--!strict

-- World presentation for Day 1 lesson payoffs (docs/specs/tutorial-overhaul.md, Part 2). The
-- shared guidance fires GuidancePayoffs; this shows the parts that live in the world: a pulse
-- on the shield when fuel goes in, and a camera turn toward the new area at generator level 2.
-- The HUD pieces (oxygen bar, bracelet slot, fuel bar) pulse in their own views.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local GuidancePayoffs = require(ReplicatedStorage.Shared.UI.GuidancePayoffs)
local CameraModeController = require(script.Parent.CameraModeController)

local LESSONS = GameConfig.FOUNDATION.TUTORIAL.DAY_ONE_LESSONS
local GUIDANCE_STYLE = GameConfig.FOUNDATION.TUTORIAL.GUIDANCE_STYLE
local REVEAL_OWNER = "DayOneLessonReveal"
local localPlayer = Players.LocalPlayer

local LessonPayoffController = {}

local pulseHighlight: Highlight? = nil

local function reducedMotion(): boolean
	return localPlayer:GetAttribute(HUDConfig.MOTION.REDUCED_MOTION_ATTRIBUTE) == true
end

local function gameMap(): Instance?
	return Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
end

-- The shield glows in the tutorial colour and fades back.
local function pulseShield(): ()
	local map = gameMap()
	local shield = if map ~= nil then map:FindFirstChild(LESSONS.SHIELD_VISUAL_NAME) else nil
	if shield == nil or reducedMotion() then
		return
	end
	if pulseHighlight ~= nil then
		pulseHighlight:Destroy()
	end
	local highlight = Instance.new("Highlight")
	highlight.Name = "LessonShieldPulse"
	highlight.Adornee = shield
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.FillColor = GUIDANCE_STYLE.COLOR
	highlight.OutlineColor = GUIDANCE_STYLE.COLOR
	highlight.FillTransparency = 1
	highlight.OutlineTransparency = 1
	highlight.Parent = Workspace
	pulseHighlight = highlight
	local tween = TweenService:Create(
		highlight,
		TweenInfo.new(LESSONS.DOME_PULSE_SECONDS, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, true),
		{
			FillTransparency = LESSONS.DOME_PULSE_FILL_TRANSPARENCY,
			OutlineTransparency = GUIDANCE_STYLE.OUTLINE_TRANSPARENCY,
		}
	)
	tween.Completed:Once(function(): ()
		highlight:Destroy()
		if pulseHighlight == highlight then
			pulseHighlight = nil
		end
	end)
	tween:Play()
end

-- The camera turns toward the edge of the area the new level opened, in the direction the
-- player is looking. Any input hands the camera straight back.
local function revealNewArea(): ()
	local map = gameMap()
	local marker = if map ~= nil then map:FindFirstChild(LESSONS.GENERATOR_MARKER_NAME) else nil
	local camera = Workspace.CurrentCamera
	if marker == nil or camera == nil then
		return
	end
	local center = marker:GetAttribute(LESSONS.EXPLORATION_CENTER_ATTRIBUTE_NAME)
	local radius = marker:GetAttribute(LESSONS.EXPLORATION_RADIUS_ATTRIBUTE_NAME)
	if typeof(center) ~= "Vector3" or type(radius) ~= "number" or radius ~= radius or radius <= 0 then
		return
	end
	local look = camera.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	local direction = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
	CameraModeController.TryFocusMoment(REVEAL_OWNER, center + direction * radius, LESSONS.REVEAL_FOCUS_SECONDS)
end

function LessonPayoffController.Init(): ()
	GuidancePayoffs.Connect(function(payoffId: string): ()
		if payoffId == "FuelGenerator" then
			pulseShield()
		elseif payoffId == "GeneratorLevel" then
			revealNewArea()
		end
	end)
end

return LessonPayoffController
