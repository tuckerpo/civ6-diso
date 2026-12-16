include("diso_adjacency")
include("diso_rules")
include("diso_map")
include("diso_validator")

local VERSION = "0.2.0"

local function OnLoadGameViewStateDone()
	local config = PlayerConfigurations[Game.GetLocalPlayer()]
	print(string.format("District Optimizer %s loaded (%s, %s)", VERSION,
		tostring(GameConfiguration.GetRuleSet()), config and config:GetLeaderTypeName() or "no local player"))
	DISO_Validator.Run()
end

DISO_Rules.Initialize()
Events.LoadGameViewStateDone.Add(OnLoadGameViewStateDone)
Events.LocalPlayerTurnBegin.Add(DISO_Validator.Run)
