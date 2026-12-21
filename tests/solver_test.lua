local root = (arg[1] or "mod") .. "/ui/"
dofile(root .. "diso_adjacency.lua")
dofile(root .. "diso_solver.lua")
dofile(root .. "diso_improver.lua")

local JUNGLE, MOUNTAIN = 5, 2
local function Rule(amount, tilesRequired, source, target)
	return { yield = 1, amount = amount, tilesRequired = tilesRequired, source = source, target = target }
end
local CAMPUS = { Rule(1, 1, "terrain", MOUNTAIN), Rule(1, 2, "feature", JUNGLE), Rule(1, 2, "anyDistrict", true) }
local HUB    = { Rule(2, 1, "river", true), Rule(2, 1, "district", 4), Rule(1, 2, "anyDistrict", true) }
local THEATER = { Rule(1, 2, "anyDistrict", true), Rule(2, 1, "wonder", true), Rule(2, 1, "district", 5), Rule(2, 1, "district", 6) }
local HARBOR = { Rule(2, 1, "district", 0), Rule(1, 2, "anyDistrict", true) }
local DISTRICTS = { { 1, CAMPUS }, { 2, HUB }, { 3, THEATER }, { 4, HARBOR }, { 5, {} }, { 6, {} },
	{ 7, CAMPUS }, { 8, HUB }, { 9, {} }, { 10, {} }, { 11, THEATER }, { 12, HARBOR } }
local CARNIVAL, COPACABANA = 5, 6

-- Axial hex map of the given radius around each center.
local function RandomProblem(centers, radius, districtCount, size)
	local problem = { tiles = {}, neighbors = {}, slots = {} }
	local function Index(q, r) return r * size + q end
	for r = 0, size - 1 do
		for q = 0, size - 1 do
			problem.tiles[Index(q, r)] = {
				terrain = math.random(6) == 1 and MOUNTAIN or 0, feature = math.random(3) == 1 and JUNGLE or -1,
				river = math.random(4) == 1, wonder = math.random(25) == 1, district = -1, anyDistrict = false, improvement = -1,
			}
			local list = {}
			for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, -1 }, { -1, 1 } }) do
				local nq, nr = q + d[1], r + d[2]
				if nq >= 0 and nr >= 0 and nq < size and nr < size then table.insert(list, Index(nq, nr)) end
			end
			problem.neighbors[Index(q, r)] = list
		end
	end
	for _, center in ipairs(centers) do
		problem.tiles[Index(center[1], center[2])] = { terrain = 0, feature = -1, improvement = -1, district = 0, anyDistrict = true }
	end
	for _, center in ipairs(centers) do
		for d = 1, districtCount do
			local slot = { city = center, district = DISTRICTS[d][1], rules = DISTRICTS[d][2], candidates = {} }
			for dr = -radius, radius do
				for dq = math.max(-radius, -dr - radius), math.min(radius, -dr + radius) do
					local index = Index(center[1] + dq, center[2] + dr)
					local tile = problem.tiles[index]
					if tile and tile.terrain ~= MOUNTAIN and not tile.anyDistrict then table.insert(slot.candidates, index) end
				end
			end
			table.insert(problem.slots, slot)
		end
	end
	for _, a in ipairs(problem.slots) do
		a.conflicts = {}
		for _, b in ipairs(problem.slots) do
			if a.city == b.city and math.min(a.district, b.district) == CARNIVAL and math.max(a.district, b.district) == COPACABANA then
				table.insert(a.conflicts, b)
			end
		end
	end
	return problem
end

-- Independent scorer used to judge the solver.
local function Evaluate(problem, positions)
	local tiles = setmetatable({}, { __index = problem.tiles })
	for slot, index in pairs(positions) do
		local tile = problem.tiles[index]
		tiles[index] = { terrain = tile.terrain, river = tile.river, feature = -1, improvement = -1, district = slot.district, anyDistrict = true }
	end
	local total = 0
	for slot, index in pairs(positions) do
		local adjacent = {}
		for i, neighbor in ipairs(problem.neighbors[index]) do adjacent[i] = tiles[neighbor] end
		for _, bonus in pairs((DISO_Adjacency.Calculate(slot.rules, tiles[index], adjacent))) do total = total + bonus end
	end
	return total
