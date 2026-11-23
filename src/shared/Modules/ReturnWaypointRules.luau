--!strict

-- Pure rules for the way-back-to-base marker (ReturnWaypointController, QA hotfix 5).

local ReturnWaypointRules = {}

export type State = {
	enabled: boolean,
	settingOn: boolean,
	runActive: boolean,
	normalRun: boolean,
	alive: boolean,
	insideShield: boolean,
	distance: number,
}

-- Whether the marker may show at all (before screen placement).
function ReturnWaypointRules.ShouldShow(state: State, hideWithinStuds: number): boolean
	return state.enabled
		and state.settingOn
		and state.runActive
		and state.normalRun
		and state.alive
		and not state.insideShield
		and state.distance == state.distance
		and state.distance > hideWithinStuds
end

export type Placement = {
	visible: boolean,
	position: Vector2,
	-- Degrees, 0 = pointing right, clockwise (GuiObject.Rotation).
	rotation: number,
}

-- Where the marker sits for a target projected to `screenPoint` (WorldToViewportPoint output:
-- X, Y in pixels and Z the depth; Z <= 0 is behind the camera). On screen it sits over the target
-- pointing down, unless the target is near the centre (hidden). Off screen or behind, it sits on
-- the edge (inset by `margin` on each axis) pointing toward the target.
function ReturnWaypointRules.Place(
	screenPoint: Vector3,
	viewport: Vector2,
	margin: Vector2,
	centerHideFraction: number
): Placement
	local center = viewport * 0.5
	local half = Vector2.new(math.max(1, center.X - margin.X), math.max(1, center.Y - margin.Y))
	local delta = Vector2.new(screenPoint.X, screenPoint.Y) - center
	local behind = screenPoint.Z <= 0
	if behind then
		-- A point behind the camera projects mirrored through the centre.
		delta = -delta
		if delta.Magnitude < 0.001 then
			delta = Vector2.new(0, 1)
		end
	end
	local inside = not behind and math.abs(delta.X) <= half.X and math.abs(delta.Y) <= half.Y
	if inside then
		local normalized = Vector2.new(delta.X / math.max(1, center.X), delta.Y / math.max(1, center.Y))
		if normalized.Magnitude <= centerHideFraction then
			return { visible = false, position = center, rotation = 90 }
		end
		return { visible = true, position = center + delta, rotation = 90 }
	end
	local scale = math.min(
		if math.abs(delta.X) > 0.001 then half.X / math.abs(delta.X) else math.huge,
		if math.abs(delta.Y) > 0.001 then half.Y / math.abs(delta.Y) else math.huge
	)
	if scale == math.huge then
		scale = 1
	end
	return {
		visible = true,
		position = center + delta * scale,
		rotation = math.deg(math.atan2(delta.Y, delta.X)),
	}
end

return table.freeze(ReturnWaypointRules)
