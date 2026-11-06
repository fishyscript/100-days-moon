--!strict
-- Appended to the shared HUD engine doubles by run-enemy-health-bar-tests.mjs. Loads the real
-- EnemyHealthBarController and EnemyHealthBarRules against tag, camera and humanoid doubles.

local vector3Meta: any = {}
local function vector3(x: number, y: number, z: number): any
	return setmetatable({ X = x, Y = y, Z = z, Magnitude = math.sqrt(x * x + y * y + z * z) }, vector3Meta)
end
vector3Meta.__sub = function(a: any, b: any): any
	return vector3(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
local Vector3 = { new = vector3 }
local Color3 = {
	new = function(r: number, g: number, b: number): any
		return { R = r, G = g, B = b }
	end,
	fromRGB = function(r: number, g: number, b: number): any
		return { R = r / 255, G = g / 255, B = b / 255 }
	end,
}
local Font = {
	new = function(family: string, weight: any): any
		return { Family = family, Weight = weight }
	end,
}

local GameConfig: any = {
	ENEMIES = {
		TAG_NAME = "Enemy",
		TYPES = { "SwordAlien", "RifleAlien", "BruteAlien" },
		SwordAlien = { displayName = "SWORD ALIEN" },
		RifleAlien = { displayName = "RIFLE ALIEN" },
		BruteAlien = { displayName = "BRUTE ALIEN" },
	},
	HUD = { GENERATOR_BILLBOARD = {} },
}
-- LOAD_PRODUCTION_CONFIG
local CONFIG = GameConfig.ENEMIES.HEALTH_BAR
local STYLE = GameConfig.HUD.GENERATOR_BILLBOARD.STYLE

-- Due times are sums of config seconds; a little slack stops float rounding from leaving
-- a tween just past the advance target.
local function settle(seconds: number): ()
	advance(seconds + 0.001)
end

local function near(actual: number, expected: number): boolean
	return math.abs(actual - expected) < 0.0001
end

-- Engine doubles for the controller's services.
local localPlayer = Instance.new("Player")
local playerGui = Instance.new("PlayerGui")
playerGui.Parent = localPlayer
localPlayer.WaitForChild = function(_self: any, name: string): any
	assert(name == "PlayerGui", "Only PlayerGui is awaited")
	return playerGui
end
local camera = Instance.new("Camera")
camera.CFrame = { Position = vector3(0, 0, 0) }
camera.ViewportSize = vector2(1920, 1080)
local workspaceDouble = Instance.new("Workspace")
workspaceDouble.CurrentCamera = camera

local tagged: { any } = {}
local CollectionService: any = { added = makeSignal(), removed = makeSignal() }
function CollectionService:GetTagged(tag: string): { any }
	assert(tag == "Enemy", "Bars follow the Enemy tag")
	return table.clone(tagged)
end
function CollectionService:GetInstanceAddedSignal(_tag: string): any
	return self.added
end
function CollectionService:GetInstanceRemovedSignal(_tag: string): any
	return self.removed
end

local hudVisible = true
local HUDController: any = { Changed = makeSignal() }
function HUDController.IsVisible(): boolean
	return hudVisible
end
local function setHud(visible: boolean): ()
	hudVisible = visible
	HUDController.Changed:Fire()
end
-- The poll loop (Start) runs on task.wait; HUD Changed drives the same refresh here.
local function refresh(): ()
	HUDController.Changed:Fire()
end

local function moduleToken(path: string): any
	return setmetatable({ _path = path }, {
		__index = function(_self: any, key: string): any
			return moduleToken(key)
		end,
	})
end
local services: any = {
	CollectionService = CollectionService,
	Players = { LocalPlayer = localPlayer },
	ReplicatedStorage = moduleToken("ReplicatedStorage"),
	TweenService = TweenService,
	Workspace = workspaceDouble,
}
local function loadSource(name: string, env: any): any
	local chunk = assert(loadstring(sources[name], name))
	setfenv(chunk, env)
	return chunk()
end
local baseEnv: any = {
	Instance = Instance,
	Enum = Enum,
	Vector2 = Vector2,
	Vector3 = Vector3,
	UDim = UDim,
	UDim2 = UDim2,
	Font = Font,
	TweenInfo = TweenInfo,
	task = task,
}
local Rules = loadSource("EnemyHealthBarRules", setmetatable({}, { __index = getfenv() }))
local modules: any = {
	EnemyHealthBarRules = Rules,
	GameConfig = GameConfig,
	HUDConfig = { MOTION = { REDUCED_MOTION_ATTRIBUTE = "ReducedHudMotion" } },
	ResponsiveUIRules = {
		GetPhoneHudScale = function(size: any): number
			return if math.min(size.X, size.Y) <= 500 then 1.3 else 1
		end,
	},
	HUDController = HUDController,
}
local controllerEnv: any = setmetatable({
	game = {
		GetService = function(_self: any, name: string): any
			return assert(services[name], "Unexpected service " .. name)
		end,
	},
	script = moduleToken("script"),
	require = function(token: any): any
		return assert(modules[token._path], "Unexpected require " .. tostring(token._path))
	end,
}, { __index = setmetatable(baseEnv, { __index = getfenv() }) })
modules.WorldHealthBar = loadSource("WorldHealthBar", controllerEnv)
local Controller = loadSource("EnemyHealthBarController", controllerEnv)

-- Enemy doubles: Model, Humanoid with health signals, and BaseParts.
local function part(name: string, position: any, size: any): any
	local instance = Instance.new("BasePart")
	instance.Name = name
	instance.Position = position
	instance.Size = size
	return instance
end
local function humanoid(health: number, maxHealth: number): any
	local instance = Instance.new("Humanoid")
	instance.Health = health
	instance.MaxHealth = maxHealth
	instance.HealthChanged = makeSignal()
	instance.Died = makeSignal()
	return instance
end
local function setHealth(target: any, health: number): ()
	target.Health = health
	target.HealthChanged:Fire(health)
	if health <= 0 then
		target.Died:Fire()
	end
end
local function enemy(enemyType: string, distance: number, options: any?): any
	local opts = options or {}
	local model = Instance.new("Model")
	model.Name = enemyType
	model:SetAttribute("EnemyType", enemyType)
	if opts.displayName ~= false then
		model:SetAttribute("EnemyDisplayName", string.upper(string.gsub(enemyType, "Alien", " ALIEN")))
	end
	model:SetAttribute("EnemyDead", if opts.dead then true else false)
	if opts.root ~= false then
		part("HumanoidRootPart", vector3(distance, 3, 0), vector3(2, 2, 1)).Parent = model
	end
	if opts.head ~= false then
		part("Head", vector3(distance, 6, 0), vector3(1, 1, 1)).Parent = model
	end
	if opts.humanoid ~= false then
		humanoid(opts.health or 150, 150).Parent = model
	end
	return model
end
local function tag(model: any): ()
	table.insert(tagged, model)
	CollectionService.added:Fire(model)
end
local function untag(model: any): ()
	table.remove(tagged, table.find(tagged, model))
	CollectionService.removed:Fire(model)
end
local function barsFor(model: any): any
	for _, gui in playerGui:GetChildren() do
		if gui.ClassName == "BillboardGui" and gui.Adornee and gui.Adornee.Parent == model then
			return gui
		end
	end
	return nil
end
local function barCount(): number
	local count = 0
	for _, gui in playerGui:GetChildren() do
		if gui.ClassName == "BillboardGui" then
			count += 1
		end
	end
	return count
end
local function opacityShown(gui: any): boolean
	return near(gui:FindFirstChild("Plate").BackgroundTransparency, STYLE.BACKING_TRANSPARENCY)
end
local function opacityHidden(gui: any): boolean
	return gui:FindFirstChild("Plate").BackgroundTransparency == 1
		and gui:FindFirstChild("NameLabel").TextTransparency == 1
end
local function fillOf(gui: any): any
	return gui:FindFirstChild("Plate"):FindFirstChild("Track"):FindFirstChild("Fill")
end
local function chipOf(gui: any): any
	return gui:FindFirstChild("Plate"):FindFirstChild("Track"):FindFirstChild("Chip")
end

-- A live Brute and an already-dead opening corpse exist before Init.
local brute = enemy("BruteAlien", 20)
local corpse = enemy("SwordAlien", 10, { dead = true })
table.insert(tagged, brute)
table.insert(tagged, corpse)
Controller.Init()
expect(barCount() == 1, "Init binds the live enemy and skips the dead opening corpse")
local bruteBar = barsFor(brute)
expect(bruteBar ~= nil, "Brute bar adorns its root part")
expect(bruteBar.Name == CONFIG.GUI_NAME and bruteBar.Parent == playerGui, "Bar lives in PlayerGui")
expect(bruteBar.ResetOnSpawn == false, "Bars survive respawns")
expect(bruteBar.AlwaysOnTop == false, "Walls hide the bar")
expect(bruteBar.MaxDistance == CONFIG.MAX_DISTANCE_BACKSTOP_STUDS, "Engine backstop distance")
expect(near(bruteBar.StudsOffsetWorldSpace.Y, 6.5 - 3 + CONFIG.HEIGHT_MARGIN_STUDS), "Bar sits above the head top")
expect(bruteBar:FindFirstChild("NameLabel").Text == "BRUTE ALIEN", "Name label reads EnemyDisplayName")
expect(fillOf(bruteBar).BackgroundColor3 == STYLE.Red, "Fill uses the panel style's red")
expect(bruteBar:FindFirstChild("Plate").BackgroundColor3 == STYLE.BACKING_COLOR, "Plate uses the panel backing")
expect(near(fillOf(bruteBar).Size.X.Scale, 1), "Full health fill")
expect(opacityHidden(bruteBar), "Bar starts transparent")
settle(CONFIG.FADE_SECONDS)
expect(opacityShown(bruteBar), "In-range bar fades in")
expect(near(bruteBar:FindFirstChild("NameLabel").TextStrokeTransparency, CONFIG.LABEL_STROKE_TRANSPARENCY), "Name stroke")
expect(bruteBar.Size.X.Offset == math.max(CONFIG.BAR_SIZE_PIXELS.X, CONFIG.LABEL_SIZE_PIXELS.X), "Desktop width")

-- Damage: the fill tweens down, the chip holds the lost health, then catches up.
local bruteHumanoid = brute:FindFirstChildOfClass("Humanoid")
setHealth(bruteHumanoid, 75)
expect(near(fillOf(bruteBar).Size.X.Scale, 1), "Fill tween has not finished yet")
settle(CONFIG.FILL_TWEEN_SECONDS)
expect(near(fillOf(bruteBar).Size.X.Scale, 0.5), "Fill shows half health")
expect(near(chipOf(bruteBar).Size.X.Scale, 1), "Chip holds the health just lost")
settle(CONFIG.CHIP_DELAY_SECONDS - CONFIG.FILL_TWEEN_SECONDS + CONFIG.CHIP_TWEEN_SECONDS)
expect(near(chipOf(bruteBar).Size.X.Scale, 0.5), "Chip catches up")
setHealth(bruteHumanoid, 60)
settle(CONFIG.CHIP_DELAY_SECONDS * 0.5)
setHealth(bruteHumanoid, 45)
settle(CONFIG.CHIP_DELAY_SECONDS * 0.75)
expect(near(chipOf(bruteBar).Size.X.Scale, 0.5), "A new hit restarts the chip delay")
settle(CONFIG.CHIP_DELAY_SECONDS + CONFIG.CHIP_TWEEN_SECONDS)
expect(near(chipOf(bruteBar).Size.X.Scale, 0.3) and near(fillOf(bruteBar).Size.X.Scale, 0.3), "Chip settles")

-- Reduced motion snaps the fill and chip.
localPlayer:SetAttribute("ReducedHudMotion", true)
setHealth(bruteHumanoid, 30)
expect(near(fillOf(bruteBar).Size.X.Scale, 0.2) and near(chipOf(bruteBar).Size.X.Scale, 0.2), "Reduced motion snaps")
localPlayer:SetAttribute("ReducedHudMotion", false)

-- Distance, with hysteresis.
camera.CFrame = { Position = vector3(20 - CONFIG.MAX_DISTANCE_STUDS - 1, 3, 0) }
refresh()
settle(CONFIG.FADE_SECONDS)
expect(opacityHidden(bruteBar), "Past the max distance the bar fades out")
camera.CFrame = { Position = vector3(20 - CONFIG.MAX_DISTANCE_STUDS + 1, 3, 0) }
refresh()
settle(CONFIG.FADE_SECONDS)
expect(opacityHidden(bruteBar), "Just inside the edge stays hidden (hysteresis)")
camera.CFrame = { Position = vector3(20 - CONFIG.MAX_DISTANCE_STUDS + CONFIG.DISTANCE_HYSTERESIS_STUDS + 1, 3, 0) }
refresh()
settle(CONFIG.FADE_SECONDS)
expect(opacityShown(bruteBar), "Inside the band the bar returns")
camera.CFrame = { Position = vector3(0, 0, 0) }

-- HUD hidden (cinematics, crafting, results) hides every bar; Enabled is never written.
setHud(false)
settle(CONFIG.FADE_SECONDS)
expect(opacityHidden(bruteBar), "Hidden HUD hides the bar")
setHud(true)
settle(CONFIG.FADE_SECONDS)
expect(opacityShown(bruteBar), "Visible HUD shows it again")
expect(rawget(bruteBar._props, "Enabled") == nil, "The controller never writes BillboardGui.Enabled")

-- Phone viewport scales the bar.
camera.ViewportSize = vector2(852, 393)
local width = math.max(CONFIG.BAR_SIZE_PIXELS.X, CONFIG.LABEL_SIZE_PIXELS.X)
expect(near(bruteBar.Size.X.Offset, width * 1.3), "Phone scale enlarges the bar")
local corner = bruteBar:FindFirstChild("Plate"):FindFirstChildOfClass("UICorner")
expect(near(corner.CornerRadius.Offset, CONFIG.CORNER_PIXELS * 1.3), "Phone scale enlarges corners")
camera.ViewportSize = vector2(1920, 1080)
expect(near(bruteBar.Size.X.Offset, width), "Desktop scale returns")

-- Streaming: no root at bind, then one arrives, then it is replaced.
local streamed = enemy("RifleAlien", 15, { root = false })
tag(streamed)
local streamedBar: any = nil
for _, gui in playerGui:GetChildren() do
	if gui.ClassName == "BillboardGui" and gui ~= bruteBar then
		streamedBar = gui
	end
end
expect(streamedBar ~= nil and streamedBar.Adornee == nil, "A rootless enemy gets an unadorned bar")
settle(CONFIG.FADE_SECONDS)
expect(opacityHidden(streamedBar), "No root part, no bar")
local firstRoot = part("HumanoidRootPart", vector3(15, 3, 0), vector3(2, 2, 1))
firstRoot.Parent = streamed
expect(streamedBar.Adornee == firstRoot, "Arriving root part adorns the bar")
settle(CONFIG.FADE_SECONDS)
expect(opacityShown(streamedBar), "Bar shows once the root arrives")
firstRoot.Parent = nil
expect(streamedBar.Adornee == nil and opacityHidden(streamedBar), "Streamed-out root hides the bar at once")
local secondRoot = part("HumanoidRootPart", vector3(15, 3, 0), vector3(2, 2, 1))
secondRoot.Parent = streamed
expect(streamedBar.Adornee == secondRoot, "A replacement root re-adorns the bar")
settle(CONFIG.FADE_SECONDS)
expect(opacityShown(streamedBar), "Bar returns with the replacement root")
local thirdRoot = part("HumanoidRootPart", vector3(15, 3, 0), vector3(2, 2, 1))
thirdRoot.Parent = streamed
expect(streamedBar.Adornee == thirdRoot, "A replacement arriving before the old root leaves takes over")
secondRoot.Parent = nil
expect(streamedBar.Adornee == thirdRoot, "Removing the superseded root keeps the current adornee")
expect(streamedBar:FindFirstChild("NameLabel").Text == "RIFLE ALIEN", "Second type's name")

-- Late humanoid and missing display name fall back cleanly.
local late = enemy("SwordAlien", 12, { humanoid = false, displayName = false, head = false })
tag(late)
local lateBar = barsFor(late)
expect(lateBar:FindFirstChild("NameLabel").Text == "SWORD ALIEN", "Name falls back to the type's displayName")
expect(near(lateBar.StudsOffsetWorldSpace.Y, CONFIG.FALLBACK_HEIGHT_STUDS), "No head uses the fallback height")
settle(CONFIG.FADE_SECONDS)
expect(opacityHidden(lateBar), "No humanoid yet, no bar")
humanoid(75, 75).Parent = late
settle(CONFIG.FADE_SECONDS)
expect(opacityShown(lateBar), "Late humanoid shows the bar")

-- Death: health 0 hides at once, before EnemyDead and the tag swap; untagging destroys it.
setHealth(bruteHumanoid, 0)
expect(opacityHidden(bruteBar), "Health 0 hides the bar without waiting for a fade")
refresh()
settle(CONFIG.FADE_SECONDS)
expect(opacityHidden(bruteBar), "A dead enemy's bar stays hidden")
brute:SetAttribute("EnemyDead", true)
untag(brute)
expect(bruteBar._destroyed == true, "Untagging destroys the bar")
expect(bruteHumanoid.HealthChanged:Count() == 0 and bruteHumanoid.Died:Count() == 0, "Humanoid connections released")
expect(brute.ChildAdded:Count() == 0 and brute.ChildRemoved:Count() == 0, "Model connections released")
expect(brute:GetAttributeChangedSignal("EnemyDead"):Count() == 0, "Attribute connection released")
setHealth(bruteHumanoid, 0)
expect(barsFor(brute) == nil, "No bar comes back for an unbound enemy")

-- EnemyDead true alone hides a live-health enemy.
late:SetAttribute("EnemyDead", true)
expect(opacityHidden(lateBar), "EnemyDead true hides the bar at once")

-- Pending chip jobs and tweens don't touch a destroyed bar.
local streamedHumanoid = streamed:FindFirstChildOfClass("Humanoid")
setHealth(streamedHumanoid, 100)
untag(streamed)
settle(CONFIG.CHIP_DELAY_SECONDS + CONFIG.CHIP_TWEEN_SECONDS + CONFIG.FADE_SECONDS)
expect(streamedBar._destroyed == true, "Untagged mid-tween bar is destroyed")

-- Tagging a corpse later never binds.
tag(enemy("SwordAlien", 5, { health = 0 }))
expect(barCount() == 1, "A tagged enemy at 0 health is skipped")

local billboards = 0
for _, instance in allInstances do
	if instance.ClassName == "BillboardGui" then
		billboards += 1
		expect(rawget(instance._props, "Enabled") == nil, "No bar ever has Enabled written")
	end
end
expect(billboards == 3, "All three bars built here (Brute, streamed, late) were checked for Enabled writes")
print(`PASS {assertions} enemy health bar assertions`)
