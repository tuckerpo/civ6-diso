-- Checks every playable leader against the real game database; run with tools/audit.ps1.
local root, data = arg[1] .. "/ui/", dofile(arg[2])
for _, name in ipairs({ "adjacency", "rules", "placement" }) do dofile(root .. "diso_" .. name .. ".lua") end

local KEYS = {
	Yields = "YieldType", Terrains = "TerrainType", Features = "FeatureType", Improvements = "ImprovementType",
	Technologies = "TechnologyType", Civics = "CivicType", Beliefs = "BeliefType", Buildings = "BuildingType",
	Districts = "DistrictType", Districts_XP2 = "DistrictType", Resources = "ResourceType",
}
GameInfo = {}
for name, rows in pairs(data) do
	local lookup = {}
	for i, row in ipairs(rows) do
		row.Index = i - 1
		lookup[i - 1] = row
		if KEYS[name] then lookup[row[KEYS[name]]] = row end
	end
	GameInfo[name] = setmetatable(lookup, { __call = function()
		local i = 0
		return function() i = i + 1 return rows[i] end
	end })
end

local function Returns(value) return function() return value end end
local function Index(name, key) return GameInfo[name][key].Index end

local majority, pantheon = -1, -1
local city = { GetID = Returns(1), GetOwner = Returns(0), GetReligion = Returns({ GetMajorityReligion = function() return majority end }) }
local player = {
	GetID = Returns(0), GetTechs = Returns({ HasTech = Returns(false) }), GetCulture = Returns({ HasCivic = Returns(false) }),
	GetReligion = Returns({ GetPantheon = function() return pantheon end }), GetCities = Returns({ Members = function() return ipairs({}) end }),
}
local plot = { GetX = Returns(0), GetY = Returns(0), GetOwner = Returns(-1), GetIndex = Returns(0), IsImpassable = Returns(false) }
local religions = { { Religion = 3, Beliefs = { Index("Beliefs", "BELIEF_WORK_ETHIC") } }, { Religion = 4, Beliefs = {} } }
Game = { GetReligion = Returns({ GetReligions = Returns(religions) }), GetNationalParks = Returns({ IsNationalPark = Returns(false) }) }
PlayerConfigurations = {}

local warnings = {}
local realPrint = print
print = function(text) table.insert(warnings, text) end
DISO_Rules.Initialize()
DISO_Placement.Initialize()
print = realPrint

local function Tile(terrain, feature, extra)
	local tile = { terrain = Index("Terrains", terrain), feature = feature and Index("Features", feature) or -1,
		improvement = -1, district = -1, anyDistrict = false, water = terrain == "TERRAIN_COAST", appeal = 0 }
	for key, value in pairs(extra or {}) do tile[key] = value end
	return tile
end
local GRASS, HILLS = Tile("TERRAIN_GRASS"), Tile("TERRAIN_GRASS_HILLS")
local MOUNTAIN = Tile("TERRAIN_GRASS_MOUNTAIN", nil, { mountain = true })
local CENTER = Tile("TERRAIN_GRASS", nil, { district = Index("Districts", "DISTRICT_CITY_CENTER"), anyDistrict = true })
local CAMPUS_TILE = Tile("TERRAIN_GRASS", nil, { district = Index("Districts", "DISTRICT_CAMPUS"), anyDistrict = true })

local function Surround(...)
	local tiles = { ... }
	while #tiles < 6 do table.insert(tiles, GRASS) end
	return tiles
end

local fullCivs, uniqueByTrait, leaders = {}, {}, {}
for row in GameInfo.Civilizations() do
	fullCivs[row.CivilizationType] = row.StartingCivilizationLevelType == "CIVILIZATION_LEVEL_FULL_CIV"
end
for row in GameInfo.Districts() do
	if row.TraitType then
		uniqueByTrait[row.TraitType] = uniqueByTrait[row.TraitType] or {}
		table.insert(uniqueByTrait[row.TraitType], row.DistrictType)
	end
