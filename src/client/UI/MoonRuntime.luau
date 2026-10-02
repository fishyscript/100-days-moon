--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local C = require(ReplicatedStorage.Shared.Config.MoonUIConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ResponsiveUIRules = require(ReplicatedStorage.Shared.Modules.ResponsiveUIRules)
local Moon = require(ReplicatedStorage.Shared.UI.MoonPresentation)
local Runtime = {}

local function text(parent: GuiObject, name: string, size: number, heading: boolean?): TextLabel
	local label: TextLabel = Moon.Node(parent, "TextLabel", name)
	label.BackgroundTransparency = 1
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.ZIndex = parent.ZIndex + 2
	Moon.Text(label, size, heading)
	return label
end

function Runtime.Warning(warning: TextLabel, visible: boolean, critical: boolean, oxygen: boolean)
	local initialized = warning:GetAttribute("MoonWarningVisible") ~= nil
	local previousVisible = warning:GetAttribute("MoonWarningVisible") == true
	local previousCritical = warning:GetAttribute("MoonWarningCritical") == true
	if
		initialized
		and previousVisible == visible
		and previousCritical == critical
		and warning:FindFirstChild("MoonWarning")
	then
		return
	end
	warning:SetAttribute("MoonWarningVisible", visible)
	warning:SetAttribute("MoonWarningCritical", critical)
	warning.Text = ""
	warning.BackgroundTransparency = 1
	warning.BorderSizePixel = 0
	for _, child in warning:GetChildren() do
		if child:IsA("UIStroke") then
			child.Enabled = false
		end
	end
	local group: CanvasGroup = Moon.Node(warning, "CanvasGroup", "MoonWarning")
	group.BackgroundTransparency = 1
	group.BorderSizePixel = 0
	group.Size = UDim2.fromScale(1, 1)
	group.ZIndex = warning.ZIndex
	Moon.Shell(group, if critical then "critical" else "warning")
	Moon.Icon(
		group,
		"WarningIcon",
		if oxygen then C.ASSETS.Oxygen else C.ASSETS.Warning,
		UDim2.fromOffset(16, 20),
		UDim2.fromOffset(32, 32)
	)
	local title = text(group, "Title", 22, true)
	title.Position = UDim2.fromOffset(60, 10)
	title.Size = UDim2.new(1, -76, 0, 27)
	title.TextColor3 = if critical then C.WARNING else C.AMBER
	title.Text = if oxygen
		then (if critical then "OXYGEN DEPLETED" else "OXYGEN LOW")
		else (if critical then "STARVING" else "HUNGER LOW")
	local detail = text(group, "Detail", 12)
	detail.Position = UDim2.fromOffset(60, 37)
	detail.Size = UDim2.new(1, -76, 0, 25)
	detail.TextColor3 = C.MUTED
	detail.TextWrapped = true
	detail.Text = if oxygen
		then "RETURN TO A POWERED SHIELD"
		else (if critical then "EAT FOOD TO RESTORE HEALTH" else "FIND SOMETHING TO EAT")
	if not initialized then
		warning.Visible = visible
		group.GroupTransparency = if visible then 0 else 1
		return
	end
	if previousVisible == visible and previousCritical == critical then
		return
	end
	local previousRevision = warning:GetAttribute("MoonWarningRevision")
	local revision = (if type(previousRevision) == "number" then previousRevision else 0) + 1
	warning:SetAttribute("MoonWarningRevision", revision)
	local reduced = Players.LocalPlayer:GetAttribute("ReducedHudMotion") == true
	if visible then
		warning.Visible = true
		if not previousVisible then
			group.GroupTransparency = 1
		end
	end
	if reduced then
		group.GroupTransparency = if visible then 0 else 1
		warning.Visible = visible
	else
		TweenService
			:Create(group, TweenInfo.new(C.ACTION_TWEEN_SECONDS), { GroupTransparency = if visible then 0 else 1 })
			:Play()
		if not visible then
			task.delay(C.ACTION_TWEEN_SECONDS, function()
				if warning.Parent and warning:GetAttribute("MoonWarningRevision") == revision then
					warning.Visible = false
				end
			end)
		end
	end
end

function Runtime.WarningLayout(warning: TextLabel, viewport: Vector2, oxygen: boolean)
	for _, child in warning:GetChildren() do
		if child:IsA("UISizeConstraint") or child:IsA("UITextSizeConstraint") then
			child:Destroy()
		end
	end
	warning.AnchorPoint = Vector2.new(0.5, 0)
	local scale = if UserInputService.TouchEnabled or ResponsiveUIRules.IsCompactViewport(viewport)
		then ResponsiveUIRules.GetNotificationScale(viewport, UserInputService.TouchEnabled)
		else 1
	local uiScale: UIScale = Moon.Node(warning, "UIScale", "ResponsiveNoticeScale")
	uiScale.Scale = scale
	warning.Size =
		UDim2.fromOffset(math.min(C.NOTICE_WIDTH, (viewport.X - C.VIEWPORT_MARGIN * 2) / scale), C.NOTICE_HEIGHT)
	local oxygenWarning = if warning.Parent
		then warning.Parent:FindFirstChild(GameConfig.HUD.OXYGEN_WARNING.NAME)
		else nil
	local stacked = not oxygen and oxygenWarning ~= nil and oxygenWarning:IsA("GuiObject") and oxygenWarning.Visible
	local top = math.max(C.NOTICE_MIN_TOP, viewport.Y * C.NOTICE_TOP_SCALE)
	warning.Position =
		UDim2.fromOffset(viewport.X / 2, top + (if stacked then C.NOTICE_HEIGHT * scale + C.NOTICE_GAP else 0))
end

function Runtime.Spectate(panel: Frame)
	Moon.Shell(panel)
	panel.Size = UDim2.fromOffset(C.SPECTATE_SIZE.X, C.SPECTATE_SIZE.Y)
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -20)
	local kicker = text(panel, "MoonKicker", 11)
	kicker.Text = "SPECTATING // CREW LINK"
	kicker.TextColor3 = C.CYAN
	kicker.Position = UDim2.fromOffset(64, 12)
	kicker.Size = UDim2.new(1, -128, 0, 20)
	kicker.TextXAlignment = Enum.TextXAlignment.Center
	local name = panel:FindFirstChild("TargetLabel")
	if name and name:IsA("TextLabel") then
		Moon.Text(name, 18, true)
		name.ZIndex = panel.ZIndex + 2
		name.TextTruncate = Enum.TextTruncate.AtEnd
		name.Position = UDim2.fromOffset(62, 34)
		name.Size = UDim2.new(1, -124, 0, 30)
	end
	for index, buttonName in { "PrevButton", "NextButton" } do
		local button = panel:FindFirstChild(buttonName)
		if button and button:IsA("TextButton") then
			button.ZIndex = panel.ZIndex + 2
			Moon.Button(button, if index == 1 then C.ASSETS.Left else C.ASSETS.Right)
			button.Position = if index == 1 then UDim2.fromOffset(10, 22) else UDim2.new(1, -54, 0, 22)
			button.Size = UDim2.fromOffset(44, 44)
		end
	end
end

function Runtime.Result(overlay: Frame, label: TextLabel)
	overlay.BackgroundColor3 = C.NAVY
	Moon.Text(label, 36, true)
	label.TextColor3 = C.ICE
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.new(0.9, 0, 0, 50)
	local kicker = text(overlay, "MoonResultKicker", 12)
	kicker.Text = "LUNAR OPERATIONS // EXPEDITION LOG"
	kicker.TextColor3 = C.CYAN
	kicker.AnchorPoint = Vector2.new(0.5, 1)
	kicker.Position = UDim2.new(0.5, 0, 0.5, -34)
	kicker.Size = UDim2.new(0.9, 0, 0, 24)
	kicker.TextXAlignment = Enum.TextXAlignment.Center
	local detail = text(overlay, "MoonResultDetail", 12)
	detail.Text = "SEALING CREW TELEMETRY"
	detail.TextColor3 = C.MUTED
	detail.AnchorPoint = Vector2.new(0.5, 0)
	detail.Position = UDim2.new(0.5, 0, 0.5, 38)
	detail.Size = UDim2.new(0.9, 0, 0, 24)
	detail.TextXAlignment = Enum.TextXAlignment.Center
end

return Runtime
