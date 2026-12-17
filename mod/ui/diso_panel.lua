-- The flyout with a priority button per yield.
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
	m_rows[yield.YieldType] = row
end

function DISO_Panel.Toggle()
	DISO_Panel.Refresh()
	Controls.PriorityPanel:SetHide(not Controls.PriorityPanel:IsHidden())
end

-- yields: set of yield indices to offer
-- actions: change runs after every change, planCity plans the selected city alone, clear removes the tacks,
-- toggle hides or shows them, and hidden tells whether they are hidden.
function DISO_Panel.Initialize(yields, actions)
	m_actions = actions
	for yield in GameInfo.Yields() do
		if yields[yield.Index] then AddRow(yield) end
	end
	Controls.CloseButton:RegisterCallback(Mouse.eLClick, DISO_Panel.Toggle)
	Controls.ResetButton:RegisterCallback(Mouse.eLClick, function()
		DISO_Settings.Reset()
		DISO_Panel.Refresh()
		m_actions.change()
	end)
	Controls.PlanCityButton:RegisterCallback(Mouse.eLClick, actions.planCity)
	Controls.HideButton:RegisterCallback(Mouse.eLClick, actions.toggle)
	Controls.ClearButton:RegisterCallback(Mouse.eLClick, actions.clear)
	Controls.PriorityStack:CalculateSize()
end
