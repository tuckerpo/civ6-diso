-- Assigns districts to tiles to maximize total adjacency. Pure: no game access.
-- problem.tiles[index]     tile facts (see diso_adjacency)
-- problem.neighbors[index] list of adjacent tile indices
-- problem.weights         optional { [yield] = factor } to favor some yields
-- problem.reported        optional { [yield] = factor } for the unweighted results, to leave some yields out
-- problem.slots            { { rules, district, candidates } or { rules, district, fixed }, ... }
-- slot.weights             optional, replaces problem.weights for this slot
-- slot.conflicts           optional list of slots that cannot be used together with this one
-- slot.groups              optional { [index] = key }: only one slot may use each key (dams on a river)
-- slot.improvement         builds this improvement instead of a district; slot.keeps is the set of features it leaves
-- slot.apart, slot.line    improvements of the kind cannot touch, or only as a line that never branches or bunches up
-- slot.wanted              place it on a harmless tile even when it earns nothing
-- slot.keepsFeature        building it leaves the woods, rainforest or marsh in place
-- slot.appeal              what it adds to the appeal of the tiles around it
-- slot.kept               a fixed district not built yet, such as one planned earlier
-- Sets slot.position (nil when the district adds nothing), slot.bonus (its own adjacency)
-- and slot.support (adjacency it gives to neighbors),
-- both unweighted, and problem.developed, the tiles once all districts stand; returns the weighted total.
DISO_Solver = {}

local MIN_RESTARTS, MAX_RESTARTS = 2, 24
local RESTART_BUDGET = 240 -- Slots times restarts, so small empires search harder.
local MAX_SWEEPS = 12
local EPSILON = 1e-6
local NONE = {}
local ROUNDING_WEIGHT = 0.01 -- Breaks ties in favor of nearly completed half bonuses.

-- spoiled: a tile that could have been left wild for a Preserve
local function DevelopedTile(tile, slot)
	local keepsFeature = slot.keepsFeature or slot.keeps and slot.keeps[tile.feature]
	local appealGiven = (slot.appeal or 0) + (tile.landAppeal or 0) + (keepsFeature and tile.featureAppeal or 0)
	if slot.improvement then
		return {
			spoiled = tile.workable, terrain = tile.terrain, river = tile.river, appeal = tile.appeal,
			freshWater = tile.freshWater, homeContinent = tile.homeContinent,
			feature = keepsFeature and tile.feature or -1, improvement = slot.improvement,
			district = -1, anyDistrict = false, appealGiven = appealGiven, fixedAppeal = tile.fixedAppeal, workable = tile.workable,
		}
	end
	return {
		spoiled = tile.workable, terrain = tile.terrain, river = tile.river, appeal = tile.appeal,
		feature = keepsFeature and tile.feature or -1, improvement = -1,
		district = slot.district, anyDistrict = true, appealGiven = appealGiven, fixedAppeal = tile.fixedAppeal,
	}
end

local APPEAL_SOURCES = { appeal = true, appealPercent = true, appealBand = true, surroundingAppeal = true }

-- Notes which slots depend on appeal: that of their own tile, or that of the tiles around them.
-- Returns whether any does, and whether any looks at the tiles around it.
local function FindAppealSeekers(slots)
	local any, around = false, false
	for _, slot in ipairs(slots) do
		slot.looksAround = false
		for _, rule in ipairs(slot.rules) do
			any = any or APPEAL_SOURCES[rule.source] == true
			slot.looksAround = slot.looksAround or rule.source == "surroundingAppeal"
		end
		around = around or slot.looksAround
	end
	return any, around
end

-- { [index] = the tiles two steps away }, as a district there changes the appeal of the tiles between.
local function FindSecondRing(neighbors)
	local touching, ring = {}, {}
	for index, list in pairs(neighbors) do
		for _, neighbor in ipairs(list) do
			touching[neighbor] = touching[neighbor] or {}
			table.insert(touching[neighbor], index)
		end
	end
	for index, list in pairs(neighbors) do
		local seen = { [index] = true }
		ring[index] = {}
		for _, neighbor in ipairs(list) do seen[neighbor] = true end
		for _, neighbor in ipairs(list) do
			for _, far in ipairs(touching[neighbor]) do
				if not seen[far] then
					seen[far] = true
					table.insert(ring[index], far)
				end
			end
		end
	end
	return ring
end

local function CopyTile(tile)
	local copy = {}
	for key, value in pairs(tile) do copy[key] = value end
	return copy
