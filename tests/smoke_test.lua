-- Runs the whole mod against a tiny fake game: catches Lua errors, not rule errors.
local root = (arg[1] or "mod") .. "/ui/"
function include(name) dofile(root .. name .. ".lua") end

-- The game's Lua rejects a missing argument; newer versions let it pass.
local convert = tonumber
function tonumber(...)
	assert(select("#", ...) > 0, "bad argument #1 to 'tonumber' (value expected)")
	return convert(...)
end

local function Table(key, rows)
	local lookup = {}
	for i, row in ipairs(rows) do
		row.Index, row.Hash = i - 1, 1000 + i
		lookup[i - 1] = row
		if key then lookup[row[key]] = row end
	end
	return setmetatable(lookup, { __call = function()
		local i = 0
		return function() i = i + 1 return rows[i] end
	end })
end

local function Change(id, yield, amount, tiles, extra)
	local row = { ID = id, YieldType = yield, YieldChange = amount, TilesRequired = tiles, AdjacentResourceClass = "NO_RESOURCECLASS" }
	for k, v in pairs(extra) do row[k] = v end
	return row
end

GameInfo = {
	Yields = Table("YieldType", { { YieldType = "YIELD_SCIENCE", Name = "Science", IconString = "S" }, { YieldType = "YIELD_FAITH", Name = "Faith", IconString = "F" } }),
	Terrains = Table("TerrainType", { { TerrainType = "GRASS" }, { TerrainType = "MOUNTAIN" }, { TerrainType = "TERRAIN_COAST" } }),
	Features = Table("FeatureType", { { FeatureType = "JUNGLE", Removable = true } }),
	Improvements = Table("ImprovementType", {
		{ ImprovementType = "MINE" },
		{ ImprovementType = "IMPROVEMENT_PYRAMID", Name = "Pyramid", TraitType = "T_LAVRA", Buildable = true, Domain = "DOMAIN_LAND", SameAdjacentValid = false },
		{ ImprovementType = "IMPROVEMENT_FORT", Name = "Fort", TraitType = "T_LAVRA", Buildable = true, Domain = "DOMAIN_SEA", OnlyOpenBorders = true },
		{ ImprovementType = "IMPROVEMENT_FOREIGN", Name = "Foreign", TraitType = "T_OTHER", Buildable = true, Domain = "DOMAIN_LAND" },
	}),
	Improvement_Adjacencies = Table(nil, {
		{ ImprovementType = "IMPROVEMENT_PYRAMID", YieldChangeId = "Campus" },
		{ ImprovementType = "IMPROVEMENT_FORT", YieldChangeId = "Campus" },
		{ ImprovementType = "IMPROVEMENT_FOREIGN", YieldChangeId = "Campus" },
	}),
	Improvement_ValidAdjacentTerrains = Table(nil, {}),
	ImprovementModifiers = Table(nil, {}),
	Requirements = Table("RequirementId", {}),
	RequirementSets = Table("RequirementSetId", {}),
	TypeTags = Table(nil, {}),
	Improvement_ValidTerrains = Table(nil, { { ImprovementType = "IMPROVEMENT_PYRAMID", TerrainType = "GRASS" } }),
	Improvement_ValidFeatures = Table(nil, {}),
	Resources = Table("ResourceType", {
		{ ResourceType = "IRON", ResourceClassType = "RESOURCECLASS_STRATEGIC" }, { ResourceType = "SHIPWRECK", ResourceClassType = "RESOURCECLASS_ARTIFACT" },
		{ ResourceType = "CATTLE", Name = "Cattle", ResourceClassType = "RESOURCECLASS_BONUS" },
	}),
	Technologies = Table("TechnologyType", { { TechnologyType = "TECH_A" } }),
	Civics = Table("CivicType", { { CivicType = "CIVIC_A" } }),
	Beliefs = Table("BeliefType", { { BeliefType = "SACRED_PATH" }, { BeliefType = "WORK_ETHIC" } }),
	Buildings = Table("BuildingType", { { BuildingType = "STAVE" } }),
	Districts = Table("DistrictType", {
		{ DistrictType = "DISTRICT_CITY_CENTER", RequiresPlacement = false },
		{ DistrictType = "CAMPUS", Name = "District", Coast = false, RequiresPlacement = true },
		{ DistrictType = "HOLY_SITE", Name = "District", Coast = false, RequiresPlacement = true },
		{ DistrictType = "LAVRA", Name = "District", Coast = false, RequiresPlacement = true, TraitType = "T_LAVRA" },
		{ DistrictType = "CARNIVAL", Name = "Carnival", Coast = false, RequiresPlacement = true, OnePerCity = true, TraitType = "T_LAVRA" },
		{ DistrictType = "COPACABANA", Name = "Copacabana", Coast = false, RequiresPlacement = true, OnePerCity = true, TraitType = "T_LAVRA" },
		{ DistrictType = "PLAZA", Name = "Plaza", Coast = false, RequiresPlacement = true, OnePerCity = true, MaxPerPlayer = 1 },
		{ DistrictType = "OTHER_CIV", Name = "Other", Coast = false, RequiresPlacement = true, OnePerCity = true, TraitType = "T_OTHER" },
		{ DistrictType = "DAM", Name = "Dam", Coast = false, RequiresPlacement = true, OnePerCity = false },
		{ DistrictType = "CANAL", Name = "Canal", Coast = false, RequiresPlacement = true, OnePerCity = false },
		{ DistrictType = "DISTRICT_WONDER", RequiresPlacement = false },
		{ DistrictType = "PRESERVE", Name = "Preserve", Coast = false, RequiresPlacement = true, OnePerCity = true, Appeal = 1 },
	}),
	Districts_XP2 = Table("DistrictType", {
		{ DistrictType = "DAM", OnePerRiver = true, Canal = false }, { DistrictType = "CANAL", OnePerRiver = false, Canal = true },
	}),
	DistrictReplaces = Table(nil, { { CivUniqueDistrictType = "LAVRA", Name = "District", Coast = false, ReplacesDistrictType = "HOLY_SITE" } }),
	Adjacency_YieldChanges = Table("ID", {
		Change("Mountain", "YIELD_SCIENCE", 1, 1, { AdjacentTerrain = "MOUNTAIN" }),
		Change("Locked", "YIELD_SCIENCE", 5, 1, { AdjacentTerrain = "MOUNTAIN", PrereqTech = "TECH_A" }),
		Change("Carnival", "YIELD_SCIENCE", 2, 1, { AdjacentDistrict = "CARNIVAL" }),
		Change("Copacabana", "YIELD_SCIENCE", 2, 1, { AdjacentDistrict = "COPACABANA" }),
		Change("Plaza", "YIELD_SCIENCE", 1, 1, { AdjacentDistrict = "PLAZA" }),
		Change("Dam", "YIELD_SCIENCE", 2, 1, { AdjacentDistrict = "DAM" }),
		Change("Canal", "YIELD_SCIENCE", 2, 1, { AdjacentDistrict = "CANAL" }),
		Change("Excluded", "YIELD_SCIENCE", 7, 1, { AdjacentTerrain = "MOUNTAIN" }),
		Change("Campus", "YIELD_FAITH", 1, 1, { AdjacentDistrict = "CAMPUS" }),
	}),
	District_Adjacencies = Table(nil, {
		{ DistrictType = "OTHER_CIV", YieldChangeId = "Mountain" },
		{ DistrictType = "CAMPUS", YieldChangeId = "Mountain" },
		{ DistrictType = "CAMPUS", YieldChangeId = "Locked" },
		{ DistrictType = "CAMPUS", YieldChangeId = "Carnival" },
		{ DistrictType = "CAMPUS", YieldChangeId = "Copacabana" },
		{ DistrictType = "CAMPUS", YieldChangeId = "Plaza" },
		{ DistrictType = "CAMPUS", YieldChangeId = "Dam" },
		{ DistrictType = "CAMPUS", YieldChangeId = "Canal" },
		{ DistrictType = "CAMPUS", YieldChangeId = "Excluded" },
	}),
	Adjacent_AppealYieldChanges = Table(nil, {
		{ DistrictType = "PRESERVE", BuildingType = "GROVE", MinimumValue = 2, MaximumValue = 3, YieldType = "YIELD_FAITH", YieldChange = 1, Unimproved = true },
		{ DistrictType = "PRESERVE", BuildingType = "SANCTUARY", MinimumValue = 2, MaximumValue = 3, YieldType = "YIELD_SCIENCE", YieldChange = 1, Unimproved = true },
	}),
	AppealHousingChanges = Table(nil, { { DistrictType = "PRESERVE", MinimumValue = 4, AppealChange = 2, Description = "LOC_TOOLTIP_APPEAL_BREATHTAKING" },
		{ DistrictType = "PRESERVE", MinimumValue = 2, AppealChange = 1, Description = "LOC_TOOLTIP_APPEAL_CHARMING" }, { DistrictType = "PRESERVE", MinimumValue = -1, AppealChange = 0 } }),
	ExcludedAdjacencies = Table(nil, { { TraitType = "T_LAVRA", YieldChangeId = "Excluded" } }),
	DynamicModifiers = Table("ModifierType", {
		{ ModifierType = "M_ALL", CollectionType = "COLLECTION_ALL_CITIES", EffectType = "EFFECT_FEATURE_ADJACENCY" },
		{ ModifierType = "M_ONE", CollectionType = "COLLECTION_OWNER", EffectType = "EFFECT_TERRAIN_ADJACENCY" },
		{ ModifierType = "M_OTHER", CollectionType = "COLLECTION_OWNER", EffectType = "EFFECT_UNRELATED" },
		{ ModifierType = "M_COPY", CollectionType = "COLLECTION_ALL_DISTRICTS", EffectType = "EFFECT_ADJUST_DISTRICT_YIELD_BASED_ON_ADJACENCY_BONUS" },
	}),
	Modifiers = Table("ModifierId", {
		{ ModifierId = "PATH", ModifierType = "M_ALL" }, { ModifierId = "STAVE", ModifierType = "M_ONE" },
		{ ModifierId = "OTHER", ModifierType = "M_OTHER" },
		{ ModifierId = "ETHIC", ModifierType = "M_COPY", SubjectRequirementSetId = "IS_HOLY" },
	}),
	ModifierArguments = Table(nil, {
		{ ModifierId = "ETHIC", Name = "YieldTypeToMirror", Value = "YIELD_FAITH" }, { ModifierId = "ETHIC", Name = "YieldTypeToGrant", Value = "YIELD_SCIENCE" },
		{ ModifierId = "PATH", Name = "DistrictType", Value = "HOLY_SITE" }, { ModifierId = "PATH", Name = "FeatureType", Value = "JUNGLE" },
		{ ModifierId = "PATH", Name = "YieldType", Value = "YIELD_FAITH" }, { ModifierId = "PATH", Name = "Amount", Value = "1" },
		{ ModifierId = "STAVE", Name = "DistrictType", Value = "HOLY_SITE" }, { ModifierId = "STAVE", Name = "TerrainType", Value = "MOUNTAIN" },
		{ ModifierId = "STAVE", Name = "YieldType", Value = "YIELD_FAITH" }, { ModifierId = "STAVE", Name = "Amount", Value = "3" },
	}),
	RequirementArguments = Table(nil, { { RequirementId = "R_HOLY", Name = "DistrictType", Value = "HOLY_SITE" } }),
	RequirementSetRequirements = Table(nil, { { RequirementSetId = "IS_HOLY", RequirementId = "R_HOLY" } }),
	TraitModifiers = Table(nil, {}),
	BeliefModifiers = Table(nil, { { BeliefType = "SACRED_PATH", ModifierID = "PATH" }, { BeliefType = "WORK_ETHIC", ModifierID = "ETHIC" } }),
	BuildingModifiers = Table(nil, { { BuildingType = "STAVE", ModifierId = "STAVE" } }),
	District_ValidTerrains = Table(nil, {}),
	District_RequiredFeatures = Table(nil, {}),
	ExcludedDistricts = Table(nil, {}),
	MutuallyExclusiveDistricts = Table(nil, { { District = "CARNIVAL", MutuallyExclusiveDistrict = "COPACABANA" } }),
	LeaderTraits = Table(nil, {}),
	CivilizationTraits = Table(nil, { { CivilizationType = "RUSSIA", TraitType = "T_LAVRA" } }),
}