end

local function Load(leader, civilization)
	PlayerConfigurations[0] = { GetLeaderTypeName = Returns(leader), GetCivilizationTypeName = Returns(civilization) }
	local districts = {}
	for _, district in ipairs(DISO_Rules.GetDistricts(player, city)) do districts[district.info.DistrictType] = district end
	return districts
end

local failures = {}
local function Check(condition, ...)
	if not condition then table.insert(failures, table.concat({ ... }, " ")) end
end

local checked, uniques = 0, {}
for row in GameInfo.CivilizationLeaders() do
	if fullCivs[row.CivilizationType] then
		checked = checked + 1
		leaders[row.LeaderType] = row.CivilizationType
		local districts, traits = Load(row.LeaderType, row.CivilizationType), {}
		for trait in GameInfo.CivilizationTraits() do
			if trait.CivilizationType == row.CivilizationType then table.insert(traits, trait.TraitType) end
		end
		for trait in GameInfo.LeaderTraits() do
			if trait.LeaderType == row.LeaderType then table.insert(traits, trait.TraitType) end
		end
		for _, trait in ipairs(traits) do
			for _, unique in ipairs(uniqueByTrait[trait] or {}) do
				Check(districts[unique], row.LeaderType, "is missing", unique)
				uniques[unique] = districts[unique] and #districts[unique].rules
				for swap in GameInfo.DistrictReplaces() do
					if swap.CivUniqueDistrictType == unique then
						Check(not districts[swap.ReplacesDistrictType], row.LeaderType, "still has", swap.ReplacesDistrictType)
					end
				end
			end
		end
		for name, district in pairs(districts) do
			local owned = not district.info.TraitType
			for _, trait in ipairs(traits) do owned = owned or trait == district.info.TraitType end
			Check(owned, row.LeaderType, "was offered", name)
		end
	end
end

local function Places(leader, name, tile, neighbors)
	local district = Load(leader, leaders[leader])[name]
	local view = {
		GetTile = Returns(tile), GetNeighborTiles = Returns(neighbors), GetRing = Returns(neighbors),
		GetFloodplainRiver = function() return tile.riverID, tile.dammed end,
		CountFloodplainRiverSides = Returns(tile.riverSides),
	}
	return DISO_Placement.CanPlace(view, district, plot, city)
end
local function Earns(leader, name, tile, neighbors)
	local district = Load(leader, leaders[leader])[name]
	return (DISO_Adjacency.Score(district.rules, tile, neighbors))
end
local function Expect(actual, expected, label)
	Check(actual == expected, label, "expected", tostring(expected), "got", tostring(actual))
end

local KOREA, SEOWON = "LEADER_SEONDEOK", "DISTRICT_SEOWON"
Expect(Places(KOREA, SEOWON, GRASS, Surround()), false, "Seowon on flat land")
Expect(Places(KOREA, SEOWON, HILLS, Surround()), true, "Seowon on hills")
Expect(Places(KOREA, SEOWON, HILLS, Surround(CENTER)), true, "Seowon next to the city center")
Expect(Earns(KOREA, SEOWON, HILLS, Surround()), 4, "Seowon alone")
Expect(Earns(KOREA, SEOWON, HILLS, Surround(MOUNTAIN, MOUNTAIN)), 4, "Seowon by mountains")
Expect(Earns(KOREA, SEOWON, HILLS, Surround(CENTER, CAMPUS_TILE)), 2, "Seowon by two districts")

