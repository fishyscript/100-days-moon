--!strict

-- The way back to base (QA hotfix 5): while the player is outside the shield, one small chevron
-- points at the generator with its distance in studs. It sits over the base when that's on
-- screen (hidden near the centre) and on the screen edge otherwise. Client only; reads the
-- generator marker and replicated attributes. Rules: ReturnWaypointRules.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CONFIG = require(ReplicatedStorage.Shared.Config.ReturnWaypointConfig)
local ReturnWaypointRules = require(ReplicatedStorage.Shared.Modules.ReturnWaypointRules)

local STYLE = CONFIG.STYLE
local localPlayer = Players.LocalPlayer

local Controller = {}

local gui: ScreenGui? = nil
local root: Frame? = nil
local chevron: Frame? = nil
local label: TextLabel? = nil
local renderConnection: RBXScriptConnection? = nil
local shownDistance = -1

local function getMarker(): BasePart?
	local gameMap = Workspace:FindFirstChild(CONFIG.GAME_MAP_NAME)
	local marker = if gameMap ~= nil then gameMap:FindFirstChild(CONFIG.GENERATOR_MARKER_NAME) else nil
	return if marker ~= nil and marker:IsA("BasePart") then marker else nil
end

local function getRootPart(): BasePart?
	local character = localPlayer.Character
	local part = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	return if part ~= nil and part:IsA("BasePart") then part else nil
end

-- One arm of a ">" pointing right. A GuiObject rotates about its own centre, so each arm sits at
-- its midpoint: both meet at the tip, and the pair is centred in the frame.
local function arm(parent: Frame, side: number): ()
	local angle = math.rad(STYLE.ARM_ANGLE_DEGREES)
	local half = STYLE.ARM_LENGTH_PIXELS / 2
	local piece = Instance.new("Frame")
	piece.AnchorPoint = Vector2.new(0.5, 0.5)
	piece.Position = UDim2.new(0.5, 0, 0.5, side * math.sin(angle) * half)
	piece.Size = UDim2.fromOffset(STYLE.ARM_LENGTH_PIXELS, STYLE.ARM_THICKNESS_PIXELS)
	piece.BackgroundColor3 = STYLE.COLOR
	piece.BackgroundTransparency = STYLE.TRANSPARENCY
	piece.BorderSizePixel = 0
	piece.Rotation = -side * STYLE.ARM_ANGLE_DEGREES
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = piece
	local stroke = Instance.new("UIStroke")
	stroke.Transparency = STYLE.STROKE_TRANSPARENCY
	stroke.Parent = piece
	piece.Parent = parent
end

local function build(): ()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild(CONFIG.SCREEN_GUI_NAME)
	if existing ~= nil then
		existing:Destroy()
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = CONFIG.SCREEN_GUI_NAME
	screen.DisplayOrder = CONFIG.DISPLAY_ORDER
	screen.IgnoreGuiInset = true
	screen.ResetOnSpawn = false
	screen.Enabled = false

	local frame = Instance.new("Frame")
	frame.Name = "Marker"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = UDim2.fromOffset(STYLE.SIZE_PIXELS, STYLE.SIZE_PIXELS)
	frame.BackgroundTransparency = 1
	frame.Parent = screen

	-- A ">" made of two arms meeting at the frame's centre; rotating the frame aims it.
	local arrow = Instance.new("Frame")
	arrow.Name = "Chevron"
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.Position = UDim2.fromScale(0.5, 0.5)
	arrow.Size = UDim2.fromScale(1, 1)
	arrow.BackgroundTransparency = 1
	arrow.Parent = frame
	arm(arrow, -1)
	arm(arrow, 1)

	local text = Instance.new("TextLabel")
	text.Name = "Distance"
	text.AnchorPoint = Vector2.new(0.5, 0)
	text.Position = UDim2.new(0.5, 0, 1, 2)
	text.Size = UDim2.fromOffset(STYLE.LABEL_WIDTH_PIXELS, STYLE.LABEL_HEIGHT_PIXELS)
	text.BackgroundTransparency = 1
	text.Font = STYLE.FONT
	text.TextSize = STYLE.TEXT_SIZE
	text.TextColor3 = STYLE.TEXT_COLOR
	text.TextStrokeTransparency = STYLE.STROKE_TRANSPARENCY
	text.Text = ""
	text.Parent = frame

	screen.Parent = playerGui
	gui, root, chevron, label = screen, frame, arrow, text
