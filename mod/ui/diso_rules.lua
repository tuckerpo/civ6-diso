-- Builds adjacency rules from the game database for a given player and city.
DISO_Rules = {}

local BOOLEAN_SOURCES = {
	Self                  = "self",
	AdjacentRiver         = "river",
	OtherDistrictAdjacent = "anyDistrict",
	AdjacentSeaResource   = "seaResource",
	AdjacentResource      = "anyResource",
	AdjacentWonder        = "wonder",
	AdjacentNaturalWonder = "naturalWonder",
}

local TYPE_SOURCES = {
	{ column = "AdjacentTerrain",     argument = "TerrainType",     source = "terrain",     info = "Terrains" },
	{ column = "AdjacentFeature",     argument = "FeatureType",     source = "feature",     info = "Features" },
	{ column = "AdjacentImprovement", argument = "ImprovementType", source = "improvement", info = "Improvements" },
	{ column = "AdjacentDistrict",    source = "district", info = "Districts" },
}

local EFFECT_SOURCES = {
	EFFECT_DISTRICT_ADJACENCY    = "anyDistrict",
	EFFECT_RIVER_ADJACENCY       = "river",
	EFFECT_FEATURE_ADJACENCY     = "typed",
	EFFECT_TERRAIN_ADJACENCY     = "typed",
	EFFECT_IMPROVEMENT_ADJACENCY = "typed",
	EFFECT_ADJUST_DISTRICT_YIELD_BASED_ON_APPEAL = "appeal",
}

-- Abilities that change where a player may build.
local LIMIT_EFFECTS = {
	EFFECT_ADJUST_PLAYER_SPECIALTY_DISTRICT_CANNOT_BE_BUILT_ADJACENT_TO_CITY = "awayFromCity",
	EFFECT_ADJUST_PLAYER_FEAUTE_REQUIRED_FOR_SPECIALTY_DISTRICTS = "requiredFeature",
	EFFECT_ADJUST_VALID_FEATURES_DISTRICTS = "extraFeature",
}

local function Append(map, key, value)
	map[key] = map[key] or {}
	table.insert(map[key], value)
end

local function FindTypedSource(values, keyName)
	for _, entry in ipairs(TYPE_SOURCES) do
		local typeName = values[entry[keyName]]
		local info = typeName and GameInfo[entry.info][typeName]
		if info then return entry.source, info.Index end
	end
end

local function FindRowSource(row)
	for column, source in pairs(BOOLEAN_SOURCES) do
		if row[column] then return source, true end
	end
	if row.AdjacentResourceClass ~= "NO_RESOURCECLASS" then
		return "resourceClass", row.AdjacentResourceClass
	end
	return FindTypedSource(row, "column")
end

local function LoadTableRules()
	local changes, byDistrict = {}, {}

	for row in GameInfo.Adjacency_YieldChanges() do
		local source, target = FindRowSource(row)
		if source then
			changes[row.ID] = {
				id = row.ID,
				yield = GameInfo.Yields[row.YieldType].Index,
				amount = row.YieldChange,
				tilesRequired = row.TilesRequired,
				source = source,
				target = target,
				prereqTech = row.PrereqTech,
				prereqCivic = row.PrereqCivic,
				obsoleteTech = row.ObsoleteTech,
				obsoleteCivic = row.ObsoleteCivic,
			}
		else
			print("Unsupported adjacency rule: " .. row.ID)
		end
	end
	for row in GameInfo.District_Adjacencies() do
		if changes[row.YieldChangeId] then
			Append(byDistrict, row.DistrictType, changes[row.YieldChangeId])
		end
	end
	return byDistrict
end

-- Arguments of every modifier whose effect is a key of the given map: { [id] = { effect, ... } }
local function LoadModifiers(effectNames)
	local effects, modifiers = {}, {}

	for row in GameInfo.DynamicModifiers() do
		effects[row.ModifierType] = effectNames[row.EffectType]
	end
	for row in GameInfo.Modifiers() do
		if effects[row.ModifierType] then modifiers[row.ModifierId] = { effect = effects[row.ModifierType] } end
	end
	for row in GameInfo.ModifierArguments() do
		if modifiers[row.ModifierId] then modifiers[row.ModifierId][row.Name] = row.Value end
	end
	return modifiers
