-- Runs the whole mod against a tiny fake game: catches Lua errors, not rule errors.
local root = (arg[1] or "mod") .. "/ui/"
function include(name) dofile(root .. name .. ".lua") end

local function Table(key, rows)
	local lookup = {}
	for i, row in ipairs(rows) do
		row.Index, row.Hash = i - 1, 1000 + i
		lookup[i - 1] = row
		if key then lookup[row[key]] = row end
	end
	return setmetatable(lookup, { __call = function()
		local i = 0
		return function() i = i + 1 return rows[i] end
	end })
end

local function Change(id, yield, amount, tiles, extra)
	local row = { ID = id, YieldType = yield, YieldChange = amount, TilesRequired = tiles, AdjacentResourceClass = "NO_RESOURCECLASS" }
	for k, v in pairs(extra) do row[k] = v end
	return row
end

GameInfo = {
	Yields = Table("YieldType", { { YieldType = "YIELD_SCIENCE" }, { YieldType = "YIELD_FAITH" } }),
	Terrains = Table("TerrainType", { { TerrainType = "GRASS" }, { TerrainType = "MOUNTAIN" } }),
	Features = Table("FeatureType", { { FeatureType = "JUNGLE" } }),
	Improvements = Table("ImprovementType", { { ImprovementType = "MINE" } }),
	Resources = Table("ResourceType", { { ResourceType = "IRON", ResourceClassType = "RESOURCECLASS_STRATEGIC" } }),
	Technologies = Table("TechnologyType", { { TechnologyType = "TECH_A" } }),
	Civics = Table("CivicType", { { CivicType = "CIVIC_A" } }),
	Beliefs = Table("BeliefType", { { BeliefType = "SACRED_PATH" } }),
	Buildings = Table("BuildingType", { { BuildingType = "STAVE" } }),
	Districts = Table("DistrictType", {
		{ DistrictType = "CITY_CENTER", RequiresPlacement = false },
		{ DistrictType = "CAMPUS", RequiresPlacement = true },
		{ DistrictType = "HOLY_SITE", RequiresPlacement = true },
		{ DistrictType = "LAVRA", RequiresPlacement = true, TraitType = "T_LAVRA" },
	}),
	DistrictReplaces = Table(nil, { { CivUniqueDistrictType = "LAVRA", ReplacesDistrictType = "HOLY_SITE" } }),
	Adjacency_YieldChanges = Table("ID", {
		Change("Mountain", "YIELD_SCIENCE", 1, 1, { AdjacentTerrain = "MOUNTAIN" }),
		Change("Locked", "YIELD_SCIENCE", 5, 1, { AdjacentTerrain = "MOUNTAIN", PrereqTech = "TECH_A" }),
		Change("Excluded", "YIELD_SCIENCE", 7, 1, { AdjacentTerrain = "MOUNTAIN" }),
	}),
	District_Adjacencies = Table(nil, {
		{ DistrictType = "CAMPUS", YieldChangeId = "Mountain" },
		{ DistrictType = "CAMPUS", YieldChangeId = "Locked" },
		{ DistrictType = "CAMPUS", YieldChangeId = "Excluded" },
	}),
	ExcludedAdjacencies = Table(nil, { { TraitType = "T_LAVRA", YieldChangeId = "Excluded" } }),
	DynamicModifiers = Table("ModifierType", {
		{ ModifierType = "M_ALL", CollectionType = "COLLECTION_ALL_CITIES", EffectType = "EFFECT_FEATURE_ADJACENCY" },
		{ ModifierType = "M_ONE", CollectionType = "COLLECTION_OWNER", EffectType = "EFFECT_TERRAIN_ADJACENCY" },
		{ ModifierType = "M_OTHER", CollectionType = "COLLECTION_OWNER", EffectType = "EFFECT_UNRELATED" },
	}),
	Modifiers = Table("ModifierId", {
		{ ModifierId = "PATH", ModifierType = "M_ALL" }, { ModifierId = "STAVE", ModifierType = "M_ONE" },
		{ ModifierId = "OTHER", ModifierType = "M_OTHER" },
	}),
	ModifierArguments = Table(nil, {
		{ ModifierId = "PATH", Name = "DistrictType", Value = "HOLY_SITE" }, { ModifierId = "PATH", Name = "FeatureType", Value = "JUNGLE" },
		{ ModifierId = "PATH", Name = "YieldType", Value = "YIELD_FAITH" }, { ModifierId = "PATH", Name = "Amount", Value = "1" },
		{ ModifierId = "STAVE", Name = "DistrictType", Value = "HOLY_SITE" }, { ModifierId = "STAVE", Name = "TerrainType", Value = "MOUNTAIN" },
		{ ModifierId = "STAVE", Name = "YieldType", Value = "YIELD_FAITH" }, { ModifierId = "STAVE", Name = "Amount", Value = "3" },
	}),
	TraitModifiers = Table(nil, {}),
	BeliefModifiers = Table(nil, { { BeliefType = "SACRED_PATH", ModifierID = "PATH" } }),
	BuildingModifiers = Table(nil, { { BuildingType = "STAVE", ModifierId = "STAVE" } }),
	LeaderTraits = Table(nil, {}),
	CivilizationTraits = Table(nil, { { CivilizationType = "RUSSIA", TraitType = "T_LAVRA" } }),
}

