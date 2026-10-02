--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local ClassMenuConfigModule = require(ReplicatedStorage.Shared.Config.ClassMenuConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

type ClassMenuConfig = typeof(ClassMenuConfigModule)
type FabricatorUIConfig = typeof(GameConfig.CRAFTING.UI)

type PanelState = {
	gui: GuiObject,
	position: UDim2,
	offset: Vector2,
}

type OpeningGlitchKeyframe = {
	durationSeconds: number,
	scale: number,
	positionOffset: Vector2,
	rotationOffsetDegrees: number,
	brightnessMultiplier: number,
	easingStyle: Enum.EasingStyle,
	easingDirection: Enum.EasingDirection,
}

type TweenLatch = {
	tween: Tween,
	done: boolean,
	playbackState: Enum.PlaybackState?,
	event: BindableEvent,
	connection: RBXScriptConnection,
}

export type Reveal = {
	_gui: SurfaceGui,
	_root: GuiObject,
	_openingScale: UIScale,
	_ownsOpeningScale: boolean,
	_panels: { PanelState },
	_config: ClassMenuConfig,
	_fabricatorUI: FabricatorUIConfig,
	_authoredRootPosition: UDim2,
	_authoredRootAnchorPoint: Vector2,
	_authoredRootRotation: number,
	_authoredBrightness: number,
	_sound: Sound?,
	_activeTweens: { Tween },
	_revision: number,
	_destroyed: boolean,
	Open: (self: Reveal, isCurrent: () -> boolean, reducedMotion: boolean) -> boolean,
	Close: (self: Reveal, isCurrent: () -> boolean, reducedMotion: boolean) -> boolean,
	Cancel: (self: Reveal) -> (),
	Restore: (self: Reveal) -> (),
	Destroy: (self: Reveal) -> (),
}

local ROOT_NAME = "Root"
local OPENING_SCALE_NAME = "ClassMenuOpeningScale"
local CENTER_ANCHOR_POINT = Vector2.new(0.5, 0.5)
local AUTHORED_SCALE = 1

local Reveal = {}
Reveal.__index = Reveal

local function expectGuiObject(parent: Instance, name: string): GuiObject
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("GuiObject") then
		error(`[ClassMenuReveal] {parent:GetFullName()}.{name} must be a GuiObject`, 3)
	end
	return child
end

local function offsetPosition(position: UDim2, offset: Vector2): UDim2
	return UDim2.new(position.X.Scale + offset.X, position.X.Offset, position.Y.Scale + offset.Y, position.Y.Offset)
end

local function findOpeningSound(gui: SurfaceGui, name: string): Sound?
	local guiSound = gui:FindFirstChild(name, true)
	if guiSound and guiSound:IsA("Sound") then
		return guiSound
	end
	local sharedSound = SoundService:FindFirstChild(name, true)
	if sharedSound and sharedSound:IsA("Sound") then
		return sharedSound
	end
	return nil
end

local function untrackTween(self: Reveal, tween: Tween)
	local index = table.find(self._activeTweens, tween)
	if index then
		table.remove(self._activeTweens, index)
	end
end

local function trackTween(self: Reveal, tween: Tween): Tween
	table.insert(self._activeTweens, tween)
	return tween
end

local function isSequenceCurrent(self: Reveal, revision: number, isCurrent: () -> boolean): boolean
	return not self._destroyed and self._revision == revision and isCurrent()
end

local function cancelIfOwned(self: Reveal, revision: number)
	if not self._destroyed and self._revision == revision then
		self:Cancel()
	end
end

local function centeredRootPosition(self: Reveal): UDim2
	local size = self._root.Size
	local horizontalFactor = CENTER_ANCHOR_POINT.X - self._authoredRootAnchorPoint.X
	local verticalFactor = CENTER_ANCHOR_POINT.Y - self._authoredRootAnchorPoint.Y
	return UDim2.new(
		self._authoredRootPosition.X.Scale + size.X.Scale * horizontalFactor,
		self._authoredRootPosition.X.Offset + size.X.Offset * horizontalFactor,
		self._authoredRootPosition.Y.Scale + size.Y.Scale * verticalFactor,
		self._authoredRootPosition.Y.Offset + size.Y.Offset * verticalFactor
	)
end

local function restoreGeometry(self: Reveal)
	if self._root.Parent ~= nil then
		self._root.AnchorPoint = self._authoredRootAnchorPoint
		self._root.Position = self._authoredRootPosition
		self._root.Rotation = self._authoredRootRotation
	end
	if self._openingScale.Parent ~= nil then
		self._openingScale.Scale = AUTHORED_SCALE
	end
	for _, panel in self._panels do
		if panel.gui.Parent ~= nil then
			panel.gui.Position = panel.position
		end
	end
	if self._gui.Parent ~= nil then
		self._gui.Brightness = self._authoredBrightness
	end
end

local function startTweenLatch(tween: Tween): TweenLatch
	local event = Instance.new("BindableEvent")
	local latch = {
		tween = tween,
		done = false,
		playbackState = nil :: Enum.PlaybackState?,
		event = event,
		connection = nil :: any,
	}
	latch.connection = tween.Completed:Connect(function(playbackState)
		latch.done = true
		latch.playbackState = playbackState
		event:Fire()
	end)
	return latch :: TweenLatch
end

local function destroyTweenLatch(latch: TweenLatch)
	latch.connection:Disconnect()
	latch.event:Destroy()
end

local function waitForTweenLatch(latch: TweenLatch): Enum.PlaybackState?
	if not latch.done then
		latch.event.Event:Wait()
	end
	return latch.playbackState
end

local function playRootPulse(
	self: Reveal,
	revision: number,
	isCurrent: () -> boolean,
	tweenInfo: TweenInfo,
	position: UDim2,
	rotation: number,
	scale: number,
	brightness: number
): boolean
	if not isSequenceCurrent(self, revision, isCurrent) then
		return false
	end

	local rootTween = trackTween(
		self,
		TweenService:Create(self._root, tweenInfo, {
			Position = position,
			Rotation = rotation,
		})
	)
	local scaleTween = trackTween(self, TweenService:Create(self._openingScale, tweenInfo, { Scale = scale }))
	local brightnessTween = trackTween(self, TweenService:Create(self._gui, tweenInfo, { Brightness = brightness }))
	scaleTween:Play()
	brightnessTween:Play()
	rootTween:Play()
	local playbackState = rootTween.Completed:Wait()
	untrackTween(self, rootTween)
	untrackTween(self, scaleTween)
	untrackTween(self, brightnessTween)
	return playbackState == Enum.PlaybackState.Completed and isSequenceCurrent(self, revision, isCurrent)
end

local function startPanelTweens(self: Reveal, opening: boolean, durationMultiplier: number): TweenLatch
	local panels = self._panels
	local finalTween: Tween? = nil
	local tweens: { Tween } = {}
	for index, panel in panels do
		local delayIndex = if opening then index - 1 else #panels - index
		local targetPosition = if opening then panel.position else offsetPosition(panel.position, panel.offset)
		local tween = trackTween(
			self,
			TweenService:Create(
				panel.gui,
				TweenInfo.new(
					self._fabricatorUI.OPEN_TWEEN_SECONDS * durationMultiplier,
					Enum.EasingStyle.Quint,
					Enum.EasingDirection.Out,
					0,
					false,
					delayIndex * self._fabricatorUI.OPEN_STAGGER_SECONDS * durationMultiplier
				),
				{ Position = targetPosition }
			)
		)
		table.insert(tweens, tween)
		if (opening and index == #panels) or (not opening and index == 1) then
			finalTween = tween
		end
	end

	local latch = startTweenLatch(finalTween :: Tween)
	for _, tween in tweens do
		tween:Play()
	end
	return latch
end

local function waitForPanels(self: Reveal, latch: TweenLatch, revision: number, isCurrent: () -> boolean): boolean
	local playbackState = waitForTweenLatch(latch)
	destroyTweenLatch(latch)
	for index = #self._activeTweens, 1, -1 do
		if self._activeTweens[index].PlaybackState ~= Enum.PlaybackState.Playing then
			table.remove(self._activeTweens, index)
		end
	end
	return playbackState == Enum.PlaybackState.Completed and isSequenceCurrent(self, revision, isCurrent)
end

local function playOpeningGlitch(self: Reveal, revision: number, isCurrent: () -> boolean): boolean
	local centeredPosition = centeredRootPosition(self)
	for _, keyframeValue in self._fabricatorUI.OPEN_GLITCH_KEYFRAMES do
		local keyframe = keyframeValue :: OpeningGlitchKeyframe
		local completed = playRootPulse(
			self,
			revision,
			isCurrent,
			TweenInfo.new(keyframe.durationSeconds, keyframe.easingStyle, keyframe.easingDirection),
			offsetPosition(centeredPosition, keyframe.positionOffset),
			self._authoredRootRotation + keyframe.rotationOffsetDegrees,
			keyframe.scale,
			self._authoredBrightness * keyframe.brightnessMultiplier
		)
		if not completed then
			return false
		end
	end
	return true
end

local function playClosingGlitch(self: Reveal, revision: number, isCurrent: () -> boolean): boolean
	local centeredPosition = centeredRootPosition(self)
	local keyframes = self._fabricatorUI.OPEN_GLITCH_KEYFRAMES
	for index = #keyframes, 1, -1 do
		local keyframe = keyframes[index] :: OpeningGlitchKeyframe
		local completed = playRootPulse(
			self,
			revision,
			isCurrent,
			TweenInfo.new(
				keyframe.durationSeconds * self._config.CLOSE_TIME_MULTIPLIER,
				keyframe.easingStyle,
				keyframe.easingDirection
			),
			offsetPosition(centeredPosition, keyframe.positionOffset),
			self._authoredRootRotation + keyframe.rotationOffsetDegrees,
			keyframe.scale,
			self._authoredBrightness * keyframe.brightnessMultiplier
		)
		if not completed then
			return false
		end
	end

	return playRootPulse(
		self,
		revision,
		isCurrent,
		TweenInfo.new(self._config.CLOSE_FINAL_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
		centeredPosition,
		self._authoredRootRotation,
		self._fabricatorUI.OPEN_START_SCALE,
		self._fabricatorUI.OPEN_START_BRIGHTNESS
	)
end

local function playOpeningSound(self: Reveal)
	local sound = self._sound
	if sound then
		sound:Stop()
		sound.TimePosition = 0
		sound:Play()
	end
end

function Reveal.new(gui: SurfaceGui, config: ClassMenuConfig, fabricatorUI: FabricatorUIConfig): Reveal
	local root = expectGuiObject(gui, ROOT_NAME)
	local scaleInstance = root:FindFirstChild(OPENING_SCALE_NAME)
	if scaleInstance ~= nil and not scaleInstance:IsA("UIScale") then
		error(`[ClassMenuReveal] {root:GetFullName()}.{OPENING_SCALE_NAME} must be a UIScale`, 2)
	end
	local ownsOpeningScale = scaleInstance == nil
	local openingScale: UIScale
	if scaleInstance and scaleInstance:IsA("UIScale") then
		openingScale = scaleInstance
	else
		openingScale = Instance.new("UIScale")
		openingScale.Name = OPENING_SCALE_NAME
		openingScale.Parent = root
	end

	local horizontalOffset = fabricatorUI.OPEN_HORIZONTAL_OFFSET_SCALE
	local verticalOffset = fabricatorUI.OPEN_VERTICAL_OFFSET_SCALE
	local panelDefinitions = {
		{ name = "Header", offset = Vector2.new(0, -verticalOffset) },
		{ name = "ClassListSection", offset = Vector2.new(-horizontalOffset, 0) },
		{ name = "ClassDetails", offset = Vector2.new(horizontalOffset, 0) },
		{ name = "ActionSlot", offset = Vector2.new(0, verticalOffset) },
	}
	local panels: { PanelState } = {}
	for _, definition in panelDefinitions do
		local panel = expectGuiObject(root, definition.name)
		table.insert(panels, {
			gui = panel,
			position = panel.Position,
			offset = definition.offset,
		})
	end

	openingScale.Scale = AUTHORED_SCALE
	return (
		setmetatable({
			_gui = gui,
			_root = root,
			_openingScale = openingScale,
			_ownsOpeningScale = ownsOpeningScale,
			_panels = panels,
			_config = config,
			_fabricatorUI = fabricatorUI,
			_authoredRootPosition = root.Position,
			_authoredRootAnchorPoint = root.AnchorPoint,
			_authoredRootRotation = root.Rotation,
			_authoredBrightness = gui.Brightness,
			_sound = findOpeningSound(gui, fabricatorUI.OPEN_SOUND_NAME),
			_activeTweens = {},
			_revision = 0,
			_destroyed = false,
		}, Reveal) :: any
	) :: Reveal
end

function Reveal.Open(self: Reveal, isCurrent: () -> boolean, reducedMotion: boolean): boolean
	self:Cancel()
	if self._destroyed or not isCurrent() then
		return false
	end
	local revision = self._revision

	if reducedMotion then
		restoreGeometry(self)
		self._gui.Brightness = self._fabricatorUI.OPEN_START_BRIGHTNESS
		playOpeningSound(self)
		local brightnessTween = trackTween(
			self,
			TweenService:Create(
				self._gui,
				TweenInfo.new(self._config.REDUCED_REVEAL_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Brightness = self._authoredBrightness }
			)
		)
		brightnessTween:Play()
		local playbackState = brightnessTween.Completed:Wait()
		untrackTween(self, brightnessTween)
		if playbackState ~= Enum.PlaybackState.Completed or not isSequenceCurrent(self, revision, isCurrent) then
			cancelIfOwned(self, revision)
			return false
		end
		restoreGeometry(self)
		return true
	end

	local centeredPosition = centeredRootPosition(self)
	self._gui.Brightness = self._fabricatorUI.OPEN_START_BRIGHTNESS
	self._root.AnchorPoint = CENTER_ANCHOR_POINT
	self._root.Position = centeredPosition
	self._root.Rotation = self._authoredRootRotation
	self._openingScale.Scale = self._fabricatorUI.OPEN_START_SCALE
	for _, panel in self._panels do
		panel.gui.Position = offsetPosition(panel.position, panel.offset)
	end
	playOpeningSound(self)

	local panelLatch = startPanelTweens(self, true, AUTHORED_SCALE)
	if not playOpeningGlitch(self, revision, isCurrent) then
		destroyTweenLatch(panelLatch)
		cancelIfOwned(self, revision)
		return false
	end
	if not waitForPanels(self, panelLatch, revision, isCurrent) then
		cancelIfOwned(self, revision)
		return false
	end
	restoreGeometry(self)
	self._activeTweens = {}
	return true
end

function Reveal.Close(self: Reveal, isCurrent: () -> boolean, reducedMotion: boolean): boolean
	self:Cancel()
	if self._destroyed or not isCurrent() then
		return false
	end
	local revision = self._revision

	if reducedMotion then
		local brightnessTween = trackTween(
			self,
			TweenService:Create(
				self._gui,
				TweenInfo.new(self._config.REDUCED_REVEAL_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Brightness = self._fabricatorUI.OPEN_START_BRIGHTNESS }
			)
		)
		brightnessTween:Play()
		local playbackState = brightnessTween.Completed:Wait()
		untrackTween(self, brightnessTween)
		if playbackState ~= Enum.PlaybackState.Completed or not isSequenceCurrent(self, revision, isCurrent) then
			cancelIfOwned(self, revision)
			return false
		end
		self._openingScale.Scale = self._fabricatorUI.OPEN_START_SCALE
		return true
	end

	self._root.AnchorPoint = CENTER_ANCHOR_POINT
	self._root.Position = centeredRootPosition(self)
	local panelLatch = startPanelTweens(self, false, self._config.CLOSE_TIME_MULTIPLIER)
	if not playClosingGlitch(self, revision, isCurrent) then
		destroyTweenLatch(panelLatch)
		cancelIfOwned(self, revision)
		return false
	end
	if not waitForPanels(self, panelLatch, revision, isCurrent) then
		cancelIfOwned(self, revision)
		return false
	end
	self._activeTweens = {}
	return true
end

function Reveal.Cancel(self: Reveal)
	if self._destroyed then
		return
	end
	self._revision += 1
	local tweens = self._activeTweens
	self._activeTweens = {}
	for _, tween in tweens do
		tween:Cancel()
	end
	if self._sound then
		self._sound:Stop()
	end
end

function Reveal.Restore(self: Reveal)
	if self._destroyed then
		return
	end
	self:Cancel()
	restoreGeometry(self)
end

function Reveal.Destroy(self: Reveal)
	if self._destroyed then
		return
	end
	self:Cancel()
	restoreGeometry(self)
	if self._ownsOpeningScale and self._openingScale.Parent ~= nil then
		self._openingScale:Destroy()
	end
	self._destroyed = true
end

return Reveal
