--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local STYLE = GameConfig.HUD.LUNAR_STYLE
local CONFIG = GameConfig.HUD.CONTROLS
local ASSETS = CONFIG.ASSETS

local LunarControls = {}

local function node(parent: Instance, className: string, name: string): any
	local existing = parent:FindFirstChild(name)
	if existing and existing.ClassName == className then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local result = Instance.new(className)
	result.Name = name
	result.Parent = parent
	return result
end

local function label(parent: GuiObject, name: string, text: string, size: number): TextLabel
	local result: TextLabel = node(parent, "TextLabel", name)
	result.BackgroundTransparency = 1
	result.BorderSizePixel = 0
	result.FontFace = STYLE.BODY_FONT
	result.Text = text
	result.TextSize = size
	result.TextScaled = false
	result.TextWrapped = false
	result.TextTruncate = Enum.TextTruncate.AtEnd
	result.TextColor3 = STYLE.ICE
	result.TextStrokeTransparency = 1
	result.TextTransparency = 0
	result.ZIndex = parent.ZIndex + 3
	return result
end

local function icon(parent: GuiObject, name: string, asset: string): ImageLabel
	local result: ImageLabel = node(parent, "ImageLabel", name)
	result.BackgroundTransparency = 1
	result.Image = asset
	result.ScaleType = Enum.ScaleType.Fit
	result.ZIndex = parent.ZIndex + 2
	return result
end

local function shell(panel: GuiObject, selected: boolean)
	panel.BackgroundColor3 = STYLE.NAVY
	panel.BackgroundTransparency = if selected then 0.06 else 0.16
	panel.BorderSizePixel = 0
	for _, child in panel:GetChildren() do
		if string.sub(child.Name, 1, 15) == "FoundationPanel" and child:IsA("GuiObject") then
			child.Visible = false
		elseif child:IsA("UIGradient") then
			child.Enabled = false
		elseif child:IsA("UIStroke") and child.Name ~= "LunarBorder" then
			child.Enabled = false
		elseif child:IsA("UICorner") then
			child.CornerRadius = UDim.new(0, 3)
		end
	end
	local stroke: UIStroke = node(panel, "UIStroke", "LunarBorder")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = if selected then STYLE.CYAN else STYLE.TRACK
	stroke.Thickness = if selected then 2 else 1
	stroke.Transparency = 0
end

-- DragControls fills the screen; MobileActionButton places each button around the jump button.
function LunarControls.Layout(gameHUD: ScreenGui)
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

local ACTION_ICONS = {
	["PICK UP"] = ASSETS.HAND,
	INTERACT = ASSETS.HAND,
	GRABBING = ASSETS.HAND,
	EAT = ASSETS.APPLE,
	RECHARGE = ASSETS.BATTERY,
	INSERT = ASSETS.INSERT,
	MINE = ASSETS.PICKAXE,
	SWING = ASSETS.KNIFE,
	STRIKE = ASSETS.PICKAXE,
	FIRE = ASSETS.RIFLE,
	SHOOT = ASSETS.RIFLE,
	STORE = ASSETS.STORE,
	SPRINT = ASSETS.SPRINT,
	DROP = ASSETS.DROP,
	["DROP LAST"] = ASSETS.DROP,
	["DROP ITEM"] = ASSETS.DROP,
}

function LunarControls.Action(button: GuiButton, text: string)
	local secondary = button:GetAttribute("LunarSecondary") == true or button.Name == "SprintButton"
	if button:IsA("TextButton") then
		button.Text = ""
	end
	if button:IsA("ImageButton") then
		button.ImageTransparency = 1
	end
	button:SetAttribute("LunarAction", text)
	local actionName = string.gsub(text, " %d+%%$", "")
	local art = icon(
		button,
		"LunarActionIcon",
		ACTION_ICONS[actionName] or (if text == "NO CHARGE" then ASSETS.RIFLE else ASSETS.HAND)
	)
	local pixels = if secondary then 22 else 32
	art.Size = UDim2.fromOffset(pixels, pixels)
	art.Position = UDim2.new(0.5, -pixels / 2, 0.17, 0)
	local copy = label(button, "LunarActionCopy", string.gsub(text, "DROP ", "DROP\n"), if secondary then 10 else 12)
	copy.Position = UDim2.fromScale(0.04, 0.59)
	copy.Size = UDim2.fromScale(0.92, 0.32)
	copy.TextWrapped = true
	copy.TextTruncate = Enum.TextTruncate.None
	local color = button:GetAttribute("LunarActionColor")
	if typeof(color) == "Color3" then
		art.ImageColor3 = color
		copy.TextColor3 = color
	end
end

function LunarControls.ActionState(button: GuiButton, color: Color3, enabled: boolean)
	button:SetAttribute("LunarActionColor", color)
	for _, name in { "LunarActionIcon", "LunarActionCopy" } do
		local child = button:FindFirstChild(name)
		if child and child:IsA("ImageLabel") then
			child.ImageColor3 = color
		end
		if child and child:IsA("TextLabel") then
			child.TextColor3 = color
		end
	end
	button.BackgroundColor3 = STYLE.NAVY
	button.BackgroundTransparency = if enabled then 0.08 else 0.35
end

return LunarControls
