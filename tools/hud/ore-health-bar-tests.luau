--!strict
-- Appended to the shared HUD engine doubles by run-ore-health-bar-tests.mjs. Loads the real
-- OreHealthBarController, WorldHealthBar and EnemyHealthBarRules against tag, camera, aim
-- and ore-node doubles.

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
	ENEMIES = {},
	HUD = { GENERATOR_BILLBOARD = {} },
	MINING = {},
}
-- LOAD_PRODUCTION_CONFIG
local BAR = GameConfig.ENEMIES.HEALTH_BAR
local ORE = GameConfig.MINING.ORE_HEALTH_BAR
local STYLE = GameConfig.HUD.GENERATOR_BILLBOARD.STYLE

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
	assert(tag == "OreNode", "Bars follow the OreNode tag")
	return table.clone(tagged)
end
function CollectionService:GetInstanceAddedSignal(tag: string): any
	assert(tag == "OreNode", "Bars follow the OreNode tag")
	return self.added
end
function CollectionService:GetInstanceRemovedSignal(tag: string): any
	assert(tag == "OreNode", "Bars follow the OreNode tag")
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
local function poll(): ()
	HUDController.Changed:Fire()
end

local aimTarget: any = nil
local targetListeners: { () -> () } = {}
local MiningPresentationController: any = {}
function MiningPresentationController.GetTarget(): any
	return aimTarget
end
function MiningPresentationController.OnTargetChanged(listener: () -> ()): ()
	table.insert(targetListeners, listener)