end

-- tracksAppeal: whether placing a district has to update the appeal around it
-- secondRing: set when a slot looks at the appeal of the tiles around it
local function CreateBoard(problem, tracksAppeal, secondRing)
	local tiles, original, neighbors = {}, {}, problem.neighbors
	local board = { tiles = tiles, occupants = {}, claims = {} }
	for index, tile in pairs(problem.tiles) do
		original[index] = tracksAppeal and CopyTile(tile) or tile
		tiles[index] = original[index]
	end

	local function Develop(index, tile)
		if tracksAppeal then DISO_Adjacency.Develop(tiles, neighbors, index, tile) else tiles[index] = tile end
	end

	local adjacent = {} -- Reused: scoring is the hot path.
	local function Score(index, weighted)
		local slot = board.occupants[index]
		if not slot or #slot.rules == 0 then return 0, 0 end

		local weights = weighted and (slot.weights or problem.weights) or not weighted and problem.reported or nil
		local around = neighbors[index]
		for i = 1, 6 do adjacent[i] = around[i] and tiles[around[i]] end
		return DISO_Adjacency.Score(slot.rules, tiles[index], adjacent, weights)
	end

	local function AreaValue(index)
		local total, unrounded = Score(index, true)
		for _, neighbor in ipairs(neighbors[index]) do
			if board.occupants[neighbor] then
				local neighborTotal, neighborUnrounded = Score(neighbor, true)
				total, unrounded = total + neighborTotal, unrounded + neighborUnrounded
			end
		end
		for _, far in ipairs(secondRing and secondRing[index] or NONE) do
			local occupant = board.occupants[far]
			if occupant and occupant.looksAround then
				local farTotal, farUnrounded = Score(far, true)
				total, unrounded = total + farTotal, unrounded + farUnrounded
			end
		end
		return total + ROUNDING_WEIGHT * unrounded, total
	end

	board.Score = Score

	-- Unweighted adjacency of the districts around a tile.
	function board.SurroundingBonus(index)
		local total = 0
		for _, neighbor in ipairs(neighbors[index]) do total = total + (Score(neighbor)) end
		return total
	end

	local function GroupOf(slot, index) return slot.groups and slot.groups[index] end

	local function FindOwnKind(slot, index)
		local touching = {}
		for _, neighbor in ipairs(neighbors[index] or {}) do
			if tiles[neighbor].improvement == slot.improvement then table.insert(touching, neighbor) end
		end
		return touching
	end

	local function SuitsOwnKind(slot, index)
		if not (slot.apart or slot.line) then return true end

		local touching = FindOwnKind(slot, index)
		if slot.apart then return #touching == 0 end
		for _, segment in ipairs(touching) do
			local others = FindOwnKind(slot, segment)
			if #others > 1 then return false end
			for _, other in ipairs(others) do
				if other == touching[1] or other == touching[2] then return false end
			end
		end
		return #touching <= 2
	end

	function board.IsFree(slot, index)
		local group = GroupOf(slot, index)
		return not board.occupants[index] and not (group and board.claims[group]) and SuitsOwnKind(slot, index)
	end

	-- Place and Lift return the change in value (with and without the tie-break).
	function board.Place(slot, index)
		local before, beforeTotal = AreaValue(index)
		slot.position, board.occupants[index] = index, slot
		local group = GroupOf(slot, index)
		if group then board.claims[group] = slot end
		if not slot.fixed or slot.kept then Develop(index, DevelopedTile(original[index], slot)) end
		local after, afterTotal = AreaValue(index)
		return after - before, afterTotal - beforeTotal
	end

	-- What Place would gain, leaving the board unchanged.
	function board.Try(slot, index)
		local before = AreaValue(index)
		local tile = tiles[index]
		board.occupants[index] = slot
		Develop(index, DevelopedTile(tile, slot))
		local after = AreaValue(index)
		board.occupants[index] = nil
		Develop(index, tile)
		return after - before
	end

	function board.Lift(slot)
		local index = slot.position
		local before, beforeTotal = AreaValue(index)
		slot.position, board.occupants[index] = nil, nil
		local group = GroupOf(slot, index)
		if group then board.claims[group] = nil end
		Develop(index, original[index])
		local after, afterTotal = AreaValue(index)
		return before - after, beforeTotal - afterTotal
	end

	return board
end

local function IsBlocked(slot)
	for _, rival in ipairs(slot.conflicts or {}) do
		if rival.position then return true end
	end
	return false