-- A 9x9 square-ish grid: terrain 1 (mountain) on even x, jungle on odd y.
local plots, SIZE = {}, 9
local OFFSETS = { [0] = { 0, 1 }, { 1, 0 }, { 1, -1 }, { 0, -1 }, { -1, 0 }, { -1, 1 } }
local function Plot(x, y)
	local constants = {
		GetX = x, GetY = y, GetIndex = y * SIZE + x, GetTerrainType = (x + 1) % 2, GetFeatureType = y % 2 - 1,
		GetImprovementType = -1, GetDistrictType = -1, GetWonderType = -1, GetResourceType = x % 3 - 2 < 0 and -1 or 0,
		IsWonderComplete = false, IsImprovementPillaged = false, IsNaturalWonder = false, IsRiver = true, IsWOfRiver = true, IsNWOfRiver = false, IsNEOfRiver = false, IsWater = false, IsLake = false, GetAppeal = 0, GetContinentType = x < 4 and 1 or 2, IsFreshWater = false, CanHaveDistrict = true,
		GetOwner = -1, IsImpassable = false, IsMountain = (x + 1) % 2 == 1,
		GetAdjacencyYield = 1,
	}
	return setmetatable({}, { __index = function(_, name)
		assert(constants[name] ~= nil, "unmocked plot method " .. name)
		return function() return constants[name] end
	end })
