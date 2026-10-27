--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local WorldFeedbackConfig = require(ReplicatedStorage.Shared.Config.WorldFeedbackConfig)
local EffectPool = require(ReplicatedStorage.Shared.Modules.EffectPool)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local CONFIG = GameConfig.CACHES
local FEEDBACK = WorldFeedbackConfig.CACHE_OPEN
local localPlayer = Players.LocalPlayer

type Lid = { part: BasePart, closed: CFrame, pivot: CFrame, inversePivot: CFrame }
type Presentation = {
	root: BasePart,
	model: Model,
	opened: boolean,
	lids: { [BasePart]: Lid },
	angle: NumberValue,
	lidTween: Tween?,
	pulseTween: Tween?,
	light: PointLight?,
	lightBrightness: number,
	lightEnabled: boolean,
	strip: BasePart?,
	stripColor: Color3?,
	sound: Sound?,
	connections: { RBXScriptConnection },
}

local records: { [Instance]: Presentation } = {}
local started = false
local Controller = {}

local function pose(lid: Lid, angle: number): ()
	lid.part:PivotTo(lid.pivot * CFrame.Angles(angle, 0, 0) * lid.inversePivot * lid.closed)
end

local function refreshStatus(record: Presentation): ()
	local strip = record.strip
	if strip then
		strip.Color = if record.opened then CONFIG.STATUS.OPEN_COLOR else CONFIG.STATUS.SEALED_COLOR
	end
	if record.pulseTween then
		record.pulseTween:Cancel()
		record.pulseTween = nil
	end
	local light = record.light
	if light == nil then
		return
	end
	light.Enabled = not record.opened
	light.Brightness = CONFIG.STATUS.PULSE_MIN
	if not record.opened and localPlayer:GetAttribute("ReducedHudMotion") ~= true then
		local tween = TweenService:Create(
			light,
			TweenInfo.new(CONFIG.STATUS.PULSE_SECONDS, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Brightness = CONFIG.STATUS.PULSE_MAX }
		)
		record.pulseTween = tween
		tween:Play()
	end
end

local function trackLid(record: Presentation, part: BasePart): ()
	if record.lids[part] or part:GetAttribute(CONFIG.LID.GROUP_ATTRIBUTE) ~= CONFIG.LID.GROUP_NAME then
		return
	end
	local pivot = part:FindFirstChild(CONFIG.LID.PIVOT_ATTACHMENT_NAME, true)
	if pivot == nil or not pivot:IsA("Attachment") then
		return
	end
	local pivotWorld = pivot.WorldCFrame
	local lid: Lid = { part = part, closed = part:GetPivot(), pivot = pivotWorld, inversePivot = pivotWorld:Inverse() }
	record.lids[part] = lid
	if record.opened then
		pose(lid, record.angle.Value)
	end
end

local function track(record: Presentation, instance: Instance): ()
	if instance:IsA("BasePart") then
		trackLid(record, instance)
		if instance.Name == CONFIG.STATUS.STRIP_NAME and record.strip == nil then
			record.strip = instance
			record.stripColor = instance.Color
			instance.Color = if record.opened then CONFIG.STATUS.OPEN_COLOR else CONFIG.STATUS.SEALED_COLOR
		end
	elseif instance:IsA("Attachment") and instance.Name == CONFIG.LID.PIVOT_ATTACHMENT_NAME then
		local part = instance:FindFirstAncestorWhichIsA("BasePart")
		if part then
			trackLid(record, part)
		end
	elseif instance:IsA("PointLight") and instance.Name == CONFIG.STATUS.LIGHT_NAME and record.light == nil then
		record.light = instance
		record.lightBrightness = instance.Brightness
		record.lightEnabled = instance.Enabled
		refreshStatus(record)
	end
end

-- The bottom of the widest lid part at its closed pose, upright with the cache root.
local function seamCFrame(record: Presentation): CFrame
	local rotation = record.root.CFrame.Rotation
	local widest: Lid? = nil
	local widestArea = -1
	for _, lid in record.lids do
		local area = lid.part.Size.X * lid.part.Size.Z
		if area > widestArea then
			widest, widestArea = lid, area
		end
	end
	if widest == nil then
		return record.root.CFrame * CFrame.new(0, record.root.Size.Y / 2, 0)
	end
	local closedPart = widest.closed * widest.part.PivotOffset:Inverse()
	return CFrame.new((closedPart * CFrame.new(0, -widest.part.Size.Y / 2, 0)).Position) * rotation
end