end

-- Puts an unplaced slot on its best free tile if it gains more than the minimum; returns the gain.
local function PlaceBest(board, slot, minimum)
	if IsBlocked(slot) then return 0 end

	local best, bestGain = nil, minimum or EPSILON
	for _, index in ipairs(slot.candidates) do
		if board.IsFree(slot, index) then
			local gain = board.Try(slot, index)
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
	if not other or other == slot or other.fixed or IsBlocked(slot) then return false end

	local loss = old and board.Lift(slot) or 0
	loss = loss + board.Lift(other)
	if board.IsFree(slot, index) then
		local gain = board.Place(slot, index)
		gain = gain + PlaceBest(board, other)
		if gain > loss + EPSILON then return true end
	end

	if other.position then board.Lift(other) end
	if slot.position then board.Lift(slot) end
	board.Place(other, index)
	if old then board.Place(slot, old) end
	return false
end

-- Removes the slots that exclude this one if using it instead is better.
local function Supplant(board, slot)
	if slot.position or not IsBlocked(slot) then return false end

	local removed, loss = {}, 0
	for _, rival in ipairs(slot.conflicts) do
		if rival.position then
			table.insert(removed, { slot = rival, index = rival.position })
			loss = loss + board.Lift(rival)
		end
	end
	if PlaceBest(board, slot) > loss + EPSILON then return true end

	if slot.position then board.Lift(slot) end
	for _, entry in ipairs(removed) do board.Place(entry.slot, entry.index) end
	return false
end

local function Sweep(board, order)
	local improved = false
	for _, slot in ipairs(order) do
		improved = Relocate(board, slot) or improved
		improved = Supplant(board, slot) or improved
	end
	if improved then return true end

	for _, slot in ipairs(order) do
		for _, index in ipairs(slot.candidates) do improved = Displace(board, slot, index) or improved end
	end
	return improved
end

-- Deterministic shuffle, so the same map always gives the same plan.
local function ShuffledOrder(slots, seed)
	local order, state = {}, seed
	for i, slot in ipairs(slots) do order[i] = slot end
	if seed == 0 then return order end

	for i = #order, 2, -1 do
		state = (state * 1103 + 12345) % 65536
		local j = state % i + 1
		order[i], order[j] = order[j], order[i]
	end
	return order
end

-- Starts slots that look around on varied tiles: once other districts stand near one, no single move gets it away.
local function Scatter(board, slots, seed)
	for i, slot in ipairs(slots) do
		local index = slot.looksAround and slot.candidates[(seed * 7 + i * 13) % math.max(#slot.candidates, 1) + 1]
		if index and board.IsFree(slot, index) and not IsBlocked(slot) then board.Place(slot, index) end
	end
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
		if slot.position then total = total + (board.Score(slot.position, true)) end
	end
	return total
end

function DISO_Solver.Solve(problem)
	local movable, best, bestTotal = {}, {}, nil
	for _, slot in ipairs(problem.slots) do
		if not slot.fixed then table.insert(movable, slot) end
	end

	local tracksAppeal, looksAround = FindAppealSeekers(problem.slots)
	local secondRing = looksAround and FindSecondRing(problem.neighbors) or nil

	local function StartBoard()
		local board = CreateBoard(problem, tracksAppeal, secondRing)
		for _, slot in ipairs(problem.slots) do
			slot.position = nil
			if slot.fixed then board.Place(slot, slot.fixed) end
		end
		return board
	end

	local restarts = problem.restarts
		or math.max(MIN_RESTARTS, math.min(MAX_RESTARTS, math.floor(RESTART_BUDGET / math.max(#movable, 1))))
	for restart = 0, restarts - 1 do
		local board = StartBoard()
		local order = ShuffledOrder(movable, restart)
		if restart % 2 == 1 then Scatter(board, movable, restart) end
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
	for _, slot in ipairs(movable) do
		if slot.wanted and not slot.position then PlaceBest(board, slot, -EPSILON) end
	end
	for _, slot in ipairs(problem.slots) do
		slot.bonus = slot.position and (board.Score(slot.position)) or 0
	end
	for _, slot in ipairs(movable) do
		local index = slot.position
		slot.support = 0
		if index then
			local with = board.SurroundingBonus(index)
			board.Lift(slot)
			slot.support = with - board.SurroundingBonus(index)
			board.Place(slot, index)
		end
	end
	problem.developed = board.tiles
	return bestTotal
end