end
for y = 0, SIZE - 1 do for x = 0, SIZE - 1 do plots[y * SIZE + x] = Plot(x, y) end end
Map = {
	GetPlot = function(x, y) return x >= 0 and y >= 0 and x < SIZE and y < SIZE and plots[y * SIZE + x] or nil end,
	GetPlotByIndex = function(index) return plots[index] end,
	GetAdjacentPlot = function(x, y, d) return Map.GetPlot(x + OFFSETS[d][1], y + OFFSETS[d][2]) end,
}

local function Returns(value) return function() return value end end
local city = { GetX = Returns(4), GetY = Returns(4), GetID = Returns(1), GetOwner = Returns(0), GetName = Returns("City"), GetReligion = Returns({ GetMajorityReligion = Returns(2) }),
	GetBuildings = Returns({ HasBuilding = Returns(true) }) }
local newCities = {} -- Cities founded during the test, by ID.
local player = {
	GetID = Returns(0), GetTechs = Returns({ HasTech = Returns(false) }), GetCulture = Returns({ HasCivic = Returns(false) }),
	GetReligion = Returns({ GetPantheon = Returns(0) }), GetResources = Returns({ IsResourceVisible = Returns(true) }),
	GetDistricts = Returns({ Members = function() return ipairs({}) end }),
	GetCities = Returns({ GetCount = Returns(1), GetCapitalCity = Returns(city), Members = function() return ipairs({ city }) end,
		FindID = function(_, id) return newCities[id] end }),
}
Players = { [0] = player }
local pins, broadcasts = {}, 0
local function Pin(id, x, y)
	local pin = { name = "" }
	function pin:GetID() return id end
	function pin:GetHexX() return x end
	function pin:GetHexY() return y end
	function pin:GetName() return self.name end
	function pin:SetName(name) self.name = name end
	function pin:GetIconName() return self.icon end
	function pin:SetIconName(icon) self.icon = icon end
	function pin:SetVisibility(visibility) self.visibility = visibility end
	return pin
end
local nextPin = 0
PlayerConfigurations = { [0] = {
	GetLeaderTypeName = Returns("PETER"), GetCivilizationTypeName = Returns("RUSSIA"),
	GetMapPins = function() return pins end,
	GetMapPinID = function(_, id) return pins[id] end,
	DeleteMapPin = function(_, id) pins[id] = nil end,
	GetMapPin = function(_, x, y)
		for _, pin in pairs(pins) do if pin:GetHexX() == x and pin:GetHexY() == y then return pin end end
		nextPin = nextPin + 1
		pins[nextPin] = Pin(nextPin, x, y)
		return pins[nextPin]
	end,
} }
-- One river along every east edge, with the whole map as its floodplain.
local rivers = { [0] = { Floodplain = {}, Edges = {} } }
for index = 0, SIZE * SIZE - 1 do
	table.insert(rivers[0].Floodplain, index)
	if index % SIZE < SIZE - 1 then table.insert(rivers[0].Edges, { index, index + 1 }) end
end
RiverManager = {
	GetRiverForFloodplain = Returns(3), GetFloodplainPlots = Returns({ 1, 2 }),
	GetNumRivers = function() return #rivers + 1 end,
	GetRiverByIndex = function(index, part)
		local river = rivers[index]
		return { Edges = part == "edges" and river.Edges or nil, Floodplain = part == "floodplain" and river.Floodplain or nil }
	end,
}
GlobalParameters = { CITY_MIN_RANGE = 1 }
Automation = { GetTime = os.clock }
Network = { BroadcastPlayerInfo = function() broadcasts = broadcasts + 1 end }
-- What a listening mod believes about the tacks. Like Detailed Map Tacks, it sees the
-- tacks around one as they were registered before the call.
local announced, seen = {}, {}
LuaEvents = {
	DMT_UpdatePinYields = function(_, subjects)
		local before = {}
		for key, icon in pairs(announced) do before[key] = icon end
		for _, subject in ipairs(subjects) do
			local key = subject.X .. "," .. subject.Y
			announced[key] = subject.Type ~= "UNKNOWN" and "ICON_" .. subject.Key or nil
			assert(subject.Type == "UNKNOWN" or subject.Key:find("^" .. subject.Type .. "_"), "a tack was announced as the wrong kind")
			seen[key] = before
		end
	end,
}
Cities = { GetPlotPurchaseCity = function() end, GetCityInPlot = function(x, y) return x == 4 and y == 4 and city or nil end }
UI = { PlaySound = function() end, GetHeadSelectedCity = function() end }
local ACTIONS = { DISO_PlanDistricts = 7, DISO_Diagnose = 8, DISO_ToggleTacks = 9, DISO_PlanCity = 10 }
Input = { GetActionId = function(name) return ACTIONS[name] end }
Mouse = { eLClick = 1, eRClick = 2, eMouseEnter = 3 }
local clicks, tooltip = {}, ""
local rows, toggles = {}, {}
local function FakeButton()
	local control = { clicks = {} }
	function control:RegisterCallback(event, callback) self.clicks[event] = callback end
	function control:SetText(text) self.text = text end
	function control:SetToolTipString(text) self.tooltip = text end
	function control:SetIcon(icon) self.icon = icon end
	function control:SetAlpha(alpha) self.alpha = alpha end
	return control
end
local panel = { hidden = true, SetHide = function(self, hide) self.hidden = hide end, IsHidden = function(self) return self.hidden end }
local toolbar, layouts, lifecycle = { ReprocessAnchoring = function() end }, 0, {}
function toolbar:CalculateSize() layouts = layouts + 1 end
local button = { SetHide = function() end, ChangeParent = function(self, parent) self.parent = parent end,
	RegisterCallback = function(_, event, callback) clicks[event] = callback end,
	SetToolTipString = function(_, text) tooltip = text end }
local function FakeStack() return { CalculateSize = function() end, DestroyAllChildren = function() toggles = {} end } end
Controls = { PlanButton = button, PriorityPanel = panel, PriorityStack = FakeStack(), DistrictStack = FakeStack(), ResourceStack = FakeStack(),
	PanelStack = FakeStack(),
	CloseButton = FakeButton(), ResetButton = FakeButton(), PlanCityButton = FakeButton(), HideButton = FakeButton(),
	ClearButton = FakeButton() }
ContextPtr = { BuildInstanceForControl = function(_, name, row)
		if name:find("Toggle$") then
			row.Button, row.Icon = FakeButton(), FakeButton()
			toggles[row.type] = row
		else
			row.Button, row.Yield, row.Level = FakeButton(), FakeButton(), FakeButton()
			table.insert(rows, row)
		end
	end, LookUpControl = Returns(toolbar),
	SetInitHandler = function(_, f) lifecycle.init = f end, SetShutdown = function(_, f) lifecycle.shutdown = f end }
PlayersVisibility = { [0] = { IsRevealed = function(_, x) return x < 7 end } }
DirectionTypes = { NUM_DIRECTION_TYPES = 6, DIRECTION_NORTHEAST = 0, DIRECTION_EAST = 1, DIRECTION_SOUTHEAST = 2,
	DIRECTION_SOUTHWEST = 3, DIRECTION_WEST = 4, DIRECTION_NORTHWEST = 5 }
