--!strict

-- The center aim marker and the item tag, drawn on the crosshair overlay proxy that
-- HelmetVisorHUDController keeps on the aim point (screen center, or the mouse while the
-- cursor is free). Not a crosshair: a brush dot marks the center, and a ring opens and
-- slowly breathes around it while it is over something usable.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)

local CONFIG = HUDConfig.RETICLE
local MOTION = CONFIG.MOTION
local TAG = CONFIG.TAG
local Z = CONFIG.Z_OFFSETS
local REDUCED_MOTION_ATTRIBUTE = HUDConfig.MOTION.REDUCED_MOTION_ATTRIBUTE
-- How far the ring opens so its band clears the hit ticks. The ring and the mark scale
-- together, so one ratio holds at every marker size.
local RING_CLEAR_SCALE = math.max(
	1,
	(CONFIG.ART_RADII.HIT_OUTER * CONFIG.MARK_PIXELS / 2 + MOTION.RING_CLEAR.CLEARANCE_PIXELS)
		/ (CONFIG.ART_RADII.RING_INNER * CONFIG.RING_PIXELS / 2)
)

export type TargetState = "None" | "Item" | "Ready" | "Blocked"
export type PulseKind = "Impact" | "Confirm" | "Reject" | "Hit" | "Kill" | "Blocked"
export type Handle = {
	SetTarget: (TargetState, boolean) -> (),
	Pulse: (PulseKind, number) -> (),
	SetTag: (string?, string?) -> (),
	SetTagSuppressed: (boolean) -> (),
	SetTagPlacement: (number, boolean) -> (),
	SetScale: (number) -> (),
	Destroy: () -> (),
}
type Motion = { DURATION: number, STYLE: string, DIRECTION: string }

local NEUTRAL = Color3.fromRGB(CONFIG.TINT.NEUTRAL.R, CONFIG.TINT.NEUTRAL.G, CONFIG.TINT.NEUTRAL.B)
local GOOD = Color3.fromRGB(CONFIG.TINT.GOOD.R, CONFIG.TINT.GOOD.G, CONFIG.TINT.GOOD.B)
local PROBLEM = Color3.fromRGB(CONFIG.TINT.PROBLEM.R, CONFIG.TINT.PROBLEM.G, CONFIG.TINT.PROBLEM.B)
local NAME_FONT = Font.new(TAG.FONT_ASSET, Enum.FontWeight.Heavy)
local KEYS_FONT = Font.new(TAG.FONT_ASSET, Enum.FontWeight.SemiBold)

local function tweenInfo(motion: Motion, repeatCount: number?, reverses: boolean?): TweenInfo
	return TweenInfo.new(
		motion.DURATION,
		(Enum.EasingStyle :: any)[motion.STYLE],
		(Enum.EasingDirection :: any)[motion.DIRECTION],
		repeatCount or 0,
		reverses or false
	)
end

-- Fades use a plain curve; Back easing would overshoot transparency past its target.
local function fadeInfo(motion: Motion): TweenInfo
	return TweenInfo.new(motion.DURATION, Enum.EasingStyle.Quad, (Enum.EasingDirection :: any)[motion.DIRECTION])
end

local function stateColor(state: TargetState): Color3
	return if state == "Ready" then GOOD elseif state == "Blocked" then PROBLEM else NEUTRAL
end

local HUDAimMarker = {}