local function playOpenFeedback(record: Presentation): ()
	-- Late attribute replays (stream-in races) open silently.
	local openedAt = record.root:GetAttribute(CONFIG.ATTRIBUTES.OPENED_AT)
	if type(openedAt) == "number" and Workspace:GetServerTimeNow() - openedAt > FEEDBACK.MAX_LATE_SECONDS then
		return
	end
	local seam = seamCFrame(record)
	if SoundCues.has(FEEDBACK.CUE) then
		SoundCues.playAt(FEEDBACK.CUE, seam.Position)
	else
		local sound = record.root:FindFirstChild(CONFIG.STATUS.OPEN_SOUND_NAME)
		if sound and sound:IsA("Sound") then
			record.sound = sound
			sound:Play()
		end
	end
	EffectPool.play(FEEDBACK.EFFECT, seam)
	if localPlayer:GetAttribute(WorldFeedbackConfig.REDUCED_MOTION_ATTRIBUTE) ~= true then
		EffectPool.play(FEEDBACK.FLASH_EFFECT, seam)
	end
end

local function open(record: Presentation, instant: boolean): ()
	if record.opened then
		return
	end
	record.opened = true
	refreshStatus(record)
	if instant then
		record.angle.Value = math.rad(CONFIG.LID.OPEN_DEGREES)
		-- Apply synchronously too: late replicas must not wait for a Changed signal.
		for _, lid in record.lids do
			pose(lid, record.angle.Value)
		end
		return
	end
	local tween = TweenService:Create(
		record.angle,
		TweenInfo.new(CONFIG.LID.OPEN_SECONDS, CONFIG.LID.EASING, CONFIG.LID.DIRECTION),
		{ Value = math.rad(CONFIG.LID.OPEN_DEGREES) }
	)
	record.lidTween = tween
	tween:Play()
	playOpenFeedback(record)
end

local function remove(instance: Instance): ()
	local record = records[instance]
	if record == nil then
		return
	end
	records[instance] = nil
	for _, connection in record.connections do
		connection:Disconnect()
	end
	if record.pulseTween then
		record.pulseTween:Cancel()
	end
	if record.lidTween then
		record.lidTween:Cancel()
	end
	record.angle:Destroy()
	if record.sound then
		record.sound:Stop()
	end
	for _, lid in record.lids do
		if lid.part.Parent then
			lid.part:PivotTo(lid.closed)
		end
	end
	if record.strip and record.stripColor then
		record.strip.Color = record.stripColor
	end
	if record.light then
		record.light.Brightness = record.lightBrightness
		record.light.Enabled = record.lightEnabled
	end
end

local function add(instance: Instance): ()
	if records[instance] or not instance:IsA("BasePart") or not instance:IsDescendantOf(Workspace) then
		return
	end
	local model = instance:FindFirstAncestorOfClass("Model")
	if model == nil then
		return
	end
	-- TweenService only animates instances inside the DataModel, so the angle value lives
	-- under the cache root (client side only; it never replicates).
	local angle = Instance.new("NumberValue")
	angle.Name = "LidAngle"
	angle.Parent = instance
	local record: Presentation = {
		root = instance,
		model = model,
		opened = false,
		lids = {},
		angle = angle,
		lidTween = nil,
		pulseTween = nil,
		light = nil,
		lightBrightness = 0,
		lightEnabled = false,
		strip = nil,
		stripColor = nil,
		sound = nil,
		connections = {},
	}
	records[instance] = record
	table.insert(
		record.connections,
		record.angle.Changed:Connect(function(angle: number): ()
			for _, lid in record.lids do
				pose(lid, angle)
			end
		end)
	)
	-- Open replicas are marked before discovery so their lights never start pulsing.
	if instance:GetAttribute(CONFIG.ATTRIBUTES.STATE) == "Open" then
		open(record, true)
	end
	for _, descendant in model:GetDescendants() do
		track(record, descendant)
	end
	table.insert(
		record.connections,
		model.DescendantAdded:Connect(function(descendant: Instance): ()
			track(record, descendant)
		end)
	)
	table.insert(
		record.connections,
		instance:GetAttributeChangedSignal(CONFIG.ATTRIBUTES.STATE):Connect(function(): ()
			if instance:GetAttribute(CONFIG.ATTRIBUTES.STATE) == "Open" then
				open(record, false)
			end
		end)
	)
	table.insert(
		record.connections,
		model.Destroying:Connect(function(): ()
			remove(instance)
		end)
	)
	table.insert(
		record.connections,
		instance.AncestryChanged:Connect(function(): ()
			if not instance:IsDescendantOf(Workspace) then
				remove(instance)
			end
		end)
	)
end

function Controller.Start(): ()
	if started then
		return
	end
	started = true
	CollectionService:GetInstanceAddedSignal(CONFIG.TAG_NAME):Connect(add)
	CollectionService:GetInstanceRemovedSignal(CONFIG.TAG_NAME):Connect(remove)
	localPlayer:GetAttributeChangedSignal("ReducedHudMotion"):Connect(function(): ()
		for _, record in records do
			refreshStatus(record)
		end
	end)
	for _, instance in CollectionService:GetTagged(CONFIG.TAG_NAME) do
		add(instance)
	end
end

return Controller
