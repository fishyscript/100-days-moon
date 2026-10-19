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

function LoadingTimeline.Percent(progress: number): number
	return math.clamp(math.floor(progress * 100), 0, 100)
end

function LoadingTimeline.StatusText(config: any, progress: number): string
	local percent = LoadingTimeline.Percent(progress)
	return string.format(
		config.STATUS_FORMAT,
		if percent >= 100 then config.STATUS_READY_TEXT else config.STATUS_LOADING_TEXT,
		percent
	)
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