end

local function BruteForce(problem)
	local best, positions, used = 0, {}, {}
	local function Visit(i)
		local slot = problem.slots[i]
		if not slot then best = math.max(best, Evaluate(problem, positions)) return end
		Visit(i + 1)
		local rival = slot.conflicts[1]
		for _, index in ipairs(slot.candidates) do
			if not used[index] and not (rival and positions[rival]) then
				used[index], positions[slot] = true, index
				Visit(i + 1)
				used[index], positions[slot] = nil, nil
			end
		end
	end
	Visit(1)
	return best
end

math.randomseed(6)
local function Run(name, trials, centers, radius, count, size)
	local optimal, gap = 0, 0
	for _ = 1, trials do
		local problem = RandomProblem(centers, radius, count, size)
		local total = DISO_Solver.Solve(problem)
		local positions, used = {}, {}
		for _, slot in ipairs(problem.slots) do
			if slot.position then
				assert(not (slot.conflicts[1] and slot.conflicts[1].position), "exclusive districts used together")
				assert(not used[slot.position], "two districts on one tile")
				used[slot.position], positions[slot] = true, slot.position
			end
		end
		assert(Evaluate(problem, positions) == total, "reported total differs from independent score")
		local best = BruteForce(problem)
		assert(total <= best)
		if total == best then optimal = optimal + 1 end
		gap = math.max(gap, best - total)
	end
	print(string.format("%s: optimal in %d/%d, worst gap %s", name, optimal, trials, gap))
	assert(optimal >= trials * 0.9 and gap <= 1, "solver quality regressed")
end

Run("one city, 3 districts", 60, { { 3, 3 } }, 2, 3, 7)
Run("one city, 4 districts", 25, { { 2, 2 } }, 1, 4, 5)
Run("two overlapping cities", 25, { { 2, 2 }, { 4, 2 } }, 1, 2, 7)

Run("one city, all 6 districts", 6, { { 2, 2 } }, 1, 6, 5)

-- Full-size cities are too big for brute force: compare with a far longer search instead.
local matched, worst = 0, 0
for _ = 1, 12 do
	local problem = RandomProblem({ { 4, 4 } }, 3, 6, 9)
	local quick = DISO_Solver.Solve(problem)
	problem.restarts = 120
	local long = DISO_Solver.Solve(problem)
	if quick == long then matched = matched + 1 end
	worst = math.max(worst, long - quick)
end
print(string.format("full-size city: matches 120 restarts in %d/12, worst gap %s", matched, worst))
assert(matched >= 11 and worst <= 1, "solver quality regressed")

-- A campus and a holy site want the same mountains: the preferred yield gets the better tile.
do
	local function Compete(science, faith, faithWhenCopied)
		local problem = RandomProblem({ { 3, 3 } }, 2, 0, 7)
		for index, tile in pairs(problem.tiles) do
			tile.terrain, tile.feature, tile.river, tile.wonder = index <= 2 and MOUNTAIN or 0, -1, false, false
		end
		local function Slot(yield)
			local slot = { district = yield, candidates = { 8, 10 },
				rules = { { yield = yield, amount = 1, tilesRequired = 1, source = "terrain", target = MOUNTAIN } } }
			table.insert(problem.slots, slot)
			return slot
		end
		local campus, holySite = Slot(1), Slot(2)
		problem.weights = { science, faith }
		holySite.weights = faithWhenCopied and { science, faithWhenCopied }
		DISO_Solver.Solve(problem)
		return campus.bonus, holySite.bonus
	end
	local campus, holySite = Compete(2, 1)
	assert(campus > holySite, "science was not preferred")
	campus, holySite = Compete(1, 2)
	assert(holySite > campus, "faith was not preferred")
	campus, holySite = Compete(1, 1, 2)
	assert(holySite > campus, "a copied yield was not worth more")
	assert(holySite == 3 or holySite == 2, "a copied yield changed the reported adjacency")
	campus, holySite = Compete(1, 0)
	assert(campus > 0 and holySite == 0, "an ignored yield was planned")
end

