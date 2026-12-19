local root = (arg[1] or "mod") .. "/ui/"
for _, name in ipairs({ "adjacency", "solver", "improver" }) do dofile(root .. "diso_" .. name .. ".lua") end

local CAMPUS, PYRAMID, JUNGLE, MINE = 1, 7, 5, 9
local LIKES_CAMPUS = { { yield = 1, amount = 1, tilesRequired = 1, source = "district", target = CAMPUS } }
local LIKES_JUNGLE = { { yield = 1, amount = 1, tilesRequired = 2, source = "feature", target = JUNGLE } }
local LIKES_OWN_KIND = { { yield = 1, amount = 1, tilesRequired = 1, source = "improvement", target = PYRAMID } }
local LIKES_MINES = { { yield = 1, amount = 1, tilesRequired = 1, source = "improvement", target = MINE } }

-- A row of tiles, each touching the next, with a built district on the given tile.
local function Row(length, district, rules, changes)
	local problem = { tiles = {}, neighbors = {}, slots = { { district = CAMPUS, rules = rules, fixed = district } } }
	for i = 1, length do
		problem.tiles[i] = { terrain = 0, feature = -1, improvement = -1, district = -1, anyDistrict = false }
		for key, value in pairs(changes[i] or {}) do problem.tiles[i][key] = value end
		problem.neighbors[i] = {}
		if i > 1 then table.insert(problem.neighbors[i], i - 1) end
		if i < length then table.insert(problem.neighbors[i], i + 1) end
	end
	problem.tiles[district].district, problem.tiles[district].anyDistrict = CAMPUS, true
	DISO_Solver.Solve(problem)
	return problem
end

local function Group(changes)
	local group = { improvement = PYRAMID, rules = LIKES_CAMPUS, candidates = { 1, 2, 3, 4, 5 }, keeps = {}, limit = 2 }
	for key, value in pairs(changes or {}) do group[key] = value end
	return group
end

local function Check(name, expected, problem, ...)
	local spots = {}
	for _, entry in ipairs(DISO_Improver.Place(problem, { ... })) do
		table.insert(spots, string.format("%d%+d", entry.position, entry.bonus))
	end
	local actual = table.concat(spots, " ")
	assert(actual == expected, string.format("%s: expected '%s', got '%s'", name, expected, actual))
end

Check("both sides of the campus", "2+1 4+1", Row(5, 3, {}, {}), Group())
Check("no more than the limit", "2+1", Row(5, 3, {}, {}), Group({ limit = 1 }))
Check("nothing left to build", "", Row(5, 3, {}, {}), Group({ limit = 0 }))
Check("only its own candidates", "4+1", Row(5, 3, {}, {}), Group({ candidates = { 4, 5 } }))
Check("one tile each", "2+1 4+1", Row(5, 3, {}, {}), Group({ limit = 1 }), Group({ improvement = 8, limit = 1 }))
Check("apart from one already built", "4+1", Row(5, 3, {}, { { improvement = PYRAMID } }), Group({ apart = true }))
Check("next to one already built", "2+1 4+1", Row(5, 3, {}, { { improvement = PYRAMID } }), Group())

local woods = { [2] = { feature = JUNGLE }, [4] = { feature = JUNGLE } }
Check("woods that a district needs", "", Row(5, 3, LIKES_JUNGLE, woods), Group())
Check("woods that stay", "2+1 4+1", Row(5, 3, LIKES_JUNGLE, woods), Group({ keeps = { [JUNGLE] = true } }))
Check("woods that nobody needs", "2+1 4+1", Row(5, 3, {}, woods), Group())
Check("a mine that a district needs", "4+1", Row(5, 3, LIKES_MINES, { [2] = { improvement = MINE } }), Group())

Check("partners that earn nothing alone", "4+1 5+1", Row(5, 1, {}, {}), Group({ rules = LIKES_OWN_KIND, candidates = { 2, 4, 5 } }))
Check("no partner in reach", "", Row(5, 1, {}, {}), Group({ rules = LIKES_OWN_KIND, candidates = { 2, 4 } }))
Check("a partner already built", "2+1", Row(5, 1, {}, { [3] = { improvement = PYRAMID } }),
	Group({ rules = LIKES_OWN_KIND, candidates = { 2 } }))

-- Six tiles around a seventh, which all touch: a wall may pass through, but not fork or bunch up.
local function Ring(limit, changes)
	local problem = { tiles = {}, neighbors = {}, slots = {}, developed = {} }
	for i = 1, 7 do
		problem.developed[i] = { terrain = 0, feature = -1, improvement = -1, district = -1, anyDistrict = false }
		problem.neighbors[i] = i == 7 and { 1, 2, 3, 4, 5, 6 } or { i % 6 + 1, (i - 2) % 6 + 1, 7 }
	end
	local group = Group({ rules = LIKES_OWN_KIND, candidates = { 1, 2, 3, 4, 5, 6, 7 }, limit = limit })
	for key, value in pairs(changes) do group[key] = value end
	local total = 0
	for _, entry in ipairs(DISO_Improver.Place(problem, { group })) do total = total + entry.bonus end
	return total, problem
end
assert(Ring(3, {}) == 6, "three partners should bunch up")
local total, walls = Ring(3, { line = true })
assert(total == 4, "a wall of three should earn 4, got " .. total)
for i = 1, 7 do
	local touching = 0
	for _, neighbor in ipairs(walls.neighbors[i]) do
		if walls.developed[neighbor].improvement == PYRAMID then touching = touching + 1 end
	end
	assert(walls.developed[i].improvement ~= PYRAMID or touching <= 2, "a wall forked")
end

local ignored = Row(5, 3, {}, {})
ignored.weights = { [1] = 0 }
Check("an ignored yield", "", ignored, Group())
print("OK: improver tests passed")
