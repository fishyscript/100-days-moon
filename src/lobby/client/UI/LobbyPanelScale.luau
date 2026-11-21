--!strict

-- Grows an artist's lobby panel by a factor (human, 2026-11-21: "scale up the quest and settings
-- UI for the lobby"). It multiplies the panel's Size, since the views already animate the panel
-- with a UIScale and a node keeps one UIScale. Once per panel copy, so a rebind doesn't compound.

local LobbyPanelScale = {}

local SCALED_ATTRIBUTE = "LobbyPanelSizeScale"

function LobbyPanelScale.Apply(panel: GuiObject, factor: number)
	if factor ~= factor or factor <= 0 or factor == 1 or panel:GetAttribute(SCALED_ATTRIBUTE) ~= nil then
		return
	end
	panel:SetAttribute(SCALED_ATTRIBUTE, factor)
	local size = panel.Size
	panel.Size = UDim2.new(size.X.Scale * factor, size.X.Offset * factor, size.Y.Scale * factor, size.Y.Offset * factor)
end

return table.freeze(LobbyPanelScale)
