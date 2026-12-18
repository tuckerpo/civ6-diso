-- Turns the player's cities into a solver problem and returns the recommended districts.
DISO_Planner = {}

local function CreateProblem(view)
	local problem = { tiles = {}, neighbors = {}, slots = {} }

	local function AddTile(plot)
		local index = plot:GetIndex()
		problem.tiles[index] = problem.tiles[index] or view:GetTile(plot)
		return index
	end

	function problem:AddPlot(plot)
		local index = AddTile(plot)
		if not self.neighbors[index] then
			self.neighbors[index] = {}
			for _, neighbor in ipairs(view:GetRevealedNeighbors(plot)) do
				table.insert(self.neighbors[index], AddTile(neighbor))
			end
		end
		return index
	end
	return problem
end

local function FindBuilt(city, plots, districtIndex)
	for _, plot in ipairs(plots) do
		if plot:GetDistrictType() == districtIndex then
			local owner = Cities.GetPlotPurchaseCity(plot)
			if owner and owner:GetOwner() == city:GetOwner() and owner:GetID() == city:GetID() then return plot end
		end
	end
end

-- Types of the player's districts that are limited to one per empire and already placed.
-- Like turned off types, they are planned only where they stand.
local function FindClaimedTypes(player)
	local claimed = {}
	for _, district in player:GetDistricts():Members() do
		local info = GameInfo.Districts[district:GetType()]
		if info.MaxPerPlayer == 1 then claimed[info.Index] = true end
	end
	return claimed
end

local function AreExclusive(a, b)
	if a.info == b.info then return a.info.MaxPerPlayer == 1 end
	if a.city ~= b.city then return false end

	for row in GameInfo.MutuallyExclusiveDistricts() do
		if row.District == a.info.DistrictType and row.MutuallyExclusiveDistrict == b.info.DistrictType then return true end
	end
	return false
end

-- Links mutually exclusive slots and drops those ruled out by a placed district.
local function ApplyConflicts(slots)
	local allowed = {}
	for _, slot in ipairs(slots) do
		local conflicts, possible = {}, true
		if not slot.fixed then
			for _, other in ipairs(slots) do
				if other ~= slot and (AreExclusive(slot, other) or AreExclusive(other, slot)) then
					table.insert(conflicts, other)
					possible = possible and not other.fixed
				end
			end
		end
		if possible then
			slot.conflicts = conflicts
			table.insert(allowed, slot)
		end
	end
	return allowed
end

-- A yield that is also granted as another one is worth both.
local function AddCopies(weights, copies)
	if #copies == 0 then return weights end

	local combined = {}
	for yield, weight in pairs(weights) do combined[yield] = weight end
	for _, copy in ipairs(copies) do combined[copy.from] = combined[copy.from] + weights[copy.to] end
	return combined
end

local function IsIgnored(rules, weights)
	for _, rule in ipairs(rules) do
		if weights[rule.yield] > 0 then return false end
	end
	return #rules > 0
end

-- kept: when only another city is planned, this city's tacks as { [district index] = plot index }.
-- Its districts without a tack are left out.
local function AddCity(problem, view, player, city, reserved, claimed, kept)
	local plots = view:GetCityPlots(city)
	for _, plot in ipairs(plots) do problem:AddPlot(plot) end

	for _, district in ipairs(DISO_Rules.GetDistricts(player, city)) do
		local slot = { city = city, info = district.info, type = district.info.DistrictType,
			district = district.info.Index, rules = district.rules }
		slot.keepsFeature = district.limits.features ~= nil
		local onePerRiver = DISO_Placement.IsOnePerRiver(district.info)
		local built = FindBuilt(city, plots, slot.district)

		slot.weights = AddCopies(problem.weights, district.copies)
		slot.wanted = district.info.TraitType ~= nil and not built and not IsIgnored(district.rules, slot.weights)

		-- Dams, canals and the like may be built again.
		if built and not district.info.OnePerCity then built = nil end

		if built then
			slot.fixed = built:GetIndex()
		elseif kept then
			slot.fixed, slot.kept = kept[slot.district], true
			local index = slot.fixed and problem:AddPlot(Map.GetPlotByIndex(slot.fixed))
			if index and problem.tiles[index].anyDistrict then slot.fixed = nil end -- Built over since.
		else
			slot.candidates, slot.groups = {}, {}
			for _, plot in ipairs(plots) do
				local index = plot:GetIndex()
				if not reserved[index] and DISO_Placement.CanPlace(view, district, plot, city) then
					table.insert(slot.candidates, index)
					if onePerRiver then slot.groups[index] = (view:GetFloodplainRiver(plot, slot.district)) end
				end
			end
		end
		if slot.fixed or (not kept and not claimed[slot.district]) then table.insert(problem.slots, slot) end
	end
end

-- cities: founded or planned (see diso_cities)
-- options.reserved: set of plot indices that must stay free
-- options.weights: { [yield] = factor }
-- options.off: optional set of types not to plan; built ones still count
-- options.focus: optional { center = "x,y", kept = { ["x,y"] = { [district index] = plot index } } } plans only
-- the city with that center, keeping the tacks of the others.
-- Returns { { city, type, position, bonus, support }, ... } for unbuilt districts, and their total bonus.
function DISO_Planner.Plan(player, view, cities, options)
	local problem, focus, off = CreateProblem(view), options.focus, options.off or {}
	local claimed = FindClaimedTypes(player)
	for info in GameInfo.Districts() do claimed[info.Index] = claimed[info.Index] or off[info.DistrictType] end
	problem.weights = options.weights
	for _, city in ipairs(cities) do
		local center = city:GetX() .. "," .. city:GetY()
		local kept = focus and center ~= focus.center and (focus.kept[center] or {})
		AddCity(problem, view, player, city, options.reserved, claimed, kept)
	end
	problem.slots = ApplyConflicts(problem.slots)
	DISO_Solver.Solve(problem)

	local plan, total = {}, 0
	for _, slot in ipairs(problem.slots) do
		if slot.position and not slot.fixed then
			table.insert(plan, slot)
			total = total + slot.bonus
		end
	end
	return plan, total
end
