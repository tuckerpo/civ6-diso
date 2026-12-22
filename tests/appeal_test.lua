-- Preserves, and districts that raise or lower the appeal around them, against an independent scorer.
local root = (arg[1] or "mod") .. "/ui/"
for _, name in ipairs({ "adjacency", "solver", "improver" }) do dofile(root .. "diso_" .. name .. ".lua") end

local MOUNTAIN, FOREST = 2, 5
local CAMPUS, HOLY_SITE, FACTORY, PRESERVE = 1, 2, 3, 4
local GIVES = { [CAMPUS] = 0, [HOLY_SITE] = 1, [FACTORY] = -1, [PRESERVE] = 1 }
local CHARMING = { minimum = 2, maximum = 3, unimproved = true }
local BREATHTAKING = { minimum = 4, maximum = 100, unimproved = true }

local function Rule(amount, source, target)
	return { yield = 1, amount = amount, tilesRequired = 1, source = source, target = target }
end
local RULES = {
	[CAMPUS] = { Rule(1, "terrain", MOUNTAIN) },
	[HOLY_SITE] = { Rule(1, "terrain", MOUNTAIN), Rule(1, "feature", FOREST) },
	[FACTORY] = { Rule(1, "anyDistrict", true) },
	[PRESERVE] = { Rule(1, "surroundingAppeal", CHARMING), Rule(3, "surroundingAppeal", BREATHTAKING), Rule(-9, "spoiled", true), Rule(1, "appealBand", { minimum = 4, maximum = 100 }) },
}

local function CreateTile(terrain, feature, appeal)
	return {
		terrain = terrain, feature = feature, improvement = -1, district = -1, anyDistrict = false, workable = terrain ~= MOUNTAIN,
		landAppeal = terrain == MOUNTAIN and 1 or 0, featureAppeal = feature == FOREST and 1 or 0,
		appealGiven = (terrain == MOUNTAIN and 1 or 0) + (feature == FOREST and 1 or 0), appeal = appeal or 0,
	}
end

-- A rhombus of hexes. Appeal starts as the sum of what the neighbors give, plus a little noise for rivers and the like.
local function RandomProblem(size, districts)
	local problem = { tiles = {}, neighbors = {}, slots = {} }
	for index = 0, size * size - 1 do
		local q, r = index % size, math.floor(index / size)
		problem.tiles[index] = CreateTile(math.random(6) == 1 and MOUNTAIN or 0, -1, math.random(0, 2))
		if problem.tiles[index].terrain ~= MOUNTAIN and math.random(3) == 1 then
			problem.tiles[index] = CreateTile(0, FOREST, problem.tiles[index].appeal)
		end
		problem.neighbors[index] = {}
		for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, -1 }, { -1, 1 } }) do
			local x, y = q + d[1], r + d[2]
			if x >= 0 and y >= 0 and x < size and y < size then table.insert(problem.neighbors[index], y * size + x) end
		end
	end
	for index, tile in pairs(problem.tiles) do
		tile.fixedAppeal = tile.terrain == MOUNTAIN or math.random(10) == 1 -- Mountains and water.
		for _, neighbor in ipairs(tile.fixedAppeal and {} or problem.neighbors[index]) do tile.appeal = tile.appeal + problem.tiles[neighbor].appealGiven end
	end
	for _, district in ipairs(districts) do
		local slot = { district = district, rules = RULES[district], appeal = GIVES[district], candidates = {} }
		for index = 0, size * size - 1 do
			if problem.tiles[index].terrain ~= MOUNTAIN then table.insert(slot.candidates, index) end
		end
		table.insert(problem.slots, slot)
	end
	return problem
end

-- Appeal of a tile once the districts stand, counted anew.
local function AppealOf(problem, occupants, index)
	local appeal = problem.tiles[index].appeal
	if problem.tiles[index].fixedAppeal then return appeal end
	for _, neighbor in ipairs(problem.neighbors[index]) do
		local tile, slot = problem.tiles[neighbor], occupants[neighbor]
		if slot then appeal = appeal - tile.featureAppeal + slot.appeal end
	end
	return appeal
end

local function Evaluate(problem, occupants)
	local total = 0
	for index, slot in pairs(occupants) do
		if slot.district == PRESERVE and AppealOf(problem, occupants, index) >= 4 then total = total + 1 end
		for _, neighbor in ipairs(problem.neighbors[index]) do
			local tile, other = problem.tiles[neighbor], occupants[neighbor]
			local appeal = AppealOf(problem, occupants, neighbor)
			if slot.district == PRESERVE then
				if other then total = total - 9 end
				if not other and tile.terrain ~= MOUNTAIN then total = total + (appeal >= 4 and 3 or appeal >= 2 and 1 or 0) end
			elseif slot.district == FACTORY then
				if other then total = total + 1 end
			elseif tile.terrain == MOUNTAIN or slot.district == HOLY_SITE and tile.feature == FOREST and not other then
				total = total + 1
			end
		end
	end
	return total
end

local function BruteForce(problem)
	local best, occupants = 0, {}
	local function Visit(i)
		local slot = problem.slots[i]
		if not slot then best = math.max(best, Evaluate(problem, occupants)) return end
		Visit(i + 1)
		for _, index in ipairs(slot.candidates) do
			if not occupants[index] then
				occupants[index] = slot
				Visit(i + 1)
				occupants[index] = nil
			end
		end
	end
	Visit(1)
	return best
end

