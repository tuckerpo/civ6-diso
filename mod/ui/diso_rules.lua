-- Builds adjacency rules from the game database for a given player and city.
-- Weighed like yields but never reported as adjacency:
DISO_Rules = {
	COMFORT = "COMFORT", -- housing and amenities
	APPEAL = "APPEAL", -- what a Preserve adds to the tiles around it
}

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

local function LoadYieldChanges()
	local changes = {}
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
	return changes
end

local function LoadTableRules(rows, typeColumn, changes)
	local byType = {}
	for row in rows() do
		if changes[row.YieldChangeId] then Append(byType, row[typeColumn], changes[row.YieldChangeId]) end
	end
	return byType
end

-- Abilities and beliefs that also grant a district's adjacency as another yield.
local COPY_EFFECTS = {
	EFFECT_ADJUST_DISTRICT_YIELD_BASED_ON_ADJACENCY_BONUS = "copy",
}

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

-- Housing and amenities for a district that stands on the right tile, such as a Holy Site by a river.
local COMFORT_EFFECTS = {
	EFFECT_ADJUST_DISTRICT_HOUSING = "housing",
	EFFECT_ADJUST_DISTRICT_AMENITY = "amenities",
	EFFECT_ADJUST_CITY_AMENITIES_FROM_RELIGION = "amenities",
}

-- Splits conditions into the district they ask for and those about its tile.
local function SplitConditions(conditions)
	local district, tile = nil, {}
	for _, condition in ipairs(conditions or {}) do
		if condition.source == "ownDistrict" then district = condition.target else table.insert(tile, condition) end
	end
	return district, tile
end

-- Bonuses that do not depend on the tile are left out: they are the same everywhere.
local function AddComfortRules(rules, sets)
	local modifiers = LoadModifiers(COMFORT_EFFECTS)
	for row in GameInfo.Modifiers() do
		local values = modifiers[row.ModifierId]
		local district, conditions = SplitConditions(values and sets[row.SubjectRequirementSetId or ""])
		if district and #conditions > 0 then
			rules[row.ModifierId] = {
				id = row.ModifierId, district = district, yield = DISO_Rules.COMFORT, grants = values.effect,
				amount = tonumber(values.Amount), tilesRequired = 1, source = "all", conditions = conditions,
			}
		end
	end
end

-- Beliefs often grant a modifier that attaches the real one.
local function FollowAttachments(rules)
	for id, values in pairs(LoadModifiers({ EFFECT_ATTACH_MODIFIER = true })) do
		rules[id] = rules[id] or rules[values.ModifierId]
	end
end

local function LoadGrants(rows, ownerColumn, modifierColumn, modifierRules)
	local grants = {}
	for row in rows() do
		local rule = modifierRules[row[modifierColumn]]
		if rule then Append(grants, row[ownerColumn], rule) end
	end
	return grants
end

-- { [id] = { from, to, districts } }, where districts is the set of types the copy applies to.
local function LoadCopies()
	local copies, requirements, districtTypes = {}, {}, {}

	for row in GameInfo.RequirementArguments() do
		if row.Name == "DistrictType" then districtTypes[row.RequirementId] = row.Value end
	end
	for row in GameInfo.RequirementSetRequirements() do
		local districtType = districtTypes[row.RequirementId]
		if districtType then
			requirements[row.RequirementSetId] = requirements[row.RequirementSetId] or {}
			requirements[row.RequirementSetId][districtType] = true
		end
	end

	local modifiers = LoadModifiers(COPY_EFFECTS)
	for row in GameInfo.Modifiers() do
		local values = modifiers[row.ModifierId]
		if values then
			copies[row.ModifierId] = {
				from = GameInfo.Yields[values.YieldTypeToMirror].Index,
				to = GameInfo.Yields[values.YieldTypeToGrant].Index,
				districts = requirements[row.SubjectRequirementSetId] or {},
			}
		end
	end
	return copies
end