local FOREST = Tile("TERRAIN_GRASS", "FEATURE_FOREST")
Expect(Places("LEADER_AMBIORIX", "DISTRICT_CAMPUS", GRASS, Surround(CENTER)), false, "Gaul campus next to the center")
Expect(Places("LEADER_AMBIORIX", "DISTRICT_CAMPUS", GRASS, Surround()), true, "Gaul campus away from the center")
Expect(Places("LEADER_AMBIORIX", "DISTRICT_OPPIDUM", GRASS, Surround(CENTER)), false, "Oppidum next to the center")
Expect(Places("LEADER_LADY_TRIEU", "DISTRICT_CAMPUS", GRASS, Surround()), false, "Vietnam campus on open land")
Expect(Places("LEADER_LADY_TRIEU", "DISTRICT_CAMPUS", FOREST, Surround()), true, "Vietnam campus in woods")
Expect(Places("LEADER_LADY_TRIEU", "DISTRICT_THANH", GRASS, Surround()), true, "Thanh on open land")
Expect(Places("LEADER_LADY_TRIEU", "DISTRICT_THANH", GRASS, Surround(CENTER)), false, "Thanh next to the center")
Expect(Places("LEADER_PERICLES", "DISTRICT_ACROPOLIS", GRASS, Surround()), false, "Acropolis on flat land")
Expect(Places("LEADER_MVEMBA", "DISTRICT_MBANZA", GRASS, Surround()), false, "Mbanza on open land")
Expect(Places("LEADER_MVEMBA", "DISTRICT_MBANZA", FOREST, Surround()), true, "Mbanza in woods")
Expect(Load("LEADER_MVEMBA", leaders.LEADER_MVEMBA).DISTRICT_HOLY_SITE, nil, "Mvemba's holy site")
Expect(Earns("LEADER_JOHN_CURTIN", "DISTRICT_CAMPUS", Tile("TERRAIN_GRASS", nil, { appeal = 4 }), Surround()), 3, "Australian campus, breathtaking")
Expect(Earns("LEADER_JOHN_CURTIN", "DISTRICT_CAMPUS", Tile("TERRAIN_GRASS", nil, { appeal = 2 }), Surround()), 1, "Australian campus, charming")

local function Copies(leader, name)
	local names = {}
	for _, copy in ipairs(Load(leader, leaders[leader])[name].copies) do
		table.insert(names, GameInfo.Yields[copy.from].YieldType:sub(7) .. ">" .. GameInfo.Yields[copy.to].YieldType:sub(7))
	end
	table.sort(names)
	return table.concat(names, " ")
end
Expect(Copies("LEADER_THEODORA", "DISTRICT_HOLY_SITE"), "FAITH>CULTURE", "Theodora's holy site")
Expect(Copies("LEADER_THEODORA", "DISTRICT_CAMPUS"), "", "Theodora's campus")
Expect(Copies("LEADER_JAYAVARMAN", "DISTRICT_HOLY_SITE"), "FAITH>FOOD", "Khmer holy site")
Expect(Copies("LEADER_PEDRO", "DISTRICT_HOLY_SITE"), "", "holy site without Work Ethic")
majority = 3
Expect(Copies("LEADER_PEDRO", "DISTRICT_HOLY_SITE"), "FAITH>PRODUCTION", "holy site with Work Ethic")
Expect(Copies("LEADER_PEDRO", "DISTRICT_CAMPUS"), "", "campus with Work Ethic")
Expect(Copies("LEADER_PETER_GREAT", "DISTRICT_LAVRA"), "FAITH>PRODUCTION", "Lavra with Work Ethic")
Expect(Copies("LEADER_THEODORA", "DISTRICT_HOLY_SITE"), "FAITH>CULTURE FAITH>PRODUCTION", "Theodora with Work Ethic")
majority = 4
Expect(Copies("LEADER_PEDRO", "DISTRICT_HOLY_SITE"), "", "holy site under another religion")
majority = -1

-- Only what holds whatever other mods change: the thresholds themselves come from the data.
local function Wild(appeal) return Tile("TERRAIN_GRASS", nil, { appeal = appeal, workable = true }) end
local function PreserveYields(...)
	local total, neighbors = 0, { ... }
	for _, rule in ipairs(Load("LEADER_PEDRO", leaders.LEADER_PEDRO).DISTRICT_PRESERVE.appeals) do
		local count = DISO_Adjacency.Score({ { yield = 1, amount = 1, tilesRequired = 1, source = rule.source, target = rule.target } }, GRASS, neighbors)
		for _, amount in pairs(rule.yields) do total = total + count * amount end
	end
	return total
