include("diso_adjacency")
include("diso_rules")
include("diso_map")
include("diso_placement")
include("diso_solver")
include("diso_improver")
include("diso_cities")
include("diso_planner")
include("diso_tacks")
include("diso_validator")
include("diso_settings")
include("diso_panel")

local VERSION = "1.2.0"
local PLAN_ACTION = Input.GetActionId("DISO_PlanDistricts")
local DIAGNOSE_ACTION = Input.GetActionId("DISO_Diagnose")
local TOGGLE_ACTION = Input.GetActionId("DISO_ToggleTacks")
local PLAN_CITY_ACTION = Input.GetActionId("DISO_PlanCity")

local m_status = {}

local function AddStatus(key, ...)
	table.insert(m_status, Locale.Lookup(key, ...))
	Controls.PlanButton:SetToolTipString(
		Locale.Lookup("LOC_DISO_PLAN_TOOLTIP") .. "[NEWLINE][NEWLINE]" .. table.concat(m_status, "[NEWLINE]"))
end

local function SetStatus(...)
	m_status = {}
	AddStatus(...)
end

local function ReportSkipped(skipped)
	for _, entry in ipairs(skipped) do
		local plot, name = entry.site.plot, Locale.Lookup(entry.site.name)
		local blocker = entry.blocker and Locale.Lookup(entry.blocker:GetName()) or ""
		AddStatus(entry.reason, name, blocker, DISO_Cities.SPACING)
		print(string.format("SKIPPED %s at (%d,%d): %s %s", name, plot:GetX(), plot:GetY(), entry.reason, blocker))
	end
end

