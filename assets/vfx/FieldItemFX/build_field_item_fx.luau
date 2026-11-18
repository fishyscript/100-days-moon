--!strict
-- Builds the FlareFX, MedGelHealFX and SapperLatchFX templates in
-- ReplicatedStorage.Shared.Assets.VFX (docs/assets/field-items.md#effects). Run through the Studio
-- MCP `execute_luau` in the game dev place's Edit DataModel. Templates are instances in the place,
-- not scripts, so Rojo doesn't sync them; this file rebuilds them.
--
-- Textures are the raid-landing set already uploaded (docs/assets/test-raid-drop-landing.md).
-- Every emitter starts disabled; the controllers enable them. EmitCount marks a one-off burst;
-- PerformanceOptional ones are off in Performance Mode.

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local vfx = game.ReplicatedStorage.Shared.Assets.VFX

local TEXTURES = {
	Flare = "rbxassetid://126954945301712",
	SkyGlow = "rbxassetid://131050098679151",
	WideGlow = "rbxassetid://129002332518454",
	LensStreak = "rbxassetid://94941864878153",
	StreakTrail = "rbxassetid://135278241334869",
	Dust = "rbxassetid://81132481843803",
}

local function colors(...: any): ColorSequence
	local args = { ... }
	local keypoints = {}
	for i = 1, #args, 2 do
		table.insert(keypoints, ColorSequenceKeypoint.new(args[i], args[i + 1]))
	end
	return ColorSequence.new(keypoints)
end

local function numbers(...: number): NumberSequence
	local args = { ... }
	local keypoints = {}
	for i = 1, #args, 2 do
		table.insert(keypoints, NumberSequenceKeypoint.new(args[i], args[i + 1]))
	end
	return NumberSequence.new(keypoints)
end

local function emitter(parent: Instance, name: string, properties: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Enabled = false
	for key, value in properties do
		if key ~= "attrs" then
			(e :: any)[key] = value
		end
	end
	for key, value in properties.attrs or {} do
		e:SetAttribute(key, value)
	end
	e.Parent = parent
	return e
end

local function folder(parent: Instance?, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function attachment(parent: Instance, name: string, position: Vector3?): Attachment
	local a = Instance.new("Attachment")
	a.Name = name
	a.Position = position or Vector3.zero
	a.Parent = parent
	return a
end

local function replace(name: string, template: Instance)
	local old = vfx:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	template.Parent = vfx
end

local rgb = Color3.fromRGB

-- FlareFX: Flight while thrown, Burn once landed. Pink reads mauve under the place's cyan grade,
-- so the burn glow is bright and redder at the core.
do
	local PINK, HOT, DEEP = rgb(255, 120, 150), rgb(255, 228, 236), rgb(194, 24, 91)
	local fx = folder(nil, "FlareFX")
	fx:SetAttribute(
		"Description",
		"Flare look: Flight (trail, sparks) while thrown, Burn (glow, star, spark fountain, smoke) once landed. Mounted on the server's flare part by FieldItemPresentationController. Brief: docs/assets/field-items.md"
	)
	local flight = folder(fx, "Flight")
	local a0 = attachment(flight, "TrailA", Vector3.new(0, 0.2, 0))
	local a1 = attachment(flight, "TrailB", Vector3.new(0, -0.2, 0))
	local trail = Instance.new("Trail")
	trail.Name = "FlightTrail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Texture = TEXTURES.StreakTrail
	trail.TextureMode = Enum.TextureMode.Stretch
	trail.Color = colors(0, HOT, 0.35, PINK, 1, DEEP)
	trail.Transparency = numbers(0, 0, 0.6, 0.4, 1, 1)
	trail.WidthScale = numbers(0, 1, 1, 0.2)
	trail.Lifetime = 0.35
	trail.LightEmission = 1
	trail.Brightness = 5
	trail.FaceCamera = true
	trail.Enabled = false
	trail.Parent = flight
	local head = attachment(flight, "Head")
	emitter(head, "HeadGlow", {
		Texture = TEXTURES.SkyGlow,
		Rate = 24,
		Lifetime = NumberRange.new(0.1, 0.12),
		Speed = NumberRange.new(0.001),
		Size = numbers(0, 2.6, 1, 3),
		Transparency = numbers(0, 0.2, 1, 1),
		Color = colors(0, HOT, 1, PINK),
		LightEmission = 1,
		Brightness = 5,
		LockedToPart = true,
		ZOffset = 0.5,
	})
	emitter(head, "FlightSparks", {
		Texture = TEXTURES.SkyGlow,
		Rate = 50,
		Lifetime = NumberRange.new(0.25, 0.45),
		Speed = NumberRange.new(2, 6),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 3,
		Size = numbers(0, 0.35, 1, 0),
		Color = colors(0, HOT, 0.5, PINK, 1, DEEP),
		LightEmission = 1,
		Brightness = 6,
	})

	local burn = folder(fx, "Burn")
	local core = attachment(burn, "Core", Vector3.new(0, 0.3, 0))
	emitter(core, "BurnGlow", {
		Texture = TEXTURES.WideGlow,
		Rate = 6,
		Lifetime = NumberRange.new(0.5, 0.7),
		Speed = NumberRange.new(0.001),
		Size = numbers(0, 3.5, 1, 5),
		Transparency = numbers(0, 0.45, 1, 1),
		Color = colors(0, rgb(255, 90, 120), 1, rgb(210, 30, 80)),
		LightEmission = 1,
		Brightness = 4,
		LockedToPart = true,
		attrs = { PerformanceOptional = true },
	})
	emitter(core, "BurnStar", {
		Texture = TEXTURES.Flare,
		Rate = 14,
		Lifetime = NumberRange.new(0.12, 0.2),
		Speed = NumberRange.new(0.001),
		Size = numbers(0, 2, 1, 3),
		Transparency = numbers(0, 0.1, 1, 1),
		Rotation = NumberRange.new(-180, 180),
		Color = colors(0, HOT, 1, PINK),
		LightEmission = 1,
		Brightness = 7,
		LockedToPart = true,
		ZOffset = 1,
	})
	emitter(core, "BurnSparks", {
		Texture = TEXTURES.SkyGlow,
		Rate = 24,
		Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(5, 10),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(28, 28),
		Acceleration = Vector3.new(0, -9, 0),
		Drag = 1,
		Size = numbers(0, 0.35, 1, 0),
		Color = colors(0, HOT, 0.4, PINK, 1, DEEP),
		LightEmission = 1,
		Brightness = 6,
	})
	local smoke = emitter(core, "BurnSmoke", {
		Texture = TEXTURES.Dust,
		Rate = 3,
		Lifetime = NumberRange.new(3, 4),
		Speed = NumberRange.new(1.5, 3),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(15, 15),
		Acceleration = Vector3.new(0, 0.6, 0),
		Size = numbers(0, 1, 1, 3.2),
		Transparency = numbers(0, 1, 0.15, 0.72, 1, 1),
		Rotation = NumberRange.new(-180, 180),
		RotSpeed = NumberRange.new(-20, 20),
		Color = colors(0, rgb(140, 110, 118), 0.5, rgb(100, 96, 98), 1, rgb(70, 68, 70)),
		LightEmission = 0,
		LightInfluence = 0.6,
		attrs = { PerformanceOptional = true },
	})
	smoke.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	smoke.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	replace("FlareFX", fx)
end

-- MedGelHealFX: on the healing player's HumanoidRootPart.
do
	local GEL, MINT, DEEP = rgb(96, 224, 142), rgb(207, 255, 224), rgb(30, 122, 69)
	local fx = folder(nil, "MedGelHealFX")
	fx:SetAttribute(
		"Description",
		"Med Gel heal: green motes and sparkles rising from the feet, a glow pool at the start, a soft body glow. Mounted on the healing player's HumanoidRootPart while MedGelHealing is true. Brief: docs/assets/field-items.md"
	)
	local feet = attachment(fx, "Feet", Vector3.new(0, -2.6, 0))
	emitter(feet, "Motes", {
		Texture = TEXTURES.SkyGlow,
		Rate = 14,
		Lifetime = NumberRange.new(1, 1.4),
		Speed = NumberRange.new(3, 5),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(35, 35),
		Acceleration = Vector3.new(0, 1.5, 0),
		Drag = 0.5,
		Size = numbers(0, 0.35, 0.7, 0.25, 1, 0),
		Color = colors(0, MINT, 0.5, GEL, 1, DEEP),
		LightEmission = 1,
		Brightness = 3,
	})
	emitter(feet, "Sparkles", {
		Texture = TEXTURES.Flare,
		Rate = 4,
		Lifetime = NumberRange.new(0.6, 0.9),
		Speed = NumberRange.new(2, 4),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(30, 30),
		Size = numbers(0, 0, 0.3, 0.7, 1, 0),
		Rotation = NumberRange.new(-45, 45),
		Color = colors(0, MINT, 1, GEL),
		LightEmission = 1,
		Brightness = 4,
	})
	emitter(feet, "Pool", {
		Texture = TEXTURES.WideGlow,
		Rate = 0,
		Lifetime = NumberRange.new(0.7),
		Speed = NumberRange.new(0.001),
		EmissionDirection = Enum.NormalId.Top,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Size = numbers(0, 1, 1, 7),
		Transparency = numbers(0, 0.25, 1, 1),
		Color = colors(0, MINT, 1, GEL),
		LightEmission = 1,
		Brightness = 2,
		attrs = { EmitCount = 1 },
	})
	local body = attachment(fx, "Body")
	emitter(body, "BodyGlow", {
		Texture = TEXTURES.WideGlow,
		Rate = 3,
		Lifetime = NumberRange.new(0.8),
		Speed = NumberRange.new(0.001),
		Size = numbers(0, 5, 1, 6),
		Transparency = numbers(0, 0.75, 1, 1),
		Color = colors(0, GEL, 1, DEEP),
		LightEmission = 1,
		Brightness = 1.5,
		LockedToPart = true,
		attrs = { PerformanceOptional = true },
	})
	local light = Instance.new("PointLight")
	light.Name = "HealLight"
	light.Color = GEL
	light.Brightness = 1.5
	light.Range = 8
	light.Shadows = false
	light.Enabled = false
	light:SetAttribute("PerformanceOptional", true)
	light.Parent = body
	replace("MedGelHealFX", fx)
end

-- SapperLatchFX: on a latched Sapper's root part; SapperTellController pulses the light.
do
	local TOXIC, LIME, DEEP = rgb(110, 255, 120), rgb(216, 255, 106), rgb(14, 74, 26)
	local fx = folder(nil, "SapperLatchFX")
	fx:SetAttribute(
		"Description",
		"Latched Sapper tell: a green glow, electric crackle and rising motes on its root part; SapperTellController pulses the light and a Highlight. Brief: docs/assets/field-items.md#sapper-tell"
	)
	local core = attachment(fx, "Core")
	emitter(core, "Glow", {
		Texture = TEXTURES.WideGlow,
		Rate = 4,
		Lifetime = NumberRange.new(0.6),
		Speed = NumberRange.new(0.001),
		Size = numbers(0, 4, 1, 5),
		Transparency = numbers(0, 0.5, 1, 1),
		Color = colors(0, TOXIC, 1, DEEP),
		LightEmission = 1,
		Brightness = 2,
		LockedToPart = true,
	})
	emitter(core, "Crackle", {
		Texture = TEXTURES.LensStreak,
		Rate = 10,
		Lifetime = NumberRange.new(0.08, 0.15),
		Speed = NumberRange.new(0.001),
		Size = numbers(0, 1.2, 1, 2),
		Rotation = NumberRange.new(-180, 180),
		Transparency = numbers(0, 0, 1, 1),
		Color = colors(0, LIME, 1, TOXIC),
		LightEmission = 1,
		Brightness = 5,
		LockedToPart = true,
		ZOffset = 1,
	})
	emitter(core, "Motes", {
		Texture = TEXTURES.SkyGlow,
		Rate = 12,
		Lifetime = NumberRange.new(0.6, 1),
		Speed = NumberRange.new(1, 3),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, 2, 0),
		Size = numbers(0, 0.3, 1, 0),
		Color = colors(0, LIME, 0.5, TOXIC, 1, DEEP),
		LightEmission = 1,
		Brightness = 3,
	})
	local light = Instance.new("PointLight")
	light.Name = "LatchLight"
	light.Color = TOXIC
	light.Brightness = 3
	light.Range = 12
	light.Shadows = false
	light.Parent = core
	replace("SapperLatchFX", fx)
end

ChangeHistoryService:SetWaypoint("Build field item effects")
return "built FlareFX, MedGelHealFX, SapperLatchFX"
