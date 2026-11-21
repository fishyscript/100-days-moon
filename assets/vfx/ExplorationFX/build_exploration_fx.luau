--!strict
-- Builds the exploration phase 2 effect templates in ReplicatedStorage.Shared.Assets.VFX
-- (docs/assets/exploration-effects.md): BurrowerRockWisp, BurrowerEruption, BurrowerTrail,
-- BurrowerBulge, NestCoreHit, NestCoreDestroy and LavaTubeVentAir. Run through the Studio MCP
-- `execute_luau` in the game dev place's Edit DataModel. Templates are instances in the place, not
-- scripts, so Rojo doesn't sync them.
--
-- Textures are the raid-landing set already uploaded (docs/assets/test-raid-drop-landing.md).
-- VFXEmit attributes: EmitDelay, EmitCount (a burst), EmitDuration (Rate for that long).
-- BurrowerTrail runs at Rate for EmitDuration (10 s, past BURROWING's dig and longest dive, about 4.2 s) and is ended with the
-- handle's stop(). LavaTubeVentAir is held for minutes, longer than VFXEmit's 30 s cap, so the game
-- clones it and enables its emitters itself; its EmitDuration (25 s) only serves previews.

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")

local function folder(parent: Instance, name: string): Instance
	local found = parent:FindFirstChild(name)
	if found then
		return found
	end
	local made = Instance.new("Folder")
	made.Name = name
	made.Parent = parent
	return made
end

local vfx = folder(folder(shared, "Assets"), "VFX")

local T = {
	Dust = "rbxassetid://81132481843803", -- RegolithDust, 4x4, one-shot
	DustRing = "rbxassetid://138903219197077", -- 4x4, one-shot
	Rocks = "rbxassetid://125243741169540", -- 2x2, random
	SoftDisc = "rbxassetid://99138917142970",
	SkyGlow = "rbxassetid://131050098679151",
	WideGlow = "rbxassetid://129002332518454",
	LensStreak = "rbxassetid://94941864878153",
	ImpactFlash = "rbxassetid://97789049891982",
	Stars = "rbxassetid://120388300738420", -- ImpactStars, 4x4, one-shot
}
local rgb = Color3.fromRGB
-- Regolith
local LIGHT, MID, DARK, SHADOW, BLACK =
	rgb(173, 171, 163), rgb(140, 138, 132), rgb(107, 105, 100), rgb(58, 56, 54), rgb(0, 0, 0)
local GRIT = rgb(78, 75, 71)
-- Nest core
local HOT, CRIMSON, DEEP, RIM = rgb(255, 214, 217), rgb(255, 42, 52), rgb(160, 16, 30), rgb(90, 12, 20)
-- Vent air
local PALE, CYAN, TEAL = rgb(216, 253, 255), rgb(91, 242, 250), rgb(42, 155, 166)
local WHITE = rgb(255, 255, 255)

local function colors(...: any): ColorSequence
	local a = { ... }
	local k = {}
	for i = 1, #a, 2 do
		table.insert(k, ColorSequenceKeypoint.new(a[i], a[i + 1]))
	end
	return ColorSequence.new(k)
end

local function numbers(...: number): NumberSequence
	local a = { ... }
	local k = {}
	for i = 1, #a, 2 do
		table.insert(k, NumberSequenceKeypoint.new(a[i], a[i + 1]))
	end
	return NumberSequence.new(k)
end

-- a constant size with a random spread (each particle draws its own size in value +- envelope)
local function spread(value: number, envelope: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, value, envelope),
		NumberSequenceKeypoint.new(1, value, envelope),
	})
end

local function range(a: number, b: number?): NumberRange
	return NumberRange.new(a, b or a)
end