local stored = {}
GameConfiguration = { GetRuleSet = Returns("RULESET_STANDARD"), GetValue = function(key)
		if stored[key] ~= nil then return stored[key] end -- Like the engine, returns nothing rather than nil.
	end,
	SetValue = function(key, value) stored[key] = value end }
Game = { GetReligion = Returns({ GetReligions = Returns({ { Religion = 2, Beliefs = { 1 } } }) }), GetNationalParks = Returns({ IsNationalPark = Returns(false) }), GetLocalPlayer = Returns(0), GetCurrentGameTurn = Returns(1) }
Locale = { Lookup = function(text, ...) return table.concat({ text, ... }, " ") end }

local handlers = {}
Events = setmetatable({}, { __index = function(_, name) return { Add = function(f) handlers[name] = f end, Remove = function() end } end })

local log, realPrint = {}, print
print = function(...) table.insert(log, table.concat({ ... }, "\t")) end
include("diso_main")
lifecycle.init(false)
assert(not button.parent, "the button was attached before the game view loaded")
handlers.LoadGameViewStateDone()
assert(button.parent == toolbar and layouts == 1, "the button was not attached")
lifecycle.shutdown()
assert(button.parent == ContextPtr and layouts == 2, "unloading left the button in the toolbar")
lifecycle.init(true)
assert(button.parent == toolbar and layouts == 3, "reloading did not attach the button again")

-- The oldest tack that fits: table order differs between Lua versions, so the first one found is not always the same.
local function FindPin(fits)
	local found
	for id, pin in pairs(pins) do
		if fits(pin) and (not found or id < found) then found = id end
	end
	return found and pins[found], found
end

local function Describe()
	local list, own = {}, 0
	for _, pin in pairs(pins) do
		if pin.name:sub(1, 4) == "DO: " then
			table.insert(list, pin.icon .. "@" .. pin:GetHexX() .. "," .. pin:GetHexY() .. pin.name)
		else
			own = own + 1
		end
	end
	table.sort(list)
	return table.concat(list, " "), #list, own
end

handlers.InputActionTriggered(99)
assert(next(pins) == nil, "unrelated hotkey placed tacks")
clicks[Mouse.eLClick]()
local first, count = Describe()
assert(count == 4 and first:find("ICON_DAM", 1, true), first)
for _, pin in pairs(pins) do
	local label = pin.name:gsub("LOC_DISO_TACK_SUPPORT ", "")
	assert(label:find("^DO: City[ %d+-]*$"), "a tack is not labeled with just its city: " .. pin.name)
end
assert(not table.concat(log, "\n"):find("CHECK", 1, true), "a normal run wrote diagnostics")
handlers.InputActionTriggered(7)
assert(Describe() == first, "replanning an unchanged map moved tacks")

handlers.InputActionTriggered(8)
assert(Describe() == first and table.concat(log, "\n"):find("CHECK turn 1", 1, true), "diagnostics did not run")

-- A tack the player renamed is theirs: keep it and plan around it.
local mine = FindPin(function(pin) return pin.icon == "ICON_LAVRA" end)
mine.name = "My spot"
clicks[Mouse.eLClick]()
local _, replanned, own = Describe()
assert(replanned > 0 and own == 1 and mine.name == "My spot", "player tack was not preserved")
for _, pin in pairs(pins) do
	assert(pin == mine or pin:GetHexX() ~= mine:GetHexX() or pin:GetHexY() ~= mine:GetHexY(), "planned onto a player tack")
