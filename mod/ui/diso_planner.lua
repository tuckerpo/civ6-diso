-- Turns the player's cities into a solver problem and returns the recommended districts.
DISO_Planner = {}

local MAX_IMPROVEMENTS, MAX_PARTNERS = 2, 3 -- Of each kind per city; more if they boost each other, as some need two neighbors.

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

local function BelongsTo(plot, city)
	local owner = Cities.GetPlotPurchaseCity(plot)
	return owner ~= nil and owner:GetOwner() == city:GetOwner() and owner:GetID() == city:GetID()
end

local function FindBuilt(city, plots, districtIndex)
	for _, plot in ipairs(plots) do
		if plot:GetDistrictType() == districtIndex and BelongsTo(plot, city) then return plot end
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

local function Concat(...)
	local all = {}
	for _, list in ipairs({ ... }) do
		for _, item in ipairs(list) do table.insert(all, item) end
	end
	return all
end

-- Turns the yields of each rule into a single amount per tile; without weights, their plain sum.
local function SumYields(rules, weights)
	local summed = {}
	for i, rule in ipairs(rules) do
		local amount = 0
		for yield, change in pairs(rule.yields) do amount = amount + change * (weights and weights[yield] or 1) end
		summed[i] = { id = rule.id, yield = DISO_Rules.APPEAL, amount = amount, tilesRequired = rule.tilesRequired,
			source = rule.source, target = rule.target }
	end
	return summed
end

local SPOILED_TILES = 3 -- What building next to a Preserve costs, in tiles of the best appeal: more than it could ever make up for.

-- What the solver weighs for a district that earns from the appeal around it. Those tiles have to stay wild.
local function WeighAppeal(rules, weights)
	local weighed, best = SumYields(rules, weights), 0
	for _, rule in ipairs(weighed) do best = math.max(best, rule.amount) end
	if best > 0 then
		table.insert(weighed, { id = "SPOILED", yield = DISO_Rules.APPEAL, amount = -SPOILED_TILES * best, tilesRequired = 1,
			source = "spoiled", target = true })
	end
	return weighed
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
			district = district.info.Index, appeal = district.info.Appeal, comforts = district.comforts, appeals = district.appeals,
			rules = Concat(district.rules, district.comforts, WeighAppeal(district.appeals, problem.weights)) }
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
				local keepsResource = problem.off[problem.tiles[index].resource]
				if not reserved[index] and not keepsResource and DISO_Placement.CanPlace(view, district, plot, city) then
					table.insert(slot.candidates, index)
					if onePerRiver then slot.groups[index] = (view:GetFloodplainRiver(plot, slot.district)) end
				end
			end
		end
		if slot.fixed or (not kept and not claimed[slot.district]) then table.insert(problem.slots, slot) end
	end
end

-- The tiles where the city could build the improvement, and how many it may still get.
local function CreateGroup(view, city, improvement, reserved)
	local info = improvement.info
	local limit = improvement.likesOwnKind and MAX_PARTNERS or MAX_IMPROVEMENTS
	local group = {
		city = city, type = info.ImprovementType, improvement = info.Index, rules = improvement.rules,
		appeal = info.Appeal, candidates = {}, keeps = {}, limit = info.OnePerCity and 1 or limit,
		apart = not info.SameAdjacentValid, line = info.BuildInLine,
	}
	for _, plot in ipairs(view:GetCityPlots(city)) do
		local feature = view:GetTile(plot).feature
		if plot:GetImprovementType() == info.Index and BelongsTo(plot, city) then
			group.limit = group.limit - 1
		elseif not reserved[plot:GetIndex()] and DISO_Placement.CanImprove(view, improvement, plot, city) then
			table.insert(group.candidates, plot:GetIndex())
			group.keeps[feature] = DISO_Placement.ImprovementKeeps(info.ImprovementType, feature)
		end
	end
	return group
end

