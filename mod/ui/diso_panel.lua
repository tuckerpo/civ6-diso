-- The flyout with a priority button per yield, and a switch per type of district, improvement or bonus resource.
DISO_Panel = {}

local m_rows, m_actions = {}, nil

function DISO_Panel.Refresh()
	for yieldType, row in pairs(m_rows) do
		row.Level:SetText(Locale.Lookup(DISO_Settings.GetLevelName(yieldType)))
	end
	Controls.HideButton:SetText(Locale.Lookup(m_actions.hidden() and "LOC_DISO_SHOW_TACKS" or "LOC_DISO_HIDE_TACKS"))
end

local function OnCycle(yieldType, step)
	DISO_Settings.Cycle(yieldType, step)
	DISO_Panel.Refresh()
	m_actions.change()
end

local function AddRow(yield)
	local row = {}
	ContextPtr:BuildInstanceForControl("PriorityRow", row, Controls.PriorityStack)
	row.Yield:SetText(yield.IconString .. " " .. Locale.Lookup(yield.Name))
	row.Button:RegisterCallback(Mouse.eLClick, function() OnCycle(yield.YieldType, 1) end)
	row.Button:RegisterCallback(Mouse.eRClick, function() OnCycle(yield.YieldType, -1) end)
	if yield.ToolTip then row.Button:SetToolTipString(Locale.Lookup(yield.ToolTip)) end
	m_rows[yield.YieldType] = row
end

local OFF_ALPHA = 0.3
local KINDS = {
	district    = { instance = "DistrictToggle",    stack = "DistrictStack", on = "LOC_DISO_DISTRICT_ON", off = "LOC_DISO_DISTRICT_OFF" },
	improvement = { instance = "ImprovementToggle", stack = "DistrictStack", on = "LOC_DISO_DISTRICT_ON", off = "LOC_DISO_DISTRICT_OFF" },
	resource    = { instance = "ImprovementToggle", stack = "ResourceStack", on = "LOC_DISO_RESOURCE_ON", off = "LOC_DISO_RESOURCE_OFF" },
}

local function ShowType(entry)
	local on, kind = DISO_Settings.IsOn(entry.type), KINDS[entry.kind]
	entry.Icon:SetAlpha(on and 1 or OFF_ALPHA)
	entry.Button:SetToolTipString(Locale.Lookup(entry.name) .. "[NEWLINE]"
		.. Locale.Lookup(on and kind.on or kind.off))
end

-- Rebuilt on opening, as new districts become worth planning during the game.
local function BuildTypes()
	Controls.DistrictStack:DestroyAllChildren()
	Controls.ResourceStack:DestroyAllChildren()
	for _, entry in ipairs(m_actions.types()) do
		local kind = KINDS[entry.kind]
		ContextPtr:BuildInstanceForControl(kind.instance, entry, Controls[kind.stack])
		entry.Icon:SetIcon("ICON_" .. entry.type)
		entry.Button:RegisterCallback(Mouse.eLClick, function()
			DISO_Settings.Toggle(entry.type)
			ShowType(entry)
			m_actions.change()
		end)
		ShowType(entry)
	end
	Controls.DistrictStack:CalculateSize()
	Controls.ResourceStack:CalculateSize()
	Controls.PanelStack:CalculateSize()
end

function DISO_Panel.Toggle()
	if Controls.PriorityPanel:IsHidden() then BuildTypes() end
	DISO_Panel.Refresh()
	Controls.PriorityPanel:SetHide(not Controls.PriorityPanel:IsHidden())
end

-- yields: set of yield indices to offer
-- actions: change runs after every change, types lists what to offer as { { type, name, kind }, ... },
-- planCity plans the selected city alone, clear removes the tacks,
-- toggle hides or shows them, and hidden tells whether they are hidden.
function DISO_Panel.Initialize(yields, actions)
	m_actions = actions
	for yield in GameInfo.Yields() do
		if yields[yield.Index] then AddRow(yield) end
	end
	AddRow({ YieldType = DISO_Rules.COMFORT, IconString = "[ICON_Amenities]", Name = "LOC_DISO_COMFORT", ToolTip = "LOC_DISO_COMFORT_TOOLTIP" })
	if DISO_Rules.UsesAppeal() then
		AddRow({ YieldType = DISO_Rules.APPEAL, IconString = "[ICON_Tourism]", Name = "LOC_DISO_APPEAL", ToolTip = "LOC_DISO_APPEAL_TOOLTIP" })
	end
	Controls.CloseButton:RegisterCallback(Mouse.eLClick, DISO_Panel.Toggle)
	Controls.ResetButton:RegisterCallback(Mouse.eLClick, function()
		DISO_Settings.Reset()
		BuildTypes()
		DISO_Panel.Refresh()
		m_actions.change()
	end)
	Controls.PlanCityButton:RegisterCallback(Mouse.eLClick, actions.planCity)
	Controls.HideButton:RegisterCallback(Mouse.eLClick, actions.toggle)
	Controls.ClearButton:RegisterCallback(Mouse.eLClick, actions.clear)
	Controls.PriorityStack:CalculateSize()
end
