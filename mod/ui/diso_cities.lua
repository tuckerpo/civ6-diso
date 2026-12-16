-- The cities to plan for: founded ones, plus spots the player marked with a City Center tack.
DISO_Cities = {}

local m_cityCenter = GameInfo.Districts["DISTRICT_CITY_CENTER"].Index
local MIN_DISTANCE = tonumber(GlobalParameters.CITY_MIN_RANGE) or 3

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

local function CanSettle(view, plot, playerID)
	local owner = plot:GetOwner()
	if not view:IsRevealed(plot) or plot:IsWater() or plot:IsMountain() or plot:IsImpassable() then return false end
	if plot:IsNaturalWonder() or (owner ~= -1 and owner ~= playerID) then return false end

	for _, nearby in ipairs(view:GetPlotsInRange(plot, MIN_DISTANCE)) do
		if view:GetTile(nearby).district == m_cityCenter then return false end
	end
	return true
end

-- Treats planned cities as founded in the given view.
-- Returns the cities and the number of tacks where no city can be founded.
function DISO_Cities.Collect(player, view, sites)
	local cities, planned, rejected = {}, 0, 0
	for _, city in player:GetCities():Members() do table.insert(cities, city) end

	for _, site in ipairs(sites) do
		if site.plot:GetDistrictType() ~= m_cityCenter then
			if CanSettle(view, site.plot, player:GetID()) then
				planned = planned + 1
				view:FoundCity(site.plot, m_cityCenter)
				table.insert(cities, CreatePlannedCity(player:GetID(), planned, site))
			else
				rejected = rejected + 1
			end
		end
	end
	return cities, rejected
end
