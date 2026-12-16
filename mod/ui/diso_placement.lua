-- Decides where a district could eventually be built, ignoring research and population.
DISO_Placement = {}

local m_validTerrains, m_requiredFeatures, m_openFeatures, m_springs = {}, {}, {}, {}
local m_coast, m_cityCenter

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
	for row in GameInfo.Features() do
		m_openFeatures[row.Index] = row.Removable and not row.NaturalWonder
		m_springs[row.Index] = row.AddsFreshWater
	end
	if GameInfo.Features_XP2 ~= nil then
		for row in GameInfo.Features_XP2() do
			if row.ValidDistrictPlacement then m_openFeatures[GameInfo.Features[row.FeatureType].Index] = true end
		end
	end
end

-- Own or unclaimed land that is not a park, wonder, mountain, district or visible key resource.
local function IsTileAvailable(district, plot, tile, city)
	local owner = plot:GetOwner()
	if owner ~= -1 then
		local owningCity = Cities.GetPlotPurchaseCity(plot)
		if owner ~= city:GetOwner() or not owningCity or owningCity:GetID() ~= city:GetID() then return false end
	end

	return not tile.anyDistrict
		and (tile.feature < 0 or m_openFeatures[tile.feature] == true or district.limits.extraFeatures[tile.feature] == true)
		and (not tile.resourceClass or tile.resourceClass == "RESOURCECLASS_BONUS")
		and not tile.mountain
		and not plot:IsImpassable()
		and not Game.GetNationalParks():IsNationalPark(plot:GetIndex())
end

local function SuitsDistrict(district, tile, neighbors)
	local info, limits = district.info, district.limits
	local terrains, features = m_validTerrains[info.DistrictType], m_requiredFeatures[info.DistrictType]
	if terrains and not terrains[tile.terrain] then return false end
	if features and not features[tile.feature] then return false end
	if limits.features and not limits.features[tile.feature] then return false end
	if info.Coast ~= tile.water or (info.Coast and tile.terrain ~= m_coast) then return false end

	local touchesLand, touchesCity, hasSource = false, false, tile.river
	for _, neighbor in ipairs(neighbors) do
		touchesLand = touchesLand or not neighbor.water
		touchesCity = touchesCity or neighbor.district == m_cityCenter
		hasSource = hasSource or neighbor.lake or neighbor.mountain or m_springs[neighbor.feature]
	end
	return (touchesLand or not info.AdjacentToLand)
		and not (touchesCity and (info.NoAdjacentCity or limits.awayFromCity))
		and (not info.Aqueduct or (touchesCity and hasSource))
end

-- district: an entry of DISO_Rules.GetDistricts
function DISO_Placement.CanPlace(district, plot, tile, neighbors, city)
	return IsTileAvailable(district, plot, tile, city) and SuitsDistrict(district, tile, neighbors)
end
