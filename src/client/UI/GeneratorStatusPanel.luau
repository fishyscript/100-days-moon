--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.GeneratorPanelRules)
local STYLE = GameConfig.HUD.GENERATOR_BILLBOARD.STYLE
local LESSONS = GameConfig.FOUNDATION.TUTORIAL.DAY_ONE_LESSONS
local GUIDANCE_COLOR = GameConfig.FOUNDATION.TUTORIAL.GUIDANCE_STYLE.COLOR

local GeneratorStatusPanel = {}
export type State = Rules.State
export type Panel = {
	Root: Frame,
	Update: (self: Panel, state: State) -> (),
	-- A Day 1 lesson payoff: the fuel bar flashes in the tutorial colour.
	Flash: (self: Panel) -> (),
	Destroy: (self: Panel) -> (),
}

local function place(node: GuiObject, position: Vector2, size: Vector2): ()
	node.Position = UDim2.fromScale(position.X / STYLE.CANVAS.X, position.Y / STYLE.CANVAS.Y)
	node.Size = UDim2.fromScale(size.X / STYLE.CANVAS.X, size.Y / STYLE.CANVAS.Y)
end

local function image(parent: Instance, name: string, asset: string): ImageLabel
	local node = Instance.new("ImageLabel")
	node.Name = name
	node.BackgroundTransparency = 1
	node.Size = UDim2.fromScale(1, 1)
	node.Image = asset
	node.ScaleType = Enum.ScaleType.Stretch
	node.Parent = parent
	return node
end

type TextLayout = { POSITION: Vector2, SIZE: Vector2, TEXT_SIZE: number }
local function label(parent: Instance, name: string, layout: TextLayout, weight: Enum.FontWeight): TextLabel
	local node = Instance.new("TextLabel")
	node.Name = name
	node.BackgroundTransparency = 1
	node.FontFace = Font.new(STYLE.FONT, weight)
	node.TextColor3 = STYLE.TEXT_COLOR
	node.TextSize = layout.TEXT_SIZE
	node.Text = ""
	node.TextXAlignment = Enum.TextXAlignment.Left
	place(node, layout.POSITION, layout.SIZE)
	node.Parent = parent
	return node
end

