--!strict
-- Builds ReplicatedStorage.Shared.Assets.VFX.MeteorImpact from RaidLanding (docs/assets/meteor-shower-vfx.md).
-- Run through the Studio MCP `execute_luau` in the game dev place's Edit DataModel. Effect templates
-- are instances in the place, not scripts, so this is not synced by Rojo; it is kept here to rebuild.

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local vfx = game.ReplicatedStorage.Shared.Assets.VFX
local source = vfx.RaidLanding

local IMPACT_SCALE = 0.42 -- raid ring ~66 studs -> ~28, against a 20-stud damage circle
local STREAK_SECONDS = 0.45
local STREAK_START = CFrame.new(26, 72, 10)
local RAID_STREAK_DELAY = 0.95
local RAID_IMPACT_TIME = 1.18
-- Red-leaning: the place's cyan ColorCorrection (#a2e9ff) turns orange into yellow-green.
local TINT, TINT_BLEND = Color3.fromRGB(255, 58, 22), 0.85
-- Matter keeps the raid landing's regolith colours.
local MATTER = {
	ColumnDust = true,
	ColumnDark = true,
	HangHaze = true,
	Skirt = true,
	RingDust = true,
	Debris = true,
	ScatterBlack = true,
	StarsBlack = true,
	Backing = true,
}
-- Dust nearest the fire gets a short red flush at birth.
local FLUSHED = { "ColumnDust", "Skirt" }
local FLUSH_END, FLUSH_MIX = 0.08, 0.6

local old = vfx:FindFirstChild("MeteorImpact")
if old then
	old:Destroy()
end
local effect = source:Clone()
effect.Name = "MeteorImpact"
effect.SkyGatherShell:Destroy()
effect.Root.SkyPoint:Destroy()

local function scaleSequence(sequence: NumberSequence, k: number): NumberSequence
	local keypoints = {}
	for _, p in sequence.Keypoints do
		table.insert(keypoints, NumberSequenceKeypoint.new(p.Time, p.Value * k, p.Envelope * k))
	end
	return NumberSequence.new(keypoints)
end

local function shiftDelay(instance: Instance, seconds: number)
	local delay = instance:GetAttribute("EmitDelay")
	if type(delay) == "number" then
		instance:SetAttribute("EmitDelay", math.max(0, delay + seconds))
	end
end

-- Streak: starts at once, longer and steeper.
local streak = effect.Streak
streak:SetAttribute("EmitDelay", 0)
streak:SetAttribute("Duration", STREAK_SECONDS)
streak.Start.CFrame = STREAK_START
for _, d in streak:GetDescendants() do
	shiftDelay(d, -RAID_STREAK_DELAY)
	if d:GetAttribute("EmitDuration") ~= nil then
		d:SetAttribute("EmitDuration", STREAK_SECONDS + 0.01)
	end
	if d:IsA("ParticleEmitter") then
		d.Size = scaleSequence(d.Size, 0.6)
	end
	if d:IsA("Attachment") and d.Name ~= "Head" and d.Name ~= "Tail" then
		d.Position *= 0.55
	end
end

-- Impact: smaller, at STREAK_SECONDS.
for _, a in effect.Root:GetChildren() do
	if a:IsA("Attachment") then
		a.Position *= IMPACT_SCALE
	end
end
for _, d in effect.Root:GetDescendants() do
	shiftDelay(d, STREAK_SECONDS - RAID_IMPACT_TIME)
	if d:IsA("ParticleEmitter") then
		d.Size = scaleSequence(d.Size, IMPACT_SCALE)
		d.Speed = NumberRange.new(d.Speed.Min * IMPACT_SCALE, d.Speed.Max * IMPACT_SCALE)
		d.Acceleration *= IMPACT_SCALE
	elseif d:IsA("PointLight") or d:IsA("SpotLight") then
		d.Range *= 0.6
	end
end

-- Colour, baked in (MeteorConfig PRESENTATION TINT_BLEND is 0).
local tintHue, tintSaturation = TINT:ToHSV()
local function tint(color: Color3): Color3
	local _, saturation, value = color:ToHSV()
	return color:Lerp(Color3.fromHSV(tintHue, math.max(saturation, tintSaturation), value), TINT_BLEND)
end
local function tintSequence(sequence: ColorSequence): ColorSequence
	local keypoints = {}
	for _, p in sequence.Keypoints do
		table.insert(keypoints, ColorSequenceKeypoint.new(p.Time, tint(p.Value)))
	end
	return ColorSequence.new(keypoints)
end
for _, d in effect:GetDescendants() do
	if d:IsA("ParticleEmitter") and MATTER[d.Name] then
		continue
	end
	if d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") then
		d.Color = tintSequence(d.Color)
	elseif d:IsA("Light") then
		d.Color = tint(d.Color)
	elseif d:IsA("BasePart") and d.Material == Enum.Material.Neon then
		d.Color = tint(d.Color)
	end
end
for _, name in FLUSHED do
	local emitter = effect.Root:FindFirstChild(name, true) :: ParticleEmitter
	local keypoints = emitter.Color.Keypoints
	local list = {
		ColorSequenceKeypoint.new(0, keypoints[1].Value:Lerp(TINT, FLUSH_MIX)),
		ColorSequenceKeypoint.new(FLUSH_END, keypoints[1].Value),
	}
	for _, p in keypoints do
		if p.Time > FLUSH_END then
			table.insert(list, p)
		end
	end
	if list[#list].Time < 1 then
		table.insert(list, ColorSequenceKeypoint.new(1, keypoints[#keypoints].Value))
	end
	emitter.Color = ColorSequence.new(list)
end

effect:SetAttribute("ImpactTime", STREAK_SECONDS)
effect:SetAttribute(
	"Description",
	"Meteor streak and impact for meteor showers, sized for the 10-stud damage circle. Built from RaidLanding by assets/vfx/MeteorRing/build_meteor_impact.luau. Brief: docs/assets/meteor-shower-vfx.md"
)
effect.Parent = vfx
ChangeHistoryService:SetWaypoint("Build MeteorImpact")
return "built " .. effect:GetFullName()