-- Conditions of bonuses that depend on the tile. Those with an argument name what they look for.
local CONDITIONS = {
	REQUIREMENT_DISTRICT_TYPE_MATCHES = { source = "ownDistrict", argument = "DistrictType" },
	REQUIREMENT_PLOT_DISTRICT_TYPE_MATCHES = { source = "ownDistrict", argument = "DistrictType" },
	REQUIREMENT_PLOT_ADJACENT_TO_RIVER = { source = "river" },
	REQUIREMENT_PLOT_IS_FRESH_WATER = { source = "freshWater" },
	REQUIREMENT_PLOT_IS_OWNER_CAPITAL_CONTINENT = { source = "homeContinent" },
	REQUIREMENT_PLOT_ADJACENT_TO_WONDER = { source = "wonder", target = true },
	REQUIREMENT_PLOT_FEATURE_TAG_MATCHES = { source = "ownFeature", argument = "Tag" },
	REQUIREMENT_PLOT_ADJACENT_RESOURCE_CLASS_TYPE_MATCHES = { source = "resourceClass", argument = "ResourceClassType" },
	REQUIREMENT_PLOT_ADJACENT_IMPROVEMENT_TYPE_MATCHES = { source = "improvement", argument = "ImprovementType", info = "Improvements" },
	REQUIREMENT_PLOT_ADJACENT_DISTRICT_TYPE_MATCHES = { source = "district", argument = "DistrictType", info = "Districts" },
}

local function FindTaggedFeatures(tag)
	local features = {}
	for row in GameInfo.TypeTags() do
		local feature = row.Tag == tag and GameInfo.Features[row.Type]
		if feature then features[feature.Index] = true end
	end
	return features
end

-- { [requirement ID] = condition } for the requirements we understand
local function LoadConditions()
	local conditions, arguments = {}, {}
	for row in GameInfo.RequirementArguments() do
		arguments[row.RequirementId] = arguments[row.RequirementId] or {}
		arguments[row.RequirementId][row.Name] = row.Value
	end
	for row in GameInfo.Requirements() do
		local known = CONDITIONS[row.RequirementType]
		if known then
			local target, value = known.target, known.argument and (arguments[row.RequirementId] or {})[known.argument]
			if known.argument == "Tag" then target = FindTaggedFeatures(value)
			elseif known.info then target = GameInfo[known.info][value] and GameInfo[known.info][value].Index
			elseif known.argument then target = value end
			conditions[row.RequirementId] = { source = known.source, target = target, inverse = row.Inverse }
		end
	end
	return conditions
end

-- { [set ID] = { condition, ... } }, or false for sets with a requirement we do not understand
local function LoadConditionSets()
	local conditions, sets, matchesAny = LoadConditions(), {}, {}
	for row in GameInfo.RequirementSets() do
		matchesAny[row.RequirementSetId] = row.RequirementSetType ~= "REQUIREMENTSET_TEST_ALL"
	end
	for row in GameInfo.RequirementSetRequirements() do
		local id, condition = row.RequirementSetId, conditions[row.RequirementId]
		if not condition or matchesAny[id] then
			sets[id] = false
		elseif sets[id] ~= false then
			Append(sets, id, condition)
		end
	end
	return sets
end

local PLOT_YIELD_EFFECTS = { EFFECT_ADJUST_PLOT_YIELD = "plotYield" }

-- Adds bonuses that depend on the tile but are granted through modifiers, or come from its appeal.
local function AddImprovementBonuses(byType, sets)
	local modifiers, conditions = LoadModifiers(PLOT_YIELD_EFFECTS), {}
	for row in GameInfo.Modifiers() do conditions[row.ModifierId] = sets[row.SubjectRequirementSetId or ""] end

	for row in GameInfo.ImprovementModifiers() do
		local id, values = row.ModifierID, modifiers[row.ModifierID]
		local yield = values and GameInfo.Yields[values.YieldType]
		if yield and conditions[id] then
			Append(byType, row.ImprovementType, {
				id = id, yield = yield.Index, amount = tonumber(values.Amount), tilesRequired = 1,
				source = "all", conditions = conditions[id],
			})
		elseif values then
			print("Unsupported improvement modifier: " .. id)
		end
	end
	for row in GameInfo.Improvements() do
		if row.YieldFromAppeal then
			Append(byType, row.ImprovementType, {
				id = row.ImprovementType .. "_APPEAL", yield = GameInfo.Yields[row.YieldFromAppeal].Index, amount = 1,
				tilesRequired = 1, source = "appealPercent", target = row.YieldFromAppealPercent,
			})
		end
	end
