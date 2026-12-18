-- Decides where a district or improvement could eventually be built, ignoring research and population,
-- and whether research still stands in the way.
DISO_Placement = {}

local m_validTerrains, m_requiredFeatures, m_openFeatures, m_springs = {}, {}, {}, {}
local m_harvestTechs, m_improvementTerrains, m_improvementFeatures, m_adjacentTerrains = {}, {}, {}, {}
local m_coast, m_cityCenter

local MIN_DAM_RIVER_EDGES = 2

local function AddToSet(sets, key, value)
	sets[key] = sets[key] or {}
	sets[key][value] = true
end

function DISO_Placement.Initialize()
	m_coast = GameInfo.Terrains["TERRAIN_COAST"].Index
	m_cityCenter = GameInfo.Districts["DISTRICT_CITY_CENTER"].Index

	for row in GameInfo.District_ValidTerrains() do
		AddToSet(m_validTerrains, row.DistrictType, GameInfo.Terrains[row.TerrainType].Index)
	end
	for row in GameInfo.District_RequiredFeatures() do
		AddToSet(m_requiredFeatures, row.DistrictType, GameInfo.Features[row.FeatureType].Index)
	end
	for row in GameInfo.Improvement_ValidTerrains() do
		AddToSet(m_improvementTerrains, row.ImprovementType, GameInfo.Terrains[row.TerrainType].Index)
	end
	for row in GameInfo.Improvement_ValidFeatures() do
		AddToSet(m_improvementFeatures, row.ImprovementType, GameInfo.Features[row.FeatureType].Index)
	end
	for row in GameInfo.Improvement_ValidAdjacentTerrains() do
		AddToSet(m_adjacentTerrains, row.ImprovementType, GameInfo.Terrains[row.TerrainType].Index)
	end
	for row in GameInfo.Features() do
		m_openFeatures[row.Index] = row.Removable and not row.NaturalWonder
		m_springs[row.Index] = row.AddsFreshWater
	end
	for row in GameInfo.Resource_Harvests() do
		m_harvestTechs[GameInfo.Resources[row.ResourceType].Index] = row.PrereqTech
	end
	if GameInfo.Features_XP2 ~= nil then
		for row in GameInfo.Features_XP2() do
			if row.ValidDistrictPlacement then m_openFeatures[GameInfo.Features[row.FeatureType].Index] = true end
		end
	end
end

-- Own or unclaimed land that is not a park, wonder, mountain or district.
local function IsTileOpen(plot, tile, city)
	local owner = plot:GetOwner()
	if owner ~= -1 then
		local owningCity = Cities.GetPlotPurchaseCity(plot)
		if owner ~= city:GetOwner() or not owningCity or owningCity:GetID() ~= city:GetID() then return false end
	end

	return not tile.occupied and not tile.mountain and not plot:IsImpassable()
		and not Game.GetNationalParks():IsNationalPark(plot:GetIndex())
end

-- An open tile without a visible key resource, or a feature that has to stay.
local function IsTileAvailable(district, plot, tile, city)
	return IsTileOpen(plot, tile, city)
		and (tile.feature < 0 or m_openFeatures[tile.feature] == true or district.limits.extraFeatures[tile.feature] == true)
		and (not tile.resourceClass or tile.resourceClass == "RESOURCECLASS_BONUS")
end

