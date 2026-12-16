-- Owns the map tacks created by this mod. Tacks are recognized by name prefix,
-- so they survive saving, and renaming one hands it over to the player.
DISO_Tacks = {}

local PREFIX = "DO: "
local CITY_ICON = "ICON_DISTRICT_CITY_CENTER"

local function IsOurs(pin)
	local name = pin:GetName()
	return name ~= nil and name:sub(1, #PREFIX) == PREFIX
end

-- Plots holding the player's own tacks, as a set of plot indices.
function DISO_Tacks.GetReservedPlots(playerID)
	local reserved = {}
	for _, pin in pairs(PlayerConfigurations[playerID]:GetMapPins() or {}) do
		local plot = not IsOurs(pin) and Map.GetPlot(pin:GetHexX(), pin:GetHexY())
		if plot then reserved[plot:GetIndex()] = true end
	end
	return reserved
end

-- Spots the player marked with a City Center tack: { { plot, name }, ... }
function DISO_Tacks.GetCitySites(playerID)
	local sites = {}
	for _, pin in pairs(PlayerConfigurations[playerID]:GetMapPins() or {}) do
		local plot = not IsOurs(pin) and pin:GetIconName() == CITY_ICON and Map.GetPlot(pin:GetHexX(), pin:GetHexY())
		if plot then
			local name = pin:GetName()
			table.insert(sites, { plot = plot, name = name and name ~= "" and name or "LOC_DISO_PLANNED_CITY" })
		end
	end
	table.sort(sites, function(a, b) return a.plot:GetIndex() < b.plot:GetIndex() end)
	return sites
end

-- The Detailed Map Tacks mod shows yields on tacks and learns of changes through the DMT_ events.
-- Without that mod nobody listens to them.
local function DeleteOurs(config)
	local ids = {}
	for _, pin in pairs(config:GetMapPins() or {}) do
		if IsOurs(pin) then table.insert(ids, pin:GetID()) end
	end
	for _, id in ipairs(ids) do
		LuaEvents.DMT_MapPinRemoved(config:GetMapPinID(id))
		config:DeleteMapPin(id)
	end
	return #ids
end

function DISO_Tacks.Clear(playerID)
	local count = DeleteOurs(PlayerConfigurations[playerID])
	if count > 0 then Network.BroadcastPlayerInfo() end
	return count
end

local function Describe(entry)
	local name = Locale.Lookup(entry.info.Name)
	if entry.bonus == 0 and entry.support == 0 then return name end
	if entry.bonus == 0 then return Locale.Lookup("LOC_DISO_TACK_SUPPORT", name, entry.support) end
	return string.format("%s %+d", name, entry.bonus)
end

function DISO_Tacks.Replace(playerID, plan)
	local config = PlayerConfigurations[playerID]
	local deleted = DeleteOurs(config)

	for _, entry in ipairs(plan) do
		local plot = Map.GetPlotByIndex(entry.position)
		local pin = config:GetMapPin(plot:GetX(), plot:GetY()) -- Creates the tack when none exists.
		pin:SetName(PREFIX .. Describe(entry))
		pin:SetIconName("ICON_" .. entry.info.DistrictType)
		pin:SetVisibility(playerID)
		LuaEvents.DMT_MapPinAdded(pin)
	end
	if deleted > 0 or #plan > 0 then Network.BroadcastPlayerInfo() end
end