end
clicks[Mouse.eRClick]()
assert(not panel.hidden and #rows == 2 and rows[1].Level.text == "LOC_DISO_PRIORITY_NORMAL", "priority panel did not open")
rows[1].Button.clicks[Mouse.eLClick]()
assert(rows[1].Level.text == "LOC_DISO_PRIORITY_HIGH" and stored.DISO_PRIORITY_YIELD_SCIENCE == 4, "priority was not raised")
rows[1].Button.clicks[Mouse.eLClick]()
assert(rows[1].Level.text == "LOC_DISO_PRIORITY_IGNORE" and not Describe():find("ICON_CAMPUS", 1, true), "ignored yield was planned")
Controls.ResetButton.clicks[Mouse.eLClick]()
assert(rows[1].Level.text == "LOC_DISO_PRIORITY_NORMAL" and Describe():find("ICON_CAMPUS", 1, true), "reset failed")
rows[2].Button.clicks[Mouse.eLClick]()
assert(stored.DISO_PRIORITY_COMFORT == 4 and rows[2].Button.tooltip == "LOC_DISO_COMFORT_TOOLTIP", "comfort has no priority")
Controls.ResetButton.clicks[Mouse.eLClick]()
assert(stored.DISO_PRIORITY_COMFORT == 3, "reset left comfort raised")

-- A district type turned off is not planned, and Reset turns it back on.
local campus = toggles.CAMPUS
assert(campus and campus.Icon.icon == "ICON_CAMPUS" and campus.Icon.alpha == 1 and not toggles.OTHER_CIV, "the district switches are wrong")
campus.Button.clicks[Mouse.eLClick]()
assert(not Describe():find("ICON_CAMPUS", 1, true) and campus.Icon.alpha < 1 and stored.DISO_DISTRICT_OFF_CAMPUS == 1,
	"a district turned off was planned")
assert(table.concat(log, "\n"):find("off: CAMPUS", 1, true) and campus.Button.tooltip:find("LOC_DISO_DISTRICT_OFF", 1, true),
	"a district turned off was not shown")
campus.Button.clicks[Mouse.eLClick]()
assert(Describe():find("ICON_CAMPUS", 1, true) and campus.Icon.alpha == 1, "a district turned on again was not planned")
campus.Button.clicks[Mouse.eLClick]()
Controls.ResetButton.clicks[Mouse.eLClick]()
assert(Describe():find("ICON_CAMPUS", 1, true) and toggles.CAMPUS.Icon.alpha == 1, "reset left a district off")

-- Hiding takes our tacks off the map and keeps them with the game; showing puts them back as they were.
local layout, count = Describe()
local spot = FindPin(function(pin) return pin.name:sub(1, 4) == "DO: " end)
local sx, sy = spot:GetHexX(), spot:GetHexY()
assert(Controls.HideButton.text == "LOC_DISO_HIDE_TACKS", "the hide button is mislabeled")
local told, listen = {}, LuaEvents.DMT_UpdatePinYields
LuaEvents.DMT_UpdatePinYields = function(id, subjects)
	for _, subject in ipairs(subjects) do told[subject.X .. "," .. subject.Y] = subject.Type end
	listen(id, subjects)
end
handlers.InputActionTriggered(9)
local _, left, own = Describe()
assert(left == 0 and own == 1 and mine.name == "My spot", "hiding missed a tack or touched the player's")
assert(told[sx .. "," .. sy] == "UNKNOWN", "other mods were not told a tack was hidden")
LuaEvents.DMT_UpdatePinYields = listen
assert(Controls.HideButton.text == "LOC_DISO_SHOW_TACKS" and tooltip:find("LOC_DISO_STATUS_HIDDEN", 1, true), "hiding was not shown")
include("diso_tacks") -- A loaded game starts with nothing in memory.
Controls.HideButton.clicks[Mouse.eLClick]()
assert(Describe() == layout, "showing did not bring the same tacks back")
assert(Controls.HideButton.text == "LOC_DISO_HIDE_TACKS" and tooltip:find("LOC_DISO_STATUS_SHOWN", 1, true), "showing was not shown")

-- A tack the player placed meanwhile keeps its spot.
handlers.InputActionTriggered(9)
local theirs = PlayerConfigurations[0]:GetMapPin(sx, sy)
theirs.name = "Mine too"
handlers.InputActionTriggered(9)
local _, back = Describe()
assert(back == count - 1 and theirs.name == "Mine too", "showing replaced a player's tack")
PlayerConfigurations[0]:DeleteMapPin(theirs:GetID())

-- Planning while hidden shows the new plan and forgets the old one.
handlers.InputActionTriggered(9)
clicks[Mouse.eLClick]()
local _, planned = Describe()
assert(planned > 0 and Controls.HideButton.text == "LOC_DISO_HIDE_TACKS", "planning left tacks hidden")
handlers.InputActionTriggered(9)
handlers.InputActionTriggered(9)
assert(select(2, Describe()) == planned, "old hidden tacks came back after planning")

Controls.ClearButton.clicks[Mouse.eLClick]()
Controls.CloseButton.clicks[Mouse.eLClick]()
assert(panel.hidden, "close button left the panel open")
clicks[Mouse.eRClick]()
clicks[Mouse.eRClick]()
assert(panel.hidden, "a second right-click left the panel open")
local _, remaining, kept = Describe()
assert(remaining == 0 and kept == 1, "clearing removed the wrong tacks")

-- City Center tacks are planned like founded cities, unless they are on a mountain or too close to another one.
for id, spot in ipairs({ { 1, 6 }, { 1, 7 }, { 4, 5 } }) do
	local pin = Pin(1000 + id, spot[1], spot[2])
	pin.icon, pin.name = "ICON_DISTRICT_CITY_CENTER", id == 3 and "Bastion" or ""
	pins[1000 + id] = pin
end
clicks[Mouse.eLClick]()
assert(log[#log] and table.concat(log, "\n"):find("2 cities, 2 skipped sites", 1, true), "city tacks were not planned")
assert(table.concat(log, "\n"):find("LOC_DISO_PLANNED_CITY 1 LAVRA", 1, true), "planned city got no districts")
assert(Describe():find("DO: LOC_DISO_PLANNED_CITY 1", 1, true), "a planned city's tack does not name it")
assert(pins[1001] and pins[1002] and pins[1003], "city tacks were removed")
local expected = {}
for _, pin in pairs(pins) do expected[pin:GetHexX() .. "," .. pin:GetHexY()] = pin.icon end
for spot, icon in pairs(expected) do
	assert(announced[spot] == ((icon:find("^ICON_DISTRICT_") or icon:find("^ICON_IMPROVEMENT_")) and icon or nil),
		"other mods were not told about a tack")
end
for spot in pairs(announced) do assert(expected[spot], "other mods still see a removed tack") end
assert(table.concat(log, "\n"):find("SKIPPED LOC_DISO_PLANNED_CITY 2 at (1,7): LOC_DISO_SKIPPED_TOO_CLOSE LOC_DISO_PLANNED_CITY 1", 1, true), "the skipped tack was not explained")
assert(table.concat(log, "\n"):find("SKIPPED Bastion at (4,5): LOC_DISO_SKIPPED_TERRAIN", 1, true), "the skipped tack was not explained")
assert(tooltip:find("LOC_DISO_SKIPPED_TOO_CLOSE", 1, true), "the tooltip hides the skipped tack")
handlers.InputActionTriggered(8)
assert(tooltip:find("LOC_DISO_SKIPPED_TOO_CLOSE", 1, true) and tooltip:find("LOC_DISO_STATUS_DIAGNOSED", 1, true), "diagnostics hid the skipped tack")

-- Unnamed City Center tacks get a number that sticks, and a new one takes the next free number.
assert(pins[1001].name == "LOC_DISO_PLANNED_CITY 1" and pins[1002].name == "LOC_DISO_PLANNED_CITY 2" and pins[1003].name == "Bastion",
	"City Center tacks were not numbered")

-- Once founded, or renamed, a city's tacks carry its real name without planning again.
-- While the founding is announced, its tile does not report the new city yet.
local founded = { GetOwner = Returns(0), GetName = Returns("Novgorod"), GetX = Returns(1), GetY = Returns(6) }
newCities[5] = founded
handlers.CityAddedToMap(1, 5, 1, 6)
assert(Describe():find("DO: LOC_DISO_PLANNED_CITY 1", 1, true), "another player's city renamed our tacks")
handlers.CityAddedToMap(0, 5, 1, 6)
assert(Describe():find("DO: Novgorod", 1, true) and not Describe():find("PLANNED_CITY 1", 1, true), "tacks kept the planned name")
assert(Describe():find("DO: City", 1, true), "founding renamed another city's tacks")
assert(table.concat(log, "\n"):find("RELABEL Novgorod at (1,6): ", 1, true), "relabeling was not logged")
founded.GetName = Returns("Kiev")
handlers.CityNameChanged(0, 5)
assert(Describe():find("DO: Kiev", 1, true) and not Describe():find("Novgorod", 1, true), "tacks kept the old name")
include("diso_tacks") -- A loaded game starts with nothing in memory.
founded.GetName = Returns("Moscow")
handlers.CityNameChanged(0, 5)
assert(Describe():find("DO: Moscow", 1, true), "tacks forgot their city after loading")

local extra = Pin(1004, 7, 1)
extra.icon, extra.name = "ICON_DISTRICT_CITY_CENTER", ""
pins[1004] = extra
clicks[Mouse.eLClick]()
assert(pins[1001].name == "LOC_DISO_PLANNED_CITY 1" and pins[1002].name == "LOC_DISO_PLANNED_CITY 2" and extra.name == "LOC_DISO_PLANNED_CITY 3",
	"City Center tack numbers were repeated or changed")

-- Planning the selected city replaces its tacks only; the others stay, and so do their tiles.
local function Split()
	local mine, others = {}, {}
	for _, pin in pairs(pins) do
		if pin.name:sub(1, 4) == "DO: " then
			local name = pin.name:gsub("LOC_DISO_TACK_SUPPORT ", "")
			table.insert(name:find("^DO: City") and mine or others, pin.icon .. "@" .. pin:GetHexX() .. "," .. pin:GetHexY() .. pin.name)
		end
	end
	table.sort(mine)
	table.sort(others)
	return table.concat(mine, " "), table.concat(others, " "), #mine, #others
end
local before = Describe()
handlers.InputActionTriggered(10)
assert(Describe() == before and tooltip:find("LOC_DISO_STATUS_SELECT_CITY", 1, true), "planned with no city selected")
UI.GetHeadSelectedCity = function() return city end
local cityTacks, otherTacks, cityCount, otherCount = Split()
assert(cityCount > 0 and otherCount > 0, "the test needs tacks for two cities")
local function Drop(prefix)
	local pin, id = FindPin(function(pin) return pin.name:find(prefix, 1, true) == 1 end)
	PlayerConfigurations[0]:DeleteMapPin(id)
	return pin
end
local lost = (Drop("DO: City") and Drop("DO: LOC_DISO_PLANNED_CITY 1"))
Controls.PlanCityButton.clicks[Mouse.eLClick]()
local _, othersAfter, cityAfter = Split()
local function At(x, y)
	for _, pin in pairs(pins) do if pin:GetHexX() == x and pin:GetHexY() == y then return pin end end
end
local spot = At(lost:GetHexX(), lost:GetHexY())
assert(cityAfter == cityCount and not (spot and spot.name:find("PLANNED_CITY", 1, true)),
	"planning one city did not restore its tacks only")
assert(select(4, Split()) == otherCount - 1, "planning one city changed another city's tacks")
assert(table.concat(log, "\n"):find("PLAN turn 1 for City: ", 1, true) and tooltip:find("LOC_DISO_STATUS_PLANNED_CITY City", 1, true),
	"planning one city was not reported")

-- Hidden tacks come back first, so the other cities keep theirs.
handlers.InputActionTriggered(9)
handlers.InputActionTriggered(10)
assert(select(4, Split()) == otherCount - 1 and Controls.HideButton.text == "LOC_DISO_HIDE_TACKS", "planning one city lost hidden tacks")
handlers.InputActionTriggered(7)
assert(select(4, Split()) == otherCount, "planning every city kept the old tacks")

-- Unique improvements are planned around the districts: at most two per city, never touching their own kind.
local pyramid = DISO_Rules.GetImprovements(player)[1].rules[1]
local source, target, iron = pyramid.source, pyramid.target, {}
for y = 0, SIZE - 1 do -- Room for improvements where the iron was.
	local index = y * SIZE + 5
	iron[index] = plots[index]
	plots[index] = setmetatable({ GetResourceType = Returns(-1) }, { __index = iron[index] })
end
handlers.InputActionTriggered(7)
local districtsBefore = Describe():gsub("ICON_IMPROVEMENT%S+", "")
pyramid.source, pyramid.target = "terrain", GameInfo.Terrains.MOUNTAIN.Index
local function Pyramids()
	local ours, others, spots = {}, {}, {}
	for _, pin in pairs(pins) do
		if pin.icon == "ICON_IMPROVEMENT_PYRAMID" then
			local x, y = pin:GetHexX(), pin:GetHexY()
			table.insert(pin.name:find("^DO: City") and ours or others, x .. "," .. y)
			spots[y * SIZE + x] = true
		end
	end
	for index in pairs(spots) do
		for d = 0, 5 do
			local neighbor = Map.GetAdjacentPlot(index % SIZE, index // SIZE, d)
			assert(not (neighbor and spots[neighbor:GetIndex()]), "two improvements of a kind touch")
		end
	end
	table.sort(ours)
	table.sort(others)
	return table.concat(ours, " "), table.concat(others, " "), #ours, #others
end
handlers.InputActionTriggered(7)
local _, othersPyramids, ourCount, otherPyramidCount = Pyramids()
assert(ourCount > 0 and ourCount <= 2 and otherPyramidCount > 0 and otherPyramidCount <= 2, "the wrong number of improvements was planned")
for tack in districtsBefore:gmatch("ICON_%u+@%d,%d") do
	assert(Describe():find(tack, 1, true), "improvements moved a district: " .. tack)
end

-- Planning one city keeps the other's improvements.
Controls.PlanCityButton.clicks[Mouse.eLClick]()
assert(select(2, Pyramids()) == othersPyramids and select(3, Pyramids()) > 0, "planning one city moved another city's improvements")

-- One that is already built counts toward the limit.
local purchaseCity = Cities.GetPlotPurchaseCity
local builtIndex = 4 * SIZE + 5
local unbuilt = plots[builtIndex]
plots[builtIndex] = setmetatable({ GetImprovementType = Returns(GameInfo.Improvements.IMPROVEMENT_PYRAMID.Index) }, { __index = unbuilt })
Cities.GetPlotPurchaseCity = function(plot) return plot == plots[builtIndex] and city or nil end
handlers.InputActionTriggered(7)
assert(select(3, Pyramids()) <= 1, "a built improvement did not count toward the limit")
plots[builtIndex], Cities.GetPlotPurchaseCity = unbuilt, purchaseCity

-- An improvement can be turned off like a district.
clicks[Mouse.eRClick]()
toggles.IMPROVEMENT_PYRAMID.Button.clicks[Mouse.eLClick]()
assert(select(3, Pyramids()) + select(4, Pyramids()) == 0 and stored.DISO_DISTRICT_OFF_IMPROVEMENT_PYRAMID == 1,
	"an improvement turned off was planned")
Controls.ResetButton.clicks[Mouse.eLClick]()
assert(select(3, Pyramids()) > 0, "reset left an improvement off")
clicks[Mouse.eRClick]()
pyramid.source, pyramid.target = source, target
for index, plot in pairs(iron) do plots[index] = plot end

UI.GetHeadSelectedCity = function() end
print = realPrint

local output = table.concat(log, "\n")
if arg[2] then print(output) end
local names = {}
for _, district in ipairs(DISO_Rules.GetDistricts(player, city)) do
	local ids = {}
	for _, rule in ipairs(district.rules) do table.insert(ids, rule.id) end
	table.sort(ids)
	table.insert(names, district.info.DistrictType .. ":" .. table.concat(ids, "+"))
end
local actual = table.concat(names, " ")
assert(actual == "CAMPUS:Canal+Carnival+Copacabana+Dam+Mountain+Plaza LAVRA:PATH+STAVE CARNIVAL: COPACABANA: PLAZA: DAM: CANAL: PRESERVE:", actual)
assert(output:find("CHECK turn 1 City: 8 districts", 1, true), output)
assert(output:find("PLACEMENT City IMPROVEMENT_PYRAMID: %d+ ours, the engine cannot be asked"), "improvements were not diagnosed")
assert(output:find("APPEAL City: ", 1, true) and output:find("odd %(%d,%d%) GRASS%S+: appeal 0, %+0 beyond nothing"), "odd appeal was not listed")
assert(output:find("UNIQUE OTHER_CIV: ", 1, true) and not output:find("UNIQUE LAVRA", 1, true), output)

for _, district in ipairs(DISO_Rules.GetDistricts(player, city)) do
	assert(#district.copies == (district.info.DistrictType == "LAVRA" and 1 or 0), "wrong yield copies for " .. district.info.DistrictType)
end

local improvements = DISO_Rules.GetImprovements(player)
assert(#improvements == 1 and improvements[1].info.ImprovementType == "IMPROVEMENT_PYRAMID" and improvements[1].rules[1].id == "Campus",
	"the wrong improvements were offered")

-- An Aqueduct needs fresh water other than a river running between it and its City Center.
-- (5,4) borders the city at (4,4) on its west edge, which always has a river here.
local function AqueductFits(eastRiver, mountain)
	local plot = setmetatable({ GetResourceType = Returns(-1), IsWOfRiver = Returns(eastRiver) }, { __index = plots[4 * SIZE + 5] })
	local tile = { terrain = 0, feature = -1, river = true, water = false }
	local neighbors = { { district = GameInfo.Districts.DISTRICT_CITY_CENTER.Index, feature = -1, water = false },
		{ feature = -1, water = false, mountain = mountain } }
	local view = { GetTile = function() return tile end, GetNeighborTiles = function() return neighbors, 0 end }
	local aqueduct = { info = { DistrictType = "AQUEDUCT", Coast = false, Aqueduct = true }, limits = { extraFeatures = {} } }
	return DISO_Placement.CanPlace(view, aqueduct, plot, city)
end
assert(not AqueductFits(false, false), "an Aqueduct took its water from the river beside its City Center")
assert(AqueductFits(true, false), "an Aqueduct ignored a river on another edge")
assert(AqueductFits(false, true), "an Aqueduct ignored a mountain")

-- Two rivers meet at plot 40, on the floodplain of the second: only that river's sides count for a dam.
local function DamSides(floodplainEdges, otherEdges)
	local original = rivers
	rivers = { [0] = { Edges = otherEdges }, { Floodplain = { 39, 40 }, Edges = floodplainEdges } }
	local sides = DISO_Map.CreateView(player):CountFloodplainRiverSides(plots[40])
	rivers = original
	return sides
end
assert(DamSides({ { 39, 40 }, { 39, 48 } }, { { 40, 41 }, { 40, 49 } }) == 1, "a dam counted the sides of another river")
assert(DamSides({ { 39, 40 }, { 41, 40 } }, {}) == 2, "a dam missed a side of its river")
assert(DamSides({ { 39, 40 }, { 40, 39 } }, {}) == 1, "a dam counted one side twice")

local wonder = setmetatable({ GetDistrictType = Returns(GameInfo.Districts.DISTRICT_WONDER.Index) }, { __index = plots[0] })
local wonderTile = DISO_Map.CreateView(player):GetTile(wonder)
assert(wonderTile.occupied and not wonderTile.anyDistrict, "a wonder must block its tile without counting as a district")

local home = DISO_Map.CreateView(player)
assert(home:GetTile(plots[4]).homeContinent and not home:GetTile(plots[3]).homeContinent, "the capital's continent was mistaken")

local function CountsAsSeaResource(resource)
	local sea = setmetatable({ GetResourceType = Returns(GameInfo.Resources[resource].Index), IsWater = Returns(true) }, { __index = plots[0] })
	return DISO_Map.CreateView(player):GetTile(sea).seaResource
end
assert(CountsAsSeaResource("IRON") and not CountsAsSeaResource("SHIPWRECK"), "shipwrecks must not count as sea resources")

local function CountsAsResource(resource)
	local land = setmetatable({ GetResourceType = Returns(GameInfo.Resources[resource].Index) }, { __index = plots[0] })
	local tile = DISO_Map.CreateView(player):GetTile(land)
	assert(tile.resourceClass == GameInfo.Resources[resource].ResourceClassType, "a resource lost its class")
	return tile.anyResource
end
assert(CountsAsResource("IRON") and not CountsAsResource("SHIPWRECK"), "archaeology must not count as a resource")

local function CountsAsDistrict(owner)
	local campus = setmetatable({ GetDistrictType = Returns(GameInfo.Districts.CAMPUS.Index), GetOwner = Returns(owner) }, { __index = plots[0] })
	local tile = DISO_Map.CreateView(player):GetTile(campus)
	assert(tile.occupied and tile.district == GameInfo.Districts.CAMPUS.Index, "a district must block its tile whoever owns it")
	return tile.anyDistrict
end
assert(CountsAsDistrict(0) and not CountsAsDistrict(1), "only our own districts may count as any district")

local function DiagnoseDistrict(complete, pillaged)
	local index = city:GetY() * SIZE + city:GetX() + 1
	local original, purchaseCity = plots[index], Cities.GetPlotPurchaseCity
	local owner = { GetDistricts = Returns({ IsComplete = Returns(complete), IsPillaged = Returns(pillaged) }) }
	plots[index] = setmetatable({ GetDistrictType = Returns(GameInfo.Districts.LAVRA.Index) }, { __index = original })
	Cities.GetPlotPurchaseCity = function(plot) return plot == plots[index] and owner or nil end

	local lines, realPrint = {}, print
	print = function(line) table.insert(lines, line) end
	DISO_Validator.Run(player, DISO_Map.CreateView(player))
	print = realPrint
	plots[index], Cities.GetPlotPurchaseCity = original, purchaseCity
	return table.concat(lines, "\n")
end
assert(DiagnoseDistrict(true, false):find(" 0 near inactive tiles", 1, true), "a working district was reported as inactive")
assert(not DiagnoseDistrict(false, false):find(" 0 near inactive tiles", 1, true), "an unfinished district was missed")
local pillaged = DiagnoseDistrict(true, true)
assert(not pillaged:find(" 0 near inactive tiles", 1, true) and pillaged:find("complete true, pillaged true", 1, true), "a pillaged district was missed")
ImprovementBuilder, player.GetTeam = { CanHaveImprovement = Returns(false) }, Returns(0)
local compared = DiagnoseDistrict(true, false)
assert(compared:find("PLACEMENT City IMPROVEMENT_PYRAMID: %d+ agree, %d+ only ours, 0 only engine"), compared)
ImprovementBuilder = nil

local function PlaceTacks(...)
	local plan = {}
	for _, index in ipairs({ ... }) do
		table.insert(plan, { city = city, type = "DISTRICT_TEST", position = index, bonus = 1, support = 0, housing = 0, amenities = 0, breathtaking = 0, charming = 0 })
	end
	DISO_Tacks.Replace(0, plan)
end
local calls, listener = 0, LuaEvents.DMT_UpdatePinYields
LuaEvents.DMT_UpdatePinYields = function(...)
	calls = calls + 1
	listener(...)
end
PlaceTacks(0, 1, 2)
assert(calls == 2 and announced["0,0"] == "ICON_DISTRICT_TEST" and announced["2,0"], "new tacks were not announced")
assert(seen["0,0"]["2,0"] and seen["2,0"]["0,0"], "new tacks could not see each other")
PlaceTacks(1, 3)
assert(calls == 4 and announced["1,0"] and announced["3,0"] and not announced["0,0"] and not announced["2,0"], "old tacks were not forgotten")
assert(seen["1,0"]["3,0"] and not seen["1,0"]["0,0"], "a tack saw a removed one")
DISO_Tacks.Clear(0)
assert(calls == 6 and not announced["1,0"] and not announced["3,0"], "cleared tacks were not forgotten")

-- A bonus resource switched off keeps districts away, and Reset lets them back.
local cattle = toggles.CATTLE
print = function() end
assert(cattle and cattle.Icon.icon == "ICON_CATTLE" and cattle.Icon.alpha == 1 and not toggles.IRON, "the resource switches are wrong")
for _, plot in pairs(plots) do
	rawset(plot, "GetResourceType", function() return 2 end)
end
clicks[Mouse.eLClick]()
assert(Describe():find("ICON_CAMPUS", 1, true), "a bonus resource blocked districts")
cattle.Button.clicks[Mouse.eLClick]()
local _, onCattle = Describe()
assert(onCattle == 0 and cattle.Icon.alpha < 1 and cattle.Button.tooltip:find("LOC_DISO_RESOURCE_OFF", 1, true),
	"a district was planned on a resource to keep")
Controls.ResetButton.clicks[Mouse.eLClick]()
assert(Describe():find("ICON_CAMPUS", 1, true) and toggles.CATTLE.Icon.alpha == 1, "reset kept a resource")
-- Housing and amenities from the spot follow the adjacency on the tack, also after renaming the city.
local getDistricts = DISO_Rules.GetDistricts
DISO_Rules.GetDistricts = function(...)
	local districts = getDistricts(...)
	for _, district in ipairs(districts) do
		if district.info.DistrictType == "LAVRA" then
			for grants, amount in pairs({ housing = 2, amenities = 1 }) do
				table.insert(district.comforts, { yield = DISO_Rules.COMFORT, grants = grants, amount = amount, tilesRequired = 1, source = "river" })
			end
		end
	end
	return districts
end
clicks[Mouse.eLClick]()
local function LavraName() return (FindPin(function(pin) return pin.icon == "ICON_LAVRA" and pin.name:find("^DO: ") end)).name end
local COMFORTS = " %+%d+, LOC_DISO_TACK_HOUSING 2, LOC_DISO_TACK_AMENITIES 1$"
assert(LavraName():find("^DO: City" .. COMFORTS), "comforts are missing from the tack: " .. LavraName())
city.GetName = Returns("Kiev")
newCities[1] = city
handlers.CityNameChanged(0, 1)
assert(LavraName():find("^DO: Kiev" .. COMFORTS), "renaming lost the comforts: " .. LavraName())
DISO_Rules.GetDistricts = getDistricts

-- A Preserve goes where the appeal is, its tack counts the tiles around it by appeal, and both survive renaming.
for _, plot in pairs(plots) do rawset(plot, "GetAppeal", Returns(plot:GetX() < 4 and (plot:GetX() < 2 and 4 or 2) or -5)) end
local function FindPreserve() return (FindPin(function(pin) return pin.icon == "ICON_PRESERVE" end)) end
clicks[Mouse.eLClick]()
assert(not FindPreserve() and toggles.PRESERVE.Icon.alpha < 1 and toggles.PRESERVE.Button.tooltip:find("LOC_DISO_APPEAL_HINT", 1, true),
	"a Preserve was planned without asking")
toggles.PRESERVE.Button.clicks[Mouse.eLClick]()
local preserve = FindPreserve()
assert(preserve and preserve:GetHexX() < 5, "no Preserve was planned by the good appeal")
for d = 0, 5 do
	local beside = Map.GetAdjacentPlot(preserve:GetHexX(), preserve:GetHexY(), d)
	assert(not (beside and FindPin(function(pin)
		return pin.name:find("^DO: ") and pin:GetHexX() == beside:GetX() and pin:GetHexY() == beside:GetY()
	end)), "something was planned next to the Preserve")
end
local function Around(least, most)
	local count = 0
	for d = 0, 5 do
		local beside = Map.GetAdjacentPlot(preserve:GetHexX(), preserve:GetHexY(), d)
		local appeal = beside and not beside:IsMountain() and beside:GetResourceType() ~= 0 and beside:GetAppeal() or -5
		if appeal >= least and appeal <= most then count = count + 1 end
	end
	return count
end
local function Named(level, count) return count > 0 and ", LOC_DISO_TACK_" .. level .. " " .. count or "" end
local LEVELS = Named("BREATHTAKING", Around(4, 100)) .. Named("CHARMING", Around(2, 3))
assert(LEVELS ~= "" and preserve.name:find(LEVELS, 1, true) and not preserve.name:find("+", 1, true), "tiles by appeal are missing from the tack: " .. preserve.name)
city.GetName = Returns("Pskov")
handlers.CityNameChanged(0, 1)
assert(preserve.name:find(LEVELS, 1, true) and preserve.name:find("Pskov", 1, true), "renaming lost the tiles by appeal: " .. preserve.name)

Controls.ResetButton.clicks[Mouse.eLClick]()
assert(not FindPreserve() and toggles.PRESERVE.Icon.alpha < 1, "reset left Preserves on")

-- An unfinished district already counts for the appeal around it, except on mountains and water, which never change.
do
	local purchaseCity, center = Cities.GetPlotPurchaseCity, plots[4 * SIZE + 4]
	local function AppealBeside(complete, x)
		plots[4 * SIZE + 4] = setmetatable({ GetOwner = Returns(0), GetDistrictType = Returns(GameInfo.Districts.PRESERVE.Index) }, { __index = center })
		Cities.GetPlotPurchaseCity = function() return { GetDistricts = Returns({ IsComplete = Returns(complete), IsPillaged = Returns(false) }) } end
		local tile = DISO_Map.CreateView(player):GetTile(plots[4 * SIZE + x])
		plots[4 * SIZE + 4], Cities.GetPlotPurchaseCity = center, purchaseCity
		return tile.appeal - plots[4 * SIZE + x]:GetAppeal()
	end
	assert(AppealBeside(false, 5) == 1 and AppealBeside(true, 5) == 0, "an unfinished district was not counted once")
	local ground = plots[4 * SIZE + 5]
	plots[4 * SIZE + 5] = setmetatable({ IsWater = Returns(true) }, { __index = ground })
	assert(AppealBeside(false, 5) == 0, "water changed its appeal")
	plots[4 * SIZE + 5] = ground
end

-- Clearing a feature and founding a city change the appeal around them.
GameInfo.Features.JUNGLE.Appeal = -1
local appealView = DISO_Map.CreateView(player)
local jungle, beside = plots[SIZE + 2], plots[SIZE + 1]
assert(appealView:GetTile(jungle).featureAppeal == -1, "a removable feature was taken for land")
appealView:FoundCity(jungle, GameInfo.Districts.DISTRICT_CITY_CENTER.Index)
assert(appealView:GetTile(beside).appeal == beside:GetAppeal() + 1 and not appealView:GetTile(jungle).workable, "founding a city kept its rainforest")
print = realPrint

print("OK: smoke test passed")
