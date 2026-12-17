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
-- An unnamed tack is named after the lowest free number, so planned cities can be told apart.
function DISO_Tacks.GetCitySites(playerID)
	local sites, unnamed, used = {}, {}, {}
	for _, pin in pairs(PlayerConfigurations[playerID]:GetMapPins() or {}) do
		local plot = not IsOurs(pin) and pin:GetIconName() == CITY_ICON and Map.GetPlot(pin:GetHexX(), pin:GetHexY())
		if plot then
			local site = { plot = plot, name = pin:GetName() }
			if site.name == nil or site.name == "" then table.insert(unnamed, { site = site, pin = pin }) end
			used[site.name or ""] = true
			table.insert(sites, site)
		end
	end
	table.sort(sites, function(a, b) return a.plot:GetIndex() < b.plot:GetIndex() end)
	table.sort(unnamed, function(a, b) return a.site.plot:GetIndex() < b.site.plot:GetIndex() end)

	local number = 0
	for _, entry in ipairs(unnamed) do
		repeat
			number = number + 1
			entry.site.name = Locale.Lookup("LOC_DISO_PLANNED_CITY", number)
		until not used[entry.site.name]
		entry.pin:SetName(entry.site.name)
	end
	if #unnamed > 0 then Network.BroadcastPlayerInfo() end
	return sites
end

-- The Detailed Map Tacks mod shows yields on tacks but has to be told about changes. Without it nobody listens.
-- It remembers each tile's contents for the length of one call, so the first call registers
-- every tack and the second, with a fresh memory, lets them all see each other.
local function NotifyDetailedMapTacks(playerID, removed)
	local subjects, districts = {}, {}
	for _, pin in pairs(PlayerConfigurations[playerID]:GetMapPins() or {}) do
		local key = (pin:GetIconName() or ""):match("^ICON_(DISTRICT_.+)")
		if key and key ~= "DISTRICT_WONDER" then
			table.insert(districts, { Id = pin:GetID(), X = pin:GetHexX(), Y = pin:GetHexY(), Key = key, Type = "DISTRICT" })
		end
	end

	for _, spot in ipairs(removed) do table.insert(subjects, { X = spot.x, Y = spot.y, Type = "UNKNOWN" }) end -- Forgets the tack.
	for _, subject in ipairs(districts) do table.insert(subjects, subject) end
	LuaEvents.DMT_UpdatePinYields(playerID, subjects)
	LuaEvents.DMT_UpdatePinYields(playerID, districts)
end

-- Returns where the tacks stood.
local function DeleteOurs(config)
	local ids, spots = {}, {}
	for _, pin in pairs(config:GetMapPins() or {}) do
		if IsOurs(pin) then
			table.insert(ids, pin:GetID())
			table.insert(spots, { x = pin:GetHexX(), y = pin:GetHexY() })
		end
	end
	for _, id in ipairs(ids) do config:DeleteMapPin(id) end
	return spots
end

function DISO_Tacks.Clear(playerID)
	local removed = DeleteOurs(PlayerConfigurations[playerID])
	if #removed > 0 then
		NotifyDetailedMapTacks(playerID, removed)
		Network.BroadcastPlayerInfo()
	end
	return #removed
end

local function Describe(entry)
	local name = Locale.Lookup(entry.city:GetName()) -- The icon already shows the district.
	if entry.bonus == 0 and entry.support == 0 then return name end
	if entry.bonus == 0 then return Locale.Lookup("LOC_DISO_TACK_SUPPORT", name, entry.support) end
	return string.format("%s %+d", name, entry.bonus)
end

function DISO_Tacks.Replace(playerID, plan)
	local config = PlayerConfigurations[playerID]
	local removed = DeleteOurs(config)

	for _, entry in ipairs(plan) do
		local plot = Map.GetPlotByIndex(entry.position)
		local pin = config:GetMapPin(plot:GetX(), plot:GetY()) -- Creates the tack when none exists.
		pin:SetName(PREFIX .. Describe(entry))
		pin:SetIconName("ICON_" .. entry.info.DistrictType)
		pin:SetVisibility(playerID)
	end
	if #removed > 0 or #plan > 0 then
		NotifyDetailedMapTacks(playerID, removed)
		Network.BroadcastPlayerInfo()
	end
end