-- A 9x9 square-ish grid: terrain 1 (mountain) on even x, jungle on odd y.
local plots, SIZE = {}, 9
local OFFSETS = { [0] = { 0, 1 }, { 1, 0 }, { 1, -1 }, { 0, -1 }, { -1, 0 }, { -1, 1 } }
local function Plot(x, y)
	local constants = {
		GetX = x, GetY = y, GetIndex = y * SIZE + x, GetTerrainType = (x + 1) % 2, GetFeatureType = y % 2 - 1,
		GetImprovementType = -1, GetDistrictType = -1, GetWonderType = -1, GetResourceType = x % 3 - 2 < 0 and -1 or 0,
		IsWonderComplete = false, IsNaturalWonder = false, IsRiver = false, IsWater = false, CanHaveDistrict = true,
		GetAdjacencyYield = 1,
	}
	return setmetatable({}, { __index = function(_, name)
		assert(constants[name] ~= nil, "unmocked plot method " .. name)
		return function() return constants[name] end
	end })
end
for y = 0, SIZE - 1 do for x = 0, SIZE - 1 do plots[y * SIZE + x] = Plot(x, y) end end
Map = {
	GetPlot = function(x, y) return x >= 0 and y >= 0 and x < SIZE and y < SIZE and plots[y * SIZE + x] or nil end,
	GetAdjacentPlot = function(x, y, d) return Map.GetPlot(x + OFFSETS[d][1], y + OFFSETS[d][2]) end,
}

local function Returns(value) return function() return value end end
local city = { GetX = Returns(4), GetY = Returns(4), GetID = Returns(1), GetName = Returns("City"),
	GetBuildings = Returns({ HasBuilding = Returns(true) }) }
local player = {
	GetID = Returns(0), GetTechs = Returns({ HasTech = Returns(false) }), GetCulture = Returns({ HasCivic = Returns(false) }),
	GetReligion = Returns({ GetPantheon = Returns(0) }), GetResources = Returns({ IsResourceVisible = Returns(true) }),
	GetCities = Returns({ GetCount = Returns(1), Members = function() return ipairs({ city }) end }),
}
Players = { [0] = player }
PlayerConfigurations = { [0] = { GetLeaderTypeName = Returns("PETER"), GetCivilizationTypeName = Returns("RUSSIA") } }
PlayersVisibility = { [0] = { IsRevealed = function(_, x) return x < 7 end } }
DirectionTypes = { NUM_DIRECTION_TYPES = 6 }
GameConfiguration = { GetRuleSet = Returns("RULESET_STANDARD") }
Game = { GetLocalPlayer = Returns(0), GetCurrentGameTurn = Returns(1) }
Locale = { Lookup = function(text) return text end }

local handlers = {}
Events = setmetatable({}, { __index = function(_, name) return { Add = function(f) handlers[name] = f end } end })

local log, realPrint = {}, print
print = function(...) table.insert(log, table.concat({ ... }, "\t")) end
include("diso_main")
handlers.LoadGameViewStateDone()
handlers.LocalPlayerTurnBegin()
print = realPrint

local output = table.concat(log, "\n")
if arg[2] then print(output) end
local names = {}
for _, district in ipairs(DISO_Rules.GetDistricts(player, city)) do
	local ids = {}
	for _, rule in ipairs(district.rules) do table.insert(ids, rule.id) end
	table.sort(ids)
	table.insert(names, district.info.DistrictType .. ":" .. table.concat(ids, "+"))
end
local actual = table.concat(names, " ")
assert(actual == "CAMPUS:Mountain LAVRA:PATH+STAVE", actual)
assert(output:find("CHECK turn 1 City: 2 districts", 1, true), output)
print("OK: smoke test passed")
