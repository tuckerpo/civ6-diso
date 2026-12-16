-- Assigns districts to tiles to maximize total adjacency. Pure: no game access.
-- problem.tiles[index]     tile facts (see diso_adjacency)
-- problem.neighbors[index] list of adjacent tile indices
-- problem.slots            { { rules, district, candidates } or { rules, district, fixed }, ... }
-- Sets slot.position (nil when the district adds nothing) and slot.bonus; returns the total.
DISO_Solver = {}

local RESTARTS = 4
local MAX_SWEEPS = 12
local EPSILON = 1e-6
local ROUNDING_WEIGHT = 0.01 -- Breaks ties in favor of nearly completed half bonuses.

local function DevelopedTile(tile, district)
	return {
		terrain = tile.terrain, river = tile.river,
		feature = -1, improvement = -1,
		district = district, anyDistrict = true,
	}
end

local function CreateBoard(problem)
	local tiles, neighbors = {}, problem.neighbors
	local board = { occupants = {} }
	for index, tile in pairs(problem.tiles) do tiles[index] = tile end

	local function Score(index)
		local slot = board.occupants[index]
		if not slot then return 0, 0 end

		local adjacent = {}
		for i, neighbor in ipairs(neighbors[index]) do adjacent[i] = tiles[neighbor] end
		return DISO_Adjacency.Score(slot.rules, tiles[index], adjacent)
	end

	local function AreaValue(index)
		local total, unrounded = Score(index)
		for _, neighbor in ipairs(neighbors[index]) do
			if board.occupants[neighbor] then
				local neighborTotal, neighborUnrounded = Score(neighbor)
				total, unrounded = total + neighborTotal, unrounded + neighborUnrounded
			end
		end
		return total + ROUNDING_WEIGHT * unrounded, total
	end

	board.Score = Score

	-- Place and Lift return the change in value (with and without the tie-break).
	function board.Place(slot, index)
		local before, beforeTotal = AreaValue(index)
		slot.position, board.occupants[index] = index, slot
		if not slot.fixed then tiles[index] = DevelopedTile(problem.tiles[index], slot.district) end
		local after, afterTotal = AreaValue(index)
		return after - before, afterTotal - beforeTotal
	end

	function board.Lift(slot)
		local index = slot.position
		local before, beforeTotal = AreaValue(index)
		slot.position, board.occupants[index] = nil, nil
		tiles[index] = problem.tiles[index]
		local after, afterTotal = AreaValue(index)
		return before - after, beforeTotal - afterTotal
	end

	return board
end

-- Puts an unplaced slot on its best free tile; returns the value gained.
local function PlaceBest(board, slot)
	local best, bestGain = nil, EPSILON
	for _, index in ipairs(slot.candidates) do
		if not board.occupants[index] then
			local gain = board.Place(slot, index)
			board.Lift(slot)
			if gain > bestGain then best, bestGain = index, gain end
		end
	end
	return best and board.Place(slot, best) or 0
end

local function Relocate(board, slot)
	local old = slot.position
	local loss = old and board.Lift(slot) or 0
	local gain = PlaceBest(board, slot)
	if gain > loss + EPSILON then return true end

	if slot.position then board.Lift(slot) end
	if old then board.Place(slot, old) end
	return false
end

-- Takes another slot's tile and lets that slot find a new home.
local function Displace(board, slot, index)
	local other, old = board.occupants[index], slot.position
	if not other or other == slot or other.fixed then return false end

	local loss = old and board.Lift(slot) or 0
	loss = loss + board.Lift(other)
	local gain = board.Place(slot, index)
	gain = gain + PlaceBest(board, other)
	if gain > loss + EPSILON then return true end

	if other.position then board.Lift(other) end
	board.Lift(slot)
	board.Place(other, index)
	if old then board.Place(slot, old) end
	return false
end

local function Sweep(board, order)
	local improved = false
	for _, slot in ipairs(order) do improved = Relocate(board, slot) or improved end
	if improved then return true end

	for _, slot in ipairs(order) do
		for _, index in ipairs(slot.candidates) do improved = Displace(board, slot, index) or improved end
	end
	return improved
end

local function RotatedOrder(slots, restart)
	local order, count = {}, #slots
	local offset = math.floor(count * restart / RESTARTS)
	for i = 1, count do order[i] = slots[(i - 1 + offset) % count + 1] end
	return order
end

-- Drops districts that earn nothing for themselves or their neighbors.
local function Prune(board, slots)
	for _, slot in ipairs(slots) do
		local index = slot.position
		if index then
			local _, loss = board.Lift(slot)
			if loss > 0 then board.Place(slot, index) end
		end
	end
end

local function Total(board, slots)
	local total = 0
	for _, slot in ipairs(slots) do
		if slot.position then total = total + (board.Score(slot.position)) end
	end
	return total
end

function DISO_Solver.Solve(problem)
	local movable, best, bestTotal = {}, {}, nil
	for _, slot in ipairs(problem.slots) do
		if not slot.fixed then table.insert(movable, slot) end
	end

	local function StartBoard()
		local board = CreateBoard(problem)
		for _, slot in ipairs(problem.slots) do
			slot.position = nil
			if slot.fixed then board.Place(slot, slot.fixed) end
		end
		return board
	end

	for restart = 0, RESTARTS - 1 do
		local board = StartBoard()
		local order = RotatedOrder(movable, restart)
		for _ = 1, MAX_SWEEPS do
			if not Sweep(board, order) then break end
		end
		Prune(board, movable)

		local total = Total(board, problem.slots)
		if not bestTotal or total > bestTotal then
			bestTotal, best = total, {}
			for _, slot in ipairs(movable) do best[slot] = slot.position end
		end
	end

	local board = StartBoard()
	for _, slot in ipairs(movable) do
		if best[slot] then board.Place(slot, best[slot]) end
	end
	for _, slot in ipairs(problem.slots) do
		slot.bonus = slot.position and (board.Score(slot.position)) or 0
	end
	return bestTotal
end
