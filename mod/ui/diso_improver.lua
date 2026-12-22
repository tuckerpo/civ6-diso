-- Places improvements around a solved district layout. Pure: no game access.
-- problem: as left by DISO_Solver.Solve; problem.developed is updated with the chosen improvements.
DISO_Improver = {}

local EPSILON = 1e-6
local DISTRICT_WEIGHT = 50 -- No improvement is worth costing a district adjacency.
local SEED = { yield = "seed", amount = 0.01, tilesRequired = 1, source = "self" } -- Lets the first of a kind wait for a second.

local function Scale(rules, factor)
	local scaled = {}
	for i, rule in ipairs(rules) do
		local copy = {}
		for key, value in pairs(rule) do copy[key] = value end
		copy.amount = rule.amount * factor
		scaled[i] = copy
	end
	return scaled
end

local function CreateSlots(problem, groups)
	local slots = {}
	for _, slot in ipairs(problem.slots) do
		if slot.position then
			table.insert(slots, { fixed = slot.position, district = slot.district,
				rules = Scale(slot.rules, DISTRICT_WEIGHT), weights = slot.weights })
		end
	end
	for _, group in ipairs(groups) do
		local rules = { SEED }
		for _, rule in ipairs(group.rules) do table.insert(rules, rule) end
		for _ = 1, group.limit do
			table.insert(slots, { group = group, improvement = group.improvement, keeps = group.keeps, rules = rules, appeal = group.appeal,
				candidates = group.candidates, apart = group.apart, line = group.line })
		end
	end
	return slots
end

-- groups: { { improvement, rules, candidates, keeps, limit, apart, line, appeal }, ... }, with slots as in DISO_Solver
-- Returns { { group, position, bonus, support }, ... }, best first.
function DISO_Improver.Place(problem, groups)
	local layout = { tiles = problem.developed, neighbors = problem.neighbors, weights = problem.weights,
		slots = CreateSlots(problem, groups) }
	DISO_Solver.Solve(layout)

	local tiles, occupants, placed = layout.developed, {}, {}
	for _, slot in ipairs(layout.slots) do
		if slot.group and slot.position then
			occupants[slot.position] = slot
			table.insert(placed, slot)
		end
	end

	local function Develop(index, tile) DISO_Adjacency.Develop(tiles, problem.neighbors, index, tile) end

	local function Score(index, weights)
		local neighbors = {}
		for i, neighbor in ipairs(problem.neighbors[index]) do neighbors[i] = tiles[neighbor] end
		return (DISO_Adjacency.Score(occupants[index].group.rules, tiles[index], neighbors, weights))
	end

	-- What the improvements around a tile earn because of the one on it.
	local function Support(index, weights)
		local function Around()
			local total = 0
			for _, neighbor in ipairs(problem.neighbors[index]) do
				if occupants[neighbor] then total = total + Score(neighbor, weights) end
			end
			return total
		end
		local tile, with = tiles[index], Around()
		Develop(index, problem.developed[index])
		local without = Around()
		Develop(index, tile)
		return with - without
	end

	-- Dropping one that earns nothing may leave another without a partner.
	local dropped
	repeat
		dropped = false
		for i = #placed, 1, -1 do
			local index = placed[i].position
			if Score(index, problem.weights) + Support(index, problem.weights) <= EPSILON then
				Develop(index, problem.developed[index])
				occupants[index] = nil
				table.remove(placed, i)
				dropped = true
			end
		end
	until not dropped

	local result = {}
	for _, slot in ipairs(placed) do
		table.insert(result, { group = slot.group, position = slot.position,
			bonus = Score(slot.position), support = Support(slot.position) })
	end
	table.sort(result, function(a, b)
		if a.bonus ~= b.bonus then return a.bonus > b.bonus end
		return a.position < b.position
	end)
	problem.developed = tiles
	return result
end
