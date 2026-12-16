local VERSION = "0.1.0"

local function OnLoadGameViewStateDone()
	local player = Players[Game.GetLocalPlayer()]
	local cityCount = player and player:GetCities():GetCount() or 0
	local summary = string.format("District Optimizer %s loaded (%s, %d cities)",
		VERSION, tostring(GameConfiguration.GetRuleSet()), cityCount)

	print(summary)
	Events.StatusMessage(summary, 10, ReportingStatusTypes.DEFAULT)
end

Events.LoadGameViewStateDone.Add(OnLoadGameViewStateDone)
print("District Optimizer " .. VERSION .. " context initialized")