end
Expect(PreserveYields(Wild(4)), 12, "Preserve by a breathtaking tile")
Check(PreserveYields(Wild(2)) >= 4 and PreserveYields(Wild(2)) < 12, "Preserve by a charming tile got", PreserveYields(Wild(2)))
Expect(PreserveYields(Tile("TERRAIN_GRASS", nil, { appeal = 4, workable = true, improvement = 0 })), 0, "Preserve by an improved tile")
Expect(PreserveYields(Tile("TERRAIN_GRASS_MOUNTAIN", nil, { appeal = 4 })), 0, "Preserve by a mountain")
local levels = DISO_Rules.GetAppealLevels("DISTRICT_PRESERVE")
Expect(levels.breathtaking.minimum, 4, "breathtaking appeal")
Expect(levels.charming.minimum .. "-" .. levels.charming.maximum, "2-3", "charming appeal")
local function PreserveHousing(appeal)
	return (DISO_Adjacency.Score(Load("LEADER_PEDRO", leaders.LEADER_PEDRO).DISTRICT_PRESERVE.comforts, Wild(appeal), {}))
end
Expect(PreserveHousing(4), 2, "Preserve on a breathtaking tile")
Expect(PreserveHousing(2), 1, "Preserve on a charming tile")
Expect(PreserveHousing(0), 0, "Preserve on an average tile")
Expect(PreserveHousing(-5), -1, "Preserve on a disgusting tile")

local function FeatureAppeal(leader, feature)
	Load(leader, leaders[leader])
	return DISO_Rules.GetFeatureAppeal(player)[Index("Features", feature)]
end
Expect(FeatureAppeal("LEADER_PEDRO", "FEATURE_JUNGLE"), 2, "Brazil's rainforest")
Expect(FeatureAppeal("LEADER_PETER_GREAT", "FEATURE_JUNGLE"), nil, "Russia's rainforest")

local RIVERSIDE = Tile("TERRAIN_GRASS", nil, { river = true })
local function Comfort(leader, name, tile, belief)
	pantheon = belief and Index("Beliefs", belief) or -1
	local comfort = DISO_Adjacency.Score(Load(leader, leaders[leader])[name].comforts, tile, Surround())
	pantheon = -1
	return comfort
end
Expect(Comfort("LEADER_PEDRO", "DISTRICT_HOLY_SITE", RIVERSIDE, "BELIEF_RIVER_GODDESS"), 4, "River Goddess by a river")
Expect(Comfort("LEADER_PEDRO", "DISTRICT_HOLY_SITE", GRASS, "BELIEF_RIVER_GODDESS"), 0, "River Goddess away from a river")
Expect(Comfort("LEADER_PEDRO", "DISTRICT_HOLY_SITE", RIVERSIDE), 0, "a river without River Goddess")
Expect(Comfort("LEADER_PEDRO", "DISTRICT_CAMPUS", RIVERSIDE, "BELIEF_RIVER_GODDESS"), 0, "River Goddess on a campus")
Expect(Comfort("LEADER_PETER_GREAT", "DISTRICT_LAVRA", RIVERSIDE, "BELIEF_RIVER_GODDESS"), 4, "River Goddess on a Lavra")
Expect(Comfort("LEADER_JAYAVARMAN", "DISTRICT_HOLY_SITE", RIVERSIDE), 2, "Khmer holy site by a river")

local function PantheonEarns(belief, neighbor)
	pantheon = Index("Beliefs", belief)
	local earned = Earns("LEADER_PEDRO", "DISTRICT_HOLY_SITE", GRASS, Surround(neighbor, neighbor))
	pantheon = -1
	return earned - Earns("LEADER_PEDRO", "DISTRICT_HOLY_SITE", GRASS, Surround(neighbor, neighbor))
