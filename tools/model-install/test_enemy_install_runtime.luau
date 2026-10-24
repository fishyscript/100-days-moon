--!strict
-- Injected legacy/modern specs and production commands by the Python test.
-- This graph/rigid-math double checks transactions and contracts, not engine physics or meshes.
local checks = 0
local function expect(ok: boolean, message: string): ()
	checks += 1
	assert(ok, message)
end
local vm: any = {}
local function v(x: number?, y: number?, z: number?): any
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, vm)
end
vm.__add = function(a: any, b: any): any
	return v(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
vm.__sub = function(a: any, b: any): any
	return v(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
vm.__unm = function(a: any): any
	return v(-a.X, -a.Y, -a.Z)
end
vm.__mul = function(a: any, b: number): any
	return v(a.X * b, a.Y * b, a.Z * b)
end
vm.__div = function(a: any, b: number): any
	return v(a.X / b, a.Y / b, a.Z / b)
end
vm.__index = function(a: any, key: string): any
	if key == "Magnitude" then
		return math.sqrt(a.X ^ 2 + a.Y ^ 2 + a.Z ^ 2)
	end
	if key == "Unit" then
		return a / a.Magnitude
	end
	if key == "Dot" then
		return function(x: any, y: any): number
			return x.X * y.X + x.Y * y.Y + x.Z * y.Z
		end
	end
	if key == "Cross" then
		return function(x: any, y: any): any
			return v(x.Y * y.Z - x.Z * y.Y, x.Z * y.X - x.X * y.Z, x.X * y.Y - x.Y * y.X)
		end
	end
	if key == "Min" then
		return function(x: any, y: any): any
			return v(math.min(x.X, y.X), math.min(x.Y, y.Y), math.min(x.Z, y.Z))
		end
	end
	if key == "Max" then
		return function(x: any, y: any): any
			return v(math.max(x.X, y.X), math.max(x.Y, y.Y), math.max(x.Z, y.Z))
		end
	end
	error("Unknown Vector3 member " .. key)
end
local vectors = { new = v, zero = v(), one = v(1, 1, 1) }
local fm: any = {}
local cf: any = {}
function cf.new(x: any, y: number?, z: number?, ...: number): any
	local p = if type(x) == "table" then x else v(x, y, z)
	local r = { ... }
	if #r == 0 then
		r = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
	end
	return setmetatable({ p = p, r = r }, fm)
end
local methods: any = {}
function methods:VectorToWorldSpace(a: any): any
	local r = self.r
	return v(
		r[1] * a.X + r[2] * a.Y + r[3] * a.Z,
		r[4] * a.X + r[5] * a.Y + r[6] * a.Z,
		r[7] * a.X + r[8] * a.Y + r[9] * a.Z
	)
end
function methods:Inverse(): any
	local r = self.r
	local inverse = cf.new(0, 0, 0, r[1], r[4], r[7], r[2], r[5], r[8], r[3], r[6], r[9])
	inverse.p = inverse:VectorToWorldSpace(-self.p)
	return inverse
end
function methods:PointToObjectSpace(a: any): any
	return self:Inverse():VectorToWorldSpace(a - self.p)
end
function methods:ToObjectSpace(a: any): any
	return self:Inverse() * a
end
fm.__index = function(a: any, key: string): any
	local r = a.r
	if key == "Position" then
		return a.p
	end
	if key == "RightVector" then
		return v(r[1], r[4], r[7])
	end
	if key == "UpVector" then
		return v(r[2], r[5], r[8])
	end
	if key == "LookVector" then
		return v(-r[3], -r[6], -r[9])
	end
	if key == "Rotation" then
		return cf.new(0, 0, 0, table.unpack(r))
	end
	return methods[key]
end
fm.__mul = function(a: any, b: any): any
	local p, r = a.p + a:VectorToWorldSpace(b.p), {}
	for row = 0, 2 do
		for col = 1, 3 do
			r[row * 3 + col] = a.r[row * 3 + 1] * b.r[col]
				+ a.r[row * 3 + 2] * b.r[col + 3]
				+ a.r[row * 3 + 3] * b.r[col + 6]
		end
	end
	return cf.new(p.X, p.Y, p.Z, table.unpack(r))
end
function cf.Angles(x: number, y: number, z: number): any
	local cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
	return cf.new(0, 0, 0, 1, 0, 0, 0, cx, -sx, 0, sx, cx)
		* cf.new(0, 0, 0, cy, 0, sy, 0, 1, 0, -sy, 0, cy)
		* cf.new(0, 0, 0, cz, -sz, 0, sz, cz, 0, 0, 0, 1)
end
function cf.lookAt(p: any, target: any): any
	local back = (p - target).Unit
	local right = v(0, 1, 0):Cross(back).Unit
	local up = back:Cross(right)
	return cf.new(p.X, p.Y, p.Z, right.X, up.X, back.X, right.Y, up.Y, back.Y, right.Z, up.Z, back.Z)
end
cf.identity = cf.new()
local nodeMethods: any = {}
local nodeMeta: any = {}
local failMove: any = nil
local function new(class: string): any
	return setmetatable({
		props = {
			Name = class,
			ClassName = class,
			Archivable = true,
			CFrame = cf.new(),
			Size = v(1, 1, 1),
			MeshId = "fixture",
			Massless = false,
			Anchored = false,
			Enabled = true,
		},
		children = {},
		attributes = {},
	}, nodeMeta)
end
function nodeMethods:IsA(class: string): boolean
	return self.ClassName == class
		or class == "Instance"
		or (class == "BasePart" and (self.ClassName == "Part" or self.ClassName == "MeshPart"))
		or (class == "LuaSourceContainer" and self.ClassName == "Script")
end
function nodeMethods:GetChildren(): any
	return table.clone(self.children)
end
function nodeMethods:GetDescendants(): any
	local all = {}
	for _, child in self.children do
		table.insert(all, child)
		for _, item in child:GetDescendants() do
			table.insert(all, item)
		end
	end
	return all
end
function nodeMethods:FindFirstChild(name: string, recursive: boolean?): any
	for _, child in (if recursive then self:GetDescendants() else self.children) do
		if child.Name == name then
			return child
		end
	end
	return nil
end
function nodeMethods:FindFirstChildOfClass(class: string): any
	for _, child in self.children do
		if child:IsA(class) then
			return child
		end
	end
	return nil
end
function nodeMethods:GetFullName(): string
	return self.Name
end
function nodeMethods:SetAttribute(key: string, value: any): ()
	self.attributes[key] = value
end
function nodeMethods:GetAttribute(key: string): any
	return self.attributes[key]
end
function nodeMethods:GetAttributes(): any
	return table.clone(self.attributes)
end
function nodeMethods:IsDescendantOf(parent: any): boolean
	local current = self.Parent
	while current do
		if current == parent then
			return true
		end
		current = current.Parent
	end
	return false
end
function nodeMethods:ClearAllChildren(): ()
	for _, child in self:GetChildren() do
		child:Destroy()
	end
end
function nodeMethods:Destroy(): ()
	self:ClearAllChildren()
	self.Parent = nil
	self.props.Destroyed = true
end
function nodeMethods:Clone(): any
	local copy = new(self.ClassName)
	copy.props = table.clone(self.props)
	copy.props.Parent = nil
	copy.attributes = table.clone(self.attributes)
	for _, child in self.children do
		local made = child:Clone()
		made.Parent = copy
	end
	return copy
end
function nodeMethods:GetBoundingBox(): (any, any)
	local low, high = v(1, 1, 1) * math.huge, v(-1, -1, -1) * math.huge
	for _, part in self:GetDescendants() do
		if part:IsA("BasePart") then
			for _, x in { -0.5, 0.5 } do
				for _, y in { -0.5, 0.5 } do
					for _, z in { -0.5, 0.5 } do
						local corner = part.CFrame.Position
							+ part.CFrame:VectorToWorldSpace(v(part.Size.X * x, part.Size.Y * y, part.Size.Z * z))
						low = low:Min(corner)
						high = high:Max(corner)
					end
				end
			end
		end
	end
	return cf.new((low + high) * 0.5), high - low
end
function nodeMethods:GetExtentsSize(): any
	local _, size = self:GetBoundingBox()
	return size
end
function nodeMethods:GetScale(): number
	return self.props.Scale or 1
end
function nodeMethods:ScaleTo(scale: number): ()
	local ratio = scale / self:GetScale()
	for _, part in self:GetDescendants() do
		if part:IsA("BasePart") then
			part.CFrame = cf.new(part.CFrame.Position * ratio) * part.CFrame.Rotation
			part.Size = part.Size * ratio
		end
	end
	self.props.Scale = scale
end
nodeMeta.__index = function(self: any, key: string): any
	if key == "WorldCFrame" then
		return self.Parent.CFrame * self.CFrame
	end
	if key == "WorldPosition" then
		return self.WorldCFrame.Position
	end
	if nodeMethods[key] then
		return nodeMethods[key]
	end
	return self.props[key]
end
nodeMeta.__newindex = function(self: any, key: string, value: any): ()
	if key == "Parent" then
		if failMove then
			failMove(self, value)
		end
		if self.props.Parent then
			local siblings = self.props.Parent.children
			table.remove(siblings, assert(table.find(siblings, self)))
		end
		if value then
			table.insert(value.children, self)
		end
	end
	self.props[key] = value
end
local enums: any = {
	Material = { SmoothPlastic = { Name = "SmoothPlastic" }, Neon = { Name = "Neon" } },
	HumanoidRigType = { R6 = "R6", R15 = "R15" },
	HumanoidDisplayDistanceType = { None = "None" },
	HumanoidHealthDisplayType = { AlwaysOff = "AlwaysOff" },
}
function enums.Material:GetEnumItems(): any
	return { self.SmoothPlastic, self.Neon }
end
local storage, workspace = new("Folder"), new("Folder")
local assets, folder = new("Folder"), new("Folder")
assets.Name = "Assets"
assets.Parent = storage
folder.Name = "Enemies"
folder.Parent = assets
local services: any = {
	ServerStorage = storage,
	Workspace = workspace,
	RunService = {
		IsStudio = function(): boolean
			return true
		end,
		IsRunning = function(): boolean
			return false
		end,
	},
}
local game: any = {
	PlaceId = 114300851838412,
	GetService = function(_: any, name: string): any
		return services[name]
	end,
}
local function run(name: string, spec: any, mode: string?): any
	services.HttpService = {
		JSONDecode = function(): any
			return spec
		end,
		JSONEncode = function(): string
			return "report"
		end,
	}
	local source = commands[name]
	if mode then
		source = source:gsub('= "import"', '= "' .. mode .. '"', 1)
	end
	local chunk = assert(loadstring(source, name))
	setfenv(
		chunk,
		setmetatable({
			game = game,
			Instance = { new = new },
			Vector3 = vectors,
			CFrame = cf,
			Enum = enums,
			Color3 = { fromRGB = v },
			print = function(): () end,
		}, { __index = getfenv() })
	)
	return chunk()
end
local function child(parent: any, name: string): any
	return assert(parent:FindFirstChild(name), name)
end
local originals = {}
for _, enemy in legacy.enemies do
	local model = new("Model")
	model.Name = enemy.name
	model.Parent = folder
	originals[enemy.name] = model
end
expect(run("install_enemies", legacy, "standin").status == "INSTALLED", "legacy install")
expect(run("verify_enemies", legacy).status == "PASS", "legacy verify")
local backup = child(child(storage, "ModelBackups"), "Enemies_Pre2026_10_21")
backup:SetAttribute("EnemyRigInstaller", "Enemies_2026_10_21_v1")
for _, model in folder:GetChildren() do
	model:SetAttribute("EnemyRigInstaller", "Enemies_2026_10_21_v1")
end
expect(run("install_enemies", modern, "standin").status == "INSTALLED", "upgrade install")
expect(run("verify_enemies", modern).status == "PASS", "upgrade verify")
for name, original in originals do
	expect(child(backup, name) == original, "first original preserved")
end
local sword = child(folder, "SwordAlien")
expect(child(sword, "Humanoid").RigType == "R15", "R15 humanoid")
expect(math.abs(child(sword, "Humanoid").HipHeight - 2.9) < 0.01, "hip height")
expect(sword:GetAttribute("EnemyRigInstaller") == "Enemies_2026_10_24_v2", "new owner")
local elbow = child(child(sword, "RightUpperArm"), "RightElbow")
expect((elbow.C0.RightVector - v(1, 0, 0)).Magnitude < 0.0001, "axis-aligned C0")
expect((elbow.C1.UpVector - v(0, 1, 0)).Magnitude < 0.0001, "axis-aligned C1")
local function corrupt(label: string, change: () -> (), undo: () -> ()): ()
	change()
	local result = run("verify_enemies", modern)
	undo()
	expect(result.status == "FAIL", "accepted corrupt rig: " .. label)
end
local humanoid = child(sword, "Humanoid")
corrupt("hipHeight", function(): ()
	humanoid.HipHeight += 0.02
end, function(): ()
	humanoid.HipHeight -= 0.02
end)
local c0 = elbow.C0
corrupt("joint rotation", function(): ()
	elbow.C0 = c0 * cf.Angles(0, 0, 0.5)
end, function(): ()
	elbow.C0 = c0
end)
local extra = new("Motor6D")
corrupt("extra motor", function(): ()
	extra.Parent = sword
end, function(): ()
	extra.Parent = nil
end)
local detail = child(sword, "ALN_UpperTorsoCore_Crimson")
corrupt("detail mass", function(): ()
	detail.Massless = false
end, function(): ()
	detail.Massless = true
end)
local weld = child(detail, "DetailWeld")
local target = weld.Part0
corrupt("detail weld", function(): ()
	weld.Part0 = child(sword, "Head")
end, function(): ()
	weld.Part0 = target
end)
local handle = child(sword, "SwordHandle")
local ew = child(handle, "EquipmentWeld")
local limb = ew.Part0
corrupt("equipment weld", function(): ()
	ew.Part0 = child(sword, "RightHand")
end, function(): ()
	ew.Part0 = limb
end)
local lancer = child(folder, "RifleAlien")
local muzzle = child(child(lancer, "CannonHandle"), "Muzzle")
local duplicate = new("Attachment")
duplicate.Name = "Muzzle"
corrupt("duplicate Muzzle", function(): ()
	duplicate.Parent = child(lancer, "Head")
end, function(): ()
	duplicate.Parent = nil
end)
local attachmentCF = muzzle.CFrame
corrupt("Muzzle direction", function(): ()
	muzzle.CFrame = attachmentCF * cf.Angles(0, 1, 0)
end, function(): ()
	muzzle.CFrame = attachmentCF
end)
corrupt("Archivable detail", function(): ()
	detail.Archivable = false
end, function(): ()
	detail.Archivable = true
end)
local script = new("Script")
corrupt("script", function(): ()
	script.Parent = sword
end, function(): ()
	script.Parent = nil
end)
local before = {}
for _, model in folder:GetChildren() do
	before[model.Name] = model
end
failMove = function(item: any, parent: any): ()
	if parent == folder and item.Name == "BruteAlien" and item ~= before.BruteAlien then
		failMove = nil
		error("injected swap failure")
	end
end
expect(not pcall(run, "install_enemies", modern, "standin"), "commit failure must reject")
for name, model in before do
	expect(
		child(folder, name) == model and child(backup, name) == originals[name],
		"commit rollback preserves identities"
	)
end
expect(run("restore_enemies", modern).status == "RESTORED", "restore")
for name, original in originals do
	expect(child(folder, name) == original, "restored original identity")
end
expect(run("restore_enemies", modern).status == "NO CHANGES", "restore idempotence")
-- Real production fitting and import branches against synthetic native MeshParts.
local function makeImports(yaw: number, tilt: boolean): ()
	local rotation = cf.Angles(0, yaw, 0)
	for _, enemy in modern.enemies do
		local source = new("Model")
		source.Name = enemy.importModelName
		source.Parent = workspace
		for _, object in enemy.objects do
			local mesh = new("MeshPart")
			mesh.Name = object.name
			mesh.CFrame = cf.new(
				(rotation:VectorToWorldSpace(v(table.unpack(object.bounds.center))) + v(7, 3, -2)) * 10
			) * rotation
			if tilt and object.name == "ALN_Head_Chitin" then
				mesh.CFrame = mesh.CFrame * cf.Angles(0, 0, 0.4)
			end
			mesh.Size = v(table.unpack(object.bounds.size)) * 10
			mesh.Parent = source
		end
	end
end
for _, yaw in { 0, math.pi / 2 } do
	makeImports(yaw, false)
	expect(run("install_enemies", modern, "import").status == "INSTALLED", "translated/scaled/yawed import branch")
	expect(run("verify_enemies", modern).status == "PASS", "import verify")
	expect(#workspace:GetChildren() == 0, "successful imports consumed")
end
local retained = child(folder, "SwordAlien")
makeImports(math.pi / 2, true)
local valid, failure = pcall(run, "install_enemies", modern, "import")
expect(
	not valid and string.find(tostring(failure), "world%-aligned axes") ~= nil,
	"tilted leader rejected after fitting"
)
expect(
	child(folder, "SwordAlien") == retained and #workspace:GetChildren() == 3,
	"failed preflight retains imports and templates"
)
game.PlaceId = 1
expect(not pcall(run, "restore_enemies", modern), "wrong place rejected")
game.PlaceId = 114300851838412
services.RunService.IsRunning = function(): boolean
	return true
end
expect(not pcall(run, "install_enemies", modern, "standin"), "Play rejected")
print(`Enemy installer offline runtime PASS {checks} checks`)