-- A district kept from an earlier plan stays put and counts as built for its neighbors.
do
	local problem = { tiles = {}, neighbors = {}, slots = {} }
	for i = 0, 3 do
		problem.tiles[i] = { terrain = 0, feature = -1, improvement = -1, district = -1, anyDistrict = false }
		problem.neighbors[i] = { i - 1 >= 0 and i - 1 or nil, i + 1 <= 3 and i + 1 or nil }
	end
	problem.neighbors[0], problem.neighbors[3] = { 1 }, { 2 }
	local harbor = { district = 4, rules = HARBOR, fixed = 0, kept = true, conflicts = {} }
	local hub = { district = 2, rules = HUB, candidates = { 1, 3 }, conflicts = {} }
	problem.slots = { harbor, hub }
	DISO_Solver.Solve(problem)
	assert(harbor.position == 0 and hub.position == 1 and hub.bonus == 2, "a kept district did not count as a neighbor")
end

-- One dam per river: two cities share river 1, and only one of them may use it.
do
	local problem = RandomProblem({ { 2, 2 }, { 4, 2 } }, 1, 2, 7)
	for _, slot in ipairs(problem.slots) do
		slot.groups = {}
		for _, index in ipairs(slot.candidates) do slot.groups[index] = 1 end
	end
	DISO_Solver.Solve(problem)
	local used = 0
	for _, slot in ipairs(problem.slots) do if slot.position then used = used + 1 end end
	assert(used <= 1, "a river was dammed twice")
end

local centers = {}
for i = 0, 11 do table.insert(centers, { 4 + (i % 4) * 5, 4 + math.floor(i / 4) * 5 }) end
local start = os.clock()
local empire = RandomProblem(centers, 3, #DISTRICTS, 24)
DISO_Solver.Solve(empire)
print(string.format("12 cities, %d districts: %.2fs", 12 * #DISTRICTS, os.clock() - start))

-- Improvements that boost each other are the slowest to place. They must not cost any district adjacency.
local function DistrictTotal()
	local total = 0
	for _, slot in ipairs(empire.slots) do
		local neighbors = {}
		for i, index in ipairs(slot.position and empire.neighbors[slot.position] or {}) do neighbors[i] = empire.developed[index] end
		if slot.position then total = total + (DISO_Adjacency.Score(slot.rules, empire.developed[slot.position], neighbors)) end
	end
	return total
end
local FARM, groups = 9, {}
for city = 1, 12 do
	table.insert(groups, { improvement = FARM, rules = { Rule(1, 1, "terrain", MOUNTAIN), Rule(1, 2, "improvement", FARM) },
		candidates = empire.slots[(city - 1) * #DISTRICTS + 1].candidates, keeps = {}, limit = 3 })
end
local before = DistrictTotal()
start = os.clock()
local improvements = DISO_Improver.Place(empire, groups)
print(string.format("12 cities, %d improvements: %.2fs", #improvements, os.clock() - start))
assert(#improvements > 0 and DistrictTotal() >= before, "improvements cost the districts adjacency")
-- Comfort steers a district but stays out of its reported bonus: 3 for a mountain loses to 4 for a river.
local function PlanComfort(weight)
	local problem = { tiles = {}, neighbors = {}, weights = { 1, comfort = weight }, reported = { comfort = 0 } }
	for index = 1, 4 do
		problem.tiles[index] = { terrain = index == 1 and MOUNTAIN or 0, feature = -1, river = index == 4, district = -1, improvement = -1 }
	end
	problem.neighbors = { { 2 }, { 1 }, { 4 }, { 3 } }
	local comfort = { yield = "comfort", amount = 4, tilesRequired = 1, source = "all", conditions = { { source = "river" } } }
	problem.slots = { { district = 1, rules = { Rule(3, 1, "terrain", MOUNTAIN), comfort }, candidates = { 2, 3, 4 } } }
	DISO_Solver.Solve(problem)
	return problem.slots[1].position, problem.slots[1].bonus
end
local position, bonus = PlanComfort(1)
assert(position == 4 and bonus == 0, "comfort was ignored or reported")
position, bonus = PlanComfort(0.5)
assert(position == 2 and bonus == 3, "low comfort outweighed adjacency")
print("OK: solver tests passed")
