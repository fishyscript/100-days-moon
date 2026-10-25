--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config.ScreenEdgeConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.ScreenEdgeRules)
local player = Players.LocalPlayer
local ScreenEdgeController = { Priority = 27 }
local started = false

function ScreenEdgeController.Init(): () end

function ScreenEdgeController.Start(): ()
	if started then
		return
	end
	started = true
	local playerGui = player:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = Config.SCREEN_GUI_NAME
	gui.IgnoreGuiInset = true
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ClipToDeviceSafeArea = false
	gui.ResetOnSpawn = false
	gui.DisplayOrder = Config.DISPLAY_ORDER
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false

	local edges: { Frame } = {}
	local function edge(name: string, rotation: number, anchor: Vector2, position: UDim2): Frame
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.BorderSizePixel = 0
		frame.BackgroundColor3 = Config.EDGE_COLOR
		frame.BackgroundTransparency = 1
		frame.Active = false
		frame.Interactable = false
		frame.AnchorPoint = anchor
		frame.Position = position
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = rotation
		gradient.Transparency = NumberSequence.new(0, 1)
		gradient.Parent = frame
		frame.Parent = gui
		table.insert(edges, frame)
		return frame
	end
	local top = edge("Top", 90, Vector2.zero, UDim2.fromScale(0, 0))
	local bottom = edge("Bottom", 270, Vector2.new(0, 1), UDim2.fromScale(0, 1))
	local left = edge("Left", 0, Vector2.zero, UDim2.fromScale(0, 0))
	local right = edge("Right", 180, Vector2.new(1, 0), UDim2.fromScale(1, 0))
	local function resize(): ()
		local size = gui.AbsoluteSize
		local depth = math.min(size.X, size.Y) * Config.EDGE_DEPTH_SCALE
		top.Size = UDim2.new(1, 0, 0, depth)
		bottom.Size = top.Size
		left.Size = UDim2.new(0, depth, 1, 0)
		right.Size = left.Size
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	gui.Parent = playerGui
	resize()

	local character: Model? = nil
	local humanoid: Humanoid? = nil
	local characterConnection: RBXScriptConnection? = nil
	local healthConnection: RBXScriptConnection? = nil
	local deathConnection: RBXScriptConnection? = nil
	local renderConnection: RBXScriptConnection? = nil
	local alive = false
	local previousHealth = 0
	local damageStart, damagePeak, damageElapsed, damageLevel = 0, 0, 0, 0
	local oxygen: number? = nil
	local maximum: number? = nil
	local pulseElapsed = 0
	local reduced = false

	local function setOpacity(opacity: number): ()
		gui.Enabled = opacity > 0
		for _, frame in edges do
			frame.BackgroundTransparency = 1 - opacity
		end
	end
	local function stopRendering(): ()
		if renderConnection then
			renderConnection:Disconnect()
			renderConnection = nil
		end
	end
	local function render(dt: number): ()
		-- Only scalar maths and writes to the four existing frames; no frame allocations.
		pulseElapsed += dt
		damageElapsed += dt
		damageLevel = if damagePeak > 0
			then Rules.FlashIntensity(damageStart, damagePeak, damageElapsed, reduced)
			else 0
		if damageLevel == 0 and damageElapsed > 0 then
			damagePeak = 0
		end
		local oxygenLevel = Rules.OxygenIntensity(oxygen, maximum, pulseElapsed, reduced, alive)
		setOpacity(Rules.Combine(damageLevel, oxygenLevel))
		if damagePeak == 0 and (oxygenLevel == 0 or reduced) then
			stopRendering()
		end
	end
	local function refresh(): ()
		local oxygenLevel = Rules.OxygenIntensity(oxygen, maximum, pulseElapsed, reduced, alive)
		setOpacity(Rules.Combine(damageLevel, oxygenLevel))
		if damagePeak > 0 or (oxygenLevel > 0 and not reduced) then
			if renderConnection == nil then
				renderConnection = RunService.RenderStepped:Connect(render)
			end
		else
			stopRendering()
		end
	end
	local function clear(): ()
		alive = false
		damageStart, damagePeak, damageElapsed, damageLevel = 0, 0, 0, 0
		pulseElapsed = 0
		stopRendering()
		setOpacity(0)
	end
	local function readAttributes(): ()
		local value = player:GetAttribute(Config.OXYGEN_ATTRIBUTE)
		local maxValue = player:GetAttribute(Config.MAX_OXYGEN_ATTRIBUTE)
		oxygen = if typeof(value) == "number" then value else nil
		maximum = if typeof(maxValue) == "number" then maxValue else nil
		reduced = player:GetAttribute(Config.REDUCED_MOTION_ATTRIBUTE) == true
		if reduced then
			damageLevel = math.min(damageLevel, Config.DAMAGE_MAX_OPACITY * Config.REDUCED_DAMAGE_MULTIPLIER)
		end
		refresh()
	end
	local function unbindHumanoid(): ()
		if healthConnection then
			healthConnection:Disconnect()
			healthConnection = nil
		end
		if deathConnection then
			deathConnection:Disconnect()
			deathConnection = nil
		end
		humanoid = nil
		clear()
	end
	local function bindHumanoid(nextHumanoid: Humanoid): ()
		if humanoid == nextHumanoid then
			return
		end
		unbindHumanoid()
		humanoid = nextHumanoid
		previousHealth = nextHumanoid.Health
		alive = previousHealth > 0
		healthConnection = nextHumanoid.HealthChanged:Connect(function(health: number): ()
			local drop = previousHealth - health
			previousHealth = health
			if health <= 0 then
				clear()
				return
			end
			-- Initial/reset health is a baseline; only a living character's losses flash.
			if not alive then
				return
			end
			local intensity = Rules.DamageIntensity(drop, reduced)
			if intensity > 0 then
				damageStart = damageLevel
				damagePeak = math.max(damageLevel, intensity)
				damageElapsed = 0
				refresh()
			end
		end)
		deathConnection = nextHumanoid.Died:Connect(clear)
		readAttributes()
	end
	local function bindCharacter(nextCharacter: Model): ()
		if characterConnection then
			characterConnection:Disconnect()
			characterConnection = nil
		end
		unbindHumanoid()
		character = nextCharacter
		characterConnection = nextCharacter.ChildAdded:Connect(function(child: Instance): ()
			if child:IsA("Humanoid") then
				bindHumanoid(child)
			end
		end)
		local found = nextCharacter:FindFirstChildOfClass("Humanoid")
		if found then
			bindHumanoid(found)
		end
	end
	player.CharacterAdded:Connect(bindCharacter)
	player.CharacterRemoving:Connect(function(removed: Model): ()
		if character ~= removed then
			return
		end
		character = nil
		if characterConnection then
			characterConnection:Disconnect()
			characterConnection = nil
		end
		unbindHumanoid()
	end)
	player:GetAttributeChangedSignal(Config.OXYGEN_ATTRIBUTE):Connect(readAttributes)
	player:GetAttributeChangedSignal(Config.MAX_OXYGEN_ATTRIBUTE):Connect(readAttributes)
	player:GetAttributeChangedSignal(Config.REDUCED_MOTION_ATTRIBUTE):Connect(readAttributes)
	if player.Character then
		bindCharacter(player.Character)
	end
end

return ScreenEdgeController
