--!strict
local Config = require(script.Parent.Parent.Config.OutcropConfig)

export type SurfaceFit = { x: number, y: number, z: number, normal: Vector3, yawRadians: number }
local Placement = {}

local function finite(n: number): boolean
	return n == n and math.abs(n) < math.huge
end

function Placement.GetBasis(normal: Vector3, yaw: number): { right: Vector3, back: Vector3 }
	local heading = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
	local right = (heading - normal * heading:Dot(normal)).Unit
	return { right = right, back = right:Cross(normal) }
end

function Placement.FitSurface(
	x: number,
	z: number,
	normal: Vector3,
	yaw: number,
	contacts: { Vector3 },
	heightAt: (number, number) -> number?
): SurfaceFit?
	if not finite(x) or not finite(z) or not finite(yaw) or #contacts == 0 then
		return nil
	end
	if not finite(normal.Magnitude) or normal.Magnitude == 0 then
		return nil
	end
	normal = normal.Unit
	if normal.Y < math.cos(math.rad(Config.MAXIMUM_SLOPE_DEGREES)) then
		return nil
	end
	local basis = Placement.GetBasis(normal, yaw)
	local minimum, maximum = math.huge, -math.huge
	for _, contact in contacts do
		local offset = basis.right * contact.X + normal * contact.Y + basis.back * contact.Z
		local height = heightAt(x + offset.X, z + offset.Z)
		if height == nil or not finite(height) then
			return nil
		end
		local requiredY = height - offset.Y
		minimum = math.min(minimum, requiredY)
		maximum = math.max(maximum, requiredY)
	end
	if maximum - minimum > Config.MAXIMUM_CONTACT_HEIGHT_SPREAD_STUDS then
		return nil
	end
	return { x = x, y = minimum - Config.CONTACT_BURIAL_STUDS, z = z, normal = normal, yawRadians = yaw }
end

return table.freeze(Placement)
