--!strict

local RaidLandingRules = {}

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

function RaidLandingRules.GetStartDelay(now: number, dropAt: number, impactTime: number, tolerance: number): number?
	if
		not isFinite(now)
		or not isFinite(dropAt)
		or not isFinite(impactTime)
		or not isFinite(tolerance)
		or impactTime <= 0
	then
		return nil
	end
	local delay = dropAt - impactTime - now
	return if isFinite(delay) and delay >= -tolerance then math.max(0, delay) else nil
end

function RaidLandingRules.IsValidFacing(value: any): boolean
	if typeof(value) ~= "Vector3" then
		return false
	end
	return isFinite(value.X)
		and isFinite(value.Y)
		and isFinite(value.Z)
		and math.abs(value.Y) < 1e-3
		and value.Magnitude >= 0.99
		and value.Magnitude <= 1.01
end

function RaidLandingRules.IsLandingPublish(landingRequested: boolean, groupIndex: number, publishIndex: number): boolean
	return landingRequested and groupIndex == 1 and publishIndex == 1
end

function RaidLandingRules.GetFacing(from: Vector3, toward: Vector3): Vector3
	local offset = Vector3.new(toward.X - from.X, 0, toward.Z - from.Z)
	local magnitude = offset.Magnitude
	return if isFinite(magnitude) and magnitude > 0 then offset / magnitude else Vector3.zero
end

return table.freeze(RaidLandingRules)