end
local function aim(model: any): ()
	aimTarget = model
	for _, listener in targetListeners do
		listener()
	end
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
	os = {
		clock = function(): number
			return clockNow
		end,
	},
}
local modules: any = {
	EnemyHealthBarRules = loadSource("EnemyHealthBarRules", setmetatable({}, { __index = getfenv() })),
	GameConfig = GameConfig,
	HUDConfig = { MOTION = { REDUCED_MOTION_ATTRIBUTE = "ReducedHudMotion" } },
	ResponsiveUIRules = {
		GetPhoneHudScale = function(size: any): number
			return if math.min(size.X, size.Y) <= 500 then 1.3 else 1
		end,
	},
	HUDController = HUDController,
	MiningPresentationController = MiningPresentationController,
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
local Controller = loadSource("OreHealthBarController", controllerEnv)

-- Ore node doubles: a Model with OreSpawner's attributes, an invisible collider PrimaryPart
-- that is taller than the drawn rock, and the rock (upright unless tilted axes are given).
local UPRIGHT = { right = vector3(1, 0, 0), up = vector3(0, 1, 0), look = vector3(0, 0, -1) }
local function basePart(name: string, position: any, size: any, axes: any, transparency: number): any
	local instance = Instance.new("BasePart")
	instance.Name = name
	instance.Position = position
	instance.Size = size
	instance.CFrame = { Position = position, RightVector = axes.right, UpVector = axes.up, LookVector = axes.look }
	instance.Transparency = transparency
	return instance
end
local function oreNode(oreType: string, nodeId: string?, x: number, options: any?): any
	local opts = options or {}
	local model = Instance.new("Model")
	model.Name = "OreNode"
	model:SetAttribute("OreType", oreType)
	if nodeId then
		model:SetAttribute("NodeId", nodeId)
	end
	model:SetAttribute("Health", opts.health or 75)
	if opts.maxHealth ~= false then
		model:SetAttribute("MaxHealth", 75)
	end
	model:SetAttribute("Stage", "Large")
	-- Collider top is 1 + 3 = 4; the drawn rock's top is 1.5 + 1.5 = 3.
	local collider = basePart("GameplayCollider", vector3(x, 1, 0), vector3(5, 6, 5), UPRIGHT, 1)
	collider.Parent = model
	model.PrimaryPart = collider
	if opts.rock ~= false then
		local rockSize = opts.rockSize or vector3(4, 3, 4)
		basePart("HostRock", vector3(x, 1.5, 0), rockSize, opts.axes or UPRIGHT, 0).Parent = model
		-- A hidden LOD twin sits higher still; hidden parts never count.
		basePart("MineralFar", vector3(x, 3, 0), vector3(2, 4, 1), UPRIGHT, 1).Parent = model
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
local function hit(model: any, health: number): ()
	model:SetAttribute("Health", health)
end
local function barFor(model: any): any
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

-- Ores exist before Init; none has a bar until it is aimed at or hit.
local coal = oreNode("Coal", "node-1", 8)
local iron = oreNode("Iron", "node-2", 12)
table.insert(tagged, coal)
table.insert(tagged, iron)
Controller.Init()
expect(barCount() == 0, "No ore has a bar until it is aimed at or hit")

-- Aiming builds the bar: alien-bar size and style, ore name, current layer health.
aim(coal)
local coalBar = barFor(coal)
expect(coalBar ~= nil, "Aiming at an ore builds its bar")
expect(coalBar.Name == ORE.GUI_NAME and coalBar.Parent == playerGui, "Bar lives in PlayerGui")
expect(coalBar.Adornee == coal.PrimaryPart, "Bar adorns the node's collider")
expect(coalBar.ResetOnSpawn == false and coalBar.AlwaysOnTop == false, "Same billboard settings as aliens")
expect(coalBar.MaxDistance == ORE.MAX_DISTANCE_BACKSTOP_STUDS, "Ore bars cull at the ore backstop distance")
expect(coalBar:FindFirstChild("NameLabel").Text == "COAL", "Label is the ore name")
expect(near(coalBar.StudsOffsetWorldSpace.Y, 3 - 1 + ORE.HEIGHT_MARGIN_STUDS), "Bar sits above the drawn rock, not the collider")
expect(near(fillOf(coalBar).Size.X.Scale, 1), "Full layer health")
expect(fillOf(coalBar).BackgroundColor3 == STYLE.Red, "Same red fill as the alien bars")
expect(coalBar.Size.X.Offset == math.max(BAR.BAR_SIZE_PIXELS.X, BAR.LABEL_SIZE_PIXELS.X), "Same width as alien bars")
expect(opacityHidden(coalBar), "Bar starts transparent")
settle(BAR.FADE_SECONDS)
expect(opacityShown(coalBar), "Aimed bar fades in")

-- A hit while aimed: the fill drops to the layer's health, the chip holds the loss.
hit(coal, 50)
settle(BAR.FILL_TWEEN_SECONDS)
expect(near(fillOf(coalBar).Size.X.Scale, 50 / 75), "A hit lowers the fill")
expect(near(chipOf(coalBar).Size.X.Scale, 1), "Chip holds the health just lost")

-- Looking away: a recent hit keeps the bar up, then it fades and is released.
aim(nil)
poll()
settle(BAR.FADE_SECONDS)
expect(opacityShown(coalBar), "A recent hit keeps the bar up after the crosshair leaves")
settle(ORE.RECENT_HIT_SECONDS)
poll()
settle(BAR.FADE_SECONDS)
expect(opacityHidden(coalBar), "The bar fades once the hit is older than the window")
settle(ORE.RELEASE_SECONDS)
poll()
expect(coalBar._destroyed == true and barFor(coal) == nil, "A bar hidden long enough is destroyed")
expect(barCount() == 0, "No bars left")

-- Aimed but never hit: looking away fades it at once.
aim(iron)
local ironBar = barFor(iron)
settle(BAR.FADE_SECONDS)
expect(ironBar ~= nil and opacityShown(ironBar), "Second ore shows when aimed")
expect(ironBar:FindFirstChild("NameLabel").Text == "IRON", "Second ore's name")
aim(coal)
local coalBar2 = barFor(coal)
settle(BAR.FADE_SECONDS)
expect(opacityHidden(ironBar), "Without a hit, moving the crosshair off fades the bar")
expect(coalBar2 ~= nil and opacityShown(coalBar2), "The new aim shows its own bar")
aim(nil)
settle(BAR.FADE_SECONDS)
expect(opacityHidden(coalBar2), "No aim, no recent hit, no bar")

-- Someone else's hit, not aimed: the hidden bar comes back at the new health.
hit(iron, 25)
settle(BAR.FADE_SECONDS)
expect(opacityShown(ironBar), "A hit on an ore nobody here aims at shows its bar")
settle(BAR.CHIP_DELAY_SECONDS + BAR.CHIP_TWEEN_SECONDS)
expect(near(fillOf(ironBar).Size.X.Scale, 25 / 75) and near(chipOf(ironBar).Size.X.Scale, 25 / 75), "At 1/3")
settle(ORE.RECENT_HIT_SECONDS + ORE.RELEASE_SECONDS)
poll()
settle(BAR.FADE_SECONDS + ORE.RELEASE_SECONDS)
poll()
expect(barCount() == 0, "Old hits release every bar")

-- Distance, with the alien bars' hysteresis rule.
local far = oreNode("Gold", "node-3", ORE.MAX_DISTANCE_STUDS + 10)
tag(far)
hit(far, 50)
expect(barFor(far) == nil, "A hit past the max distance builds no bar")
camera.CFrame = { Position = vector3(ORE.MAX_DISTANCE_STUDS + 10 - ORE.MAX_DISTANCE_STUDS + 1, 0, 0) }
poll()
expect(barFor(far) == nil, "Just inside the edge stays hidden (hysteresis)")
camera.CFrame = { Position = vector3(20, 0, 0) }
poll()
local farBar = barFor(far)
expect(farBar ~= nil and farBar:FindFirstChild("NameLabel").Text == "GOLD", "Walking closer inside the window shows it")
expect(near(fillOf(farBar).Size.X.Scale, 50 / 75), "A late bar starts at the current health")
camera.CFrame = { Position = vector3(0, 0, 0) }
settle(ORE.RECENT_HIT_SECONDS + ORE.RELEASE_SECONDS)
poll()
settle(ORE.RELEASE_SECONDS)
poll()
expect(barCount() == 0, "Far ore released")

-- HUD hidden (cinematics, crafting, results) hides the bar; Enabled is never written.
aim(coal)
local hudBar = barFor(coal)
settle(BAR.FADE_SECONDS)
setHud(false)
settle(BAR.FADE_SECONDS)
expect(opacityHidden(hudBar), "Hidden HUD hides the bar")
setHud(true)
settle(BAR.FADE_SECONDS)
expect(opacityShown(hudBar), "Visible HUD shows it again")

-- Phone viewport scales live and new bars.
camera.ViewportSize = vector2(852, 393)
local width = math.max(BAR.BAR_SIZE_PIXELS.X, BAR.LABEL_SIZE_PIXELS.X)
expect(near(hudBar.Size.X.Offset, width * 1.3), "Phone scale enlarges a live bar")
aim(iron)
expect(near(barFor(iron).Size.X.Offset, width * 1.3), "A bar built on a phone uses the phone scale")
camera.ViewportSize = vector2(1920, 1080)
expect(near(barFor(iron).Size.X.Offset, width), "Desktop scale returns")
aim(coal)
settle(BAR.FADE_SECONDS)

-- Layer break, next layer tagged before the old model leaves: the bar moves over at once.
hit(coal, 25)
settle(BAR.FILL_TWEEN_SECONDS)
local coalNext = oreNode("Coal", "node-1", 8)
tag(coalNext)
local nextBar = barFor(coalNext)
expect(nextBar ~= nil and opacityShown(nextBar), "The next layer's bar shows at once, without a fade")
expect(near(fillOf(nextBar).Size.X.Scale, 1), "The next layer starts full")
expect(opacityHidden(hudBar), "The old layer's bar hides at once")
untag(coal)
expect(hudBar._destroyed == true, "The old layer's bar is destroyed with its model")
expect(coal.AttributeChanged:Count() == 0, "The old layer's attribute connection is released")
aim(coalNext)
settle(ORE.RECENT_HIT_SECONDS)
poll()
expect(opacityShown(nextBar), "Aimed next layer stays up")

-- Layer break, old model leaves first: the bar still moves over at once.
untag(coalNext)
expect(nextBar._destroyed == true, "Untagging destroys the bar")
local coalThird = oreNode("Coal", "node-1", 8)
tag(coalThird)
local thirdBar = barFor(coalThird)
expect(thirdBar ~= nil and opacityShown(thirdBar), "Old-then-new order also carries the bar over")
aim(coalThird)

-- A one-hit layer break by someone else lowers no Health; the swap itself counts as a hit.
local silver = oreNode("Silver", "node-4", 10)
tag(silver)
untag(silver)
local silverNext = oreNode("Silver", "node-4", 10)
tag(silverNext)
local silverBar = barFor(silverNext)
expect(silverBar ~= nil and opacityHidden(silverBar), "A swap nobody watched fades in rather than popping")
settle(BAR.FADE_SECONDS)
expect(opacityShown(silverBar), "A layer swap counts as a hit")
expect(silverBar:FindFirstChild("NameLabel").Text == "SILVER", "Swap keeps the ore name")
local veridite = oreNode("Veridite", "node-8", 10)
tag(veridite)
local veriditeNext = oreNode("Veridite", "node-8", 10)
tag(veriditeNext)
untag(veridite)
settle(BAR.FADE_SECONDS)
local veriditeBar = barFor(veriditeNext)
expect(veriditeBar ~= nil and opacityShown(veriditeBar), "New-then-old swap nobody watched also counts as a hit")

-- A NodeId that left too long ago is not a layer swap.
local bismuth = oreNode("Bismuth", "node-5", 10)
tag(bismuth)
untag(bismuth)
settle(ORE.HANDOFF_SECONDS)
poll()
local bismuthLater = oreNode("Bismuth", "node-5", 10)
tag(bismuthLater)
expect(barFor(bismuthLater) == nil, "Past the handoff window a new model is just a new ore")

-- Depletion: Health 0 hides at once, then the tag removal destroys the bar.
hit(coalThird, 0)
expect(opacityHidden(thirdBar), "Health 0 hides the bar without a fade")
coalThird:SetAttribute("Stage", "Depleted")
poll()
settle(BAR.FADE_SECONDS)
expect(opacityHidden(thirdBar), "A depleted ore's bar stays hidden")
untag(coalThird)
expect(thirdBar._destroyed == true, "Depleted node's bar destroyed")

-- Bad attributes draw nothing; a node without a NodeId still works.
local broken = oreNode("Iron", "node-6", 10, { maxHealth = false })
tag(broken)
aim(broken)
expect(barFor(broken) == nil, "No MaxHealth, no guessed bar")
local loose = oreNode("Iron", nil, 10)
tag(loose)
aim(loose)
expect(barFor(loose) ~= nil, "A node without NodeId gets a bar keyed by its model")

-- A tilted rock: the bar clears its highest corner.
local tilted = oreNode("Rosalite", "node-7", 10, {
	axes = { right = vector3(0, 1, 0), up = vector3(-1, 0, 0), look = vector3(0, 0, -1) },
	rockSize = vector3(6, 2, 2),
})
tag(tilted)
aim(tilted)
expect(near(barFor(tilted).StudsOffsetWorldSpace.Y, 1.5 + 3 - 1 + ORE.HEIGHT_MARGIN_STUDS), "Tilted rock top")

-- Nothing drawn (still streaming in): the collider's top stands in.
local bare = oreNode("Lunacite", "node-9", 10, { rock = false })
tag(bare)
aim(bare)
expect(near(barFor(bare).StudsOffsetWorldSpace.Y, 4 - 1 + ORE.HEIGHT_MARGIN_STUDS), "Collider top when nothing is drawn")
-- The rock streams in while the bar is up: the next poll measures again.
local bareRock = Instance.new("BasePart")
bareRock.Name = "HostRock"
bareRock.Position = vector3(10, 1.5, 0)
bareRock.Size = vector3(4, 3, 4)
bareRock.CFrame = { Position = bareRock.Position, RightVector = UPRIGHT.right, UpVector = UPRIGHT.up, LookVector = UPRIGHT.look }
bareRock.Transparency = 0
bareRock.Parent = bare
poll()
expect(near(barFor(bare).StudsOffsetWorldSpace.Y, 3 - 1 + ORE.HEIGHT_MARGIN_STUDS), "A late-streamed rock moves the bar down")

-- The collider is missing at bind, then streams in.
local streamed = oreNode("Crimsonite", "node-10", 10)
local streamedCollider = streamed.PrimaryPart
streamed.PrimaryPart = nil
tag(streamed)
aim(streamed)
expect(barFor(streamed) == nil, "No collider yet, no bar")
streamed.PrimaryPart = streamedCollider
poll()
local streamedBar = barFor(streamed)
expect(streamedBar ~= nil and streamedBar.Adornee == streamedCollider, "The poll shows the bar once the collider arrives")

-- A Buried Supplies outcrop breaks in place: it swaps its rock and resets Health and
-- MaxHealth for the next Stage, in OutcropSystem.refresh's order.
local outcrop = oreNode("Buried Supplies", "Outcrop_L1_02", 10, { health = 60 })
outcrop:SetAttribute("MaxHealth", 60)
outcrop:SetAttribute("Stage", "Intact")
tag(outcrop)
hit(outcrop, 30)
local outcropBar = barFor(outcrop)
expect(outcropBar ~= nil and outcropBar:FindFirstChild("NameLabel").Text == "BURIED SUPPLIES", "Outcrop label")
settle(ORE.RECENT_HIT_SECONDS + BAR.FADE_SECONDS)
poll()
settle(BAR.FADE_SECONDS)
expect(opacityHidden(outcropBar), "Outcrop bar fades after its hit window")
outcrop:FindFirstChild("HostRock"):Destroy()
local exposedRock = Instance.new("BasePart")
exposedRock.Name = "HostRock"
exposedRock.Position = vector3(10, 2, 0)
exposedRock.Size = vector3(4, 5, 4)
exposedRock.CFrame = { Position = exposedRock.Position, RightVector = UPRIGHT.right, UpVector = UPRIGHT.up, LookVector = UPRIGHT.look }
exposedRock.Transparency = 0
exposedRock.Parent = outcrop
outcrop:SetAttribute("Stage", "Exposed")
outcrop:SetAttribute("Health", 45)
outcrop:SetAttribute("MaxHealth", 45)
settle(BAR.FADE_SECONDS)
expect(opacityShown(outcropBar), "An in-place break counts as a hit though Health went up")
expect(near(fillOf(outcropBar).Size.X.Scale, 1), "The next stage starts full")
expect(near(outcropBar.StudsOffsetWorldSpace.Y, 4.5 - 1 + ORE.HEIGHT_MARGIN_STUDS), "The bar moves to the new rock's top")
outcrop:SetAttribute("Stage", "Spent")
expect(opacityHidden(outcropBar), "Stage Spent alone hides the bar at once")
outcrop:SetAttribute("Health", 0)
outcrop:SetAttribute("MaxHealth", 0)
expect(opacityHidden(outcropBar), "A spent outcrop's bar stays hidden")
untag(outcrop)
expect(outcropBar._destroyed == true and outcrop.AttributeChanged:Count() == 0, "Spent outcrop bar and connection released")

-- An outcrop that breaks while its bar is still up moves the bar to the new rock at once.
local busyOutcrop = oreNode("Buried Supplies", "Outcrop_L1_03", 10, { health = 60 })
busyOutcrop:SetAttribute("MaxHealth", 60)
busyOutcrop:SetAttribute("Stage", "Intact")
tag(busyOutcrop)
hit(busyOutcrop, 30)
settle(BAR.FADE_SECONDS)
local busyBar = barFor(busyOutcrop)
expect(opacityShown(busyBar), "Busy outcrop bar is up")
busyOutcrop:FindFirstChild("HostRock"):Destroy()
local busyRock = Instance.new("BasePart")
busyRock.Name = "HostRock"
busyRock.Position = vector3(10, 2, 0)
busyRock.Size = vector3(4, 5, 4)
busyRock.CFrame = { Position = busyRock.Position, RightVector = UPRIGHT.right, UpVector = UPRIGHT.up, LookVector = UPRIGHT.look }
busyRock.Transparency = 0
busyRock.Parent = busyOutcrop
busyOutcrop:SetAttribute("Stage", "Exposed")
busyOutcrop:SetAttribute("Health", 45)
busyOutcrop:SetAttribute("MaxHealth", 45)
expect(near(busyBar.StudsOffsetWorldSpace.Y, 4.5 - 1 + ORE.HEIGHT_MARGIN_STUDS), "A shown bar re-measures on a stage change")

local billboards = 0
for _, instance in allInstances do
	if instance.ClassName == "BillboardGui" then
		billboards += 1
		expect(rawget(instance._props, "Enabled") == nil, "No bar ever has Enabled written")
	end
end
expect(billboards >= 10, "Every bar built here was checked for Enabled writes")

print(`PASS {assertions} ore health bar assertions`)