-- only: a city to plan alone, keeping the tacks of the others.
local function PlanDistricts(only)
	local playerID = Game.GetLocalPlayer()
	local player = Players[playerID]
	if not player then return end

	local focus
	if only then
		if DISO_Tacks.AreHidden(playerID) then DISO_Tacks.SetHidden(playerID, false) end
		local center = only:GetX() .. "," .. only:GetY()
		local kept, improvements = DISO_Tacks.GetKept(playerID, center)
		focus = { center = center, kept = kept, improvements = improvements }
	end

	local started = Automation.GetTime()
	local view = DISO_Map.CreateView(player)
	local cities, skipped = DISO_Cities.Collect(player, view, DISO_Tacks.GetCitySites(playerID))
	if #cities == 0 then
		SetStatus("LOC_DISO_STATUS_NO_CITIES")
		ReportSkipped(skipped)
		return
	end

	local plan, total = DISO_Planner.Plan(player, view, cities, {
		reserved = DISO_Tacks.GetReservedPlots(playerID), weights = DISO_Settings.GetWeights(),
		off = DISO_Settings.GetOff(), focus = focus,
	})
	local planned = Automation.GetTime()
	DISO_Tacks.Replace(playerID, plan, focus and focus.center)
	local finished = Automation.GetTime()
	UI.PlaySound("Map_Pin_Add")
	if only then
		SetStatus("LOC_DISO_STATUS_PLANNED_CITY", Locale.Lookup(only:GetName()), #plan, total)
	else
		SetStatus("LOC_DISO_STATUS_PLANNED", #plan, total)
	end
	DISO_Panel.Refresh()

	print(string.format("PLAN turn %d%s: %d cities, %d skipped sites, %d tacks, total %+d", Game.GetCurrentGameTurn(),
		only and " for " .. Locale.Lookup(only:GetName()) or "", #cities, #skipped, #plan, total))
	ReportSkipped(skipped)
	print(string.format("    planned in %.2fs, tacks placed in %.2fs", planned - started, finished - planned))
	print("    priorities " .. DISO_Settings.Describe())
	for _, entry in ipairs(plan) do
		local plot = Map.GetPlotByIndex(entry.position)
		print(string.format("    %s %s at (%d,%d) %+d, gives %+d", Locale.Lookup(entry.city:GetName()),
			entry.type, plot:GetX(), plot:GetY(), entry.bonus, entry.support))
	end
end

local function Diagnose()
	PlanDistricts()
	local player = Players[Game.GetLocalPlayer()]
	if not player then return end

	DISO_Validator.Run(player, DISO_Map.CreateView(player)) -- Without planned cities, as the engine sees it.
	AddStatus("LOC_DISO_STATUS_DIAGNOSED")
end

local function PlanAll() PlanDistricts() end

local function PlanSelectedCity()
	local city = UI.GetHeadSelectedCity()
	if city and city:GetOwner() == Game.GetLocalPlayer() then
		PlanDistricts(city)
	else
		SetStatus("LOC_DISO_STATUS_SELECT_CITY")
	end
end

-- The types the player could plan, with districts as offered to their first city.
local function ListTypes()
	local player, types = Players[Game.GetLocalPlayer()], {}
	if not player then return types end
	for _, city in player:GetCities():Members() do
		for _, district in ipairs(DISO_Rules.GetDistricts(player, city)) do
			table.insert(types, { type = district.info.DistrictType, name = district.info.Name, instance = "DistrictToggle" })
		end
		break
	end
	for _, improvement in ipairs(DISO_Rules.GetImprovements(player)) do
		table.insert(types, { type = improvement.info.ImprovementType, name = improvement.info.Name, instance = "ImprovementToggle" })
	end
	return types
end

local function ClearTacks()
	local playerID = Game.GetLocalPlayer()
	if not Players[playerID] then return end

	if DISO_Tacks.Clear(playerID) > 0 then UI.PlaySound("Map_Pin_Remove") end
	SetStatus("LOC_DISO_STATUS_CLEARED")
	DISO_Panel.Refresh()
end

local function AreTacksHidden()
	return DISO_Tacks.AreHidden(Game.GetLocalPlayer())
end

local function ToggleTacks()
	local playerID = Game.GetLocalPlayer()
	if not Players[playerID] then return end

	local hide = not DISO_Tacks.AreHidden(playerID)
	if DISO_Tacks.SetHidden(playerID, hide) > 0 then
		UI.PlaySound(hide and "Map_Pin_Remove" or "Map_Pin_Add")
		SetStatus(hide and "LOC_DISO_STATUS_HIDDEN" or "LOC_DISO_STATUS_SHOWN")
	end
	DISO_Panel.Refresh()
end

local function OnInputActionTriggered(actionID)
	if actionID == PLAN_ACTION then
		PlanAll()
	elseif actionID == PLAN_CITY_ACTION then
		PlanSelectedCity()
	elseif actionID == DIAGNOSE_ACTION then
		Diagnose()
	elseif actionID == TOGGLE_ACTION then
		ToggleTacks()
	end
end

-- Moves the button into the minimap toolbar, or back out of it.
local function MoveButton(attach)
	local toolbar = ContextPtr:LookUpControl("/InGame/MinimapPanel/OptionsStack")
	Controls.PlanButton:ChangeParent(attach and toolbar or ContextPtr)
	if toolbar then
		toolbar:CalculateSize()
		toolbar:ReprocessAnchoring()
	end
	return toolbar ~= nil
end

local function AttachButton()
	if not MoveButton(true) then
		print("Minimap toolbar not found; only the hotkey is available")
	end
	Controls.PlanButton:SetHide(false)
end

local function OnLoadGameViewStateDone()
	AttachButton()
	print(string.format("District Optimizer %s loaded (%s, hotkey %s)", VERSION,
		tostring(GameConfiguration.GetRuleSet()), tostring(PLAN_ACTION)))
end

-- The game reloads a mod whose files change while it runs, without loading the game view again.
local function OnInit(isReload)
	if isReload then OnLoadGameViewStateDone() end
end

-- Founding or renaming a city renames its tacks.
local function OnCityChanged(playerID, cityID)
	if playerID ~= Game.GetLocalPlayer() or not Players[playerID] then return end

	local city = Players[playerID]:GetCities():FindID(cityID)
	local changed, centers = DISO_Tacks.Relabel(playerID, city)
	if city then
		print(string.format("RELABEL %s at (%d,%d): %d tacks renamed, tacks serve %s", Locale.Lookup(city:GetName()),
			city:GetX(), city:GetY(), changed, table.concat(centers, " ")))
	end
end

-- Research may unlock a district, or let the player clear its tile.
local function OnResearched(playerID)
	if playerID ~= Game.GetLocalPlayer() or not Players[playerID] then return end

	local changed = DISO_Tacks.Relabel(playerID)
	if changed > 0 then print(string.format("UNLOCK turn %d: %d tacks relabeled", Game.GetCurrentGameTurn(), changed)) end
end

local function OnShutdown()
	Events.LoadGameViewStateDone.Remove(OnLoadGameViewStateDone)
	Events.InputActionTriggered.Remove(OnInputActionTriggered)
	Events.CityAddedToMap.Remove(OnCityChanged)
	Events.CityNameChanged.Remove(OnCityChanged)
	Events.ResearchCompleted.Remove(OnResearched)
	Events.CivicCompleted.Remove(OnResearched)
	MoveButton(false)
end

DISO_Rules.Initialize()
DISO_Placement.Initialize()
DISO_Panel.Initialize(DISO_Rules.GetEarnedYields(),
	{ change = PlanAll, types = ListTypes, planCity = PlanSelectedCity, clear = ClearTacks, toggle = ToggleTacks, hidden = AreTacksHidden })
Controls.PlanButton:RegisterCallback(Mouse.eLClick, PlanAll)
Controls.PlanButton:RegisterCallback(Mouse.eRClick, DISO_Panel.Toggle)
Controls.PlanButton:RegisterCallback(Mouse.eMouseEnter, function() UI.PlaySound("Main_Menu_Mouse_Over") end)
Events.LoadGameViewStateDone.Add(OnLoadGameViewStateDone)
Events.InputActionTriggered.Add(OnInputActionTriggered)
Events.CityAddedToMap.Add(OnCityChanged)
Events.CityNameChanged.Add(OnCityChanged)
Events.ResearchCompleted.Add(OnResearched)
Events.CivicCompleted.Add(OnResearched)
ContextPtr:SetInitHandler(OnInit)
ContextPtr:SetShutdown(OnShutdown)
