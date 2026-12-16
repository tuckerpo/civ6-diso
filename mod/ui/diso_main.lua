local VERSION = "0.1.1"

local function OnLoadGameViewStateDone()
	local player = Players[Game.GetLocalPlayer()]
	local cityCount = player and player:GetCities():GetCount() or 0

	print(string.format("District Optimizer %s loaded (%s, %d cities)",
		VERSION, tostring(GameConfiguration.GetRuleSet()), cityCount))
end

Events.LoadGameViewStateDone.Add(OnLoadGameViewStateDone)
print("District Optimizer " .. VERSION .. " context initialized")