function GeneratorStatusPanel.new(parent: Instance): Panel
	local root = Instance.new("Frame")
	root.Name = "GeneratorStatusPanel"
	root.BackgroundTransparency = 1
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromScale(1, 1)
	local backing = Instance.new("Frame")
	backing.Name = "Backing"
	backing.BackgroundColor3 = STYLE.BACKING_COLOR
	backing.BackgroundTransparency = STYLE.BACKING_TRANSPARENCY
	backing.BorderSizePixel = 0
	backing.Size = UDim2.fromScale(1, 1)
	local backingCorner = Instance.new("UICorner")
	backingCorner.CornerRadius = UDim.new(0, STYLE.BACKING_CORNER_PIXELS)
	backingCorner.Parent = backing
	backing.Parent = root
	for index, anchorY in { 0, 1 } do
		local edge = image(root, if index == 1 then "EdgeTop" else "EdgeBottom", STYLE.EDGE_LINE_IMAGE)
		edge.AnchorPoint = Vector2.new(0.5, anchorY)
		edge.Position = UDim2.fromScale(0.5, anchorY)
		edge.Size = UDim2.new(1, 0, STYLE.EDGE_LINE_HEIGHT_PIXELS / STYLE.CANVAS.Y, 0)
		edge.ImageColor3 = STYLE.TEXT_COLOR
		edge.ImageTransparency = STYLE.EDGE_LINE_TRANSPARENCY
	end
	label(root, "Title", STYLE.TITLE_LAYOUT, STYLE.HEAVY_WEIGHT).Text = STYLE.TITLE
	local level = label(root, "Level", STYLE.LEVEL_LAYOUT, STYLE.HEAVY_WEIGHT)
	-- Scale about the center of the number, independently of HologramReveal's root scale.
	level.AnchorPoint = Vector2.new(0.5, 0.5)
	place(level, STYLE.LEVEL_LAYOUT.POSITION + STYLE.LEVEL_LAYOUT.SIZE / 2, STYLE.LEVEL_LAYOUT.SIZE)
	level.TextXAlignment = Enum.TextXAlignment.Right
	local levelScale = Instance.new("UIScale")
	levelScale.Parent = level
	local caption = label(root, "Mode", STYLE.CAPTION_LAYOUT, STYLE.HEAVY_WEIGHT)
	local percent = label(root, "Percent", STYLE.PERCENT_LAYOUT, STYLE.HEAVY_WEIGHT)
	percent.TextXAlignment = Enum.TextXAlignment.Right
	-- Rasterize just the bar before the reveal rotates its ancestors, preserving
	-- the inner clip even on clients without rotated ClipsDescendants support.
	local progress = Instance.new("CanvasGroup")
	progress.Name = "Progress"
	progress.BackgroundTransparency = 1
	place(progress, STYLE.BAR_POSITION, STYLE.BAR_SIZE)
	progress.Parent = root
	-- A rounded bar reads at in-world distances; the hairline brush stroke vanished.
	local track = Instance.new("Frame")
	track.Name = "Track"
	track.BackgroundColor3 = STYLE.TEXT_COLOR
	track.BackgroundTransparency = STYLE.TRACK_TRANSPARENCY
	track.BorderSizePixel = 0
	track.Size = UDim2.fromScale(1, 1)
	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0.5, 0)
	trackCorner.Parent = track
	track.Parent = progress
	local clip = Instance.new("Frame")
	clip.Name = "FillClip"
	clip.BackgroundTransparency = 1
	clip.BorderSizePixel = 0
	clip.Size = UDim2.fromScale(0, 1)
	clip.ClipsDescendants = true
	clip.Parent = track
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BorderSizePixel = 0
	-- Logical canvas pixels: AbsoluteSize includes HologramReveal's UIScale.
	fill.Size = UDim2.fromOffset(STYLE.BAR_SIZE.X, STYLE.BAR_SIZE.Y)
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0.5, 0)
	fillCorner.Parent = fill
	fill.Parent = clip
	local dot = image(root, "StatusDot", STYLE.DOT_IMAGE)
	place(dot, STYLE.DOT_POSITION, STYLE.DOT_SIZE)
	dot.ScaleType = Enum.ScaleType.Fit
	local status = label(root, "Status", STYLE.STATUS_LAYOUT, STYLE.STATUS_WEIGHT)
	local fillTween: Tween? = nil
	local flashTween: Tween? = nil
	local fillColor = fill.BackgroundColor3
	local popTween: Tween? = nil
	local popConnection: RBXScriptConnection? = nil
	local lastLevel: number? = nil
	local lastRatio: number? = nil
	local destroyed = false
	local function cancelPop(): ()
		if popConnection then
			popConnection:Disconnect()
			popConnection = nil
		end
		if popTween then
			popTween:Cancel()
			popTween = nil
		end
		levelScale.Scale = 1
	end
	local function settleMotion(): ()
		if fillTween then
			fillTween:Cancel()
			fillTween = nil
		end
		if flashTween then
			flashTween:Cancel()
			flashTween = nil
			fill.BackgroundColor3 = fillColor
		end
		clip.Size = UDim2.fromScale(lastRatio or 0, 1)
		cancelPop()
	end
	local motionConnection = Players.LocalPlayer:GetAttributeChangedSignal("ReducedHudMotion"):Connect(function(): ()
		if Players.LocalPlayer:GetAttribute("ReducedHudMotion") == true then
			settleMotion()
		end
	end)
	local panel: Panel = {
		Root = root,
		Update = function(_self: Panel, state: State): ()
			if destroyed then
				return
			end
			local presentation = Rules.Present(state)
			level.Text = presentation.levelText
			percent.Text = presentation.percentText
			caption.Text = state.mode
			status.Text = presentation.statusText
			dot.ImageColor3 = if state.active then STYLE.Green else STYLE.Red
			fillColor = STYLE[presentation.fillTone]
			if flashTween == nil then
				fill.BackgroundColor3 = fillColor
			end
			root:SetAttribute("MissionControlGeneratorActive", state.active)
			local reduced = Players.LocalPlayer:GetAttribute("ReducedHudMotion") == true
			if state.ratio ~= lastRatio then
				if fillTween then
					fillTween:Cancel()
				end
				local target = UDim2.fromScale(state.ratio, 1)
				if reduced or lastRatio == nil then
					clip.Size = target
				else
					fillTween = TweenService:Create(
						clip,
						TweenInfo.new(STYLE.FILL_TWEEN_SECONDS, STYLE.EASING_STYLE, STYLE.EASING_DIRECTION),
						{ Size = target }
					)
					fillTween:Play()
				end
				lastRatio = state.ratio
			end
			if state.level ~= lastLevel then
				cancelPop()
				if not reduced and lastLevel ~= nil then
					local info = TweenInfo.new(STYLE.LEVEL_POP_SECONDS / 2, STYLE.EASING_STYLE, STYLE.EASING_DIRECTION)
					local outward = TweenService:Create(levelScale, info, { Scale = STYLE.LEVEL_POP_SCALE })
					popTween = outward
					popConnection = outward.Completed:Connect(function(playbackState: Enum.PlaybackState): ()
						if playbackState ~= Enum.PlaybackState.Completed or destroyed then
							return
						end
						if popConnection then
							popConnection:Disconnect()
							popConnection = nil
						end
						popTween = TweenService:Create(levelScale, info, { Scale = 1 })
						popTween:Play()
					end)
					outward:Play()
				end
				lastLevel = state.level
			end
		end,
		Flash = function(_self: Panel): ()
			if destroyed or Players.LocalPlayer:GetAttribute("ReducedHudMotion") == true then
				return
			end
			if flashTween then
				flashTween:Cancel()
			end
			fill.BackgroundColor3 = fillColor
			local tween = TweenService:Create(
				fill,
				TweenInfo.new(
					LESSONS.PANEL_FLASH_SECONDS,
					Enum.EasingStyle.Sine,
					Enum.EasingDirection.InOut,
					LESSONS.PANEL_FLASH_REPEATS,
					true
				),
				{ BackgroundColor3 = GUIDANCE_COLOR }
			)
			flashTween = tween
			tween.Completed:Once(function(): ()
				if flashTween == tween then
					flashTween = nil
					fill.BackgroundColor3 = fillColor
				end
			end)
			tween:Play()
		end,
		Destroy = function(_self: Panel): ()
			if destroyed then
				return
			end
			destroyed = true
			settleMotion()
			motionConnection:Disconnect()
			root:Destroy()
		end,
	}
	root.Parent = parent
	return panel
end

return GeneratorStatusPanel