end

-- { [district type] = rules } for yields a district adds to the tiles around it, by their appeal.
-- Each rule stands for a band of appeal, with yields = { [yield] = amount per tile } from all of the district's buildings.
local function LoadAppealRules()
	local byType, byBand = {}, {}
	for row in GameInfo.Adjacent_AppealYieldChanges() do
		local id = table.concat({ row.DistrictType, "APPEAL", row.MinimumValue, row.MaximumValue, tostring(row.Unimproved) }, "_")
		if not byBand[id] then
			byBand[id] = {
				id = id, yields = {}, tilesRequired = 1, source = "surroundingAppeal",
				target = { minimum = row.MinimumValue, maximum = row.MaximumValue, unimproved = row.Unimproved },
			}
			Append(byType, row.DistrictType, byBand[id])
		end
		local yields, yield = byBand[id].yields, GameInfo.Yields[row.YieldType].Index
		yields[yield] = (yields[yield] or 0) + row.YieldChange
	end
	return byType
end

-- { [district type] = rules } for housing that depends on the appeal of the district's own tile.
-- The game takes the highest band the tile reaches.
local function LoadAppealHousing()
	local rows, byType = {}, {}
	for row in GameInfo.AppealHousingChanges() do Append(rows, row.DistrictType, row) end
	for districtType, bands in pairs(rows) do
		table.sort(bands, function(a, b) return a.MinimumValue > b.MinimumValue end)
		local maximum = math.huge
		for _, row in ipairs(bands) do
			if row.AppealChange ~= 0 then
				Append(byType, districtType, {
					id = districtType .. "_HOUSING_" .. row.MinimumValue, yield = DISO_Rules.COMFORT, grants = "housing",
					amount = row.AppealChange, tilesRequired = 1, source = "appealBand",
					target = { minimum = row.MinimumValue, maximum = maximum },
				})
			end
			maximum = row.MinimumValue - 1
		end
	end
	return byType
end

-- The levels of appeal worth naming on a tack, by the name the game gives them.
local APPEAL_LEVELS = { LOC_TOOLTIP_APPEAL_BREATHTAKING = "breathtaking", LOC_TOOLTIP_APPEAL_CHARMING = "charming" }

-- { [district type] = { breathtaking = band, charming = band } } for wild tiles around it
local function LoadAppealLevels()
	local minimums, levels = {}, {}
	for row in GameInfo.AppealHousingChanges() do
		local level = APPEAL_LEVELS[row.Description]
		if level then
			minimums[row.DistrictType] = minimums[row.DistrictType] or {}
			minimums[row.DistrictType][level] = row.MinimumValue
		end
	end
	for districtType, minimum in pairs(minimums) do
		local top = minimum.breathtaking or math.huge
		levels[districtType] = {
			breathtaking = { minimum = top, maximum = math.huge, unimproved = true },
			charming = { minimum = minimum.charming or top, maximum = top - 1, unimproved = true },
		}
	end
	return levels
end

local FEATURE_APPEAL_EFFECTS = { EFFECT_ADJUST_FEATURE_APPEAL_MODIFIER = "featureAppeal" }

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

local m_improvementRules
local m_appealRules, m_appealHousing, m_appealLevels, m_traitAppeal, m_buildingAppeal
local m_tableRules, m_traitGrants, m_traitLimits, m_beliefGrants, m_buildingGrants, m_singleCity
local m_traitCopies, m_beliefCopies
local m_replaces, m_exclusions, m_excludedDistricts = {}, {}, {}