function HUDAimMarker.Mount(parent: GuiObject, baseZIndex: number): Handle
	local player = Players.LocalPlayer
	local alive = true
	local scale = 1
	local targetState: TargetState = "None"
	local tintGoal = NEUTRAL
	local ringRevision = 0
	local markRevision = 0
	local clearRevision = 0
	local pulseRevision = 0
	local tagRevision = 0
	local tagName: string? = nil
	local tagKeys: string? = nil
	local tagShown = false
	local tagSuppressed = false
	local tagAnchorX = 0.5
	local tagAbove = true
	local active: { [string]: Tween } = {}
	local connections: { RBXScriptConnection } = {}

	local function reduced(): boolean
		return player:GetAttribute(REDUCED_MOTION_ATTRIBUTE) == true
	end

	local function stop(slot: string): ()
		local tween = active[slot]
		if tween then
			tween:Cancel()
			active[slot] = nil
		end
	end

	local function play(slot: string, instance: Instance, info: TweenInfo, goals: { [string]: any }): Tween
		stop(slot)
		local tween = TweenService:Create(instance, info, goals)
		active[slot] = tween
		tween:Play()
		return tween
	end

	local function image(name: string, asset: string, zOffset: number, container: GuiObject): ImageLabel
		local label = Instance.new("ImageLabel")
		label.Name = name
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromScale(0.5, 0.5)
		label.BackgroundTransparency = 1
		label.BorderSizePixel = 0
		label.Image = asset
		label.ImageColor3 = NEUTRAL
		label.ScaleType = Enum.ScaleType.Fit
		label.Active = false
		label.Selectable = false
		label.ZIndex = baseZIndex + zOffset
		label.Parent = container
		return label
	end

	local marker = Instance.new("Frame")
	marker.Name = "AimMarker"
	marker.AnchorPoint = Vector2.new(0.5, 0.5)
	marker.Position = UDim2.fromScale(0.5, 0.5)
	marker.BackgroundTransparency = 1
	marker.BorderSizePixel = 0
	marker.Active = false
	marker.Selectable = false
	marker.ZIndex = baseZIndex
	marker.Parent = parent
	local pulseScale = Instance.new("UIScale")
	pulseScale.Name = "PulseScale"
	pulseScale.Parent = marker

	-- The ring sits in its own holder so opening past a hit mark composes with the ring's
	-- open and breathing scale instead of fighting it.
	local ringClear = Instance.new("Frame")
	ringClear.Name = "RingClear"
	ringClear.AnchorPoint = Vector2.new(0.5, 0.5)
	ringClear.Position = UDim2.fromScale(0.5, 0.5)
	ringClear.Size = UDim2.fromScale(1, 1)
	ringClear.BackgroundTransparency = 1
	ringClear.BorderSizePixel = 0
	ringClear.Active = false
	ringClear.Selectable = false
	ringClear.ZIndex = baseZIndex + Z.RING
	ringClear.Parent = marker
	local clearScale = Instance.new("UIScale")
	clearScale.Parent = ringClear
	local ring = image("Ring", CONFIG.ASSETS.RING, Z.RING, ringClear)
	ring.ImageTransparency = 1
	local ringScale = Instance.new("UIScale")
	ringScale.Scale = MOTION.RING_IN.FROM_SCALE
	ringScale.Parent = ring
	local dot = image("Dot", CONFIG.ASSETS.DOT, Z.DOT, marker)
	local dotScale = Instance.new("UIScale")
	dotScale.Parent = dot
	local mark = image("Mark", CONFIG.ASSETS.MARK_HIT, Z.MARK, marker)
	mark.ImageTransparency = 1

	local tag = Instance.new("Frame")
	tag.Name = "ItemTag"
	tag.BackgroundTransparency = 1
	tag.BorderSizePixel = 0
	tag.Active = false
	tag.Selectable = false
	tag.Visible = false
	tag.ZIndex = baseZIndex + Z.TAG_BACKING
	tag.Parent = parent
	local tagScale = Instance.new("UIScale")
	tagScale.Parent = tag
	-- The same dark rounded card as the item info card, so the two read as one family.
	local backing = Instance.new("Frame")
	backing.Name = "Backing"
	backing.BackgroundColor3 = Color3.new(0, 0, 0)
	backing.BackgroundTransparency = 1
	backing.BorderSizePixel = 0
	backing.Size = UDim2.fromScale(1, 1)
	backing.Active = false
	backing.Selectable = false
	backing.ZIndex = baseZIndex + Z.TAG_BACKING
	backing.Parent = tag
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, TAG.CORNER_PIXELS)
	corner.Parent = backing

	local function text(name: string, font: Font): TextLabel
		local label = Instance.new("TextLabel")
		label.Name = name
		label.AnchorPoint = Vector2.new(0.5, 0)
		label.BackgroundTransparency = 1
		label.BorderSizePixel = 0
		label.FontFace = font
		label.Text = ""
		label.TextColor3 = NEUTRAL
		label.TextTransparency = 1
		label.TextScaled = false
		label.TextWrapped = false
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.Active = false
		label.Selectable = false
		label.ZIndex = baseZIndex + Z.TAG_TEXT
		label.Parent = tag
		return label
	end
	local nameLabel = text("NameT", NAME_FONT)
	local keysLabel = text("KeysT", KEYS_FONT)

	-- The tag hugs its text. TextBounds settles a frame after a text change, so this also
	-- runs from its change signal.
	local function layoutTag(): ()
		local nameSize = math.floor(TAG.NAME_TEXT_SIZE * scale + 0.5)
		local keysSize = math.floor(TAG.KEYS_TEXT_SIZE * scale + 0.5)
		local hasKeys = tagKeys ~= nil
		local gap = TAG.LINE_GAP_PIXELS * scale
		local paddingX, paddingY = TAG.PADDING_X_PIXELS * scale, TAG.PADDING_Y_PIXELS * scale
		nameLabel.TextSize = nameSize
		keysLabel.TextSize = keysSize
		keysLabel.Visible = hasKeys
		local width = math.max(nameLabel.TextBounds.X, if hasKeys then keysLabel.TextBounds.X else 0)
		local height = nameSize + (if hasKeys then gap + keysSize else 0)
		tag.Size = UDim2.fromOffset(width + 2 * paddingX, height + 2 * paddingY)
		nameLabel.Size = UDim2.new(1, 0, 0, nameSize)
		nameLabel.Position = UDim2.new(0.5, 0, 0, paddingY)
		keysLabel.Size = UDim2.new(1, 0, 0, keysSize)
		keysLabel.Position = UDim2.new(0.5, 0, 0, paddingY + nameSize + gap)
		local offset = CONFIG.RING_PIXELS * scale / 2 + TAG.OFFSET_PIXELS * scale
		tag.AnchorPoint = Vector2.new(tagAnchorX, if tagAbove then 1 else 0)
		tag.Position = UDim2.new(0.5, 0, 0.5, if tagAbove then -offset else offset)
	end
	table.insert(connections, nameLabel:GetPropertyChangedSignal("TextBounds"):Connect(layoutTag))
	table.insert(connections, keysLabel:GetPropertyChangedSignal("TextBounds"):Connect(layoutTag))

	local function fadeTag(shown: boolean, animate: boolean): ()
		local backingGoal = if shown then TAG.BACKING_TRANSPARENCY else 1
		local nameGoal = if shown then 0 else 1
		local keysGoal = if shown then TAG.KEYS_TRANSPARENCY else 1
		if not animate then
			stop("tagBacking")
			stop("tagName")
			stop("tagKeys")
			backing.BackgroundTransparency = backingGoal
			nameLabel.TextTransparency = nameGoal
			keysLabel.TextTransparency = keysGoal
			return
		end
		local info = fadeInfo(if shown then MOTION.TAG_IN else MOTION.TAG_OUT)
		play("tagBacking", backing, info, { BackgroundTransparency = backingGoal })
		play("tagName", nameLabel, info, { TextTransparency = nameGoal })
		play("tagKeys", keysLabel, info, { TextTransparency = keysGoal })
	end

	local function applyTag(textChanged: boolean): ()
		local name = tagName
		local animate = not reduced()
		if name ~= nil and not tagSuppressed then
			nameLabel.Text = name
			keysLabel.Text = tagKeys or ""
			layoutTag()
			if not tagShown then
				tagShown = true
				tagRevision += 1
				tag.Visible = true
				if animate then
					tagScale.Scale = MOTION.TAG_IN.FROM_SCALE
					play("tagScale", tagScale, tweenInfo(MOTION.TAG_IN), { Scale = 1 })
				else
					stop("tagScale")
					tagScale.Scale = 1
				end
				fadeTag(true, animate)
			elseif textChanged and animate then
				tagScale.Scale = MOTION.TAG_BUMP.FROM_SCALE
				play("tagScale", tagScale, tweenInfo(MOTION.TAG_BUMP), { Scale = 1 })
			end
		elseif tagShown then
			tagShown = false
			tagRevision += 1
			local revision = tagRevision
			fadeTag(false, animate)
			if animate then
				task.delay(MOTION.TAG_OUT.DURATION, function(): ()
					if alive and revision == tagRevision and not tagShown then
						tag.Visible = false
					end
				end)
			else
				tag.Visible = false
			end
		end
	end

	-- Callers re-apply the same state often (hover, crafting refreshes); only a new goal tweens.
	local function tint(color: Color3, animate: boolean): ()
		if color == tintGoal then
			return
		end
		tintGoal = color
		if animate then
			play("dotColor", dot, tweenInfo(MOTION.TINT), { ImageColor3 = color })
			play("ringColor", ring, tweenInfo(MOTION.TINT), { ImageColor3 = color })
		else
			stop("dotColor")
			stop("ringColor")
			dot.ImageColor3 = color
			ring.ImageColor3 = color
		end
	end

	local function openRing(animate: boolean): ()
		ringRevision += 1
		local revision = ringRevision
		if not animate then
			stop("ringFade")
			stop("ringScale")
			stop("dotScale")
			ring.ImageTransparency = 0
			ringScale.Scale = 1
			dotScale.Scale = MOTION.DOT_ON_TARGET_SCALE
			return
		end
		play("ringFade", ring, fadeInfo(MOTION.RING_IN), { ImageTransparency = 0 })
		play("dotScale", dotScale, tweenInfo(MOTION.RING_IN), { Scale = MOTION.DOT_ON_TARGET_SCALE })
		local grow = play("ringScale", ringScale, tweenInfo(MOTION.RING_IN), { Scale = 1 })
		grow.Completed:Once(function(state: Enum.PlaybackState): ()
			if
				alive
				and state == Enum.PlaybackState.Completed
				and revision == ringRevision
				and targetState ~= "None"
				and not reduced()
			then
				-- An engine tween that repeats until the target is lost; no per-frame script work.
				play("ringScale", ringScale, tweenInfo(MOTION.BREATH, -1, true), { Scale = MOTION.BREATH.SCALE })
			end
		end)
	end

	local function closeRing(animate: boolean): ()
		ringRevision += 1
		if not animate then
			stop("ringFade")
			stop("ringScale")
			stop("dotScale")
			ring.ImageTransparency = 1
			ringScale.Scale = MOTION.RING_IN.FROM_SCALE
			dotScale.Scale = 1
			return
		end
		play("ringFade", ring, fadeInfo(MOTION.RING_OUT), { ImageTransparency = 1 })
		play("ringScale", ringScale, tweenInfo(MOTION.RING_OUT), { Scale = MOTION.RING_IN.FROM_SCALE })
		play("dotScale", dotScale, tweenInfo(MOTION.RING_OUT), { Scale = 1 })
	end

	local function clearRing(animate: boolean): ()
		clearRevision += 1
		local revision = clearRevision
		if not animate then
			stop("ringClear")
			clearScale.Scale = RING_CLEAR_SCALE
			task.delay(MOTION.MARK_FADE.DURATION, function(): ()
				if alive and revision == clearRevision then
					clearScale.Scale = 1
				end
			end)
			return
		end
		local open = play("ringClear", clearScale, tweenInfo(MOTION.RING_CLEAR.OPEN), { Scale = RING_CLEAR_SCALE })
		open.Completed:Once(function(state: Enum.PlaybackState): ()
			if alive and state == Enum.PlaybackState.Completed and revision == clearRevision then
				play("ringClear", clearScale, tweenInfo(MOTION.RING_CLEAR.CLOSE), { Scale = 1 })
			end
		end)
	end

	local function applyScale(): ()
		marker.Size = UDim2.fromOffset(CONFIG.RING_PIXELS * scale, CONFIG.RING_PIXELS * scale)
		ring.Size = UDim2.fromOffset(CONFIG.RING_PIXELS * scale, CONFIG.RING_PIXELS * scale)
		dot.Size = UDim2.fromOffset(CONFIG.DOT_PIXELS * scale, CONFIG.DOT_PIXELS * scale)
		mark.Size = UDim2.fromOffset(CONFIG.MARK_PIXELS * scale, CONFIG.MARK_PIXELS * scale)
		layoutTag()
	end
	applyScale()

	table.insert(
		connections,
		player:GetAttributeChangedSignal(REDUCED_MOTION_ATTRIBUTE):Connect(function(): ()
			if reduced() and targetState ~= "None" then
				openRing(false)
			end
		end)
	)

	local handle: Handle = {
		SetTarget = function(state: TargetState, animate: boolean): ()
			if not alive then
				return
			end
			local wasOpen = targetState ~= "None"
			targetState = state
			local motion = animate and not reduced()
			tint(stateColor(state), motion)
			if state ~= "None" and not wasOpen then
				openRing(motion)
			elseif state == "None" and wasOpen then
				closeRing(motion)
			end
		end,
		-- A short feedback beat: the marker eases out to `peakScale` and back, flashes a tint and,
		-- for hits and refusals, a brush mark. The caller restores the target tint afterwards.
		Pulse = function(kind: PulseKind, peakScale: number): ()
			if not alive then
				return
			end
			local color = if kind == "Confirm" or kind == "Kill"
				then GOOD
				elseif kind == "Reject" or kind == "Blocked" then PROBLEM
				else NEUTRAL
			local markAsset = if kind == "Hit" or kind == "Kill"
				then CONFIG.ASSETS.MARK_HIT
				elseif kind == "Reject" then CONFIG.ASSETS.MARK_REJECTED
				elseif kind == "Blocked" then CONFIG.ASSETS.MARK_BLOCKED
				else nil
			local animate = not reduced()
			tint(color, animate)
			if animate then
				pulseRevision += 1
				local revision = pulseRevision
				local rise = play("pulse", pulseScale, tweenInfo(MOTION.PULSE.RISE), { Scale = peakScale })
				rise.Completed:Once(function(state: Enum.PlaybackState): ()
					if alive and state == Enum.PlaybackState.Completed and revision == pulseRevision then
						play("pulse", pulseScale, tweenInfo(MOTION.PULSE.SETTLE), { Scale = 1 })
					end
				end)
			end
			if markAsset ~= nil then
				markRevision += 1
				local revision = markRevision
				mark.Image = markAsset
				mark.ImageColor3 = color
				mark.ImageTransparency = 0
				if markAsset == CONFIG.ASSETS.MARK_HIT then
					clearRing(animate)
				end
				if animate then
					play("mark", mark, tweenInfo(MOTION.MARK_FADE), { ImageTransparency = 1 })
				else
					stop("mark")
					task.delay(MOTION.MARK_FADE.DURATION, function(): ()
						if alive and revision == markRevision then
							mark.ImageTransparency = 1
						end
					end)
				end
			end
		end,
		SetTag = function(name: string?, keys: string?): ()
			if not alive then
				return
			end
			local nextName = if name ~= nil and name ~= "" then name else nil
			local nextKeys = if keys ~= nil and keys ~= "" then keys else nil
			if nextName == tagName and nextKeys == tagKeys then
				return
			end
			local textChanged = tagName ~= nil and nextName ~= tagName
			tagName, tagKeys = nextName, nextKeys
			applyTag(textChanged)
		end,
		SetTagSuppressed = function(suppressed: boolean): ()
			if not alive or tagSuppressed == suppressed then
				return
			end
			tagSuppressed = suppressed
			applyTag(false)
		end,
		SetTagPlacement = function(anchorX: number, above: boolean): ()
			if not alive or (tagAnchorX == anchorX and tagAbove == above) then
				return
			end
			tagAnchorX, tagAbove = anchorX, above
			layoutTag()
		end,
		SetScale = function(nextScale: number): ()
			if not alive or scale == nextScale then
				return
			end
			scale = nextScale
			applyScale()
		end,
		Destroy = function(): ()
			if not alive then
				return
			end
			alive = false
			for slot in active do
				stop(slot)
			end
			for _, connection in connections do
				connection:Disconnect()
			end
			table.clear(connections)
			marker:Destroy()
			tag:Destroy()
		end,
	}
	return handle
end

return table.freeze(HUDAimMarker)
