--!strict

-- Pure layout and timing rules for the Brush Title loading screen, kept apart from the view so
-- they can be checked offline (tools/onboarding/run-loading-screen-tests.mjs).

export type Star = {
	x: number,
	y: number,
	size: number,
	transparency: number,
	twinkle: boolean,
}

local LoadingTimeline = {}

export type ShootingStarPath = {
	startX: number,
	endX: number,
	width: number,
	height: number,
	driftY: number,
}

-- X and drift are slot-relative so an active engine tween follows viewport resizes.
function LoadingTimeline.ShootingStarPath(
	config: any,
	viewportWidth: number,
	scale: number,
	direction: number
): ShootingStarPath
	local shooting = config.SHOOTING_STARS
	local lineWidth = config.TITLE_LINE_WIDTH_PIXELS * scale
	local width = lineWidth * shooting.STREAK_WIDTH_SCALE
	local height = lineWidth / config.TITLE_LINE_ASPECT
	local halfWidth = width / (2 * math.max(1, viewportWidth))
	local left = math.max(shooting.SPAN_MIN_SCALE, halfWidth)
	local right = math.min(shooting.SPAN_MAX_SCALE, 1 - halfWidth)
	return {
		startX = if direction > 0 then left else right,
		endX = if direction > 0 then right else left,
		width = width,
		height = height,
		driftY = shooting.DRIFT_PIXELS * scale / height,
	}
end

function LoadingTimeline.ShootingStarOffset(config: any, index: number): number
	local cycle = config.MOTION.SHOOTING_STAR_TRAVEL.DURATION + config.SHOOTING_STARS.PAUSE_SECONDS
	return if index == 1 then 0 else cycle * config.SHOOTING_STARS.BOTTOM_CYCLE_OFFSET
end

-- Designed at the reference size, floored for phones, and shrunk further on narrow portrait
-- screens so the title never runs off the sides.
function LoadingTimeline.LayoutScale(config: any, viewport: Vector2): number
	if viewport.X <= 0 or viewport.Y <= 0 then
		return 1
	end
	local fit = math.min(
		viewport.X / config.REFERENCE_VIEWPORT_WIDTH_PIXELS,
		viewport.Y / config.REFERENCE_VIEWPORT_HEIGHT_PIXELS
	)
	local scale = math.clamp(fit, config.MIN_LAYOUT_SCALE, config.MAX_LAYOUT_SCALE)
	return math.min(scale, viewport.X / config.FIT_WIDTH_PIXELS)
end

function LoadingTimeline.TextSize(config: any, size: number, scale: number): number
	return math.max(config.MIN_TEXT_SIZE, math.floor(size * scale + 0.5))
end

-- A seeded Park-Miller sequence, so every load shows the same sky.
function LoadingTimeline.Stars(stars: any): { Star }
	local seed = stars.SEED
	local function nextValue(): number
		seed = (seed * 16807) % 2147483647
		return (seed - 1) / 2147483646
	end
	local result: { Star } = {}
	for index = 1, stars.COUNT do
		table.insert(result, {
			x = nextValue(),
			y = nextValue() * stars.SKY_HEIGHT_SCALE,
			size = stars.MIN_PIXELS + nextValue() * (stars.MAX_PIXELS - stars.MIN_PIXELS),
			transparency = stars.MIN_TRANSPARENCY + nextValue() * (stars.MAX_TRANSPARENCY - stars.MIN_TRANSPARENCY),
			twinkle = index % stars.TWINKLE_EVERY == 0,
		})
	end
	return result
end

function LoadingTimeline.NextTip(config: any, index: number): number
	return index % #config.TIPS + 1
end

-- How long the rest of the minimum sequence takes; readiness speeds it up.
function LoadingTimeline.RemainingSequenceSeconds(config: any, progress: number, ready: boolean): number
	local remaining = math.max(0, config.SEQUENCE_PROGRESS_WEIGHT - progress) / config.SEQUENCE_PROGRESS_WEIGHT
	local seconds = remaining * config.SEQUENCE_SECONDS
	return if ready then seconds * config.READY_TIMING_SCALE else seconds
end

export type IntroSnapshot = {
	runState: unknown,
	participant: unknown,
	rejoining: unknown,
	alive: unknown,
	phase: unknown,
	introState: unknown,
}

-- Whether the run intro is still getting ready for this player. The intro starts the moment
-- the loading screen leaves, so the screen holds while this is true. Only a living
-- participant in the opening's Blackout waits; a decided intro (Playing, Off, Finished)
-- or any later phase lets the screen go.
function LoadingTimeline.IsIntroPending(intro: any, opening: any, snapshot: IntroSnapshot): boolean
	if
		snapshot.runState ~= "Active"
		or snapshot.participant ~= true
		or snapshot.rejoining == true
		or snapshot.alive ~= true
	then
		return false
	end
	if snapshot.phase ~= nil and snapshot.phase ~= opening.PHASES.BLACKOUT then
		return false
	end
	local state = snapshot.introState
	return state == nil or state == intro.STATES.IDLE or state == intro.STATES.PENDING
end

function LoadingTimeline.Percent(progress: number): number
	return math.clamp(math.floor(progress * 100), 0, 100)
end

-- An empty label shows the percentage alone.
function LoadingTimeline.StatusText(config: any, progress: number): string
	local percent = LoadingTimeline.Percent(progress)
	local label = if percent >= 100 then config.STATUS_READY_TEXT else config.STATUS_LOADING_TEXT
	if label == "" then
		return string.format(config.STATUS_PERCENT_FORMAT, percent)
	end
	return string.format(config.STATUS_FORMAT, label, percent)
end

-- Hair spaces between letters stand in for letter spacing, which TextLabels don't have.
function LoadingTimeline.Tracked(text: string, hairSpaces: number): string
	local characters: { string } = {}
	for _, codepoint in utf8.codes(text) do
		table.insert(characters, utf8.char(codepoint))
	end
	return table.concat(characters, string.rep(utf8.char(0x200A), hairSpaces))
end

return table.freeze(LoadingTimeline)