end

local function LoadModifierRules()
	local rules = {}
	for id, values in pairs(LoadModifiers(EFFECT_SOURCES)) do
		local source, target = values.effect, true
		if source == "typed" then source, target = FindTypedSource(values, "argument") end
		if source == "appeal" then target = tonumber(values.RequiredAppeal) end

		if source and values.DistrictType and values.YieldType then
			rules[id] = {
				id = id,
				district = values.DistrictType,
				yield = GameInfo.Yields[values.YieldType].Index,
				amount = tonumber(values.Amount or values.YieldChange),
				tilesRequired = tonumber(values.TilesRequired or 1),
				source = source,
				target = target,
			}
		else
			print("Unsupported adjacency modifier: " .. id)
		end
	end
	return rules
end

local function LoadGrants(rows, ownerColumn, modifierColumn, modifierRules)
	local grants = {}
	for row in rows() do
		local rule = modifierRules[row[modifierColumn]]
		if rule then Append(grants, row[ownerColumn], rule) end
	end
	return grants
end

local function LoadSingleCityModifiers()
	local ownerOnly, singleCity = {}, {}
	for row in GameInfo.DynamicModifiers() do
		ownerOnly[row.ModifierType] = row.CollectionType == "COLLECTION_OWNER"
	end
	for row in GameInfo.Modifiers() do
		singleCity[row.ModifierId] = ownerOnly[row.ModifierType]
	end
	return singleCity
end

local m_tableRules, m_traitGrants, m_traitLimits, m_beliefGrants, m_buildingGrants, m_singleCity
local m_replaces, m_exclusions, m_excludedDistricts = {}, {}, {}

function DISO_Rules.Initialize()
	local modifierRules = LoadModifierRules()

	m_tableRules = LoadTableRules()
	m_traitGrants = LoadGrants(GameInfo.TraitModifiers, "TraitType", "ModifierId", modifierRules)
	m_traitLimits = LoadGrants(GameInfo.TraitModifiers, "TraitType", "ModifierId", LoadModifiers(LIMIT_EFFECTS))
	m_beliefGrants = LoadGrants(GameInfo.BeliefModifiers, "BeliefType", "ModifierID", modifierRules)
	m_buildingGrants = LoadGrants(GameInfo.BuildingModifiers, "BuildingType", "ModifierId", modifierRules)
	m_singleCity = LoadSingleCityModifiers()

	for row in GameInfo.DistrictReplaces() do
		m_replaces[row.CivUniqueDistrictType] = row.ReplacesDistrictType
	end
	for row in GameInfo.ExcludedAdjacencies() do
		Append(m_exclusions, row.TraitType, row.YieldChangeId)
	end
	for row in GameInfo.ExcludedDistricts() do
		Append(m_excludedDistricts, row.TraitType, row.DistrictType)
	end
end

-- The yields that any placeable district can earn from adjacency, as a set of indices.
function DISO_Rules.GetEarnedYields()
	local yields = {}
	for districtType, rules in pairs(m_tableRules) do
		if GameInfo.Districts[districtType].RequiresPlacement then
			for _, rule in ipairs(rules) do yields[rule.yield] = true end
		end
	end
	return yields
end

local function GetTraits(playerID)
	local config, traits = PlayerConfigurations[playerID], {}
	local leader, civilization = config:GetLeaderTypeName(), config:GetCivilizationTypeName()

	for row in GameInfo.LeaderTraits() do
		if row.LeaderType == leader then traits[row.TraitType] = true end
	end
	for row in GameInfo.CivilizationTraits() do
		if row.CivilizationType == civilization then traits[row.TraitType] = true end
	end
	return traits
end