-- Improvements never raise a district's adjacency, so they are placed around the finished districts.
local function PlanImprovements(problem, view, player, cities, off, reserved)
	local groups = {}
	for _, improvement in ipairs(DISO_Rules.GetImprovements(player)) do
		if not off[improvement.info.ImprovementType] then
			for _, city in ipairs(cities) do table.insert(groups, CreateGroup(view, city, improvement, reserved)) end
		end
	end
	return DISO_Improver.Place(problem, groups)
end

-- The housing and amenities the city gets because of where the district stands. For one that seeks appeal, also
-- how many breathtaking and charming tiles around it stay wild, and the yields it adds to them.
local function CountExtras(problem, slot)
	local totals, neighbors = { housing = 0, amenities = 0, breathtaking = 0, charming = 0 }, {}
	for i, index in ipairs(problem.neighbors[slot.position]) do neighbors[i] = problem.developed[index] end
	for _, rule in ipairs(slot.comforts) do
		local amount = DISO_Adjacency.Score({ rule }, problem.developed[slot.position], neighbors)
		totals[rule.grants] = totals[rule.grants] + amount
	end
	totals.tileYields = DISO_Adjacency.Score(SumYields(slot.appeals), problem.developed[slot.position], neighbors)
	for level, band in pairs(#slot.appeals > 0 and DISO_Rules.GetAppealLevels(slot.type) or {}) do
		local rule = { amount = 1, tilesRequired = 1, source = "surroundingAppeal", target = band }
		totals[level] = DISO_Adjacency.Score({ rule }, problem.developed[slot.position], neighbors)
	end
	return totals
end

local function CenterOf(city) return city:GetX() .. "," .. city:GetY() end

-- cities: founded or planned (see diso_cities)
-- options.reserved: set of plot indices that must stay free
-- options.weights: { [yield] = factor }
-- options.off: optional set of district and improvement types not to plan, though built ones still count,
-- and of resources not to build districts on
-- options.focus: optional { center = "x,y", kept = { ["x,y"] = { [district index] = plot index } },
-- improvements = { [plot index] = improvement index } } plans only the city with that center, keeping the tacks of the others.
-- Returns { { city, type, position, bonus, support, housing, amenities, breathtaking, charming, tileYields }, ... } for unbuilt districts and improvements,
-- and their total bonus.
function DISO_Planner.Plan(player, view, cities, options)
	local problem, focus, off = CreateProblem(view), options.focus, options.off or {}
	local claimed = FindClaimedTypes(player)
	for info in GameInfo.Districts() do claimed[info.Index] = claimed[info.Index] or off[info.DistrictType] end
	local reserved, planned = {}, {}
	for index in pairs(options.reserved) do reserved[index] = true end
	for index, improvement in pairs(focus and focus.improvements or {}) do
		local plot, typeName = Map.GetPlotByIndex(index), GameInfo.Improvements[improvement].ImprovementType
		reserved[index] = true
		view:Improve(plot, improvement, DISO_Placement.ImprovementKeeps(typeName, view:GetTile(plot).feature))
	end

	problem.weights, problem.off = options.weights, off
	problem.reported = { [DISO_Rules.COMFORT] = 0, [DISO_Rules.APPEAL] = 0 }
	for _, city in ipairs(cities) do
		local center = CenterOf(city)
		local kept = focus and center ~= focus.center and (focus.kept[center] or {})
		if not kept then table.insert(planned, city) end
		AddCity(problem, view, player, city, reserved, claimed, kept)
	end
	problem.slots = ApplyConflicts(problem.slots)
	DISO_Solver.Solve(problem)

	local improvements = PlanImprovements(problem, view, player, planned, off, reserved) -- They change the appeal around them.
	local plan, total = {}, 0
	for _, slot in ipairs(problem.slots) do
		if slot.position and not slot.fixed then
			for name, amount in pairs(CountExtras(problem, slot)) do slot[name] = amount end
			table.insert(plan, slot)
			total = total + slot.bonus
		end
	end
	for _, entry in ipairs(improvements) do
		table.insert(plan, { city = entry.group.city, type = entry.group.type, position = entry.position,
			bonus = entry.bonus, support = entry.support, housing = 0, amenities = 0,
			breathtaking = 0, charming = 0, tileYields = 0 })
		total = total + entry.bonus
	end
	return plan, total
end
