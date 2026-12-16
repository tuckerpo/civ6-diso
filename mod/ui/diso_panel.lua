-- The flyout with a priority button per yield.
DISO_Panel = {}

local m_rows, m_onChange = {}, nil

local function Refresh()
	for yieldType, row in pairs(m_rows) do
		row.Level:SetText(Locale.Lookup(DISO_Settings.GetLevelName(yieldType)))
	end
end

local function OnCycle(yieldType, step)
	DISO_Settings.Cycle(yieldType, step)
	Refresh()
	m_onChange()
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
	Refresh()
	Controls.PriorityPanel:SetHide(not Controls.PriorityPanel:IsHidden())
end

-- yields: set of yield indices to offer; onChange runs after every change; onClear removes the tacks.
function DISO_Panel.Initialize(yields, onChange, onClear)
	m_onChange = onChange
	for yield in GameInfo.Yields() do
		if yields[yield.Index] then AddRow(yield) end
	end
	Controls.CloseButton:RegisterCallback(Mouse.eLClick, DISO_Panel.Toggle)
	Controls.ResetButton:RegisterCallback(Mouse.eLClick, function()
		DISO_Settings.Reset()
		Refresh()
		m_onChange()
	end)
	Controls.ClearButton:RegisterCallback(Mouse.eLClick, onClear)
	Controls.PriorityStack:CalculateSize()
end
