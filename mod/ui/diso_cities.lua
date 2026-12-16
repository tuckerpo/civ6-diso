-- The cities to plan for: founded ones, plus spots the player marked with a City Center tack.
DISO_Cities = {}

local m_cityCenter = GameInfo.Districts["DISTRICT_CITY_CENTER"].Index
local MIN_DISTANCE = tonumber(GlobalParameters.CITY_MIN_RANGE) or 3
DISO_Cities.SPACING = MIN_DISTANCE + 1

local function CreatePlannedCity(playerID, number, site)
	return {
		planned     = true,
		GetID       = function() return -number end,
		GetOwner    = function() return playerID end,
		GetX        = function() return site.plot:GetX() end,
		GetY        = function() return site.plot:GetY() end,
		GetName     = function() return site.name end,
	}
end

-- Returns why no city can be founded on the plot, and the city in the way if there is one; nil if one can.
local function FindObstacle(view, plot, playerID, planned)
	local owner = plot:GetOwner()
	if not view:IsRevealed(plot) then return "LOC_DISO_SKIPPED_HIDDEN" end
	if plot:IsWater() or plot:IsMountain() or plot:IsImpassable() or plot:IsNaturalWonder() then return "LOC_DISO_SKIPPED_TERRAIN" end
	if owner ~= -1 and owner ~= playerID then return "LOC_DISO_SKIPPED_FOREIGN" end

	for _, nearby in ipairs(view:GetPlotsInRange(plot, MIN_DISTANCE)) do
		if view:GetTile(nearby).district == m_cityCenter then
			return "LOC_DISO_SKIPPED_TOO_CLOSE", planned[nearby:GetIndex()] or Cities.GetCityInPlot(nearby:GetX(), nearby:GetY())
		end
	end
end

-- Treats planned cities as founded in the given view.
-- Returns the cities and the skipped tacks: { { site, reason, blocker }, ... }
function DISO_Cities.Collect(player, view, sites)
	local cities, planned, count, skipped = {}, {}, 0, {}
	for _, city in player:GetCities():Members() do table.insert(cities, city) end

	for _, site in ipairs(sites) do
		if site.plot:GetDistrictType() ~= m_cityCenter then
			local reason, blocker = FindObstacle(view, site.plot, player:GetID(), planned)
			if reason then
				table.insert(skipped, { site = site, reason = reason, blocker = blocker })
			else
				count = count + 1
				local city = CreatePlannedCity(player:GetID(), count, site)
				planned[site.plot:GetIndex()] = city
				view:FoundCity(site.plot, m_cityCenter)
				table.insert(cities, city)
			end
		end
	end
	return cities, skipped
end
