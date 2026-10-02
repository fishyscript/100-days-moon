--!strict

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CONFIG = GameConfig.HUD.GENERATOR_BILLBOARD
local KEYFRAMES = GameConfig.CRAFTING.UI.OPEN_GLITCH_KEYFRAMES

local HologramReveal = {}

function HologramReveal.new(surface: SurfaceGui, panel: Frame)
	local scale = Instance.new("UIScale")
	scale.Name = "HologramRevealScale"
	scale.Parent = panel
	local origin = panel.Position
	local rotation = panel.Rotation
	local brightness = surface.Brightness
	local targetVisible = false
	local reducedMotion = false
	local destroyed = false
	local revision = 0
	local worker: thread? = nil
	local tweens: { Tween } = {}
	surface.Enabled = false
	panel.Visible = false
	surface:SetAttribute("RevealState", "Hidden")

	local function cancel()
		revision += 1
		local previous = worker
		worker = nil
		if previous and coroutine.status(previous) ~= "dead" and previous ~= coroutine.running() then
			task.cancel(previous)
		end
		for _, tween in tweens do
			tween:Cancel()
		end
		table.clear(tweens)
	end

	local function settle(visible: boolean)
		panel.Position = origin
		panel.Rotation = rotation
		scale.Scale = 1
		surface.Brightness = brightness
		panel.Visible = visible
		surface.Enabled = visible
		surface:SetAttribute("RevealState", if visible then "Visible" else "Hidden")
	end

	local function tweenStep(
		duration: number,
		targetScale: number,
		offset: Vector2,
		angle: number,
		light: number,
		easing: Enum.EasingStyle,
		direction: Enum.EasingDirection
	)
		local info = TweenInfo.new(duration, easing, direction)
		local primary = TweenService:Create(scale, info, { Scale = targetScale })
		table.insert(tweens, primary)
		table.insert(
			tweens,
			TweenService:Create(panel, info, {
				Position = origin + UDim2.fromScale(offset.X, offset.Y),
				Rotation = rotation + angle,
			})
		)
		table.insert(tweens, TweenService:Create(surface, info, { Brightness = brightness * light }))
		for _, tween in tweens do
			tween:Play()
		end
		primary.Completed:Wait()
		table.clear(tweens)
	end

	local function setVisible(visible: boolean, reduced: boolean)
		if destroyed or (visible == targetVisible and reduced == reducedMotion) then
			return
		end
		targetVisible = visible
		reducedMotion = reduced
		cancel()
		if reduced then
			settle(visible)
			return
		end
		local generation = revision
		if visible and not surface.Enabled then
			scale.Scale = CONFIG.REVEAL_INITIAL_SCALE
			surface.Brightness = 0
		end
		if not surface.Enabled and not visible then
			settle(false)
			return
		end
		panel.Visible = true
		surface.Enabled = true
		surface:SetAttribute("RevealState", if visible then "Opening" else "Closing")
		worker = task.spawn(function()
			if visible then
				for _, keyframe in KEYFRAMES do
					tweenStep(
						keyframe.durationSeconds,
						keyframe.scale,
						keyframe.positionOffset,
						keyframe.rotationOffsetDegrees,
						keyframe.brightnessMultiplier,
						keyframe.easingStyle,
						keyframe.easingDirection
					)
					if revision ~= generation then
						return
					end
				end
			else
				for index = #KEYFRAMES - 1, 1, -1 do
					local keyframe = KEYFRAMES[index]
					tweenStep(
						keyframe.durationSeconds * CONFIG.REVEAL_CLOSE_TIME_MULTIPLIER,
						keyframe.scale,
						keyframe.positionOffset,
						keyframe.rotationOffsetDegrees,
						keyframe.brightnessMultiplier,
						keyframe.easingStyle,
						keyframe.easingDirection
					)
					if revision ~= generation then
						return
					end
				end
				tweenStep(
					CONFIG.REVEAL_CLOSE_FINAL_SECONDS,
					CONFIG.REVEAL_INITIAL_SCALE,
					Vector2.zero,
					0,
					0,
					Enum.EasingStyle.Quad,
					Enum.EasingDirection.In
				)
			end
			if revision == generation and not destroyed then
				settle(visible)
				worker = nil
			end
		end)
	end

	return {
		SetVisible = setVisible,
		IsTargetVisible = function(): boolean
			return targetVisible
		end,
		Destroy = function()
			if destroyed then
				return
			end
			destroyed = true
			cancel()
		end,
	}
end

return HologramReveal