-- A canal joins two waters, or water and a city center, with land on both sides of it:
-- going around the tile, water and city centers form exactly two separate stretches.
local function FitsCanal(ring)
	if not ring then return false end

	local function Connects(tile) return tile.water or tile.district == m_cityCenter end
	local stretches, hasWater = 0, false
	local previous = ring[#ring]
	for _, tile in ipairs(ring) do
		if Connects(tile) and not Connects(previous) then stretches = stretches + 1 end
		hasWater = hasWater or tile.water
		previous = tile
	end
	return stretches == 2 and hasWater
end

-- Rules that only exist in Gathering Storm.
local function SuitsExpansion(info, view, plot, tile)
	local extra = GameInfo.Districts_XP2 and GameInfo.Districts_XP2[info.DistrictType]
	if not extra then return true end
	if extra.Canal then return FitsCanal(view:GetRing(plot)) end
	if extra.OnePerRiver then
		local river, taken = view:GetFloodplainRiver(plot, info.Index)
		return river ~= nil and not taken and tile.riverEdges >= MIN_DAM_RIVER_EDGES
	end
	return true
end

function DISO_Placement.IsOnePerRiver(info)
	local extra = GameInfo.Districts_XP2 and GameInfo.Districts_XP2[info.DistrictType]
	return extra ~= nil and extra.OnePerRiver
end

-- A river running between an Aqueduct and its City Center does not supply it.
local function HasAqueductRiver(plot, city)
	for _, direction in ipairs(DISO_Map.GetRiverEdges(plot)) do
		local across = Map.GetAdjacentPlot(plot:GetX(), plot:GetY(), direction)
		if not (across and across:GetX() == city:GetX() and across:GetY() == city:GetY()) then return true end
	end
	return false
end

-- river: the tile has a river that can supply it.
local function SuitsDistrict(district, tile, neighbors, river)
	local info, limits = district.info, district.limits
	local terrains, features = m_validTerrains[info.DistrictType], m_requiredFeatures[info.DistrictType]
	if terrains and not terrains[tile.terrain] then return false end
	if features and not features[tile.feature] then return false end
	if limits.features and not limits.features[tile.feature] then return false end
	if info.Coast ~= tile.water or (info.Coast and tile.terrain ~= m_coast) then return false end

	local touchesLand, touchesCity, hasSource = false, false, river
	for _, neighbor in ipairs(neighbors) do
		touchesLand = touchesLand or not neighbor.water
		touchesCity = touchesCity or neighbor.district == m_cityCenter
		hasSource = hasSource or neighbor.lake or neighbor.mountain or m_springs[neighbor.feature]
	end
	return (touchesLand or not info.AdjacentToLand)
		and not (touchesCity and (info.NoAdjacentCity or limits.awayFromCity))
		and (not info.Aqueduct or (touchesCity and hasSource))
end

-- Whether the improvement leaves the feature in place rather than having it cleared first.
function DISO_Placement.ImprovementKeeps(improvementType, feature)
	local features = m_improvementFeatures[improvementType]
	return features ~= nil and features[feature] == true
end

-- Whether the surroundings meet the improvement's demands.
local function SuitsImprovement(view, info, plot, tile)
	local terrains = m_adjacentTerrains[info.ImprovementType] or {}
	local matching, luxury, bonus, seaResource, land = 0, false, false, false, false
	for _, neighbor in ipairs((view:GetNeighborTiles(plot))) do
		if terrains[neighbor.terrain] then matching = matching + 1 end
		luxury = luxury or neighbor.resourceClass == "RESOURCECLASS_LUXURY"
		bonus = bonus or neighbor.resourceClass == "RESOURCECLASS_BONUS"
		seaResource = seaResource or neighbor.seaResource
		land = land or not neighbor.water
	end
	return matching >= (info.ValidAdjacentTerrainAmount or 0)
		and (luxury or bonus or not info.RequiresAdjacentBonusOrLuxury)
		and (luxury or not info.RequiresAdjacentLuxury)
		and (seaResource or not info.AdjacentSeaResource)
		and (land or not info.AdjacentToLand)
		and (tile.river or (info.RequiresRiver or 0) == 0)
		and (not info.MinimumAppeal or tile.appeal >= info.MinimumAppeal)
end

-- Owned land next to a tile that is not.
local function IsOnBorder(view, plot)
	local owner = plot:GetOwner()
	local neighbors, hidden = view:GetRevealedNeighbors(plot)
	if owner == -1 then return false end
	for _, neighbor in ipairs(neighbors) do
		if neighbor:GetOwner() ~= owner then return true end
	end
	return hidden > 0
end

-- Resources are left to the improvements that use them.
-- improvement: an entry of DISO_Rules.GetImprovements
function DISO_Placement.CanImprove(view, improvement, plot, city)
	local tile, info = view:GetTile(plot), improvement.info
	local terrains, feature = m_improvementTerrains[info.ImprovementType], tile.feature
	return IsTileOpen(plot, tile, city)
		and not tile.resourceClass
		and tile.improvement ~= info.Index
		and terrains ~= nil and terrains[tile.terrain] == true
		and (feature < 0 or DISO_Placement.ImprovementKeeps(info.ImprovementType, feature) or GameInfo.Features[feature].Removable)
		and SuitsImprovement(view, info, plot, tile)
		and (not info.BuildOnFrontier or IsOnBorder(view, plot))
end

-- Whether the player knows everything needed to build the district or improvement on the plot, including to clear it.
function DISO_Placement.IsUnlocked(player, typeName, plot)
	local district, required, featureType = GameInfo.Districts[typeName], m_requiredFeatures[typeName], plot:GetFeatureType()
	local info = district or GameInfo.Improvements[typeName]
	local feature = featureType >= 0 and GameInfo.Features[featureType]
	local clears = feature and feature.Removable and not (required and required[feature.Index])
		and not DISO_Placement.ImprovementKeeps(typeName, feature.Index)
		and not (district and DISO_Rules.KeepsFeature(player, district, feature.Index))

	return DISO_Rules.HasPrereqs(player, info.PrereqTech, info.PrereqCivic)
		and (not clears or DISO_Rules.HasPrereqs(player, feature.RemoveTech))
		and DISO_Rules.HasPrereqs(player, m_harvestTechs[plot:GetResourceType()])
end

-- district: an entry of DISO_Rules.GetDistricts
function DISO_Placement.CanPlace(view, district, plot, city)
	local tile = view:GetTile(plot)
	local river = tile.river and (not district.info.Aqueduct or HasAqueductRiver(plot, city))
	return IsTileAvailable(district, plot, tile, city)
		and SuitsDistrict(district, tile, (view:GetNeighborTiles(plot)), river)
		and SuitsExpansion(district.info, view, plot, tile)
end
