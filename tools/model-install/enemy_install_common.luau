--!strict
-- Build-time include for the alien rig installer; generated commands are the runnable entry points.
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local INSTALLER = "Enemies_2026_10_24_v2"
local LEGACY_INSTALLER = "Enemies_2026_10_21_v1"
local OWNER_ATTRIBUTE = "EnemyRigInstaller"
local BACKUP_NAME = "Enemies_Pre2026_10_21"
local FIT_LIMIT = 0.05
-- __MODEL_COMMON__

type PartSpec = { leader: string, members: { string }, collide: boolean }
type JointSpec = { part0: string, part1: string, position: Triple }
type AttachmentSpec = { name: string, part: string, position: Triple, look: Triple }
type EnemySpec = {
	schema: string,
	rigType: string,
	hipHeight: number,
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

local R6_PARTS = { "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }
local R15_PARTS = {
	"LowerTorso",
	"UpperTorso",
	"Head",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
}
local R6_JOINTS: { [string]: { string } } = {
	RootJoint = { "HumanoidRootPart", "Torso" },
	Neck = { "Torso", "Head" },
	["Left Shoulder"] = { "Torso", "Left Arm" },
	["Right Shoulder"] = { "Torso", "Right Arm" },
	["Left Hip"] = { "Torso", "Left Leg" },
	["Right Hip"] = { "Torso", "Right Leg" },
}
local R15_JOINTS: { [string]: { string } } = {
	Root = { "HumanoidRootPart", "LowerTorso" },
	Waist = { "LowerTorso", "UpperTorso" },
	Neck = { "UpperTorso", "Head" },
	LeftShoulder = { "UpperTorso", "LeftUpperArm" },
	RightShoulder = { "UpperTorso", "RightUpperArm" },
	LeftElbow = { "LeftUpperArm", "LeftLowerArm" },
	RightElbow = { "RightUpperArm", "RightLowerArm" },
	LeftWrist = { "LeftLowerArm", "LeftHand" },
	RightWrist = { "RightLowerArm", "RightHand" },
	LeftHip = { "LowerTorso", "LeftUpperLeg" },
	RightHip = { "LowerTorso", "RightUpperLeg" },
	LeftKnee = { "LeftUpperLeg", "LeftLowerLeg" },
	RightKnee = { "RightUpperLeg", "RightLowerLeg" },
	LeftAnkle = { "LeftLowerLeg", "LeftFoot" },
	RightAnkle = { "RightLowerLeg", "RightFoot" },
}
local R15_COLLIDERS: { [string]: boolean } = {
	LowerTorso = true,
	UpperTorso = true,
	Head = true,
	LeftUpperLeg = true,
	RightUpperLeg = true,
	LeftLowerLeg = true,
	RightLowerLeg = true,
}
local R15_EQUIPMENT: { [string]: { string } } = {
	Scythe = { "SwordHandle", "RightLowerArm" },
	Brute = { "ClubHandle", "RightHand" },
	Lancer = { "CannonHandle", "RightLowerArm" },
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
	local owner = item:GetAttribute(OWNER_ATTRIBUTE)
	return owner == INSTALLER or owner == LEGACY_INSTALLER
end

local function bodyParts(enemy: EnemySpec): { string }
	assert(enemy.schema == "alien-rig-1" or enemy.schema == "alien-rig-2", "Unknown enemy rig schema")
	return if enemy.schema == "alien-rig-2" then R15_PARTS else R6_PARTS
end

local function jointRotation(enemy: EnemySpec, name: string): CFrame
	return if enemy.schema == "alien-rig-2" then CFrame.identity else R6_ROTATION[name]
end

local function checkSpec(spec: Spec): ()
	assert(game.PlaceId == 114300851838412 and spec.placeId == game.PlaceId, "Dev place 114300851838412 only")
	assert(RunService:IsStudio() and not RunService:IsRunning(), "Studio Edit mode only; stop Play")
	assert(spec.schemaVersion == 1 and #spec.enemies == 3, "Wrong enemy spec")
	for _, enemy in spec.enemies do
		local names = bodyParts(enemy)
		local isR15 = enemy.schema == "alien-rig-2"
		assert(enemy.rigType == (if isR15 then "R15" else "R6"), "Schema/rig type mismatch")
		assert(enemy.hipHeight >= 0 and enemy.hipHeight < math.huge, "Invalid HipHeight")
		local count = 0
		for name, part in enemy.parts do
			assert(table.find(names, name), `Unexpected body part {name}`)
			if isR15 then
				assert(part.collide == (R15_COLLIDERS[name] == true), `Wrong collision spec {name}`)
			end
			count += 1
		end
		assert(count == #names, "Missing body parts")
		local topology = if isR15 then R15_JOINTS else R6_JOINTS
		count = 0
		for name, joint in enemy.joints do
			local pair = topology[name]
			assert(pair and joint.part0 == pair[1] and joint.part1 == pair[2], `Wrong joint topology {name}`)
			vec(joint.position)
			count += 1
		end
		assert(count == #names, "Missing joints")
		if isR15 then
			local equipment = R15_EQUIPMENT[enemy.stem]
			assert(
				equipment and enemy.equipment.handleName == equipment[1] and enemy.equipment.limb == equipment[2],
				"Wrong equipment contract"
			)
			assert(
				math.abs(enemy.hipHeight - (enemy.root.center[2] - enemy.root.size[2] / 2)) <= 0.01,
				"Wrong root clearance"
			)
			assert(#enemy.attachments == (if enemy.stem == "Lancer" then 1 else 0), "Wrong attachment count")
			for _, attachment in enemy.attachments do
				assert(
					attachment.name == spec.contract.muzzle and attachment.part == enemy.equipment.leader,
					"Wrong Muzzle contract"
				)
			end
		end
	end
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
	local isR15 = enemy.schema == "alien-rig-2"
	assert(
		humanoid
			and humanoid.RigType == (if isR15 then Enum.HumanoidRigType.R15 else Enum.HumanoidRigType.R6)
			and not humanoid.RequiresNeck,
		"Wrong Humanoid"
	)
	assert(math.abs(humanoid.HipHeight - enemy.hipHeight) <= 0.01, "Wrong Humanoid HipHeight")
	assert(
		not humanoid.BreakJointsOnDeath and humanoid:FindFirstChildOfClass("Animator"),
		"Wrong animation/death setup"
	)
	if model:GetAttribute(OWNER_ATTRIBUTE) == INSTALLER then
		assert(model:GetAttribute("RigSchema") == enemy.schema, "Wrong installed schema")
	end
	local root = requiredPart(model, "HumanoidRootPart")
	assert(model.PrimaryPart == root and root.Transparency == 1 and not root.CanCollide, "Wrong root")
	local warnings: { string } = {}
	local partCount, jointCount, motorCount, humanoidCount, muzzleCount = 0, 0, 0, 0, 0
	local expectedParts: { [Instance]: boolean } = { [root] = true }
	local expectedMotors: { [Instance]: boolean } = {}
	local expectedWelds: { [Instance]: boolean } = {}
	local objectParts: { [string]: BasePart } = {}
	local function checkWeld(part: BasePart, name: string, part0: BasePart, part1: BasePart): ()
		local weld = uniqueChild(part, name)
		assert(
			weld and weld:IsA("WeldConstraint") and weld.Part0 == part0 and weld.Part1 == part1 and weld.Enabled,
			`Wrong {name} on {part.Name}`
		)
		expectedWelds[weld] = true
	end
	local function checkMembers(leader: BasePart, leaderName: string, members: { string }): ()
		objectParts[leaderName] = leader
		expectedParts[leader] = true
		for _, member in members do
			if member ~= leaderName then
				local detail = requiredPart(model, member)
				assert(detail.Massless and not detail.CanCollide, `Wrong detail physics {member}`)
				checkWeld(detail, "DetailWeld", leader, detail)
				objectParts[member] = detail
				expectedParts[detail] = true
			end
		end
	end
	for _, partName in bodyParts(enemy) do
		local part = requiredPart(model, partName)
		assert(part.CanCollide == enemy.parts[partName].collide, `Wrong collision on {partName}`)
		assert(not part.Massless, `Body leader {partName} must carry mass`)
		if isR15 then
			assert(
				cfClose(part.CFrame.Rotation, CFrame.identity),
				`Rig-2 leader {partName} must have baked, world-aligned axes`
			)
		end
		checkMembers(part, enemy.parts[partName].leader, enemy.parts[partName].members)
	end
	for jointName, joint in enemy.joints do
		local parent = requiredPart(model, joint.part0)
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
		local pivot, rotation = vec(joint.position), jointRotation(enemy, jointName)
		assert(
			cfClose(motor.C0, CFrame.new((motor.Part0 :: BasePart).CFrame:PointToObjectSpace(pivot)) * rotation),
			`Wrong {jointName} C0 frame`
		)
		assert(
			cfClose(motor.C1, CFrame.new((motor.Part1 :: BasePart).CFrame:PointToObjectSpace(pivot)) * rotation),
			`Wrong {jointName} C1 frame`
		)
		expectedMotors[motor] = true
		jointCount += 1
	end
	local handle = requiredPart(model, enemy.equipment.handleName)
	assert(not handle.CanCollide and handle.Massless, "Wrong equipment physics")
	checkMembers(handle, enemy.equipment.leader, enemy.equipment.members)
	checkWeld(handle, "EquipmentWeld", requiredPart(model, enemy.equipment.limb), handle)
	for _, object in enemy.objects do
		local part = objectParts[object.name]
		assert(part, `Missing object {object.name}`)
		if mode == "import" then
			assert(part:IsA("MeshPart") and part.MeshId ~= "", `Expected uploaded MeshPart {object.name}`)
		else
			assert(part:IsA("Part") and part:GetAttribute("StandIn") == true, `Expected stand-in Part {object.name}`)
		end
	end
	for _, attachment in enemy.attachments do
		local host = objectParts[attachment.part]
		assert(host, "Unknown attachment host")
		local found = uniqueChild(host, attachment.name)
		assert(
			found
				and found:IsA("Attachment")
				and (host == handle or table.find(enemy.equipment.members, attachment.part)),
			`Missing attachment {attachment.name}`
		)
		assert(
			(found.WorldPosition - vec(attachment.position)).Magnitude < FIT_LIMIT,
			`Attachment {attachment.name} misplaced`
		)
		assert(
			(found.WorldCFrame.LookVector - vec(attachment.look).Unit).Magnitude < AXIS_EPSILON,
			`Wrong attachment direction {attachment.name}`
		)
	end
	for _, item in model:GetDescendants() do
		assert(
			item.Archivable and not item:IsA("LuaSourceContainer"),
			"Every descendant must be Archivable; scripts forbidden in installed rigs"
		)
		if item:IsA("BasePart") then
			assert(expectedParts[item] and not item.Anchored, `Unexpected or anchored part {item.Name}`)
			partCount += 1
		elseif item:IsA("Motor6D") then
			assert(expectedMotors[item], `Unexpected Motor6D {item.Name}`)
			motorCount += 1
		elseif item:IsA("WeldConstraint") then
			assert(expectedWelds[item], `Unexpected WeldConstraint {item.Name}`)
		elseif item:IsA("Humanoid") then
			humanoidCount += 1
		elseif item:IsA("Attachment") and item.Name == spec.contract.muzzle then
			muzzleCount += 1
		end
	end
	assert(motorCount == #bodyParts(enemy) and jointCount == motorCount, "Wrong Motor6D count")
	assert(humanoidCount == 1, "Expected exactly one Humanoid")
	assert(muzzleCount == (if enemy.stem == "Lancer" then 1 else 0), "Wrong Muzzle count")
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
