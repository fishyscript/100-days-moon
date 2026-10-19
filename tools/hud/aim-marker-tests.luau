--!strict
-- Production HUDAimMarker against the shared engine doubles (time-controlled tweens).
local localPlayer = Instance.new("Player")
local Color3 = {
	fromRGB = function(r: number, g: number, b: number): any
		return { R = r, G = g, B = b }
	end,
	new = function(r: number, g: number, b: number): any
		return { R = r * 255, G = g * 255, B = b * 255 }
	end,
}
local Font = {
	new = function(asset: string, weight: any): any
		return { asset = asset, weight = weight }
	end,
}
local function token(name: string): any
	return setmetatable({ _path = name }, {
		__index = function(_self: any, key: string): any
			return token(key)
		end,
	})
end
-- The doubles have no text engine; tests set TextBounds by hand.
local function newInstance(class: string): any
	local instance = Instance.new(class)
	if class == "TextLabel" then
		instance.TextBounds = Vector2.new(0, 0)
	end
	return instance
end
local environment: any = setmetatable({
	Instance = { new = newInstance },
	Enum = Enum,
	TweenInfo = TweenInfo,
	UDim = UDim,
	UDim2 = UDim2,
	Vector2 = Vector2,
	Color3 = Color3,
	Font = Font,
	task = task,
	script = token("script"),
	game = {
		GetService = function(_self: any, name: string): any
			if name == "Players" then
				return { LocalPlayer = localPlayer }
			elseif name == "TweenService" then
				return TweenService
			elseif name == "ReplicatedStorage" then
				return token("ReplicatedStorage")
			end
			error("Unexpected service: " .. name)
		end,
	},
}, { __index = getfenv() })
local modules: any = { GameConfig = GameConfig }
environment.require = function(module: any): any
	local name = if type(module) == "string" then module else module._path
	if modules[name] then
		return modules[name]
	end
	local load, message = loadstring(assert(sources[name], "Missing source: " .. name), "@" .. name)
	assert(load, message)
	setfenv(load, environment)
	local value = load()
	modules[name] = value
	return value
end
local Config = environment.require("HUDConfig").RETICLE
local MOTION = Config.MOTION
local TAG = Config.TAG
local AimMarker = environment.require("HUDAimMarker")

local function sameColor(color: any, tint: any): boolean
	return math.abs(color.R - tint.R) < 0.01 and math.abs(color.G - tint.G) < 0.01 and math.abs(color.B - tint.B) < 0.01
end
local function lastTween(instance: any, property: string): any
	for index = #TweenService.created, 1, -1 do
		local tween = TweenService.created[index]
		if tween.instance == instance and tween.props[property] ~= nil and not tween.cancelled then
			return tween
		end
	end
	return nil
end

local parent = Instance.new("Frame")
local Z = 100
local marker = AimMarker.Mount(parent, Z)
local markerFrame = parent:FindFirstChild("AimMarker")
local tag = parent:FindFirstChild("ItemTag")
local dot, ring, mark = markerFrame:FindFirstChild("Dot"), markerFrame:FindFirstChild("Ring", true), markerFrame:FindFirstChild("Mark")
local clearScale = markerFrame:FindFirstChild("RingClear"):FindFirstChildOfClass("UIScale")
local ringScale = ring:FindFirstChildOfClass("UIScale")
local dotScale = dot:FindFirstChildOfClass("UIScale")
local pulseScale = markerFrame:FindFirstChildOfClass("UIScale")
local nameLabel, keysLabel = tag:FindFirstChild("NameT"), tag:FindFirstChild("KeysT")
local backing = tag:FindFirstChild("Backing")
local tagScale = tag:FindFirstChildOfClass("UIScale")

expect(markerFrame ~= nil and tag ~= nil and dot ~= nil and ring ~= nil and mark ~= nil, "Marker parts mount on the proxy")
expect(dot.Image == Config.ASSETS.DOT and ring.Image == Config.ASSETS.RING, "Marker uses the brush dot and ring art")
expect(ring.ImageTransparency == 1 and mark.ImageTransparency == 1, "Ring and marks start hidden")
expect(not tag.Visible, "Tag starts hidden")
expect(dot.Size.X.Offset == Config.DOT_PIXELS and ring.Size.X.Offset == Config.RING_PIXELS, "Base sizes")
expect(
	ring.ZIndex == Z + Config.Z_OFFSETS.RING and dot.ZIndex == Z + Config.Z_OFFSETS.DOT and mark.ZIndex > dot.ZIndex,
	"Dot draws over ring, marks over both"
)
expect(nameLabel.ZIndex > backing.ZIndex, "Tag text draws over its card")

