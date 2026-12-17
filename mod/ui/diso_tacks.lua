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

-- The city center each of our tacks serves, and its bonuses, so labels can follow the city's name.
-- Kept with the game: { ["x,y"] = { centerX, centerY, bonus, support } }
local STORE_KEY = "DISO_TACK_CENTERS_"
local m_centers = {}

local function Key(x, y) return x .. "," .. y end

local function LoadCenters(playerID)
	if not m_centers[playerID] then
		local centers, stored = {}, GameConfiguration.GetValue(STORE_KEY .. playerID)
		for x, y, values in tostring(stored or ""):gmatch("(%-?%d+),(%-?%d+),([%d,%-]+)") do
			local entry = {}
			for value in values:gmatch("%-?%d+") do table.insert(entry, tonumber(value)) end
			if #entry == 4 then centers[Key(x, y)] = entry end
		end
		m_centers[playerID] = centers
	end
	return m_centers[playerID]
end

local function SaveCenters(playerID, centers)
	m_centers[playerID] = centers
	local entries = {}
	for key, e in pairs(centers) do
		table.insert(entries, string.format("%s,%d,%d,%d,%d", key, e[1], e[2], e[3], e[4]))
	end
	GameConfiguration.SetValue(STORE_KEY .. playerID, table.concat(entries, ";"))
end

-- The icon already shows the district.
local function Label(cityName, bonus, support)
	if bonus == 0 and support == 0 then return PREFIX .. cityName end
	if bonus == 0 then return PREFIX .. Locale.Lookup("LOC_DISO_TACK_SUPPORT", cityName, support) end
	return string.format("%s%s %+d", PREFIX, cityName, bonus)
end

-- The player's founded city on the plot, else the planned one marked there.
-- known: a city just founded or renamed, which its plot may not report yet.
local function FindCityName(playerID, x, y, sites, known)
	local city = known and known:GetX() == x and known:GetY() == y and known or Cities.GetCityInPlot(x, y)
	if city and city:GetOwner() == playerID then return Locale.Lookup(city:GetName()) end
	for _, site in ipairs(sites) do
		if site.plot:GetX() == x and site.plot:GetY() == y then return Locale.Lookup(site.name) end
	end
end

-- Names our tacks after their city again, as after founding or renaming the given city.
-- Returns how many tacks changed, and the city centers they serve.
function DISO_Tacks.Relabel(playerID, city)
	local centers, sites, changed, served = LoadCenters(playerID), DISO_Tacks.GetCitySites(playerID), 0, {}
	for _, pin in pairs(PlayerConfigurations[playerID]:GetMapPins() or {}) do
		local entry = IsOurs(pin) and centers[Key(pin:GetHexX(), pin:GetHexY())]
		local name = entry and FindCityName(playerID, entry[1], entry[2], sites, city)
		if entry then served[Key(entry[1], entry[2])] = true end
		if name and pin:GetName() ~= Label(name, entry[3], entry[4]) then
			pin:SetName(Label(name, entry[3], entry[4]))
			changed = changed + 1
		end
	end
	if changed > 0 then Network.BroadcastPlayerInfo() end

	local list = {}
	for key in pairs(served) do table.insert(list, "(" .. key .. ")") end
	table.sort(list)
	return changed, list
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

function DISO_Tacks.AreHidden(playerID)
	for _, pin in pairs(PlayerConfigurations[playerID]:GetMapPins() or {}) do
		if IsOurs(pin) then return not pin:IsVisible(playerID) end
	end
	return false
end

-- Hidden tacks stay where they are, seen by nobody, so showing them brings back the same plan.
-- Returns how many tacks changed, or nil if the game kept showing them.
function DISO_Tacks.SetHidden(playerID, hidden)
	local changed = {}
	for _, pin in pairs(PlayerConfigurations[playerID]:GetMapPins() or {}) do
		if IsOurs(pin) and pin:IsVisible(playerID) == hidden then
			pin:SetVisibility(hidden and ChatTargetTypes.NO_CHATTARGET or playerID)
			table.insert(changed, pin)
		end
	end
	if #changed == 0 then return 0 end

	local refused = hidden and changed[1]:IsVisible(playerID)
	if refused then
		for _, pin in ipairs(changed) do pin:SetVisibility(playerID) end
	end
	Network.BroadcastPlayerInfo()
	return not refused and #changed or nil
end

function DISO_Tacks.Clear(playerID)
	local removed = DeleteOurs(PlayerConfigurations[playerID])
	SaveCenters(playerID, {})
	if #removed > 0 then
		NotifyDetailedMapTacks(playerID, removed)
		Network.BroadcastPlayerInfo()
	end
	return #removed
end

function DISO_Tacks.Replace(playerID, plan)
	local config, centers = PlayerConfigurations[playerID], {}
	local removed = DeleteOurs(config)

	for _, entry in ipairs(plan) do
		local plot = Map.GetPlotByIndex(entry.position)
		local pin = config:GetMapPin(plot:GetX(), plot:GetY()) -- Creates the tack when none exists.
		pin:SetName(Label(Locale.Lookup(entry.city:GetName()), entry.bonus, entry.support))
		pin:SetIconName("ICON_" .. entry.info.DistrictType)
		pin:SetVisibility(playerID)
		centers[Key(plot:GetX(), plot:GetY())] = { entry.city:GetX(), entry.city:GetY(), entry.bonus, entry.support }
	end
	SaveCenters(playerID, centers)
	if #removed > 0 or #plan > 0 then
		NotifyDetailedMapTacks(playerID, removed)
		Network.BroadcastPlayerInfo()
	end
end
