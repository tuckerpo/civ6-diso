-- How much each yield matters to the player, and which districts to plan; stored with the game,
-- so every save has its own.
DISO_Settings = {}

local KEY_PREFIX = "DISO_PRIORITY_"
local OFF_PREFIX = "DISO_DISTRICT_OFF_"
local DEFAULT_LEVEL = 3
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

function DISO_Settings.IsDistrictOn(districtType)
	local off = m_off[districtType]
	if off == nil then
		local stored = GameConfiguration.GetValue(OFF_PREFIX .. districtType)
		off = tonumber(stored) == 1
	end
	return not off
end

local function SetDistrictOn(districtType, on)
	m_off[districtType] = not on
	GameConfiguration.SetValue(OFF_PREFIX .. districtType, on and 0 or 1)
end

function DISO_Settings.ToggleDistrict(districtType)
	SetDistrictOn(districtType, not DISO_Settings.IsDistrictOn(districtType))
end

-- District indices not to plan.
function DISO_Settings.GetDistrictsOff()
	local off = {}
	for row in GameInfo.Districts() do
		if not DISO_Settings.IsDistrictOn(row.DistrictType) then off[row.Index] = true end
	end
	return off
end

function DISO_Settings.Reset()
	for row in GameInfo.Yields() do SetLevel(row.YieldType, DEFAULT_LEVEL) end
	for row in GameInfo.Districts() do
		if not DISO_Settings.IsDistrictOn(row.DistrictType) then SetDistrictOn(row.DistrictType, true) end
	end
end

function DISO_Settings.GetWeights()
	local weights = {}
	for row in GameInfo.Yields() do weights[row.Index] = LEVELS[GetLevel(row.YieldType)].weight end
	return weights
end

function DISO_Settings.Describe()
	local parts, off = {}, {}
	for row in GameInfo.Yields() do
		table.insert(parts, row.YieldType .. "=" .. LEVELS[GetLevel(row.YieldType)].weight)
	end
	for row in GameInfo.Districts() do
		if not DISO_Settings.IsDistrictOn(row.DistrictType) then table.insert(off, row.DistrictType) end
	end
	if #off > 0 then table.insert(parts, "off: " .. table.concat(off, " ")) end
	return table.concat(parts, " ")
end