local function emitter(parent: Instance, name: string, p: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Enabled = false
	e.Rate = 0
	for key, value in p do
		if key ~= "attrs" then
			(e :: any)[key] = value
		end
	end
	for key, value in p.attrs or {} do
		e:SetAttribute(key, value)
	end
	e.Parent = parent
	return e
end

-- flipbook presets for the uploaded sheets
local function dustSheet(p: { [string]: any }): { [string]: any }
	p.Texture = T.Dust
	p.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	p.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	return p
end

local function ringSheet(p: { [string]: any }): { [string]: any }
	p.Texture = T.DustRing
	p.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	p.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	return p
end

local function rockSheet(p: { [string]: any }): { [string]: any }
	p.Texture = T.Rocks
	p.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2
	p.FlipbookMode = Enum.ParticleFlipbookMode.Random
	return p
end

local function starSheet(p: { [string]: any }): { [string]: any }
	p.Texture = T.Stars
	p.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	p.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	return p
end

local function root(model: Model, size: Vector3?): Part
	local part = Instance.new("Part")
	part.Name = "Root"
	part.Size = size or Vector3.one
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.Transparency, part.CastShadow = 1, false
	part.CFrame = CFrame.identity
	part.Parent = model
	model.PrimaryPart = part
	return part
end

local function attachment(parent: Instance, name: string, position: Vector3?): Attachment
	local a = Instance.new("Attachment")
	a.Name = name
	a.Position = position or Vector3.zero
	a.Parent = parent
	return a
end

local function light(parent: Instance, name: string, p: { [string]: any }, attrs: { [string]: any })
	local l = Instance.new("PointLight")
	l.Name = name
	l.Shadows = false
	for key, value in p do
		(l :: any)[key] = value
	end
	for key, value in attrs do
		l:SetAttribute(key, value)
	end
	l.Parent = parent
end

local function newModel(name: string, description: string): Model
	local old = vfx:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("Description", description .. " Brief: docs/assets/exploration-effects.md")
	return model
end

local built = {}
local function finish(model: Model)
	model.Parent = vfx
	local count = 0
	for _, d in model:GetDescendants() do
		if d:IsA("ParticleEmitter") then
			count += 1
		end
	end
	table.insert(built, `{model.Name} ({count} emitters)`)
end

ChangeHistoryService:SetWaypoint("Before building the exploration effects")

-- 1. BurrowerRockWisp: the idle tell. Played at the rock's base on the ground, upright.
do
	local model = newModel(
		"BurrowerRockWisp",
		"Idle tell of a rock hiding a Burrower: a small grey wisp of dust rising at its base and a few grit specks. Repeats every 4-7 s, so it stays small: 6 particles."
	)
	local r = root(model)
	local base = attachment(r, "Base", Vector3.new(0, 0.2, 0))
	emitter(
		base,
		"DustDark",
		dustSheet({
			Lifetime = range(1.4, 1.8),
			Speed = range(1, 2),
			SpreadAngle = Vector2.new(30, 30),
			Drag = 1.5,
			Acceleration = Vector3.new(0, 0.5, 0),
			Rotation = range(0, 360),
			RotSpeed = range(-20, 20),
			Color = ColorSequence.new(DARK),
			LightEmission = 0,
			LightInfluence = 1,
			Size = numbers(0, 1, 1, 2.8),
			Transparency = numbers(0, 0.65, 0.35, 0.55, 1, 1),
			ZOffset = -0.2,
			attrs = { EmitCount = 1 },
		})
	)
	emitter(
		base,
		"DustLight",
		dustSheet({
			Lifetime = range(1.2, 1.6),
			Speed = range(1.5, 3),
			SpreadAngle = Vector2.new(35, 35),
			Drag = 1.5,
			Acceleration = Vector3.new(0, 0.6, 0),
			Rotation = range(0, 360),
			RotSpeed = range(-20, 20),
			Color = ColorSequence.new(LIGHT),
			LightEmission = 0,
			LightInfluence = 1,
			Size = numbers(0, 0.8, 1, 2.4),
			Transparency = numbers(0, 0.55, 0.3, 0.45, 1, 1),
			attrs = { EmitCount = 2, EmitDelay = 0.03 },
		})
	)
	emitter(
		base,
		"Grit",
		rockSheet({
			Lifetime = range(0.6, 0.9),
			Speed = range(3, 6),
			SpreadAngle = Vector2.new(50, 50),
			Drag = 0.35,
			Acceleration = Vector3.new(0, -8, 0),
			Rotation = range(0, 360),
			RotSpeed = range(-200, 200),
			Color = ColorSequence.new(GRIT),
			LightEmission = 0,
			LightInfluence = 1,
			Size = spread(0.2, 0.06),
			attrs = { EmitCount = 3 },
		})
	)
	finish(model)
end

-- 2. BurrowerEruption: the crack-and-debris burst. Played on the ground under the Burrower.
do
	local model = newModel(
		"BurrowerEruption",
		"The ambush: dark cracks radiate on the ground, a dust column bursts up to about 10 studs with rocks thrown out, then a ragged dust ring spreads along the ground to about 14 studs and the haze hangs."
	)
	model:SetAttribute("ImpactTime", 0.05)
	local r = root(model)
	local ground = attachment(r, "Ground", Vector3.new(0, 0.1, 0))
	local column = attachment(r, "Column", Vector3.new(0, 0.6, 0))
	local mid = attachment(r, "Middle", Vector3.new(0, 2.5, 0))
	emitter(ground, "Cracks", {
		Texture = T.LensStreak,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(0, 0),
		Speed = range(0.001),
		Lifetime = range(1.4, 1.8),
		Rotation = range(0, 360),
		Color = ColorSequence.new(BLACK),
		Brightness = 0,
		LightEmission = 0,
		LightInfluence = 0,
		Size = numbers(0, 1, 0.08, 6, 1, 6.5),
		Transparency = numbers(0, 0.15, 0.7, 0.3, 1, 1),
		ZOffset = 0.05,
		attrs = { EmitCount = 5 },
	})
	emitter(mid, "Backing", {
		Texture = T.SoftDisc,
		Speed = range(0.001),
		Lifetime = range(0.6),
		Color = ColorSequence.new(BLACK),
		Brightness = 1,
		LightEmission = 0,
		LightInfluence = 0,
		Size = numbers(0, 4, 0.2, 8, 1, 10),
		Transparency = numbers(0, 0.55, 1, 1),
		ZOffset = -1,
		attrs = { EmitCount = 1, EmitDelay = 0.05 },
	})
	emitter(
		column,
		"ColumnDark",
		dustSheet({
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(22, 22),
			Speed = range(14, 24),
			Drag = 3.5,
			Acceleration = Vector3.new(0, 0.5, 0),
			Lifetime = range(1.6, 2.2),
			Rotation = range(0, 360),
			RotSpeed = range(-25, 25),
			Color = ColorSequence.new(SHADOW),
			LightEmission = 0,
			LightInfluence = 1,
			Size = numbers(0, 2.2, 0.15, 4.2, 1, 7.5),
			Transparency = numbers(0, 0.3, 1, 1.2),
			ZOffset = -0.3,
			attrs = { EmitCount = 3, EmitDelay = 0.05 },
		})
	)
	emitter(
		column,
		"ColumnDust",
		dustSheet({
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(18, 18),
			Speed = range(18, 30),
			Drag = 3.5,
			Acceleration = Vector3.new(0, 0.5, 0),
			Lifetime = range(1.6, 2.2),
			Rotation = range(0, 360),
			RotSpeed = range(-25, 25),
			Color = ColorSequence.new(LIGHT),
			LightEmission = 0,
			LightInfluence = 1,
			Size = numbers(0, 2, 0.15, 4, 1, 7),
			Transparency = numbers(0, 0.2, 0.4, 0.35, 1, 1.15),
			attrs = { EmitCount = 6, EmitDelay = 0.05 },
		})
	)
	emitter(
		column,
		"Rocks",
		rockSheet({
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(40, 40),
			Speed = range(12, 22),
			Drag = 0.35,
			Acceleration = Vector3.new(0, -8, 0),
			Lifetime = range(1.8, 2.6),
			Rotation = range(0, 360),
			RotSpeed = range(-180, 180),
			Color = ColorSequence.new(GRIT),
			LightEmission = 0,
			LightInfluence = 1,
			Size = spread(0.6, 0.3),
			ZOffset = 0.2,
			attrs = { EmitCount = 12, EmitDelay = 0.08 },
		})
	)
	emitter(
		ground,
		"Ring",
		ringSheet({
			Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(0, 0),
			Speed = range(0.001),
			Lifetime = range(1.0),
			Rotation = range(0, 360),
			Color = ColorSequence.new(MID),
			LightEmission = 0,
			LightInfluence = 1,
			Size = numbers(0, 2, 0.35, 11, 1, 14),
			Transparency = numbers(0, 0.25, 0.5, 0.5, 1, 1),
			ZOffset = 0.1,
			attrs = { EmitCount = 1, EmitDelay = 0.1 },
		})
	)
	emitter(
		ground,
		"Skirt",
		dustSheet({
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(80, 80),
			Speed = range(8, 14),
			Drag = 2,
			Acceleration = Vector3.new(0, 0.3, 0),
			Lifetime = range(1.6, 2.4),
			TimeScale = 0.8,
			Rotation = range(0, 360),
			RotSpeed = range(-20, 20),
			Color = ColorSequence.new(MID),
			LightEmission = 0,
			LightInfluence = 1,
			Size = numbers(0, 1.5, 1, 4),
			Transparency = numbers(0, 0.35, 1, 1.1),
			attrs = { EmitCount = 8, EmitDelay = 0.15 },
		})
	)
	finish(model)
end

-- 3. BurrowerTrail: dust churned along the surface while it travels underground. Its root is
-- moved with the Burrower; the dust isn't locked to it, so it hangs behind as a trail.
do
	local model = newModel(
		"BurrowerTrail",
		"Underground travel: low dust humps and flicked grit over a 1.6-stud patch, left hanging behind as the root moves. Runs at Rate for EmitDuration (10 s); end it with stop(). About 20 particles a second."
	)
	local r = root(model, Vector3.new(1.6, 0.2, 1.6))
	local function stream(name: string, p: { [string]: any }, rate: number)
		p.Shape = Enum.ParticleEmitterShape.Box
		p.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		p.EmissionDirection = Enum.NormalId.Top
		p.attrs = { EmitDuration = 10 }
		local e = emitter(r, name, p)
		e.Rate = rate
	end
	stream(
		"HumpsDark",
		dustSheet({
			SpreadAngle = Vector2.new(50, 50),
			Speed = range(1, 2.5),
			Drag = 1.5,
			Acceleration = Vector3.new(0, 0.4, 0),
			Lifetime = range(1.0, 1.4),
			Rotation = range(0, 360),
			RotSpeed = range(-30, 30),
			Color = ColorSequence.new(rgb(92, 89, 85)),
			LightEmission = 0,
			LightInfluence = 1,
			Size = numbers(0, 1.4, 1, 3),
			Transparency = numbers(0, 0.5, 1, 1),
			ZOffset = -0.2,
		}),
		4
	)
	stream(
		"Humps",
		dustSheet({
			SpreadAngle = Vector2.new(55, 55),
			Speed = range(1.5, 3.5),
			Drag = 1.5,
			Acceleration = Vector3.new(0, 0.4, 0),
			Lifetime = range(0.9, 1.3),
			Rotation = range(0, 360),
			RotSpeed = range(-30, 30),
			Color = ColorSequence.new(rgb(158, 156, 149)),
			LightEmission = 0,
			LightInfluence = 1,
			Size = numbers(0, 1.2, 1, 2.8),
			Transparency = numbers(0, 0.45, 1, 1),
		}),
		10
	)
	stream(
		"Grit",
		rockSheet({
			SpreadAngle = Vector2.new(40, 40),
			Speed = range(3, 7),
			Drag = 0.35,
			Acceleration = Vector3.new(0, -8, 0),
			Lifetime = range(0.6, 0.9),
			Rotation = range(0, 360),
			RotSpeed = range(-200, 200),
			Color = ColorSequence.new(GRIT),
			LightEmission = 0,
			LightInfluence = 1,
			Size = spread(0.22, 0.08),
		}),
		6
	)
	finish(model)
end

-- 4. BurrowerBulge: the 1.2 s warning before it surfaces next to a player; the eruption follows.
do
	local model = newModel(
		"BurrowerBulge",
		"The 1.2 s warning before it surfaces: dust pushing up from a 3-stud patch, grit popping, a dark ring and cracks opening on the ground. Play BurrowerEruption at the same spot when it surfaces; the bulge's last dust (to 2.4 s) settles under the eruption."
	)
	local r = root(model, Vector3.new(3, 0.2, 3))
	local ground = attachment(r, "Ground", Vector3.new(0, 0.1, 0))
	local function stream(name: string, p: { [string]: any }, rate: number, duration: number)
		p.Shape = Enum.ParticleEmitterShape.Box
		p.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		p.EmissionDirection = Enum.NormalId.Top
		p.attrs = { EmitDuration = duration }
		local e = emitter(r, name, p)
		e.Rate = rate
	end
	stream(
		"Push",
		dustSheet({
			SpreadAngle = Vector2.new(30, 30),
			Speed = range(1, 3),
			Drag = 1.2,
			Acceleration = Vector3.new(0, 0.5, 0),
			Lifetime = range(0.8, 1.2),
			Rotation = range(0, 360),
			RotSpeed = range(-25, 25),
			Color = ColorSequence.new(LIGHT),
			LightEmission = 0,
			LightInfluence = 1,
			Size = numbers(0, 0.8, 1, 2.2),
			Transparency = numbers(0, 0.5, 1, 1),
		}),
		14,
		1.1
	)
	stream(
		"PushDark",
		dustSheet({
			SpreadAngle = Vector2.new(25, 25),
			Speed = range(0.6, 2),
			Drag = 1.2,
			Acceleration = Vector3.new(0, 0.4, 0),
			Lifetime = range(0.9, 1.3),
			Rotation = range(0, 360),
			RotSpeed = range(-25, 25),
			Color = ColorSequence.new(DARK),
			LightEmission = 0,
			LightInfluence = 1,
			Size = numbers(0, 1, 1, 2.4),
			Transparency = numbers(0, 0.6, 1, 1),
			ZOffset = -0.2,
		}),
		5,
		1.1
	)
	stream(
		"Grit",
		rockSheet({
			SpreadAngle = Vector2.new(35, 35),
			Speed = range(2, 5),
			Drag = 0.35,
			Acceleration = Vector3.new(0, -8, 0),
			Lifetime = range(0.4, 0.7),
			Rotation = range(0, 360),
			RotSpeed = range(-220, 220),
			Color = ColorSequence.new(GRIT),
			LightEmission = 0,
			LightInfluence = 1,
			Size = spread(0.18, 0.06),
		}),
		10,
		1.15
	)
	emitter(
		ground,
		"DarkRing",
		ringSheet({
			Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(0, 0),
			Speed = range(0.001),
			Lifetime = range(1.4),
			Rotation = range(0, 360),
			Color = ColorSequence.new(SHADOW),
			LightEmission = 0,
			LightInfluence = 1,
			Size = numbers(0, 1, 0.85, 5, 1, 5.5),
			Transparency = numbers(0, 0.95, 0.7, 0.45, 1, 1),
			ZOffset = 0.05,
			attrs = { EmitCount = 1 },
		})
	)
	emitter(ground, "Cracks", {
		Texture = T.LensStreak,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(0, 0),
		Speed = range(0.001),
		Lifetime = range(1.3),
		Rotation = range(0, 360),
		Color = ColorSequence.new(BLACK),
		Brightness = 0,
		LightEmission = 0,
		LightInfluence = 0,
		Size = numbers(0, 0, 0.85, 3.5, 1, 3.8),
		Transparency = numbers(0, 0.85, 0.6, 0.35, 1, 1),
		ZOffset = 0.06,
		attrs = { EmitCount = 3, EmitDelay = 0.2 },
	})
	finish(model)
end

-- 5a. NestCoreHit: a hit on the crimson crystal orb. Frequent, so small and short.
do
	local model = newModel(
		"NestCoreHit",
		"A hit on the Nest Core's crystal orb: a crimson flash, impact stars as a colour, black and white stack, crystal streaks and a pulse of glow, with a short light. About a third of a second and 15 particles."
	)
	model:SetAttribute("ImpactTime", 0)
	local r = root(model)
	local c = attachment(r, "Center")
	emitter(c, "Flash", {
		Texture = T.ImpactFlash,
		Speed = range(0.001),
		Lifetime = range(0.07, 0.1),
		Rotation = range(0, 360),
		Color = ColorSequence.new(HOT),
		Brightness = 12,
		LightEmission = 0,
		LightInfluence = 0,
		Size = numbers(0, 1.5, 0.3, 4.5, 1, 5),
		Transparency = numbers(0, 0, 1, 1),
		ZOffset = 3, -- in front of the opaque orb (radius about 2.1)
		attrs = { EmitCount = 1 },
	})
	emitter(c, "Pulse", {
		Texture = T.WideGlow,
		Speed = range(0.001),
		Lifetime = range(0.3),
		Color = ColorSequence.new(CRIMSON),
		Brightness = 2,
		LightEmission = 1,
		LightInfluence = 0,
		Size = numbers(0, 4, 1, 8),
		Transparency = numbers(0, 0.4, 1, 1),
		ZOffset = -0.5,
		attrs = { EmitCount = 1 },
	})
	for _, layer in
		{
			{
				name = "StarsColour",
				color = CRIMSON,
				brightness = 6,
				emission = -1,
				z = 2.6,
				count = 2,
				size = { 2, 4 },
			},
			{ name = "StarsBlack", color = BLACK, brightness = 1, emission = 0, z = 2.75, count = 2, size = { 2, 4 } },
			{ name = "StarsWhite", color = WHITE, brightness = 2, emission = 0, z = 3.2, count = 1, size = { 1, 2 } },
		}
	do
		emitter(
			c,
			layer.name,
			starSheet({
				Speed = range(0.001),
				Lifetime = range(0.1, 0.15),
				Rotation = range(0, 360),
				Color = ColorSequence.new(layer.color),
				Brightness = layer.brightness,
				LightEmission = layer.emission,
				LightInfluence = 0,
				Size = numbers(0, layer.size[1], 1, layer.size[2]),
				Transparency = numbers(0, 0, 1, 0.4),
				ZOffset = layer.z,
				attrs = { EmitCount = layer.count, EmitDelay = 0.03 },
			})
		)
	end
	emitter(c, "Shards", {
		Texture = T.LensStreak,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		SpreadAngle = Vector2.new(180, 180),
		Speed = range(30, 55),
		Drag = 8,
		Lifetime = range(0.18, 0.3),
		Rotation = range(90),
		Color = colors(0, HOT, 1, DEEP),
		Brightness = 8,
		LightEmission = 0,
		LightInfluence = 0,
		Size = numbers(0, 1.2, 1, 0),
		Squash = numbers(0, 2, 1, 1),
		ZOffset = 2.6,
		attrs = { EmitCount = 8, EmitDelay = 0.03 },
	})
	light(c, "HitLight", { Brightness = 6, Range = 12, Color = CRIMSON }, { EmitDuration = 0.3 })
	finish(model)
end

-- 5b. NestCoreDestroy: the Nest's finish. The cup is left empty, so this carries the moment.
-- Played at the core's pivot (the orb's centre, the mound's Core socket); the cup floor is about
-- 4.2 studs below it.
do
	local model = newModel(
		"NestCoreDestroy",
		"The Nest Core's death: its glow implodes into the orb, then a flash, stars, crimson shards and embers burst, a ring runs out along the mound and dark smoke rises from the cup, where a faint red glow fades over about 3 s."
	)
	model:SetAttribute("ImpactTime", 0.25)
	local r = root(model)
	local c = attachment(r, "Center")
	local cup = attachment(r, "Cup", Vector3.new(0, -3.4, 0))
	local rim = attachment(r, "Rim", Vector3.new(0, -3.9, 0))
	emitter(c, "Implode", {
		Texture = T.WideGlow,
		Speed = range(0.001),
		Lifetime = range(0.22),
		Rotation = range(0, 360),
		RotSpeed = range(-400, -300),
		Color = ColorSequence.new(CRIMSON),
		Brightness = 3,
		LightEmission = 1,
		LightInfluence = 0,
		Size = numbers(0, 12, 1, 0),
		Transparency = numbers(0, 0.5, 0.3, 0, 1, 0),
		ZOffset = 2.6, -- the core may still be there for the implosion
		attrs = { EmitCount = 1 },
	})
	emitter(
		c,
		"ImplodeSpikes",
		starSheet({
			Speed = range(0.001),
			Lifetime = range(0.2),
			Rotation = range(0, 360),
			Color = ColorSequence.new(CRIMSON),
			Brightness = 4,
			LightEmission = 0,
			LightInfluence = 0,
			Size = numbers(0, 10, 1, 0),
			Transparency = numbers(0, 0.3, 1, 0),
			ZOffset = 2.8,
			attrs = { EmitCount = 1, EmitDelay = 0.04 },
		})
	)
	emitter(c, "Flash", {
		Texture = T.ImpactFlash,
		Speed = range(0.001),
		Lifetime = range(0.08, 0.12),
		Rotation = range(0, 360),
		Color = ColorSequence.new(HOT),
		Brightness = 25,
		LightEmission = 0,
		LightInfluence = 0,
		Size = numbers(0, 4, 0.25, 16, 1, 18),
		Transparency = numbers(0, 0, 1, 1),
		ZOffset = 3,
		attrs = { EmitCount = 1, EmitDelay = 0.25 },
	})
	for _, layer in
		{
			{
				name = "StarsColour",
				color = CRIMSON,
				brightness = 8,
				emission = -1,
				z = 2.6,
				count = 4,
				size = { 6, 12 },
			},
			{ name = "StarsBlack", color = BLACK, brightness = 1, emission = 0, z = 2.75, count = 4, size = { 6, 12 } },
			{ name = "StarsWhite", color = WHITE, brightness = 2, emission = 0, z = 3.2, count = 2, size = { 3, 6 } },
		}
	do
		emitter(
			c,
			layer.name,
			starSheet({
				Speed = range(0.001),
				Lifetime = range(0.12, 0.18),
				Rotation = range(0, 360),
				Color = ColorSequence.new(layer.color),
				Brightness = layer.brightness,
				LightEmission = layer.emission,
				LightInfluence = 0,
				Size = numbers(0, layer.size[1], 1, layer.size[2]),
				Transparency = numbers(0, 0, 1, 0.4),
				ZOffset = layer.z,
				attrs = { EmitCount = layer.count, EmitDelay = 0.28 },
			})
		)
	end
	emitter(c, "Streaks", {
		Texture = T.LensStreak,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		SpreadAngle = Vector2.new(180, 180),
		Speed = range(70, 140),
		Drag = 10,
		Lifetime = range(0.2, 0.35),
		Rotation = range(90),
		Color = colors(0, HOT, 1, DEEP),
		Brightness = 12,
		LightEmission = 0,
		LightInfluence = 0,
		Size = numbers(0, 2, 1, 0),
		Squash = numbers(0, 3, 1, 1),
		ZOffset = 2.6,
		attrs = { EmitCount = 14, EmitDelay = 0.28 },
	})
	emitter(
		c,
		"Shards",
		rockSheet({
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(75, 75),
			Speed = range(20, 34),
			Drag = 0.4,
			Acceleration = Vector3.new(0, -8, 0),
			Lifetime = range(1.6, 2.4),
			Rotation = range(0, 360),
			RotSpeed = range(-200, 200),
			Color = colors(0, CRIMSON, 0.3, DEEP, 1, RIM),
			Brightness = 3,
			LightEmission = 0.3,
			LightInfluence = 0,
			Size = spread(0.7, 0.3),
			ZOffset = 0.5,
			attrs = { EmitCount = 14, EmitDelay = 0.28 },
		})
	)
	emitter(c, "Embers", {
		Texture = T.SkyGlow,
		SpreadAngle = Vector2.new(180, 180),
		Speed = range(10, 40),
		Drag = 3,
		Acceleration = Vector3.new(0, 1, 0),
		Lifetime = range(1.2, 2.2),
		Color = colors(0, HOT, 0.3, CRIMSON, 1, DEEP),
		Brightness = 4,
		LightEmission = 1,
		LightInfluence = 0,
		Size = numbers(0, 0.5, 1, 0),
		ZOffset = 1,
		attrs = { EmitCount = 24, EmitDelay = 0.3 },
	})
	emitter(
		rim,
		"Ring",
		ringSheet({
			Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(0, 0),
			Speed = range(0.001),
			Lifetime = range(1.2),
			Rotation = range(0, 360),
			Color = colors(0, CRIMSON, 0.3, rgb(140, 50, 56), 1, rgb(102, 97, 92)),
			Brightness = 2,
			LightEmission = 0,
			LightInfluence = 0.5,
			Size = numbers(0, 3, 0.4, 9, 1, 11),
			Transparency = numbers(0, 0.2, 1, 1),
			ZOffset = 0.2,
			attrs = { EmitCount = 1, EmitDelay = 0.3 },
		})
	)
	emitter(
		cup,
		"Smoke",
		dustSheet({
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(25, 25),
			Speed = range(6, 14),
			Drag = 2,
			Acceleration = Vector3.new(0, 1.2, 0),
			Lifetime = range(2.4, 3.2),
			TimeScale = 0.8,
			Rotation = range(0, 360),
			RotSpeed = range(-20, 20),
			Color = colors(0, rgb(90, 16, 24), 0.4, rgb(64, 52, 52), 1, rgb(46, 44, 43)),
			LightEmission = 0,
			LightInfluence = 0.6,
			Size = numbers(0, 3, 1, 9),
			Transparency = numbers(0, 0.25, 1, 1.1),
			ZOffset = -0.3,
			attrs = { EmitCount = 8, EmitDelay = 0.32 },
		})
	)
	emitter(cup, "Residue", {
		Texture = T.WideGlow,
		Speed = range(0.001),
		Lifetime = range(3),
		Color = ColorSequence.new(CRIMSON),
		Brightness = 1.5,
		LightEmission = 1,
		LightInfluence = 0,
		Size = numbers(0, 4, 1, 3),
		Transparency = numbers(0, 0.3, 0.5, 0.6, 1, 1),
		ZOffset = 0.5, -- a negative offset sinks it into the cup's walls
		attrs = { EmitCount = 1, EmitDelay = 0.35 },
	})
	light(c, "BurstLight", { Brightness = 14, Range = 24, Color = CRIMSON }, { EmitDelay = 0.25, EmitDuration = 1.2 })
	light(cup, "ResidueLight", { Brightness = 3, Range = 10, Color = CRIMSON }, { EmitDelay = 0.4, EmitDuration = 2.8 })
	finish(model)
end

-- 6. LavaTubeVentAir: faint air leaking from the glowing crack. The root is the crack's box (place
-- it at VentGlow's CFrame); the streams fill it and blow toward its front (-Z), into the chamber.
do
	local model = newModel(
		"LavaTubeVentAir",
		"Air leaking from the Lava Tube's vent crack: pale cyan wisps drifting out and up, tiny glints and a soft glow held on the crack. A held effect: clone it to VentGlow and set each emitter's Enabled to true, then turn them off once the air is used; VFXEmit.play shows a 25 s preview only (MAX_EFFECT_SECONDS is 30). About 8 particles a second."
	)
	local r = root(model, Vector3.new(0.84, 7.4, 0.14))
	local function stream(name: string, p: { [string]: any }, rate: number)
		p.Shape = Enum.ParticleEmitterShape.Box
		p.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		p.EmissionDirection = Enum.NormalId.Front
		-- Under VFXEmit's MAX_EFFECT_SECONDS (30) with the 3 s lifetimes, so play() previews it whole.
		p.attrs = { EmitDuration = 25 }
		local e = emitter(r, name, p)
		e.Rate = rate
	end
	stream("CrackGlow", {
		Texture = T.WideGlow,
		Speed = range(0.001),
		LockedToPart = true,
		Lifetime = range(2.5, 3),
		Color = ColorSequence.new(CYAN),
		Brightness = 0.6,
		LightEmission = 1,
		LightInfluence = 0,
		Size = numbers(0, 2.4, 1, 2.8),
		Transparency = numbers(0, 1, 0.3, 0.82, 0.7, 0.82, 1, 1),
		ZOffset = 0.5, -- a negative offset sinks it into the end wall
	}, 1)
	stream(
		"Wisps",
		dustSheet({
			SpreadAngle = Vector2.new(25, 25),
			Speed = range(0.6, 1.4),
			Drag = 0.8,
			Acceleration = Vector3.new(0, 0.25, 0),
			Lifetime = range(2.2, 3),
			Rotation = range(0, 360),
			RotSpeed = range(-15, 15),
			Color = colors(0, PALE, 1, TEAL),
			Brightness = 1.2,
			LightEmission = 0.6,
			LightInfluence = 0,
			Size = numbers(0, 0.8, 1, 3.2),
			Transparency = numbers(0, 1, 0.2, 0.75, 1, 1),
		}),
		4
	)
	stream("Glints", {
		Texture = T.SkyGlow,
		SpreadAngle = Vector2.new(35, 35),
		Speed = range(0.5, 1.2),
		Acceleration = Vector3.new(0, 0.2, 0),
		Lifetime = range(1.5, 2.5),
		Color = ColorSequence.new(CYAN),
		Brightness = 3,
		LightEmission = 1,
		LightInfluence = 0,
		Size = numbers(0, 0.12, 0.5, 0.2, 1, 0),
		ZOffset = 0.2,
	}, 3)
	finish(model)
end

ChangeHistoryService:SetWaypoint("Built the exploration effects")
return "BUILT " .. table.concat(built, ", ")