end
Expect(PantheonEarns("BELIEF_DANCE_OF_THE_AURORA", Tile("TERRAIN_TUNDRA")), 2, "Dance of the Aurora")
Expect(PantheonEarns("BELIEF_DESERT_FOLKLORE", Tile("TERRAIN_DESERT_HILLS")), 2, "Desert Folklore")
Expect(PantheonEarns("BELIEF_SACRED_PATH", Tile("TERRAIN_GRASS", "FEATURE_JUNGLE")), 2, "Sacred Path")
Expect(PantheonEarns("BELIEF_RIVER_GODDESS", GRASS), 0, "River Goddess adjacency")

local function Others(leader)
	Load(leader, leaders[leader])
	local rules = {}
	for _, district in ipairs(DISO_Rules.GetOtherUniques(player)) do rules[district.info.DistrictType] = #district.rules end
	return rules
end
Check((Others("LEADER_PEDRO").DISTRICT_HANSA or 0) > 0, "Brazil cannot compare the Hansa")
Check(not Others("LEADER_BARBAROSSA").DISTRICT_HANSA, "Germany compares its own Hansa as foreign")

local PEDRO, DAM, CANAL = "LEADER_PEDRO", "DISTRICT_DAM", "DISTRICT_CANAL"
local function Floodplain(sides, river, dammed)
	return Tile("TERRAIN_DESERT", "FEATURE_FLOODPLAINS", { river = true, riverSides = sides, riverID = river, dammed = dammed })
end
local WATER = Tile("TERRAIN_COAST")
local G, W, C = GRASS, WATER, CENTER
Expect(Places(PEDRO, DAM, Floodplain(2, 3, false), Surround()), true, "dam on two sides of its river")
Expect(Places(PEDRO, DAM, Floodplain(1, 3, false), Surround()), false, "dam on one side of its river")
Expect(Places(PEDRO, DAM, Floodplain(3, 3, true), Surround()), false, "dam on a dammed river")
Expect(Places(PEDRO, DAM, GRASS, Surround()), false, "dam off the floodplain")
Expect(Places(PEDRO, CANAL, GRASS, { W, G, G, W, G, G }), true, "straight canal")
Expect(Places(PEDRO, CANAL, GRASS, { W, G, W, G, G, G }), true, "bent canal")
Expect(Places(PEDRO, CANAL, GRASS, { W, G, G, G, G, W }), false, "canal along one coast")
Expect(Places(PEDRO, CANAL, GRASS, { W, G, W, G, W, G }), false, "three-way canal")
Expect(Places(PEDRO, CANAL, GRASS, { W, G, G, C, G, G }), true, "canal to the city center")
Expect(Places(PEDRO, CANAL, GRASS, { W, C, G, G, G, G }), false, "canal turning too sharply")
Expect(Places(PEDRO, CANAL, GRASS, { W, W, W, G, W, G }), true, "canal across an isthmus")
Expect(Places(PEDRO, CANAL, GRASS, { G, W, W, G, W, W }), true, "canal between two wide waters")
Expect(Places(PEDRO, CANAL, GRASS, { W, C, W, G, G, G }), false, "canal around a city center")
Expect(Places(PEDRO, CANAL, HILLS, { W, G, G, W, G, G }), false, "canal on hills")