function DISO_Rules.Initialize()
	local modifierRules, copies, changes = LoadModifierRules(), LoadCopies(), LoadYieldChanges()
	local conditionSets = LoadConditionSets()
	AddComfortRules(modifierRules, conditionSets)
	FollowAttachments(modifierRules)

	m_tableRules = LoadTableRules(GameInfo.District_Adjacencies, "DistrictType", changes)
	m_improvementRules = LoadTableRules(GameInfo.Improvement_Adjacencies, "ImprovementType", changes)
	AddImprovementBonuses(m_improvementRules, conditionSets)
	m_traitGrants = LoadGrants(GameInfo.TraitModifiers, "TraitType", "ModifierId", modifierRules)
	m_traitLimits = LoadGrants(GameInfo.TraitModifiers, "TraitType", "ModifierId", LoadModifiers(LIMIT_EFFECTS))
	m_beliefGrants = LoadGrants(GameInfo.BeliefModifiers, "BeliefType", "ModifierID", modifierRules)
	m_buildingGrants = LoadGrants(GameInfo.BuildingModifiers, "BuildingType", "ModifierId", modifierRules)
	m_traitCopies = LoadGrants(GameInfo.TraitModifiers, "TraitType", "ModifierId", copies)
	m_beliefCopies = LoadGrants(GameInfo.BeliefModifiers, "BeliefType", "ModifierID", copies)
	m_singleCity = LoadSingleCityModifiers()

	local featureAppeal = LoadModifiers(FEATURE_APPEAL_EFFECTS)
	m_appealRules, m_appealHousing, m_appealLevels = LoadAppealRules(), LoadAppealHousing(), LoadAppealLevels()
	m_traitAppeal = LoadGrants(GameInfo.TraitModifiers, "TraitType", "ModifierId", featureAppeal)
	m_buildingAppeal = LoadGrants(GameInfo.BuildingModifiers, "BuildingType", "ModifierId", featureAppeal)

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

-- Whether a district earns from the appeal around it, as the Preserve does.
function DISO_Rules.SeeksAppeal(districtType)
	return m_appealRules[districtType] ~= nil
end

-- The bands of appeal called breathtaking and charming around the district.
function DISO_Rules.GetAppealLevels(districtType)
	return m_appealLevels[districtType] or {}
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

local function HasPrereqs(player, tech, civic)
	return (not tech or player:GetTechs():HasTech(GameInfo.Technologies[tech].Index))
		and (not civic or player:GetCulture():HasCivic(GameInfo.Civics[civic].Index))
end

local function IsUnlocked(player, rule)
	return HasPrereqs(player, rule.prereqTech, rule.prereqCivic)
		and not (rule.obsoleteTech and HasPrereqs(player, rule.obsoleteTech))
		and not (rule.obsoleteCivic and HasPrereqs(player, nil, rule.obsoleteCivic))
end

local function OwnsBuilding(player, buildingType)
	for _, city in player:GetCities():Members() do
		if city:GetBuildings():HasBuilding(GameInfo.Buildings[buildingType].Index) then return true end
	end
	return false
end

-- How the player's abilities and buildings change the appeal of features, such as Brazil's rainforests: { [feature index] = amount }
function DISO_Rules.GetFeatureAppeal(player)
	local changes = {}
	local function Add(list)
		for _, change in ipairs(list or {}) do
			local feature = GameInfo.Features[change.FeatureType]
			if feature then changes[feature.Index] = (changes[feature.Index] or 0) + tonumber(change.Amount) end
		end
	end
	for trait in pairs(GetTraits(player:GetID())) do Add(m_traitAppeal[trait]) end
	for buildingType, list in pairs(m_buildingAppeal) do
		if OwnsBuilding(player, buildingType) then Add(list) end
	end
	return changes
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

local function GetMajorityBeliefs(city)
	if city.planned then return {} end

	local majority = city:GetReligion():GetMajorityReligion()
	if majority < 0 then return {} end
	for _, religion in ipairs(Game.GetReligion():GetReligions()) do
		if religion.Religion == majority then return religion.Beliefs end
	end
	return {}
end

-- Yield copies in effect for the city. Golden Age dedications are left out on purpose:
-- they end with the era, while a district stays.
local function CollectCopies(city, traits)
	local copies = {}
	local function Add(list)
		for _, copy in ipairs(list or {}) do table.insert(copies, copy) end
	end

	for trait in pairs(traits) do Add(m_traitCopies[trait]) end
	for _, belief in pairs(GetMajorityBeliefs(city)) do Add(m_beliefCopies[GameInfo.Beliefs[belief].BeliefType]) end
	return copies
end

local function FilterCopies(copies, info)
	local matching = {}
	for _, copy in ipairs(copies) do
		if copy.districts[info.DistrictType] or copy.districts[m_replaces[info.DistrictType] or info.DistrictType] then
			table.insert(matching, copy)
		end
	end
	return matching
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

