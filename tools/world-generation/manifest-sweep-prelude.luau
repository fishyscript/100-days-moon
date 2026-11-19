-- Engine doubles for the offline manifest sweep (manifest-sweep.mjs). Vector2, Vector3 and
-- CFrame are real rigid-transform math, so the real WorldManifestBuilderV3, TerrainHeightmap
-- and MapGenerationValidator run unchanged. Random is a seeded mulberry32, not Roblox's
-- generator, so a seed builds a representative world, not the same world Studio builds.
-- Vector2 and Vector3 keep single-precision components and compute Magnitude, Unit, Dot and
-- Cross in single precision, as Roblox does, so a double-precision limit the validator re-checks
-- with vectors fails here too (a Probe exactly 110 studs out reads 110.0000076 in Studio).
local host = getfenv()

local V2 = {}
local V3 = {}
local CF = {}

-- Rounds to the nearest single-precision value (Luau's native vector has float32 lanes).
local function f32(value: number): number
	return (vector.create(value, 0, 0) :: any).x
end
local function v2(x, y)
	return setmetatable({ X = f32(x or 0), Y = f32(y or 0) }, V2)
end
local function v3(x, y, z)
	return setmetatable({ X = f32(x or 0), Y = f32(y or 0), Z = f32(z or 0) }, V3)
end
local function length2(x: number, y: number): number
	return f32(math.sqrt(f32(f32(x * x) + f32(y * y))))
end
local function length3(x: number, y: number, z: number): number
	return f32(math.sqrt(f32(f32(f32(x * x) + f32(y * y)) + f32(z * z))))
end

local v2Methods = {}
function v2Methods.Dot(a, b)
	return f32(f32(a.X * b.X) + f32(a.Y * b.Y))
end
function v2Methods.Cross(a, b)
	return f32(f32(a.X * b.Y) - f32(a.Y * b.X))
end
function v2Methods.Lerp(a, b, t)
	return v2(a.X + (b.X - a.X) * t, a.Y + (b.Y - a.Y) * t)
end
function v2Methods.Min(a, b)
	return v2(math.min(a.X, b.X), math.min(a.Y, b.Y))
end
function v2Methods.Max(a, b)
	return v2(math.max(a.X, b.X), math.max(a.Y, b.Y))
end
V2.__index = function(a, key)
	if key == "Magnitude" then
		return length2(a.X, a.Y)
	elseif key == "Unit" then
		local m = length2(a.X, a.Y)
		return v2(a.X / m, a.Y / m)
	end
	return v2Methods[key]
end
V2.__add = function(a, b)
	return v2(a.X + b.X, a.Y + b.Y)
end
V2.__sub = function(a, b)
	return v2(a.X - b.X, a.Y - b.Y)
end
V2.__mul = function(a, b)
	if type(a) == "number" then
		return v2(a * b.X, a * b.Y)
	elseif type(b) == "number" then
		return v2(a.X * b, a.Y * b)
	end
	return v2(a.X * b.X, a.Y * b.Y)
end
V2.__div = function(a, b)
	if type(b) == "number" then
		return v2(a.X / b, a.Y / b)
	end
	return v2(a.X / b.X, a.Y / b.Y)
end
V2.__unm = function(a)
	return v2(-a.X, -a.Y)
end
V2.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y
end
V2.__tostring = function(a)
	return `{a.X}, {a.Y}`
end

local v3Methods = {}
function v3Methods.Dot(a, b)
	return f32(f32(f32(a.X * b.X) + f32(a.Y * b.Y)) + f32(a.Z * b.Z))
end
function v3Methods.Cross(a, b)
	return v3(f32(a.Y * b.Z) - f32(a.Z * b.Y), f32(a.Z * b.X) - f32(a.X * b.Z), f32(a.X * b.Y) - f32(a.Y * b.X))
end
function v3Methods.Lerp(a, b, t)
	return v3(a.X + (b.X - a.X) * t, a.Y + (b.Y - a.Y) * t, a.Z + (b.Z - a.Z) * t)
end
function v3Methods.Min(a, b)
	return v3(math.min(a.X, b.X), math.min(a.Y, b.Y), math.min(a.Z, b.Z))
end
function v3Methods.Max(a, b)
	return v3(math.max(a.X, b.X), math.max(a.Y, b.Y), math.max(a.Z, b.Z))
end
function v3Methods.Abs(a)
	return v3(math.abs(a.X), math.abs(a.Y), math.abs(a.Z))
end
V3.__index = function(a, key)
	if key == "Magnitude" then
		return length3(a.X, a.Y, a.Z)
	elseif key == "Unit" then
		local m = length3(a.X, a.Y, a.Z)
		return v3(a.X / m, a.Y / m, a.Z / m)
	end
	return v3Methods[key]
end
V3.__add = function(a, b)
	return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
V3.__sub = function(a, b)
	return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
V3.__mul = function(a, b)
	if type(a) == "number" then
		return v3(a * b.X, a * b.Y, a * b.Z)
	elseif type(b) == "number" then
		return v3(a.X * b, a.Y * b, a.Z * b)
	end
	return v3(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V3.__div = function(a, b)
	if type(b) == "number" then
		return v3(a.X / b, a.Y / b, a.Z / b)
	end
	return v3(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
end
V3.__unm = function(a)
	return v3(-a.X, -a.Y, -a.Z)
end
V3.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y and a.Z == b.Z
end
V3.__tostring = function(a)
	return `{a.X}, {a.Y}, {a.Z}`
end

-- CFrame: position plus a row-major rotation matrix.
local function cf(px, py, pz, r00, r01, r02, r10, r11, r12, r20, r21, r22)
	return setmetatable({
		px = px,
		py = py,
		pz = pz,
		r00 = r00,
		r01 = r01,
		r02 = r02,
		r10 = r10,
		r11 = r11,
		r12 = r12,
		r20 = r20,
		r21 = r21,
		r22 = r22,
	}, CF)
end
local cfMethods = {}
local function rotate(c, x, y, z)
	return c.r00 * x + c.r01 * y + c.r02 * z, c.r10 * x + c.r11 * y + c.r12 * z, c.r20 * x + c.r21 * y + c.r22 * z
end
local function rotateInverse(c, x, y, z)
	return c.r00 * x + c.r10 * y + c.r20 * z, c.r01 * x + c.r11 * y + c.r21 * z, c.r02 * x + c.r12 * y + c.r22 * z
end
local function multiply(a, b)
	local px, py, pz = rotate(a, b.px, b.py, b.pz)
	return cf(
		a.px + px,
		a.py + py,
		a.pz + pz,
		a.r00 * b.r00 + a.r01 * b.r10 + a.r02 * b.r20,
		a.r00 * b.r01 + a.r01 * b.r11 + a.r02 * b.r21,
		a.r00 * b.r02 + a.r01 * b.r12 + a.r02 * b.r22,
		a.r10 * b.r00 + a.r11 * b.r10 + a.r12 * b.r20,
		a.r10 * b.r01 + a.r11 * b.r11 + a.r12 * b.r21,
		a.r10 * b.r02 + a.r11 * b.r12 + a.r12 * b.r22,
		a.r20 * b.r00 + a.r21 * b.r10 + a.r22 * b.r20,
		a.r20 * b.r01 + a.r21 * b.r11 + a.r22 * b.r21,
		a.r20 * b.r02 + a.r21 * b.r12 + a.r22 * b.r22
	)
end
function cfMethods.Inverse(c)
	local px, py, pz = rotateInverse(c, -c.px, -c.py, -c.pz)
	return cf(px, py, pz, c.r00, c.r10, c.r20, c.r01, c.r11, c.r21, c.r02, c.r12, c.r22)
end
function cfMethods.ToObjectSpace(c, other)
	return multiply(cfMethods.Inverse(c), other)
end
function cfMethods.ToWorldSpace(c, other)
	return multiply(c, other)
end
function cfMethods.PointToWorldSpace(c, v)
	local x, y, z = rotate(c, v.X, v.Y, v.Z)
	return v3(c.px + x, c.py + y, c.pz + z)
end
function cfMethods.PointToObjectSpace(c, v)
	return v3(rotateInverse(c, v.X - c.px, v.Y - c.py, v.Z - c.pz))
end
function cfMethods.VectorToWorldSpace(c, v)
	return v3(rotate(c, v.X, v.Y, v.Z))
end
function cfMethods.VectorToObjectSpace(c, v)
	return v3(rotateInverse(c, v.X, v.Y, v.Z))
end
function cfMethods.GetComponents(c)
	return c.px, c.py, c.pz, c.r00, c.r01, c.r02, c.r10, c.r11, c.r12, c.r20, c.r21, c.r22
end
function cfMethods.ToOrientation(c)
	-- Roblox's YXZ order (CFrame.fromOrientation = Angles(0, y, 0) * Angles(x, 0, 0) * Angles(0, 0, z)).
	local x = math.asin(math.clamp(-c.r12, -1, 1))
	local y, z
	if math.abs(c.r12) < 0.9999999 then
		y = math.atan2(c.r02, c.r22)
		z = math.atan2(c.r10, c.r11)
	else
		y = math.atan2(-c.r20, c.r00)
		z = 0
	end
	return x, y, z
end
CF.__index = function(c, key)
	if key == "Position" or key == "p" then
		return v3(c.px, c.py, c.pz)
	elseif key == "X" then
		return c.px
	elseif key == "Y" then
		return c.py
	elseif key == "Z" then
		return c.pz
	elseif key == "RightVector" or key == "XVector" then
		return v3(c.r00, c.r10, c.r20)
	elseif key == "UpVector" or key == "YVector" then
		return v3(c.r01, c.r11, c.r21)
	elseif key == "LookVector" then
		return v3(-c.r02, -c.r12, -c.r22)
	elseif key == "ZVector" then
		return v3(c.r02, c.r12, c.r22)
	elseif key == "Rotation" then
		return cf(0, 0, 0, c.r00, c.r01, c.r02, c.r10, c.r11, c.r12, c.r20, c.r21, c.r22)
	end
	return cfMethods[key]
end
CF.__mul = function(a, b)
	if getmetatable(b) == V3 then
		return cfMethods.PointToWorldSpace(a, b)
	end
	return multiply(a, b)
end
CF.__add = function(a, b)
	return cf(a.px + b.X, a.py + b.Y, a.pz + b.Z, a.r00, a.r01, a.r02, a.r10, a.r11, a.r12, a.r20, a.r21, a.r22)
end
CF.__eq = function(a, b)
	for _, key in { "px", "py", "pz", "r00", "r01", "r02", "r10", "r11", "r12", "r20", "r21", "r22" } do
		if a[key] ~= b[key] then
			return false
		end
	end
	return true
end

local function rotationX(a)
	local c, s = math.cos(a), math.sin(a)
	return cf(0, 0, 0, 1, 0, 0, 0, c, -s, 0, s, c)
end
local function rotationY(a)
	local c, s = math.cos(a), math.sin(a)
	return cf(0, 0, 0, c, 0, s, 0, 1, 0, -s, 0, c)
end
local function rotationZ(a)
	local c, s = math.cos(a), math.sin(a)
	return cf(0, 0, 0, c, -s, 0, s, c, 0, 0, 0, 1)
end

local Vector2 = {
	new = v2,
	zero = v2(0, 0),
	one = v2(1, 1),
	xAxis = v2(1, 0),
	yAxis = v2(0, 1),
}
local Vector3 = {
	new = v3,
	zero = v3(0, 0, 0),
	one = v3(1, 1, 1),
	xAxis = v3(1, 0, 0),
	yAxis = v3(0, 1, 0),
	zAxis = v3(0, 0, 1),
}
local CFrame = {
	new = function(x, y, z, ...)
		if x == nil then
			return cf(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1)
		elseif type(x) == "table" then
			return cf(x.X, x.Y, x.Z, 1, 0, 0, 0, 1, 0, 0, 0, 1)
		elseif select("#", ...) >= 9 then
			return cf(x, y, z, ...)
		end
		return cf(x, y or 0, z or 0, 1, 0, 0, 0, 1, 0, 0, 0, 1)
	end,
	Angles = function(x, y, z)
		return multiply(multiply(rotationX(x or 0), rotationY(y or 0)), rotationZ(z or 0))
	end,
	fromOrientation = function(x, y, z)
		return multiply(multiply(rotationY(y or 0), rotationX(x or 0)), rotationZ(z or 0))
	end,
	identity = cf(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1),
}
CFrame.fromEulerAnglesXYZ = CFrame.Angles
CFrame.fromEulerAnglesYXZ = CFrame.fromOrientation

-- mulberry32 with an exact 32-bit multiply (16-bit halves keep doubles exact).
local function imul(a, b)
	local aHigh, aLow = bit32.rshift(a, 16), bit32.band(a, 0xFFFF)
	local bHigh, bLow = bit32.rshift(b, 16), bit32.band(b, 0xFFFF)
	return bit32.band(aLow * bLow + bit32.lshift(bit32.band(aHigh * bLow + aLow * bHigh, 0xFFFF), 16), 0xFFFFFFFF)
end
local Random = {
	new = function(seed)
		local state = bit32.band(math.floor(seed or os.time()) % 4294967296, 0xFFFFFFFF)
		state = bit32.bxor(state, 0x9E3779B9)
		local function nextUnit()
			state = bit32.band(state + 0x6D2B79F5, 0xFFFFFFFF)
			local t = imul(bit32.bxor(state, bit32.rshift(state, 15)), bit32.bor(state, 1))
			t = bit32.bxor(t, bit32.band(t + imul(bit32.bxor(t, bit32.rshift(t, 7)), bit32.bor(t, 61)), 0xFFFFFFFF))
			return bit32.bxor(t, bit32.rshift(t, 14)) / 4294967296
		end
		local generator = {}
		function generator:NextNumber(minimum, maximum)
			local unit = nextUnit()
			if minimum == nil then
				return unit
			end
			return minimum + unit * (maximum - minimum)
		end
		function generator:NextInteger(minimum, maximum)
			return minimum + math.floor(nextUnit() * (maximum - minimum + 1))
		end
		function generator:Shuffle(list)
			for index = #list, 2, -1 do
				local swap = self:NextInteger(1, index)
				list[index], list[swap] = list[swap], list[index]
			end
		end
		return generator
	end,
}

-- Enum items keep their identity so config comparisons work.
local enumCache = {}
local Enum = setmetatable({}, {
	__index = function(_, enumName)
		local items = enumCache[enumName]
		if items == nil then
			items = setmetatable({}, {
				__index = function(itemsTable, itemName)
					local item = setmetatable({ Name = itemName, EnumType = enumName, Value = 0 }, {
						__tostring = function()
							return `Enum.{enumName}.{itemName}`
						end,
					})
					rawset(itemsTable, itemName, item)
					return item
				end,
			})
			enumCache[enumName] = items
		end
		return items
	end,
})

local function stubValue(kind)
	return function(...)
		return { __type = kind, args = { ... } }
	end
end
local function stubConstructor(kind)
	local constructor = setmetatable({}, {
		__index = function()
			return stubValue(kind)
		end,
	})
	return constructor
end
-- Colors compare by value (the validator checks the terrain palette's colors).
local ColorMeta = {
	__eq = function(a, b)
		return a.R == b.R and a.G == b.G and a.B == b.B
	end,
}
local function color(r, g, b)
	return setmetatable({ __type = "Color3", R = r or 0, G = g or 0, B = b or 0 }, ColorMeta)
end
local Color3 = {
	new = color,
	fromRGB = function(r, g, b)
		return color((r or 0) / 255, (g or 0) / 255, (b or 0) / 255)
	end,
	fromHSV = function(h, s, v)
		return color(h, s, v)
	end,
	fromHex = function()
		return color(0, 0, 0)
	end,
}
local UDim = stubConstructor("UDim")
local UDim2 = stubConstructor("UDim2")
local NumberSequence = stubConstructor("NumberSequence")
local NumberSequenceKeypoint = stubConstructor("NumberSequenceKeypoint")
local ColorSequence = stubConstructor("ColorSequence")
local ColorSequenceKeypoint = stubConstructor("ColorSequenceKeypoint")
local NumberRange = stubConstructor("NumberRange")
local Rect = stubConstructor("Rect")
local Font = stubConstructor("Font")
local TweenInfo = stubConstructor("TweenInfo")
local PhysicalProperties = stubConstructor("PhysicalProperties")

local function typeof(value)
	local meta = getmetatable(value)
	if meta == V2 then
		return "Vector2"
	elseif meta == V3 then
		return "Vector3"
	elseif meta == CF then
		return "CFrame"
	elseif type(value) == "table" and rawget(value, "__type") then
		return value.__type
	elseif type(value) == "table" and rawget(value, "EnumType") then
		return "EnumItem"
	end
	return host.typeof(value)
end

local function ref(name)
	return setmetatable({
		Name = name,
		WaitForChild = function(_, child)
			return ref(child)
		end,
		FindFirstChild = function(_, child)
			return ref(child)
		end,
		GetAttribute = function()
			return nil
		end,
		IsA = function()
			return false
		end,
	}, {
		__index = function(_, child)
			return ref(child)
		end,
	})
end

local cache = {}
local function loadModule(reference)
	local name = if type(reference) == "string" then reference else reference.Name
	if cache[name] ~= nil then
		return cache[name]
	end
	local source = sources[name]
	if source == nil then
		error(`manifest sweep: no source bundled for {name}`, 2)
	end
	local chunk = assert(loadstring(source, name))
	setfenv(
		chunk,
		setmetatable({
			script = ref(name),
			require = loadModule,
			game = {
				GetService = function(_, service)
					return ref(service)
				end,
			},
			workspace = ref("Workspace"),
			task = {
				wait = function() end,
				spawn = function() end,
				defer = function() end,
				delay = function() end,
			},
			Vector2 = Vector2,
			Vector3 = Vector3,
			CFrame = CFrame,
			Random = Random,
			Enum = Enum,
			Color3 = Color3,
			UDim = UDim,
			UDim2 = UDim2,
			NumberSequence = NumberSequence,
			NumberSequenceKeypoint = NumberSequenceKeypoint,
			ColorSequence = ColorSequence,
			ColorSequenceKeypoint = ColorSequenceKeypoint,
			NumberRange = NumberRange,
			Rect = Rect,
			Font = Font,
			TweenInfo = TweenInfo,
			PhysicalProperties = PhysicalProperties,
			typeof = typeof,
			warn = function() end,
		}, { __index = host })
	)
	local result = chunk()
	cache[name] = result
	return result
end

harness = {
	Vector2 = Vector2,
	Vector3 = Vector3,
	CFrame = CFrame,
	require = loadModule,
	-- The driver swaps in timing wrappers here before the builder loads.
	cache = cache,
}