end

local function render(): ()
	local frame, arrow, text, screen = root, chevron, label, gui
	local camera = Workspace.CurrentCamera
	local marker = getMarker()
	local part = getRootPart()
	if
		frame == nil
		or arrow == nil
		or text == nil
		or screen == nil
		or camera == nil
		or marker == nil
		or part == nil
	then
		return
	end
	local target = marker.Position + Vector3.yAxis * CONFIG.TARGET_LIFT_STUDS
	local viewport = camera.ViewportSize
	local margin = Vector2.new(
		math.max(CONFIG.EDGE_MARGIN_MIN_PIXELS, viewport.X * CONFIG.EDGE_MARGIN_FRACTION.X),
		math.max(CONFIG.EDGE_MARGIN_MIN_PIXELS, viewport.Y * CONFIG.EDGE_MARGIN_FRACTION.Y)
	)
	local placement =
		ReturnWaypointRules.Place(camera:WorldToViewportPoint(target), viewport, margin, CONFIG.CENTER_HIDE_FRACTION)
	frame.Visible = placement.visible
	if not placement.visible then
		return
	end
	frame.Position = UDim2.fromOffset(placement.position.X, placement.position.Y)
	arrow.Rotation = placement.rotation
	-- Measured to the marker itself, the same distance the 30-stud hide check uses.
	local distance = math.floor((marker.Position - part.Position).Magnitude + 0.5)
	if distance ~= shownDistance then
		shownDistance = distance
		text.Text = string.format(STYLE.LABEL_FORMAT, distance)
	end
end

local function setShown(shown: boolean): ()
	local screen = gui
	if screen == nil or screen.Enabled == shown then
		return
	end
	screen.Enabled = shown
	if shown then
		-- Per frame only while shown: one projection and a few property writes, no new
		-- instances, so the marker tracks the camera without lag.
		renderConnection = RunService.RenderStepped:Connect(render)
		render()
	elseif renderConnection ~= nil then
		renderConnection:Disconnect()
		renderConnection = nil
	end
end

local function check(): ()
	local marker = getMarker()
	local part = getRootPart()
	local distance = if marker ~= nil and part ~= nil then (marker.Position - part.Position).Magnitude else 0
	setShown(ReturnWaypointRules.ShouldShow({
		enabled = CONFIG.ENABLED,
		settingOn = localPlayer:GetAttribute(CONFIG.ENABLED_ATTRIBUTE_NAME) ~= false,
		runActive = Workspace:GetAttribute(CONFIG.RUN_STATE_ATTRIBUTE_NAME) == CONFIG.RUN_ACTIVE_STATE,
		normalRun = Workspace:GetAttribute(CONFIG.OPENING_PHASE_ATTRIBUTE_NAME) == CONFIG.NORMAL_RUN_PHASE,
		alive = localPlayer:GetAttribute(CONFIG.ALIVE_ATTRIBUTE_NAME) == true,
		insideShield = localPlayer:GetAttribute(CONFIG.INSIDE_SHIELD_ATTRIBUTE_NAME) == true,
		distance = distance,
	}, CONFIG.HIDE_WITHIN_STUDS))
end

function Controller.Start(): ()
	if not CONFIG.ENABLED then
		return
	end
	build()
	task.spawn(function(): ()
		while true do
			check()
			task.wait(CONFIG.CHECK_SECONDS)
		end
	end)
end

return Controller
