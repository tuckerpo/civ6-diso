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

local function AddCity(problem, view, player, city, reserved)
	local plots = view:GetCityPlots(city)
	for _, plot in ipairs(plots) do problem:AddPlot(plot) end

	for _, district in ipairs(DISO_Rules.GetDistricts(player, city)) do
		local slot = { city = city, info = district.info, district = district.info.Index, rules = district.rules }
		local built = FindBuilt(city, plots, slot.district)

		if built then
			slot.fixed = built:GetIndex()
		else
			slot.candidates = {}
			for _, plot in ipairs(plots) do
				local index, tile = plot:GetIndex(), view:GetTile(plot)
				if not reserved[index]
					and DISO_Placement.CanPlace(slot.info, plot, tile, (view:GetNeighborTiles(plot)), city) then
					table.insert(slot.candidates, index)
				end
			end
		end
		table.insert(problem.slots, slot)
	end
end

-- reserved: set of plot indices that must stay free
-- Returns { { city, info, position, bonus }, ... } for unbuilt districts, and their total bonus.
function DISO_Planner.Plan(player, view, reserved)
	local problem = CreateProblem(view)
	for _, city in player:GetCities():Members() do AddCity(problem, view, player, city, reserved) end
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