local function Improvements(leader)
	Load(leader, leaders[leader])
	local names = {}
	for _, improvement in ipairs(DISO_Rules.GetImprovements(player)) do
		table.insert(names, improvement.info.ImprovementType:sub(13) .. ":" .. #improvement.rules)
	end
	return table.concat(names, " ")
end
Expect(Improvements("LEADER_AMANITORE"), "PYRAMID:7", "Nubia's improvements")
Expect(Improvements("LEADER_PHILIP_II"), "MISSION:5", "Spain's improvements")
Expect(Improvements("LEADER_CYRUS"), "PAIRIDAEZA:4", "Persia's improvements")
Expect(Improvements("LEADER_TOMYRIS"), "KURGAN:1", "Scythia's improvements")
Expect(Improvements("LEADER_PEDRO"), "", "Brazil's improvements")
Expect(Improvements("LEADER_QIN"), "GREAT_WALL:1", "China's improvements")
Expect(Improvements("LEADER_PACHACUTI"), "TERRACE_FARM:7", "the Inca's improvements, without their tunnel")
Expect(Improvements("LEADER_JOAO_III"), "", "Portugal's improvements, which need foreign land")

local function Improves(leader, tile, neighbors)
	Load(leader, leaders[leader])
	local view = { GetTile = Returns(tile), GetNeighborTiles = Returns(neighbors or Surround()) }
	return DISO_Placement.CanImprove(view, DISO_Rules.GetImprovements(player)[1], plot, city)
end
local NUBIA, SPAIN = "LEADER_AMANITORE", "LEADER_PHILIP_II"
Expect(Improves(NUBIA, Tile("TERRAIN_DESERT")), true, "Pyramid in the desert")
Expect(Improves(NUBIA, GRASS), false, "Pyramid on grassland")
Expect(Improves(NUBIA, Tile("TERRAIN_DESERT", "FEATURE_FLOODPLAINS")), true, "Pyramid on floodplains")
Expect(Improves(NUBIA, Tile("TERRAIN_DESERT", "FEATURE_OASIS")), false, "Pyramid on an oasis")
Expect(Improves(NUBIA, Tile("TERRAIN_DESERT", nil, { resourceClass = "RESOURCECLASS_LUXURY" })), false, "Pyramid on a resource")
Expect(Improves(SPAIN, FOREST), true, "Mission in woods, which are cleared")
Expect(Improves(SPAIN, Tile("TERRAIN_GRASS", "FEATURE_FLOODPLAINS_GRASSLAND")), false, "Mission on floodplains")
Expect(Improves(SPAIN, Tile("TERRAIN_GRASS", nil, { occupied = true })), false, "Mission on a district")
Expect(Improves("LEADER_TOMYRIS", HILLS), false, "Kurgan on hills")

local function Resource(class, sea) return Tile("TERRAIN_GRASS", nil, { resourceClass = class, seaResource = sea }) end
local LUXURY, BONUS, STRATEGIC = Resource("RESOURCECLASS_LUXURY"), Resource("RESOURCECLASS_BONUS"), Resource("RESOURCECLASS_STRATEGIC")
Expect(Improves("LEADER_CATHERINE_DE_MEDICI", GRASS, Surround(BONUS)), true, "Chateau by a bonus resource")
Expect(Improves("LEADER_CATHERINE_DE_MEDICI", GRASS, Surround(LUXURY)), true, "Chateau by a luxury")
Expect(Improves("LEADER_CATHERINE_DE_MEDICI", GRASS, Surround(STRATEGIC)), false, "Chateau by a strategic resource")
Expect(Improves("LEADER_LAUTARO", Tile("TERRAIN_GRASS", nil, { appeal = 4 })), true, "Chemamull on a breathtaking tile")
Expect(Improves("LEADER_LAUTARO", Tile("TERRAIN_GRASS", nil, { appeal = 3 })), false, "Chemamull on a charming tile")
local COAST = Tile("TERRAIN_COAST")
Expect(Improves("LEADER_WILHELMINA", COAST, { GRASS, GRASS, HILLS, COAST, COAST, COAST }), true, "Polder by three land tiles")
Expect(Improves("LEADER_WILHELMINA", COAST, { GRASS, GRASS, MOUNTAIN, COAST, COAST, COAST }), false, "Polder by two and a mountain")
Expect(Improves("LEADER_GITARJA", COAST, { COAST, Resource("RESOURCECLASS_BONUS", true) }), true, "Kampung by fish")
Expect(Improves("LEADER_GITARJA", COAST, { COAST, GRASS }), false, "Kampung without fish")

-- What an improvement earns once its requirements, but nothing else, are researched.
local function Yields(leader, tile, neighbors)
	Load(leader, leaders[leader])
	return (DISO_Adjacency.Score(DISO_Rules.GetImprovements(player)[1].rules, tile, neighbors))
end
local EGYPT, PLAIN = "LEADER_CLEOPATRA", { homeContinent = true }
local WONDER = Tile("TERRAIN_GRASS", nil, { wonder = true })
local FARM = Tile("TERRAIN_GRASS", nil, { improvement = Index("Improvements", "IMPROVEMENT_FARM") })
local HOLY_SITE = Tile("TERRAIN_GRASS", nil, { district = Index("Districts", "DISTRICT_HOLY_SITE"), anyDistrict = true })
local AQUEDUCT = Tile("TERRAIN_GRASS", nil, { district = Index("Districts", "DISTRICT_AQUEDUCT"), anyDistrict = true })
Expect(Yields(EGYPT, GRASS, Surround(WONDER, WONDER)), 2, "Sphinx by two wonders")
Expect(Yields(EGYPT, Tile("TERRAIN_DESERT", "FEATURE_FLOODPLAINS"), Surround(WONDER)), 3, "Sphinx by a wonder on floodplains")
Expect(Yields(EGYPT, GRASS, Surround()), 0, "Sphinx in the open")
Expect(Yields("LEADER_GILGAMESH", Tile("TERRAIN_GRASS", nil, { river = true }), Surround()), 1, "Ziggurat by a river")
Expect(Yields("LEADER_GANDHI", GRASS, Surround(FARM, FARM, HOLY_SITE)), 2, "Stepwell by two farms and a holy site")
Expect(Yields("LEADER_CATHERINE_DE_MEDICI", Tile("TERRAIN_GRASS", nil, { river = true }), Surround(WONDER)), 3, "Chateau by a river and a wonder")
Expect(Yields("LEADER_LAUTARO", Tile("TERRAIN_GRASS", nil, { appeal = 5 }), Surround()), 3, "Chemamull with five appeal")
Expect(Yields(SPAIN, Tile("TERRAIN_GRASS", nil, PLAIN), Surround(CAMPUS_TILE)), 1, "Mission at home")
Expect(Yields(SPAIN, GRASS, Surround(CAMPUS_TILE)), 5, "Mission abroad")
local WET = Tile("TERRAIN_GRASS_HILLS", nil, { freshWater = true })
Expect(Yields("LEADER_PACHACUTI", WET, Surround(MOUNTAIN)), 2, "Terrace Farm by a mountain and fresh water")
Expect(Yields("LEADER_PACHACUTI", WET, Surround(AQUEDUCT)), 2, "Terrace Farm by an Aqueduct")

local planned = {}
for leader in pairs(leaders) do
	for name in Improvements(leader):gmatch("[%u_]+") do planned[name] = true end
end

local earned = {}
for yield in pairs(DISO_Rules.GetEarnedYields()) do table.insert(earned, GameInfo.Yields[yield].YieldType) end
table.sort(earned)
print("Yields with a priority: " .. table.concat(earned, ", "))

local names = {}
for name, rules in pairs(uniques) do table.insert(names, string.format("%s (%d rules)", name:sub(10), rules)) end
table.sort(names)
print("Unique districts: " .. table.concat(names, ", "))
names = {}
for name in pairs(planned) do table.insert(names, name) end
table.sort(names)
print("Unique improvements: " .. table.concat(names, ", "))
for _, warning in ipairs(warnings) do print("WARNING: " .. warning) end
for _, failure in ipairs(failures) do print("FAILED: " .. failure) end
if #failures > 0 then os.exit(1) end
print(string.format("OK: %d leaders audited", checked))