-- Districts that earn adjacency themselves, boost a neighbor by type or a Preserve by their appeal, or are unique to the player.
local function SelectRelevant(available)
	local boosters, relevant, seeksAppeal = {}, {}, false
	for _, district in ipairs(available) do
		seeksAppeal = seeksAppeal or #district.appeals > 0
		for _, rule in ipairs(district.rules) do
			if rule.source == "district" then boosters[rule.target] = true end
		end
	end
	for _, district in ipairs(available) do
		local info = district.info
		if #district.rules > 0 or #district.comforts > 0 or #district.appeals > 0 or boosters[info.Index] or info.TraitType
			or seeksAppeal and (info.Appeal or 0) > 0 then
			table.insert(relevant, district)
		end
	end
	return relevant
end

-- Districts worth planning for this player, built or not: { { info, rules, comforts, appeals, limits, copies }, ... }
-- comforts: rules for housing and amenities, as named by rule.grants, apart from the adjacency in rules
-- appeals: rules for yields on the tiles around it, see LoadAppealRules
-- copies: { { from, to }, ... }, yields that the district's adjacency is also granted as
function DISO_Rules.GetDistricts(player, city)
	local traits = GetTraits(player:GetID())
	local granted, copies = CollectGrants(player, city, traits), CollectCopies(city, traits)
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
			local rules, comforts = {}, {}
			for _, rule in ipairs(m_tableRules[info.DistrictType] or {}) do
				if not excluded[rule.id] and IsUnlocked(player, rule) then table.insert(rules, rule) end
			end
			for _, rule in pairs(granted) do
				if rule.district == info.DistrictType or rule.district == m_replaces[info.DistrictType] then
					table.insert(rule.yield == DISO_Rules.COMFORT and comforts or rules, rule)
				end
			end
			local appeals = m_appealRules[info.DistrictType] or {}
			if #appeals > 0 then
				for _, rule in ipairs(m_appealHousing[info.DistrictType] or {}) do table.insert(comforts, rule) end
			end
			table.insert(districts, {
				info = info, rules = rules, comforts = comforts, appeals = appeals,
				limits = GetLimits(info, traits), copies = FilterCopies(copies, info),
			})
		end
	end
	return SelectRelevant(districts)
end

-- Whether it can stand on the player's own land, by rules we know.
local function IsPlannable(info)
	return info.Buildable and not info.OnlyOpenBorders and not info.NoAdjacentSpecialtyDistrict
end

-- Whether the rule applies by the time the player can build the improvement.
local function AppliesOnceBuilt(player, rule, info)
	return IsUnlocked(player, rule)
		or rule.prereqTech ~= nil and rule.prereqTech == info.PrereqTech
		or rule.prereqCivic ~= nil and rule.prereqCivic == info.PrereqCivic
end

-- The player's unique improvements whose yields depend on the tile: { { info, rules, likesOwnKind }, ... }
function DISO_Rules.GetImprovements(player)
	local traits, improvements = GetTraits(player:GetID()), {}
	for info in GameInfo.Improvements() do
		if info.TraitType and traits[info.TraitType] and IsPlannable(info) then
			local rules, likesOwnKind = {}, false
			for _, rule in ipairs(m_improvementRules[info.ImprovementType] or {}) do
				if AppliesOnceBuilt(player, rule, info) then
					table.insert(rules, rule)
					likesOwnKind = likesOwnKind or rule.source == "improvement" and rule.target == info.Index
				end
			end
			if #rules > 0 then table.insert(improvements, { info = info, rules = rules, likesOwnKind = likesOwnKind }) end
		end
	end
	return improvements
end

-- Unique districts of other civilizations with their basic rules, to compare with the engine.
function DISO_Rules.GetOtherUniques(player)
	local traits, districts = GetTraits(player:GetID()), {}
	for info in GameInfo.Districts() do
		if info.TraitType and not traits[info.TraitType] and m_tableRules[info.DistrictType] then
			local rules = {}
			for _, rule in ipairs(m_tableRules[info.DistrictType]) do
				if IsUnlocked(player, rule) then table.insert(rules, rule) end
			end
			table.insert(districts, { info = info, rules = rules })
		end
	end
	return districts
end
