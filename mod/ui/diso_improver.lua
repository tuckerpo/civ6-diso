-- Picks tiles for improvements around a solved district layout. Pure: no game access.
-- problem: as left by DISO_Solver.Solve; problem.developed is updated with the chosen improvements.
DISO_Improver = {}

local EPSILON = 1e-6

local function Improve(tile, group)
	return {
		terrain = tile.terrain, river = tile.river, appeal = tile.appeal,
		feature = group.keeps[tile.feature] and tile.feature or -1, improvement = group.improvement,
		district = -1, anyDistrict = false,
	}
end

-- groups: { { improvement, rules, candidates, keeps, limit, apart }, ... }
-- keeps: set of features that stay on the tile; apart: two of the kind cannot touch
-- Returns { { group, position, bonus }, ... }, best first. A tile is skipped if improving it costs a district adjacency.
function DISO_Improver.Place(problem, groups)
	local tiles, weights = problem.developed, problem.weights
	local occupants, options, counts, placed = {}, {}, {}, {}
	for _, slot in ipairs(problem.slots) do
		if slot.position then occupants[slot.position] = slot end
	end

	local function Neighbors(index)
		local list = {}
		for i, neighbor in ipairs(problem.neighbors[index]) do list[i] = tiles[neighbor] end
		return list
	end

	local function DistrictValue(index)
		local total = 0
		for _, neighbor in ipairs(problem.neighbors[index]) do
			local slot = occupants[neighbor]
			if slot then
				total = total + (DISO_Adjacency.Score(slot.rules, tiles[neighbor], Neighbors(neighbor), slot.weights or weights))
			end
		end
		return total
	end

	local function TouchesOwnKind(group, index)
		for _, neighbor in ipairs(problem.neighbors[index]) do
			if tiles[neighbor].improvement == group.improvement then return true end
		end
		return false
	end

	local function Harms(group, index)
		local tile, before = tiles[index], DistrictValue(index)
		tiles[index] = Improve(tile, group)
		local after = DistrictValue(index)
		tiles[index] = tile
		return after < before - EPSILON
	end

	for _, group in ipairs(groups) do
		counts[group] = 0
		for _, index in ipairs(group.candidates) do
			local value = occupants[index] and 0
				or (DISO_Adjacency.Score(group.rules, Improve(tiles[index], group), Neighbors(index), weights))
			if value > EPSILON then
				table.insert(options, { group = group, index = index, value = value, order = #options })
			end
		end
	end
	table.sort(options, function(a, b)
		if a.value ~= b.value then return a.value > b.value end
		return a.order < b.order
	end)

	for _, option in ipairs(options) do
		local group, index = option.group, option.index
		if counts[group] < group.limit and not occupants[index]
			and not (group.apart and TouchesOwnKind(group, index)) and not Harms(group, index) then
			tiles[index] = Improve(tiles[index], group)
			occupants[index] = { rules = {} }
			counts[group] = counts[group] + 1
			table.insert(placed, { group = group, position = index,
				bonus = (DISO_Adjacency.Score(group.rules, tiles[index], Neighbors(index))) })
		end
	end
	return placed
end
