include("diso_adjacency")
include("diso_rules")
include("diso_map")
include("diso_placement")
include("diso_solver")
include("diso_planner")
include("diso_tacks")
include("diso_validator")

local VERSION = "0.4.0"
local PLAN_ACTION = Input.GetActionId("DISO_PlanDistricts")

local function SetStatus(key, ...)
	Controls.PlanButton:SetToolTipString(
		Locale.Lookup("LOC_DISO_PLAN_TOOLTIP") .. "[NEWLINE][NEWLINE]" .. Locale.Lookup(key, ...))
end

local function PlanDistricts()
	local playerID = Game.GetLocalPlayer()
	local player = Players[playerID]
	if not player then return end

	if player:GetCities():GetCount() == 0 then
		SetStatus("LOC_DISO_STATUS_NO_CITIES")
		return
	end

	local view = DISO_Map.CreateView(player)
	local plan, total = DISO_Planner.Plan(player, view, DISO_Tacks.GetReservedPlots(playerID))
	DISO_Tacks.Replace(playerID, plan)
	UI.PlaySound("Map_Pin_Add")
	SetStatus("LOC_DISO_STATUS_PLANNED", #plan, total)

	print(string.format("PLAN turn %d: %d tacks, total %+d", Game.GetCurrentGameTurn(), #plan, total))
	for _, entry in ipairs(plan) do
		local plot = Map.GetPlotByIndex(entry.position)
		print(string.format("    %s %s at (%d,%d) %+d, gives %+d", Locale.Lookup(entry.city:GetName()),
			entry.info.DistrictType, plot:GetX(), plot:GetY(), entry.bonus, entry.support))
	end
	DISO_Validator.Run(player, view)
end

local function ClearTacks()
	local playerID = Game.GetLocalPlayer()
	if not Players[playerID] then return end

	if DISO_Tacks.Clear(playerID) > 0 then UI.PlaySound("Map_Pin_Remove") end
	SetStatus("LOC_DISO_STATUS_CLEARED")
end

local function OnInputActionTriggered(actionID)
	if actionID == PLAN_ACTION then PlanDistricts() end
end

local function AttachButton()
	local toolbar = ContextPtr:LookUpControl("/InGame/MinimapPanel/OptionsStack")
	if toolbar then
		Controls.PlanButton:ChangeParent(toolbar)
		toolbar:CalculateSize()
		toolbar:ReprocessAnchoring()
	else
		print("Minimap toolbar not found; only the hotkey is available")
	end
	Controls.PlanButton:SetHide(false)
end

local function OnLoadGameViewStateDone()
	AttachButton()
	print(string.format("District Optimizer %s loaded (%s, hotkey %s)", VERSION,
		tostring(GameConfiguration.GetRuleSet()), tostring(PLAN_ACTION)))
end

local function OnShutdown()
	Events.LoadGameViewStateDone.Remove(OnLoadGameViewStateDone)
	Events.InputActionTriggered.Remove(OnInputActionTriggered)
	Controls.PlanButton:ChangeParent(ContextPtr)
end

DISO_Rules.Initialize()
DISO_Placement.Initialize()
Controls.PlanButton:RegisterCallback(Mouse.eLClick, PlanDistricts)
Controls.PlanButton:RegisterCallback(Mouse.eRClick, ClearTacks)
Controls.PlanButton:RegisterCallback(Mouse.eMouseEnter, function() UI.PlaySound("Main_Menu_Mouse_Over") end)
Events.LoadGameViewStateDone.Add(OnLoadGameViewStateDone)
Events.InputActionTriggered.Add(OnInputActionTriggered)
ContextPtr:SetShutdown(OnShutdown)
