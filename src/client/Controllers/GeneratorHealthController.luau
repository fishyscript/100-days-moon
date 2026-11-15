--!strict

-- Generator health on the client (docs/specs/generator-health-and-oxygen-bubble.md): the shared
-- world health bar over the generator while it is damaged, and during Life Support Critical a
-- countdown notice, the alarm and the countdown on the bar. Display only: ShieldGenerator owns
-- health and publishes it on Workspace. It wakes on attribute changes; the countdown ticks once
-- a second only while critical.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local GeneratorHealthRules = require(ReplicatedStorage.Shared.Modules.GeneratorHealthRules)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local HUDNotifications = require(ReplicatedStorage.Shared.UI.HUDNotifications)
local HUDController = require(script.Parent.HUDController)
local WorldHealthBar = require(script.Parent.Parent.UI.WorldHealthBar)

local CONFIG = HUDConfig.GENERATOR_HEALTH
local HEALTH = GameConfig.GENERATOR.HEALTH
local ATTRIBUTES = HEALTH.ATTRIBUTES

local GeneratorHealthController = { Priority = 61 }

local function formatSeconds(seconds: number): string
	local whole = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", whole // 60, whole % 60)
end

function GeneratorHealthController.Init(): ()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local bar: WorldHealthBar.Bar? = nil
	local countdown: thread? = nil
	local wasCritical = false
	local mapConnection: RBXScriptConnection? = nil
	local refresh: () -> ()

	local function getAnchor(): BasePart?
		local map = Workspace:FindFirstChild("GameMap")
		if map and mapConnection == nil then
			-- The anchor can stream in after the map does.
			mapConnection = map.ChildAdded:Connect(function(child: Instance): ()
				if child.Name == CONFIG.ANCHOR_NAME then
					refresh()
				end
			end)
		end
		local part = if map then map:FindFirstChild(CONFIG.ANCHOR_NAME) else nil
		return if part and part:IsA("BasePart") then part else nil
	end

	local function secondsLeft(): number
		local endsAt = Workspace:GetAttribute(ATTRIBUTES.CRITICAL_ENDS_AT)
		return if type(endsAt) == "number" and endsAt == endsAt
			then math.max(0, endsAt - Workspace:GetServerTimeNow())
			else 0
	end

	local function stopCountdown(): ()
		local current = countdown
		countdown = nil
		if current then
			task.cancel(current)
		end
	end

	local function startCountdown(): ()
		stopCountdown()
		countdown = task.spawn(function(): ()
			while true do
				local left = formatSeconds(secondsLeft())
				HUDNotifications.Update(CONFIG.NOTICE_KEY, string.format(CONFIG.CRITICAL_NOTICE, left))
				local current = bar
				if current then
					WorldHealthBar.SetLabel(current, string.format(CONFIG.CRITICAL_LABEL, left))
				end
				task.wait(CONFIG.COUNTDOWN_TICK_SECONDS)
			end
		end)
	end

	refresh = function(): ()
		local health = Workspace:GetAttribute(ATTRIBUTES.HEALTH)
		local maxHealth = Workspace:GetAttribute(ATTRIBUTES.MAX_HEALTH)
		local critical = Workspace:GetAttribute(ATTRIBUTES.CRITICAL) == true
			and Workspace:GetAttribute("RunState") == "Active"
		local ratio = GeneratorHealthRules.GetRatio(health, maxHealth)
		local damaged = type(maxHealth) == "number" and maxHealth > 0 and ratio < 1
		local anchor = getAnchor()
		if (damaged or critical) and HUDController.IsVisible() and anchor then
			local current: WorldHealthBar.Bar
			if bar then
				current = bar
			else
				current = WorldHealthBar.new(CONFIG.GUI_NAME, CONFIG.LABEL, 1, CONFIG.MAX_DISTANCE_STUDS)
				current.gui.Parent = playerGui
				bar = current
			end
			current.gui.Adornee = anchor
			current.gui.StudsOffsetWorldSpace = Vector3.new(0, CONFIG.OFFSET_STUDS, 0)
			WorldHealthBar.SetRatio(current, ratio, false)
			if not critical then
				WorldHealthBar.SetLabel(current, CONFIG.LABEL)
			end
			WorldHealthBar.SetShown(current, true)
		elseif bar then
			WorldHealthBar.SetShown(bar, false)
		end
		if critical ~= wasCritical then
			wasCritical = critical
			if critical then
				HUDNotifications.Show(
					CONFIG.NOTICE_KEY,
					string.format(CONFIG.CRITICAL_NOTICE, formatSeconds(secondsLeft())),
					"Problem"
				)
				if SoundCues.has(CONFIG.CRITICAL_SOUND) then
					SoundCues.play(CONFIG.CRITICAL_SOUND)
				end
				startCountdown()
			else
				stopCountdown()
				HUDNotifications.Clear(CONFIG.NOTICE_KEY)
			end
		end
	end

	for _, name in { ATTRIBUTES.HEALTH, ATTRIBUTES.MAX_HEALTH, ATTRIBUTES.CRITICAL, "RunState" } do
		Workspace:GetAttributeChangedSignal(name):Connect(refresh)
	end
	Workspace.ChildAdded:Connect(function(child: Instance): ()
		if child.Name == "GameMap" then
			if mapConnection then
				mapConnection:Disconnect()
				mapConnection = nil
			end
			refresh()
		end
	end)
	HUDController.Changed:Connect(refresh)
	refresh()
end

return GeneratorHealthController