local function IsUnlocked(player, rule)
	local techs, culture = player:GetTechs(), player:GetCulture()
	local function HasTech(name) return techs:HasTech(GameInfo.Technologies[name].Index) end
	local function HasCivic(name) return culture:HasCivic(GameInfo.Civics[name].Index) end

	return (not rule.prereqTech or HasTech(rule.prereqTech))
		and (not rule.prereqCivic or HasCivic(rule.prereqCivic))
		and not (rule.obsoleteTech and HasTech(rule.obsoleteTech))
		and not (rule.obsoleteCivic and HasCivic(rule.obsoleteCivic))
end

local function CollectGrants(player, city, traits)
	local granted = {}
	local function Grant(rules)
		for _, rule in ipairs(rules or {}) do granted[rule.id] = rule end
	end

	for trait in pairs(traits) do Grant(m_traitGrants[trait]) end

	local pantheon = player:GetReligion():GetPantheon()
	if pantheon >= 0 then Grant(m_beliefGrants[GameInfo.Beliefs[pantheon].BeliefType]) end

	for buildingType, rules in pairs(m_buildingGrants) do
		local building = GameInfo.Buildings[buildingType].Index
		for _, owned in player:GetCities():Members() do
			if owned:GetBuildings():HasBuilding(building) then
				for _, rule in ipairs(rules) do
					if not m_singleCity[rule.id] or owned:GetID() == city:GetID() then granted[rule.id] = rule end
				end
			end
		end
	end
	return granted
end

-- Returns { awayFromCity, features, extraFeatures } for a district, from the player's abilities.
local function GetLimits(info, traits)
	local limits = { extraFeatures = {} }
	local specialty = info.RequiresPopulation

	for trait in pairs(traits) do
		for _, limit in ipairs(m_traitLimits[trait] or {}) do
			local feature = limit.FeatureType and GameInfo.Features[limit.FeatureType]
			if limit.effect == "awayFromCity" then
				limits.awayFromCity = limits.awayFromCity or specialty
			elseif limit.effect == "requiredFeature" and specialty and not info.Coast and feature then
				limits.features = limits.features or {}
				limits.features[feature.Index] = true
			elseif limit.effect == "extraFeature" and limit.DistrictType == info.DistrictType and feature then
				limits.extraFeatures[feature.Index] = true
			end
		end
	end
	return limits
end

-- Districts that earn adjacency themselves, boost a neighbor by type, or are unique to the player.
local function SelectRelevant(available)
	local boosters, relevant = {}, {}
	for _, district in ipairs(available) do
		for _, rule in ipairs(district.rules) do
			if rule.source == "district" then boosters[rule.target] = true end
		end
	end
	for _, district in ipairs(available) do
		local info = district.info
		if #district.rules > 0 or boosters[info.Index] or info.TraitType then table.insert(relevant, district) end
	end
	return relevant
end

-- Districts worth planning for this player, built or not: { { info, rules, limits }, ... }
function DISO_Rules.GetDistricts(player, city)
	local traits = GetTraits(player:GetID())
	local granted = CollectGrants(player, city, traits)
	local excluded, unavailable, districts = {}, {}, {}

	for trait in pairs(traits) do
		for _, id in ipairs(m_exclusions[trait] or {}) do excluded[id] = true end
		for _, districtType in ipairs(m_excludedDistricts[trait] or {}) do unavailable[districtType] = true end
	end
	for unique, base in pairs(m_replaces) do
		if traits[GameInfo.Districts[unique].TraitType] then unavailable[base] = true end
	end

	for info in GameInfo.Districts() do
		local available = info.RequiresPlacement and not info.InternalOnly
			and not unavailable[info.DistrictType]
			and (not info.TraitType or traits[info.TraitType])

		if available then
			local rules = {}
			for _, rule in ipairs(m_tableRules[info.DistrictType] or {}) do
				if not excluded[rule.id] and IsUnlocked(player, rule) then table.insert(rules, rule) end
			end
			for _, rule in pairs(granted) do
				if rule.district == info.DistrictType or rule.district == m_replaces[info.DistrictType] then
					table.insert(rules, rule)
				end
			end
			table.insert(districts, { info = info, rules = rules, limits = GetLimits(info, traits) })
		end
	end
	return SelectRelevant(districts)
end