local function Occupants(problem)
	local occupants = {}
	for _, slot in ipairs(problem.slots) do
		if slot.position then occupants[slot.position] = slot end
	end
	return occupants
end

math.randomseed(4)
local TRIALS, optimal, worst = 30, 0, 0
for _ = 1, TRIALS do
	local problem = RandomProblem(5, { PRESERVE, HOLY_SITE, FACTORY })
	local before = {}
	for index, tile in pairs(problem.tiles) do before[index] = tile.appeal end
	local total = DISO_Solver.Solve(problem)
	local occupants = Occupants(problem)
	assert(total == Evaluate(problem, occupants), "reported total differs from independent score")
	for index, tile in pairs(problem.developed) do
		assert(tile.appeal == AppealOf(problem, occupants, index), "the appeal after building is wrong")
		assert(problem.tiles[index].appeal == before[index], "solving changed the map")
	end
	local best = BruteForce(problem)
	if total == best then optimal = optimal + 1 end
	worst = math.max(worst, best - total)
end
print(string.format("preserve and two districts: optimal in %d/%d, worst gap %s", optimal, TRIALS, worst))
assert(optimal >= TRIALS * 0.9 and worst <= 2, "solver quality regressed")

-- A row of tiles: the factory's best spot would spoil the tile between it and the preserve.
local function PlanRow(preserveWeight)
	local problem = { tiles = {}, neighbors = {}, slots = {}, weights = { 1 } }
	for i = 1, 7 do
		problem.tiles[i] = CreateTile(0, -1, 2)
		problem.neighbors[i] = {}
		if i > 1 then table.insert(problem.neighbors[i], i - 1) end
		if i < 7 then table.insert(problem.neighbors[i], i + 1) end
	end
	problem.tiles[2].appeal, problem.tiles[4].appeal, problem.tiles[6].terrain = 1, 3, MOUNTAIN
	local preserve = { district = PRESERVE, appeal = 1, rules = RULES[PRESERVE], fixed = 3, kept = true, weights = { preserveWeight } }
	local factory = { district = FACTORY, appeal = -1, rules = { Rule(2, "terrain", MOUNTAIN) }, candidates = { 5, 7 } }
	problem.slots = { preserve, factory }
	DISO_Solver.Solve(problem)
	return factory.position, problem
end
assert(PlanRow(1) == 7, "a factory spoiled the preserve")

-- With appeal first, a district gives up any adjacency rather than spoil a tile, and is left out if it has to.
do
	local _, problem = PlanRow(10)
	local factory = problem.slots[2]
	factory.rules, factory.candidates = { Rule(9, "terrain", MOUNTAIN), Rule(1, "self") }, { 1, 5 }
	problem.tiles[1].appeal = 2
	DISO_Solver.Solve(problem)
	assert(factory.position == nil, "adjacency outweighed appeal")
end

-- Even a plain tile next to a preserve stays wild, though a holy site there would earn more and raise the appeal.
do
	local _, problem = PlanRow(10)
	problem.tiles[4].appeal, problem.tiles[1].terrain = -4, 0
	problem.slots[2] = { district = HOLY_SITE, appeal = 1, rules = { Rule(9, "terrain", 0) }, candidates = { 4, 5 } }
	DISO_Solver.Solve(problem)
	assert(problem.slots[1].position == 3 and problem.slots[2].position == 5, "a district was built next to a preserve")
end

-- An improvement on a tile next to the preserve would cost its yields.
local _, row = PlanRow(1)
local placed = DISO_Improver.Place(row, { { improvement = 9, rules = { Rule(1, "self") }, candidates = { 2, 4, 5 }, keeps = {}, limit = 3, appeal = 1 } })
assert(#placed == 1 and placed[1].position == 5, "an improvement took a tile from the preserve")
assert(row.developed[4].appeal == 3 + 1 + 1 and row.developed[6].appeal == 2 - 1 + 1, "an improvement did not raise the appeal around it")

-- An empire of overlapping cities, each planning within three tiles of its center.
local SIZE, KINDS = 24, { CAMPUS, HOLY_SITE, FACTORY, CAMPUS, HOLY_SITE, FACTORY, CAMPUS, HOLY_SITE, FACTORY, CAMPUS, HOLY_SITE, PRESERVE }
local function TimeEmpire(kinds)
	math.randomseed(9)
	local districts = {}
	for _ = 1, 12 do for _, kind in ipairs(kinds) do table.insert(districts, kind) end end
	local empire = RandomProblem(SIZE, districts)
	for i, slot in ipairs(empire.slots) do
		local city, near = math.floor((i - 1) / #kinds), {}
		local q, r = 4 + city % 4 * 5, 4 + math.floor(city / 4) * 5
		for _, index in ipairs(slot.candidates) do
			local dq, dr = index % SIZE - q, math.floor(index / SIZE) - r
			if math.max(math.abs(dq), math.abs(dr), math.abs(dq + dr)) <= 3 then table.insert(near, index) end
		end
		slot.candidates = near
	end
	local start = os.clock()
	DISO_Solver.Solve(empire)
	return os.clock() - start
end
print(string.format("12 cities, 144 districts: %.2fs with preserves, %.2fs without", TimeEmpire(KINDS),
	TimeEmpire({ CAMPUS, HOLY_SITE, FACTORY, CAMPUS, HOLY_SITE, FACTORY, CAMPUS, HOLY_SITE, FACTORY, CAMPUS, HOLY_SITE, FACTORY })))
print("OK: appeal tests passed")
