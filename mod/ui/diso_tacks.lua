-- Owns the map tacks created by this mod. Tacks are recognized by name prefix,
-- so they survive saving, and renaming one hands it over to the player.
DISO_Tacks = {}

local PREFIX = "DO: "
local CITY_ICON = "ICON_DISTRICT_CITY_CENTER"

local function IsOurs(pin)
	local name = pin:GetName()
	return name ~= nil and name:sub(1, #PREFIX) == PREFIX
end

-- The type of district or improvement a tack stands for, from its icon.
local function GetType(pin)
	return (pin:GetIconName() or ""):sub(#"ICON_" + 1)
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
-- Kept with the game: { ["x,y"] = { centerX, centerY, bonus, support, housing, amenities, breathtaking, charming } },
-- where housing and amenities are missing before 1.3, and the counts of tiles by appeal before 1.4
local STORE_KEY = "DISO_TACK_CENTERS_"
local m_centers = {}

local function Key(x, y) return x .. "," .. y end

local function LoadCenters(playerID)
	if not m_centers[playerID] then
		local centers, stored = {}, GameConfiguration.GetValue(STORE_KEY .. playerID)
		for x, y, values in tostring(stored or ""):gmatch("(%-?%d+),(%-?%d+),([%d,%-]+)") do
			local entry = {}
			for value in values:gmatch("%-?%d+") do table.insert(entry, tonumber(value)) end
			if #entry >= 4 then
				for i = 5, 8 do entry[i] = entry[i] or 0 end
				centers[Key(x, y)] = entry
			end
		end
		m_centers[playerID] = centers
	end
	return m_centers[playerID]
end

local function SaveCenters(playerID, centers)
	m_centers[playerID] = centers
	local entries = {}
	for key, e in pairs(centers) do
		table.insert(entries, string.format("%s,%d,%d,%d,%d,%d,%d,%d,%d", key, e[1], e[2], e[3], e[4], e[5], e[6], e[7], e[8]))
	end
	GameConfiguration.SetValue(STORE_KEY .. playerID, table.concat(entries, ";"))
end

-- The icon already shows the district or improvement.
-- entry: as kept in the centers
local function Label(cityName, entry)
	local bonus, support, housing, amenities, breathtaking, charming = entry[3], entry[4], entry[5], entry[6], entry[7], entry[8]
	local label = cityName
	if bonus ~= 0 then
		label = string.format("%s %+d", cityName, bonus)
	elseif support ~= 0 then
		label = Locale.Lookup("LOC_DISO_TACK_SUPPORT", cityName, support)
	end
	if breathtaking > 0 then label = label .. ", " .. Locale.Lookup("LOC_DISO_TACK_BREATHTAKING", breathtaking) end
	if charming > 0 then label = label .. ", " .. Locale.Lookup("LOC_DISO_TACK_CHARMING", charming) end
	if housing > 0 then label = label .. ", " .. Locale.Lookup("LOC_DISO_TACK_HOUSING", housing) end
	if amenities > 0 then label = label .. ", " .. Locale.Lookup("LOC_DISO_TACK_AMENITIES", amenities) end
	return PREFIX .. label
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
		local label = name and Label(name, entry)
		if entry then served[Key(entry[1], entry[2])] = true end
		if label and pin:GetName() ~= label then
			pin:SetName(label)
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
	local subjects, planned = {}, {}
	for _, pin in pairs(PlayerConfigurations[playerID]:GetMapPins() or {}) do
		local key = GetType(pin)
		local kind = key:match("^DISTRICT") or key:match("^IMPROVEMENT")
		if kind and key ~= "DISTRICT_WONDER" then
			table.insert(planned, { Id = pin:GetID(), X = pin:GetHexX(), Y = pin:GetHexY(), Key = key, Type = kind })
		end
	end

	for _, spot in ipairs(removed) do table.insert(subjects, { X = spot.x, Y = spot.y, Type = "UNKNOWN" }) end -- Forgets the tack.
	for _, subject in ipairs(planned) do table.insert(subjects, subject) end
	LuaEvents.DMT_UpdatePinYields(playerID, subjects)
	LuaEvents.DMT_UpdatePinYields(playerID, planned)
end

-- Deletes our tacks, or those the optional filter(pin) accepts.
-- Returns the tacks as they stood: { { x, y, icon, name }, ... }
local function DeleteOurs(config, filter)
	local ids, tacks = {}, {}
	for _, pin in pairs(config:GetMapPins() or {}) do
		if IsOurs(pin) and (not filter or filter(pin)) then
			table.insert(ids, pin:GetID())
			table.insert(tacks, { x = pin:GetHexX(), y = pin:GetHexY(), icon = pin:GetIconName(), name = pin:GetName() })
		end
	end
	for _, id in ipairs(ids) do config:DeleteMapPin(id) end
	return tacks
end

-- The game shows players all of their own tacks, so hidden ones are taken off the map and kept with the game.
local HIDDEN_KEY = "DISO_HIDDEN_TACKS_"

local function LoadHidden(playerID)
	local tacks, stored = {}, GameConfiguration.GetValue(HIDDEN_KEY .. playerID)
	for line in tostring(stored or ""):gmatch("[^\n]+") do
		local x, y, icon, name = line:match("^(%-?%d+)\t(%-?%d+)\t([^\t]+)\t(.+)$")
		if x then table.insert(tacks, { x = tonumber(x), y = tonumber(y), icon = icon, name = name }) end
	end
	return tacks
end

local function SaveHidden(playerID, tacks)
	local lines = {}
	for _, tack in ipairs(tacks) do
		table.insert(lines, string.format("%d\t%d\t%s\t%s", tack.x, tack.y, tack.icon, tack.name))
	end
	GameConfiguration.SetValue(HIDDEN_KEY .. playerID, table.concat(lines, "\n"))
end

function DISO_Tacks.AreHidden(playerID)
	return #LoadHidden(playerID) > 0
end

-- Puts hidden tacks back, except where the player has placed one of their own since.
local function ShowHidden(playerID)
	local config, taken, shown = PlayerConfigurations[playerID], {}, 0
	for _, pin in pairs(config:GetMapPins() or {}) do taken[Key(pin:GetHexX(), pin:GetHexY())] = true end

	for _, tack in ipairs(LoadHidden(playerID)) do
		if not taken[Key(tack.x, tack.y)] then
			local pin = config:GetMapPin(tack.x, tack.y)
			pin:SetName(tack.name)
			pin:SetIconName(tack.icon)
			pin:SetVisibility(playerID)
			shown = shown + 1
		end
	end
	SaveHidden(playerID, {})
	DISO_Tacks.Relabel(playerID) -- A city may have been founded or renamed meanwhile.
	return shown
end

-- Returns how many tacks were hidden or shown.
function DISO_Tacks.SetHidden(playerID, hidden)
	local count
	if hidden then
		local tacks = DeleteOurs(PlayerConfigurations[playerID])
		for _, tack in ipairs(LoadHidden(playerID)) do table.insert(tacks, tack) end
		SaveHidden(playerID, tacks)
		NotifyDetailedMapTacks(playerID, tacks)
		count = #tacks
	else
		count = ShowHidden(playerID)
		NotifyDetailedMapTacks(playerID, {})
	end
	Network.BroadcastPlayerInfo()
	return count
end

function DISO_Tacks.Clear(playerID)
	local removed, hidden = DeleteOurs(PlayerConfigurations[playerID]), #LoadHidden(playerID)
	SaveCenters(playerID, {})
	SaveHidden(playerID, {})
	if #removed > 0 then
		NotifyDetailedMapTacks(playerID, removed)
		Network.BroadcastPlayerInfo()
	end
	return #removed + hidden
end

-- Our tacks that serve another city than the given center: the districts as
-- { ["x,y"] = { [district index] = plot index } } and the improvements as { [plot index] = improvement index }.
function DISO_Tacks.GetKept(playerID, center)
	local districts, improvements, centers = {}, {}, LoadCenters(playerID)
	for _, pin in pairs(PlayerConfigurations[playerID]:GetMapPins() or {}) do
		local entry = IsOurs(pin) and centers[Key(pin:GetHexX(), pin:GetHexY())]
		local city = entry and Key(entry[1], entry[2])
		if entry and city ~= center then
			local plot, typeName = Map.GetPlot(pin:GetHexX(), pin:GetHexY()):GetIndex(), GetType(pin)
			local district, improvement = GameInfo.Districts[typeName], GameInfo.Improvements[typeName]
			if district then
				districts[city] = districts[city] or {}
				districts[city][district.Index] = plot
			elseif improvement then
				improvements[plot] = improvement.Index
			end
		end
	end
	return districts, improvements
end

-- center: optional "x,y" of the only city planned. The other cities' tacks stay, except those
-- whose city is unknown, as from an older version of the mod.
function DISO_Tacks.Replace(playerID, plan, center)
	local config, centers = PlayerConfigurations[playerID], {}
	local kept = center and LoadCenters(playerID) or {}
	local removed = DeleteOurs(config, function(pin)
		local entry = kept[Key(pin:GetHexX(), pin:GetHexY())]
		return not entry or Key(entry[1], entry[2]) == center
	end)
	for _, pin in pairs(config:GetMapPins() or {}) do
		local key = Key(pin:GetHexX(), pin:GetHexY())
		if IsOurs(pin) then centers[key] = kept[key] end
	end

	for _, entry in ipairs(plan) do
		local plot = Map.GetPlotByIndex(entry.position)
		local pin = config:GetMapPin(plot:GetX(), plot:GetY()) -- Creates the tack when none exists.
		local record = { entry.city:GetX(), entry.city:GetY(), entry.bonus, entry.support, entry.housing, entry.amenities,
			entry.breathtaking, entry.charming }
		pin:SetName(Label(Locale.Lookup(entry.city:GetName()), record))
		pin:SetIconName("ICON_" .. entry.type)
		pin:SetVisibility(playerID)
		centers[Key(plot:GetX(), plot:GetY())] = record
	end
	SaveCenters(playerID, centers)
	SaveHidden(playerID, {}) -- A new plan replaces hidden tacks too.
	if #removed > 0 or #plan > 0 then
		NotifyDetailedMapTacks(playerID, removed)
		Network.BroadcastPlayerInfo()
	end
end
