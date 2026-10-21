--!strict
-- Build-time include for the alien rig installer; generated commands are the runnable entry points.
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local INSTALLER = "Enemies_2026_10_21_v1"
local OWNER_ATTRIBUTE = "EnemyRigInstaller"
local BACKUP_NAME = "Enemies_Pre2026_10_21"
local FIT_LIMIT = 0.05
-- __MODEL_COMMON__

type PartSpec = { leader: string, members: { string }, collide: boolean }
type JointSpec = { part0: string, part1: string, position: Triple }
type AttachmentSpec = { name: string, part: string, position: Triple, look: Triple }
type EnemySpec = {
	name: string,
	stem: string,
	importModelName: string,
	displayName: string,
	sourceFBX: string,
	fbxExists: boolean,
	height: number,
	objects: { ObjectSpec },
	parts: { [string]: PartSpec },
	joints: { [string]: JointSpec },
	root: Bounds,
	equipment: { handleName: string, limb: string, leader: string, members: { string } },
	attachments: { AttachmentSpec },
	bounds: Bounds,
	triangles: number,
	enemySpecId: string,
}
type Spec = {
	schemaVersion: number,
	placeId: number,
	specId: string,
	enemies: { EnemySpec },
	contract: { templateFolder: string, muzzle: string },
}
type EnemyReport = { name: string, parts: number, joints: number, mode: string, height: number, warnings: { string } }

local ROBLOX_PARTS = { "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }
local JOINT_PARENTS: { [string]: string } = {
	RootJoint = "HumanoidRootPart",
	Neck = "Torso",
	["Left Shoulder"] = "Torso",
	["Right Shoulder"] = "Torso",
	["Left Hip"] = "Torso",
	["Right Hip"] = "Torso",
}
-- Standard R6 joint rotation frames (translation stripped); animations assume these.
local R6_ROTATION: { [string]: CFrame } = {
	RootJoint = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0),
	Neck = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0),
	["Right Shoulder"] = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0),
	["Right Hip"] = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0),
	["Left Shoulder"] = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0),
	["Left Hip"] = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0),
}

local function owned(item: Instance): boolean
	return item:GetAttribute(OWNER_ATTRIBUTE) == INSTALLER
end

local function checkSpec(spec: Spec): ()
	assert(game.PlaceId == 114300851838412 and spec.placeId == game.PlaceId, "Dev place 114300851838412 only")
	assert(RunService:IsStudio() and not RunService:IsRunning(), "Studio Edit mode only; stop Play")
	assert(spec.schemaVersion == 1 and #spec.enemies == 3, "Wrong enemy spec")
end

local function templateFolder(spec: Spec): Folder
	local assets = uniqueChild(ServerStorage, "Assets")
	assert(assets and assets:IsA("Folder"), "Missing ServerStorage.Assets")
	local folder = uniqueChild(assets, spec.contract.templateFolder)
	assert(folder and folder:IsA("Folder"), `Missing ServerStorage.Assets.{spec.contract.templateFolder}`)
	return folder
end

local function backupFor(): Folder?
	local parent = uniqueChild(ServerStorage, "ModelBackups")
	if not parent then
		return nil
	end
	assert(parent:IsA("Folder"), "ModelBackups must be Folder")
	local backup = uniqueChild(parent, BACKUP_NAME)
	if not backup then
		return nil
	end
	assert(backup:IsA("Folder") and owned(backup), "Foreign enemy backup; refusing changes")
	return backup
end

local function materialFor(name: string): Enum.Material
	for _, value in Enum.Material:GetEnumItems() do
		if value.Name == name then
			return value :: Enum.Material
		end
	end
	error(`Unknown material {name}`)
end

local function validateEnemy(model: Model, spec: Spec, enemy: EnemySpec): EnemyReport
	assert(owned(model) and model.Archivable and model.Name == enemy.name, "Not an owned Archivable installation")
	local mode = model:GetAttribute("InstallMode")
	assert(mode == "import" or mode == "standin", "Invalid mode")
	assert(
		model:GetAttribute("AssetName") == enemy.importModelName and model:GetAttribute("SourceFBX") == enemy.sourceFBX,
		"Wrong source"
	)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	assert(humanoid and humanoid.RigType == Enum.HumanoidRigType.R6 and not humanoid.RequiresNeck, "Wrong Humanoid")
	local root = requiredPart(model, "HumanoidRootPart")
	assert(model.PrimaryPart == root and root.Transparency == 1 and not root.CanCollide, "Wrong root")
	local warnings: { string } = {}
	local partCount, jointCount = 0, 0
	for _, partName in ROBLOX_PARTS do
		local part = requiredPart(model, partName)
		assert(part.CanCollide == enemy.parts[partName].collide, `Wrong collision on {partName}`)
		assert(not part.Anchored, `{partName} must not be anchored`)
	end
	for jointName, joint in enemy.joints do
		local parent = requiredPart(model, JOINT_PARENTS[jointName])
		local motor = uniqueChild(parent, jointName)
		assert(motor and motor:IsA("Motor6D"), `Missing Motor6D {jointName}`)
		assert(
			motor.Part0 == requiredPart(model, joint.part0) and motor.Part1 == requiredPart(model, joint.part1),
			`Wrong joint parts {jointName}`
		)
		local world0 = (motor.Part0 :: BasePart).CFrame * motor.C0
		local world1 = (motor.Part1 :: BasePart).CFrame * motor.C1
		assert((world0.Position - vec(joint.position)).Magnitude < FIT_LIMIT, `Joint {jointName} C0 misplaced`)
		assert((world1.Position - world0.Position).Magnitude < FIT_LIMIT, `Joint {jointName} rest pose mismatch`)
		jointCount += 1
	end
	local handle = model:FindFirstChild(enemy.equipment.handleName, true)
	assert(
		handle and handle:IsA("BasePart") and not handle.CanCollide,
		`Missing equipment {enemy.equipment.handleName}`
	)
	for _, attachment in enemy.attachments do
		local found = model:FindFirstChild(attachment.name, true)
		assert(
			found and found:IsA("Attachment") and found:IsDescendantOf(handle),
			`Missing attachment {attachment.name}`
		)
		assert(
			(found.WorldPosition - vec(attachment.position)).Magnitude < FIT_LIMIT,
			`Attachment {attachment.name} misplaced`
		)
	end
	for _, item in model:GetDescendants() do
		assert(not item:IsA("LuaSourceContainer"), "Scripts forbidden in installed rigs")
		if item:IsA("BasePart") then
			partCount += 1
			if mode == "standin" then
				assert(item == root or item:GetAttribute("StandIn") == true, `Unexpected non stand-in part {item.Name}`)
			end
		end
	end
	assert(partCount == #enemy.objects + 1, `Wrong part count {partCount}`)
	local _, size = model:GetBoundingBox()
	if math.abs(size.Y - enemy.height) > 0.6 then
		table.insert(warnings, `{enemy.name}: bounding height {size.Y} differs from Blender {enemy.height} (verify)`)
	end
	return {
		name = enemy.name,
		parts = partCount,
		joints = jointCount,
		mode = mode,
		height = size.Y,
		warnings = warnings,
	}
end

type Undo = () -> ()
local function move(journal: { Undo }, item: Instance, parent: Instance?): ()
	local before = item.Parent
	table.insert(journal, function(): ()
		item.Parent = before
	end)
	item.Parent = parent
end

local function rollback(journal: { Undo }): ()
	for index = #journal, 1, -1 do
		journal[index]()
	end
end
