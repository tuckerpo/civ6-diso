-- How much each yield matters to the player, which districts and improvements to plan, and which resources
-- to build over; stored with the game, so every save has its own.
DISO_Settings = {}

local KEY_PREFIX = "DISO_PRIORITY_"
local OFF_PREFIX = "DISO_DISTRICT_OFF_"
local DEFAULT_LEVEL = 3
local COMFORT_VALUE = 0.5 -- Of a yield, for each point of housing or amenities.
local APPEAL_VALUE = 10 -- Those who plan Preserves want appeal first: adjacency only settles what is left.
local LEVELS = {
	{ weight = 0,   name = "LOC_DISO_PRIORITY_IGNORE" },
	{ weight = 0.5, name = "LOC_DISO_PRIORITY_LOW" },
	{ weight = 1,   name = "LOC_DISO_PRIORITY_NORMAL" },
	{ weight = 2,   name = "LOC_DISO_PRIORITY_HIGH" },
}

local m_levels, m_off = {}, {} -- Also keep the choices for this session should the game refuse to store them.

local function GetLevel(yieldType)
	local stored = GameConfiguration.GetValue(KEY_PREFIX .. yieldType) -- Returns no value at all when unset.
	local level = m_levels[yieldType] or tonumber(stored)
	return LEVELS[level] and level or DEFAULT_LEVEL
end

local function SetLevel(yieldType, level)
	m_levels[yieldType] = level
	GameConfiguration.SetValue(KEY_PREFIX .. yieldType, level)
end

function DISO_Settings.GetLevelName(yieldType)
	return LEVELS[GetLevel(yieldType)].name
end

-- Moves to the next (step 1) or previous (step -1) level, wrapping around.
function DISO_Settings.Cycle(yieldType, step)
	SetLevel(yieldType, (GetLevel(yieldType) - 1 + step) % #LEVELS + 1)
end

-- Preserves change how everything else is planned, so the player has to ask for them.
local function IsOnByDefault(typeName) return not DISO_Rules.SeeksAppeal(typeName) end

function DISO_Settings.IsOn(typeName)
	local off = m_off[typeName]
	if off == nil then
		local stored = GameConfiguration.GetValue(OFF_PREFIX .. typeName)
		if stored == nil then return IsOnByDefault(typeName) end
		off = tonumber(stored) == 1
	end
	return not off
end

local function SetOn(typeName, on)
	m_off[typeName] = not on
	GameConfiguration.SetValue(OFF_PREFIX .. typeName, on and 0 or 1)
end

function DISO_Settings.Toggle(typeName)
	SetOn(typeName, not DISO_Settings.IsOn(typeName))
end

-- The bonus resources, which are the only ones a district may replace.
function DISO_Settings.GetReplaceable()
	local resources = {}
	for row in GameInfo.Resources() do
		if row.ResourceClassType == "RESOURCECLASS_BONUS" then table.insert(resources, row) end
	end
	return resources
end

local function ListSwitches()
	local names = {}
	for row in GameInfo.Districts() do table.insert(names, row.DistrictType) end
	for row in GameInfo.Improvements() do table.insert(names, row.ImprovementType) end
	for _, row in ipairs(DISO_Settings.GetReplaceable()) do table.insert(names, row.ResourceType) end
	return names
end

-- The types not to plan and the resources to keep, as a set and in order.
function DISO_Settings.GetOff()
	local off, names = {}, {}
	for _, typeName in ipairs(ListSwitches()) do
		if not DISO_Settings.IsOn(typeName) then
			off[typeName] = true
			table.insert(names, typeName)
		end
	end
	return off, names
end

function DISO_Settings.Reset()
	for row in GameInfo.Yields() do SetLevel(row.YieldType, DEFAULT_LEVEL) end
	SetLevel(DISO_Rules.COMFORT, DEFAULT_LEVEL)
	for _, typeName in ipairs(ListSwitches()) do
		local on = IsOnByDefault(typeName)
		if DISO_Settings.IsOn(typeName) ~= on then SetOn(typeName, on) end
	end
end

function DISO_Settings.GetWeights()
	local weights = { [DISO_Rules.COMFORT] = LEVELS[GetLevel(DISO_Rules.COMFORT)].weight * COMFORT_VALUE, [DISO_Rules.APPEAL] = APPEAL_VALUE }
	for row in GameInfo.Yields() do weights[row.Index] = LEVELS[GetLevel(row.YieldType)].weight end
	return weights
end

function DISO_Settings.Describe()
	local parts, _, off = {}, DISO_Settings.GetOff()
	for row in GameInfo.Yields() do
		table.insert(parts, row.YieldType .. "=" .. LEVELS[GetLevel(row.YieldType)].weight)
	end
	table.insert(parts, DISO_Rules.COMFORT .. "=" .. LEVELS[GetLevel(DISO_Rules.COMFORT)].weight * COMFORT_VALUE)
	if #off > 0 then table.insert(parts, "off: " .. table.concat(off, " ")) end
	return table.concat(parts, " ")
end
