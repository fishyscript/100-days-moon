--!strict

-- Dash layout for the tutorial's ground trail (docs/specs/tutorial-overhaul.md, Part 1).
-- Dashes sit at fixed distances from the target, so they stay put on the ground while the
-- player walks along the line; only the dashes at the two ends appear and disappear, and
-- those fade over TRAIL_EDGE_FADE_STUDS so the trail can follow the player every frame.

export type Style = {
	TRAIL_MIN_DISTANCE_STUDS: number,
	TRAIL_SEGMENT_STUDS: number,
	TRAIL_MAX_SEGMENTS: number,
	TRAIL_TRANSPARENCY: number,
	TRAIL_START_OFFSET_STUDS: number,
	TRAIL_END_CLEARANCE_STUDS: number,
	TRAIL_FADE_STUDS: number,
	TRAIL_EDGE_FADE_STUDS: number,
}

local GuidanceTrailRules = {}

local function finite(value: number): boolean
	return value == value and math.abs(value) ~= math.huge
end

-- `distance` is the flat distance from the player to the target's centre, and `footprint`
-- the target's flat half-extent. Fills `distances` (studs from the target's centre to each
-- dash's near end, the dash nearest the player first) and `transparencies`, and returns how
-- many dashes to show. The caller owns and reuses both tables.
function GuidanceTrailRules.Layout(
	distance: number,
	footprint: number,
	style: Style,
	distances: { number },
	transparencies: { number }
): number
	if not finite(distance) or not finite(footprint) or distance <= style.TRAIL_MIN_DISTANCE_STUDS then
		return 0
	end
	local nearest = math.max(0, footprint) + style.TRAIL_END_CLEARANCE_STUDS
	local farthest = distance - style.TRAIL_START_OFFSET_STUDS
	local spacing = style.TRAIL_SEGMENT_STUDS
	if farthest < nearest or spacing <= 0 or style.TRAIL_MAX_SEGMENTS < 1 then
		return 0
	end
	local lastIndex = math.floor((farthest - nearest) / spacing)
	local firstIndex = math.max(0, lastIndex - style.TRAIL_MAX_SEGMENTS + 1)
	local fadeStuds = math.max(0.001, style.TRAIL_FADE_STUDS)
	local edgeFadeStuds = math.max(0.001, style.TRAIL_EDGE_FADE_STUDS)
	-- How far the player's end has moved past the newest dash. It fades that dash in as the
	-- player walks away (out as they walk on), and when the trail is capped it fades the
	-- far-end dash out by the same amount, so the swap at either end is invisible.
	local enter = math.clamp((farthest - (nearest + lastIndex * spacing)) / edgeFadeStuds, 0, 1)
	local capped = firstIndex > 0
	local count = 0
	for index = lastIndex, firstIndex, -1 do
		local fromTarget = nearest + index * spacing
		local opacity = math.clamp((fromTarget - nearest) / fadeStuds, 0, 1)
		if index == lastIndex then
			opacity = math.min(opacity, enter)
		end
		if capped and index == firstIndex then
			opacity = math.min(opacity, 1 - enter)
		end
		count += 1
		distances[count] = fromTarget
		transparencies[count] = if opacity >= 1
			then style.TRAIL_TRANSPARENCY
			else math.min(1, style.TRAIL_TRANSPARENCY + (1 - style.TRAIL_TRANSPARENCY) * (1 - opacity))
	end
	return count
end

return table.freeze(GuidanceTrailRules)