-- Aiming at something opens the ring, then it breathes until the target is lost.
marker.SetTarget("Item", true)
expect(ringScale.Scale == MOTION.RING_IN.FROM_SCALE, "Ring opens from its small scale")
expect(lastTween(ringScale, "Scale").info.EasingStyle == "EasingStyle.Back", "Ring opens with Back easing")
advance(MOTION.RING_IN.DURATION)
expect(ring.ImageTransparency == 0 and ringScale.Scale == 1, "Ring fully open")
expect(dotScale.Scale == MOTION.DOT_ON_TARGET_SCALE, "Dot tucks in while the ring is open")
local breath = lastTween(ringScale, "Scale")
expect(
	breath ~= nil and breath.info.RepeatCount == -1 and breath.info.Reverses and breath.props.Scale == MOTION.BREATH.SCALE,
	"Ring breathes with an engine-repeated tween"
)
local tweensBefore = #TweenService.created
for _ = 1, 5 do
	marker.SetTarget("Item", true)
end
expect(#TweenService.created == tweensBefore, "Re-applying the same target state starts no tweens")
marker.SetTarget("Ready", true)
advance(MOTION.TINT.DURATION)
expect(sameColor(dot.ImageColor3, Config.TINT.GOOD) and sameColor(ring.ImageColor3, Config.TINT.GOOD), "Ready tints green")
expect(not breath.cancelled, "Changing tint keeps the ring breathing")
marker.SetTarget("Blocked", true)
advance(MOTION.TINT.DURATION)
expect(sameColor(ring.ImageColor3, Config.TINT.PROBLEM), "Blocked tints red")
marker.SetTarget("None", true)
expect(breath.cancelled, "Losing the target stops the breathing")
advance(MOTION.RING_OUT.DURATION)
expect(
	ring.ImageTransparency == 1 and ringScale.Scale == MOTION.RING_IN.FROM_SCALE and dotScale.Scale == 1,
	"Ring closes back to the dot"
)
expect(sameColor(dot.ImageColor3, Config.TINT.NEUTRAL), "No target is white")
marker.SetTarget("Item", true)
marker.SetTarget("None", true)
advance(MOTION.RING_IN.DURATION + 1)
for _, tween in TweenService.created do
	if tween.instance == ringScale and tween.info.RepeatCount == -1 then
		expect(tween.cancelled, "A ring closed mid-open never starts breathing")
	end
end

-- Feedback beats: a kick, a tint flash and, for hits and refusals, a brush mark.
marker.Pulse("Hit", 1.12)
expect(pulseScale.Scale == 1 and mark.ImageTransparency == 0 and mark.Image == Config.ASSETS.MARK_HIT, "Hit marks at once")
expect(lastTween(pulseScale, "Scale").info.EasingStyle == "EasingStyle.Sine", "The kick eases instead of snapping")
advance(MOTION.PULSE.RISE.DURATION)
expect(pulseScale.Scale == 1.12, "The kick eases out to its peak")
advance(MOTION.PULSE.SETTLE.DURATION)
expect(pulseScale.Scale == 1, "The kick eases back")
marker.Pulse("Hit", 1.12)
marker.Pulse("Hit", 1.2)
advance(MOTION.PULSE.RISE.DURATION + MOTION.PULSE.SETTLE.DURATION + 0.01)
expect(pulseScale.Scale == 1, "Back-to-back kicks still settle")
advance(MOTION.MARK_FADE.DURATION)
expect(mark.ImageTransparency == 1, "Mark fades out")
marker.Pulse("Reject", 1.12)
expect(mark.Image == Config.ASSETS.MARK_REJECTED and sameColor(mark.ImageColor3, Config.TINT.PROBLEM), "Reject marks red")
marker.Pulse("Blocked", 1.12)
expect(mark.Image == Config.ASSETS.MARK_BLOCKED, "Blocked mark")
advance(1)

-- Hit ticks would cross the ring, so the ring opens just past them and closes as they fade.
local art = Config.ART_RADII
local function ringClearsTicks(): boolean
	local ringInside = art.RING_INNER * Config.RING_PIXELS / 2 * clearScale.Scale
	return ringInside >= art.HIT_OUTER * Config.MARK_PIXELS / 2 + MOTION.RING_CLEAR.CLEARANCE_PIXELS - 1e-6
end
expect(clearScale.Scale == 1 and not ringClearsTicks(), "At rest the ring and the hit ticks share space")
marker.Pulse("Hit", 1.12)
advance(MOTION.RING_CLEAR.OPEN.DURATION)
expect(ringClearsTicks(), "A hit opens the ring past the ticks")
expect(lastTween(clearScale, "Scale").info.EasingStyle == "EasingStyle.Quart", "The ring then closes as the mark fades")
advance(MOTION.RING_CLEAR.CLOSE.DURATION)
expect(clearScale.Scale == 1, "The ring closes back once the mark is gone")
marker.Pulse("Reject", 1.12)
marker.Pulse("Blocked", 1.12)
advance(MOTION.RING_CLEAR.OPEN.DURATION)
expect(clearScale.Scale == 1, "Refusal marks leave the ring where it is")
advance(1)
marker.Pulse("Impact", 1.12)
expect(mark.ImageTransparency == 1, "Mining impacts don't flash a mark")
advance(1)

-- The tag pops in with the name and keys, sized to its text.
marker.SetTag("Pickaxe", "[E] Pick Up   [C] Info")
expect(tag.Visible and nameLabel.Text == "Pickaxe" and keysLabel.Text == "[E] Pick Up   [C] Info", "Tag shows name and keys")
expect(tagScale.Scale == MOTION.TAG_IN.FROM_SCALE, "Tag pops in from its small scale")
nameLabel.TextBounds = Vector2.new(70, 19)
keysLabel.TextBounds = Vector2.new(150, 14)
expect(tag.Size.X.Offset == 150 + 2 * TAG.PADDING_X_PIXELS, "Tag hugs the wider line")
expect(
	tag.Size.Y.Offset == TAG.NAME_TEXT_SIZE + TAG.LINE_GAP_PIXELS + TAG.KEYS_TEXT_SIZE + 2 * TAG.PADDING_Y_PIXELS,
	"Tag height fits both lines"
)
expect(tag.AnchorPoint.Y == 1 and tag.Position.Y.Offset < 0, "Tag sits above the marker")
advance(MOTION.TAG_IN.DURATION)
expect(
	tagScale.Scale == 1
		and nameLabel.TextTransparency == 0
		and keysLabel.TextTransparency == TAG.KEYS_TRANSPARENCY
		and backing.BackgroundTransparency == TAG.BACKING_TRANSPARENCY,
	"Tag settles opaque"
)
marker.SetTag("Pickaxe", nil)
expect(not keysLabel.Visible and tag.Size.X.Offset == 70 + 2 * TAG.PADDING_X_PIXELS, "Touch tag is the name alone")
marker.SetTag("Coal Chunk", nil)
expect(tagScale.Scale == MOTION.TAG_BUMP.FROM_SCALE, "A new name bumps the tag")
advance(MOTION.TAG_BUMP.DURATION)
marker.SetTagPlacement(0, false)
expect(tag.AnchorPoint.X == 0 and tag.AnchorPoint.Y == 0 and tag.Position.Y.Offset > 0, "Tag docks below near the top edge")
marker.SetTagSuppressed(true)
advance(MOTION.TAG_OUT.DURATION)
expect(not tag.Visible, "Suppressed tag hides (the info card shows the name)")
marker.SetTagSuppressed(false)
expect(tag.Visible, "Tag returns after the card closes")
marker.SetTag(nil, nil)
advance(MOTION.TAG_OUT.DURATION)
expect(not tag.Visible and nameLabel.TextTransparency == 1, "No target hides the tag")

marker.SetScale(2)
expect(dot.Size.X.Offset == Config.DOT_PIXELS * 2 and ring.Size.X.Offset == Config.RING_PIXELS * 2, "Desktop scale grows the marker")
expect(nameLabel.TextSize == TAG.NAME_TEXT_SIZE * 2, "Desktop scale grows the tag text")

-- Reduced motion: every change lands at once and nothing breathes.
localPlayer:SetAttribute(HUD_REDUCED_MOTION_ATTRIBUTE, true)
local before = #TweenService.created
marker.SetTarget("Item", true)
marker.SetTag("Battery", "[E] Recharge")
marker.Pulse("Hit", 1.12)
expect(ring.ImageTransparency == 0 and ringScale.Scale == 1 and tag.Visible and tagScale.Scale == 1, "Reduced motion is instant")
expect(pulseScale.Scale == 1, "Reduced motion skips the kick")
expect(ringClearsTicks(), "Reduced motion still keeps the ring off the hit ticks")
for index = before + 1, #TweenService.created do
	expect(TweenService.created[index].info.RepeatCount ~= -1, "Reduced motion never breathes")
end
advance(MOTION.MARK_FADE.DURATION)
expect(mark.ImageTransparency == 1, "Reduced motion still clears the mark")
expect(clearScale.Scale == 1, "Reduced motion closes the ring with the mark")

marker.Destroy()
expect(markerFrame._destroyed and tag._destroyed, "Destroy removes the marker and tag")
marker.SetTarget("Ready", true)
marker.SetTag("Late", nil)
print(string.format("PASS HUD aim marker states, breathing, pulses, tag layout and reduced motion (%d assertions)", assertions))
