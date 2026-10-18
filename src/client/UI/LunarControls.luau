--!strict

local LunarControls = {}

-- DragControls fills the screen; MobileActionButton places each button around the jump button.
function LunarControls.Layout(gameHUD: ScreenGui): ()
	local actions = gameHUD:FindFirstChild("DragControls")
	if actions and actions:IsA("Frame") then
		actions:SetAttribute("LunarControls", true)
		actions.AnchorPoint = Vector2.zero
		actions.Position = UDim2.fromScale(0, 0)
		actions.Size = UDim2.fromScale(1, 1)
		actions.BackgroundTransparency = 1
		actions.ClipsDescendants = false
	end
end

return LunarControls
