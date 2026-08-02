--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local STATE_FOLDER_NAME = "RagdollUtilityState"
local STATE_OWNED_ATTRIBUTE = "RagdollUtilityOwned"
local GENERATED_ATTRIBUTE = "RagdollUtilityGenerated"
local HUMANOID_REFERENCE_NAME = "HumanoidReference"
local ANIMATION_CONSTRAINT_STATE_NAME = "AnimationConstraintState"
local JOINT_STATE_NAME = "JointState"
local PART_STATE_NAME = "PartState"
local INSTANCE_REFERENCE_NAME = "InstanceReference"
local ATTACHMENT_0_REFERENCE_NAME = "Attachment0Reference"
local ATTACHMENT_1_REFERENCE_NAME = "Attachment1Reference"

local RagdollUtility = {}

local function isRootJointName(name: string): boolean
	return name == "Root" or name == "RootJoint"
end

local function createReference(name: string, value: Instance, parent: Instance): ObjectValue
	local reference = Instance.new("ObjectValue")
	reference.Name = name
	reference.Value = value
	reference.Parent = parent
	return reference
end

local function getReference(parent: Instance, name: string): Instance?
	local reference = parent:FindFirstChild(name)
	if reference and reference:IsA("ObjectValue") then
		return reference.Value
	end
	return nil
end

local function isOwnedStateFolder(instance: Instance): boolean
	return instance:IsA("Folder") and instance:GetAttribute(STATE_OWNED_ATTRIBUTE) == true
end

local function saveHumanoidState(stateFolder: Folder, humanoid: Humanoid)
	createReference(HUMANOID_REFERENCE_NAME, humanoid, stateFolder)
	stateFolder:SetAttribute("HumanoidAutoRotate", humanoid.AutoRotate)
	stateFolder:SetAttribute("HumanoidPlatformStand", humanoid.PlatformStand)
	stateFolder:SetAttribute("HumanoidSit", humanoid.Sit)

	humanoid.AutoRotate = false
	humanoid:ChangeState(Enum.HumanoidStateType.Physics)
end

local function savePartState(stateFolder: Folder, part: BasePart)
	local partState = Instance.new("Folder")
	partState.Name = PART_STATE_NAME
	partState:SetAttribute("CanCollide", part.CanCollide)
	partState:SetAttribute("CanQuery", part.CanQuery)
	partState:SetAttribute("CanTouch", part.CanTouch)
	createReference(INSTANCE_REFERENCE_NAME, part, partState)
	partState.Parent = stateFolder

	part.CanCollide = part.Name ~= "HumanoidRootPart" and not part.Massless
	local canSetOwnership = part:CanSetNetworkOwnership()
	if canSetOwnership then
		part:SetNetworkOwner(nil)
	end
end

local function saveJointState(stateFolder: Folder, motor: Motor6D, jointIndex: number): boolean
	local part0 = motor.Part0
	local part1 = motor.Part1
	if part0 == nil or part1 == nil then
		return false
	end

	local jointState = Instance.new("Folder")
	jointState.Name = JOINT_STATE_NAME
	jointState:SetAttribute("MotorEnabled", motor.Enabled)
	jointState:SetAttribute("MotorTransform", motor.Transform)
	createReference(INSTANCE_REFERENCE_NAME, motor, jointState)

	local attachment0 = Instance.new("Attachment")
	attachment0.Name = `RagdollAttachment0_{jointIndex}`
	attachment0.CFrame = motor.C0
	attachment0:SetAttribute(GENERATED_ATTRIBUTE, true)
	attachment0.Parent = part0
	createReference(ATTACHMENT_0_REFERENCE_NAME, attachment0, jointState)

	local attachment1 = Instance.new("Attachment")
	attachment1.Name = `RagdollAttachment1_{jointIndex}`
	attachment1.CFrame = motor.C1
	attachment1:SetAttribute(GENERATED_ATTRIBUTE, true)
	attachment1.Parent = part1
	createReference(ATTACHMENT_1_REFERENCE_NAME, attachment1, jointState)

	local socket = Instance.new("BallSocketConstraint")
	socket.Name = `RagdollSocket_{jointIndex}`
	socket.Attachment0 = attachment0
	socket.Attachment1 = attachment1
	socket.LimitsEnabled = true
	socket.UpperAngle = GameConfig.RAGDOLL.SOCKET_UPPER_ANGLE
	socket.TwistLimitsEnabled = true
	socket.TwistLowerAngle = GameConfig.RAGDOLL.SOCKET_TWIST_LOWER_ANGLE
	socket.TwistUpperAngle = GameConfig.RAGDOLL.SOCKET_TWIST_UPPER_ANGLE
	socket:SetAttribute(GENERATED_ATTRIBUTE, true)
	socket.Parent = jointState
	jointState.Parent = stateFolder

	motor.Enabled = false
	return true
end

local function saveAnimationConstraintState(stateFolder: Folder, constraint: AnimationConstraint)
	local constraintState = Instance.new("Folder")
	constraintState.Name = ANIMATION_CONSTRAINT_STATE_NAME
	constraintState:SetAttribute("Enabled", constraint.Enabled)
	constraintState:SetAttribute("IsKinematic", constraint.IsKinematic)
	constraintState:SetAttribute("Transform", constraint.Transform)
	constraintState:SetAttribute("LinearStrength", constraint.LinearStrength)
	constraintState:SetAttribute("LinearDamping", constraint.LinearDamping)
	constraintState:SetAttribute("AngularStrength", constraint.AngularStrength)
	constraintState:SetAttribute("AngularDamping", constraint.AngularDamping)
	constraintState:SetAttribute("MaxForce", constraint.MaxForce)
	constraintState:SetAttribute("MaxTorque", constraint.MaxTorque)
	createReference(INSTANCE_REFERENCE_NAME, constraint, constraintState)
	constraintState.Parent = stateFolder

	constraint.Enabled = true
	constraint.IsKinematic = false
	constraint.LinearStrength = 0
	constraint.LinearDamping = 0
	constraint.AngularStrength = 0
	constraint.AngularDamping = 0
	constraint.MaxForce = 0
	constraint.MaxTorque = 0
end

function RagdollUtility.Apply(model: Model): boolean
	local existingState = model:FindFirstChild(STATE_FOLDER_NAME)
	if existingState ~= nil then
		return isOwnedStateFolder(existingState)
	end

	local stateFolder = Instance.new("Folder")
	stateFolder.Name = STATE_FOLDER_NAME
	stateFolder:SetAttribute(STATE_OWNED_ATTRIBUTE, true)
	stateFolder.Parent = model

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		saveHumanoidState(stateFolder, humanoid)
	end

	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			savePartState(stateFolder, descendant)
		end
	end

	local jointIndex = 0
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Motor6D") and not isRootJointName(descendant.Name) then
			jointIndex += 1
			saveJointState(stateFolder, descendant, jointIndex)
		elseif descendant:IsA("AnimationConstraint") and not isRootJointName(descendant.Name) then
			saveAnimationConstraintState(stateFolder, descendant)
		end
	end

	return true
end

local function restoreAnimationConstraintState(constraintState: Folder): boolean
	local constraintInstance = getReference(constraintState, INSTANCE_REFERENCE_NAME)
	local enabled = constraintState:GetAttribute("Enabled")
	local isKinematic = constraintState:GetAttribute("IsKinematic")
	local transform = constraintState:GetAttribute("Transform")
	local linearStrength = constraintState:GetAttribute("LinearStrength")
	local linearDamping = constraintState:GetAttribute("LinearDamping")
	local angularStrength = constraintState:GetAttribute("AngularStrength")
	local angularDamping = constraintState:GetAttribute("AngularDamping")
	local maxForce = constraintState:GetAttribute("MaxForce")
	local maxTorque = constraintState:GetAttribute("MaxTorque")
	if
		constraintInstance == nil
		or not constraintInstance:IsA("AnimationConstraint")
		or type(enabled) ~= "boolean"
		or type(isKinematic) ~= "boolean"
		or typeof(transform) ~= "CFrame"
		or type(linearStrength) ~= "number"
		or type(linearDamping) ~= "number"
		or type(angularStrength) ~= "number"
		or type(angularDamping) ~= "number"
		or type(maxForce) ~= "number"
		or type(maxTorque) ~= "number"
	then
		return false
	end

	constraintInstance.Enabled = enabled
	constraintInstance.IsKinematic = isKinematic
	constraintInstance.Transform = transform
	constraintInstance.LinearStrength = linearStrength
	constraintInstance.LinearDamping = linearDamping
	constraintInstance.AngularStrength = angularStrength
	constraintInstance.AngularDamping = angularDamping
	constraintInstance.MaxForce = maxForce
	constraintInstance.MaxTorque = maxTorque
	return true
end

local function restoreJointState(jointState: Folder): boolean
	local motorInstance = getReference(jointState, INSTANCE_REFERENCE_NAME)
	local attachment0 = getReference(jointState, ATTACHMENT_0_REFERENCE_NAME)
	local attachment1 = getReference(jointState, ATTACHMENT_1_REFERENCE_NAME)

	for _, child in jointState:GetChildren() do
		if child:IsA("BallSocketConstraint") and child:GetAttribute(GENERATED_ATTRIBUTE) == true then
			child:Destroy()
		end
	end
	if attachment0 and attachment0:IsA("Attachment") then
		attachment0:Destroy()
	end
	if attachment1 and attachment1:IsA("Attachment") then
		attachment1:Destroy()
	end

	local wasEnabled = jointState:GetAttribute("MotorEnabled")
	local transform = jointState:GetAttribute("MotorTransform")
	if motorInstance == nil or not motorInstance:IsA("Motor6D") or type(wasEnabled) ~= "boolean" then
		return false
	end
	if typeof(transform) == "CFrame" then
		motorInstance.Transform = transform
	end
	motorInstance.Enabled = wasEnabled
	return true
end

local function restorePartState(partState: Folder): boolean
	local partInstance = getReference(partState, INSTANCE_REFERENCE_NAME)
	local canCollide = partState:GetAttribute("CanCollide")
	local canQuery = partState:GetAttribute("CanQuery")
	local canTouch = partState:GetAttribute("CanTouch")
	if
		partInstance == nil
		or not partInstance:IsA("BasePart")
		or type(canCollide) ~= "boolean"
		or type(canQuery) ~= "boolean"
		or type(canTouch) ~= "boolean"
	then
		return false
	end

	partInstance.CanCollide = canCollide
	partInstance.CanQuery = canQuery
	partInstance.CanTouch = canTouch
	local canSetOwnership = partInstance:CanSetNetworkOwnership()
	if canSetOwnership then
		partInstance:SetNetworkOwnershipAuto()
	end
	return true
end

local function restoreHumanoidState(stateFolder: Folder): boolean
	local humanoidInstance = getReference(stateFolder, HUMANOID_REFERENCE_NAME)
	if humanoidInstance == nil then
		return true
	end
	if not humanoidInstance:IsA("Humanoid") then
		return false
	end

	local autoRotate = stateFolder:GetAttribute("HumanoidAutoRotate")
	local platformStand = stateFolder:GetAttribute("HumanoidPlatformStand")
	local sit = stateFolder:GetAttribute("HumanoidSit")
	if type(autoRotate) ~= "boolean" or type(platformStand) ~= "boolean" or type(sit) ~= "boolean" then
		return false
	end

	humanoidInstance.AutoRotate = autoRotate
	humanoidInstance.PlatformStand = platformStand
	humanoidInstance.Sit = sit
	if humanoidInstance.Health > 0 then
		humanoidInstance:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
	return true
end

function RagdollUtility.Restore(model: Model): boolean
	local stateInstance = model:FindFirstChild(STATE_FOLDER_NAME)
	if stateInstance == nil then
		return true
	end
	if not stateInstance:IsA("Folder") or not isOwnedStateFolder(stateInstance) then
		return false
	end
	local stateFolder = stateInstance
	local restoredAll = true

	for _, child in stateFolder:GetChildren() do
		if child:IsA("Folder") and child.Name == JOINT_STATE_NAME then
			restoredAll = restoreJointState(child) and restoredAll
		elseif child:IsA("Folder") and child.Name == ANIMATION_CONSTRAINT_STATE_NAME then
			restoredAll = restoreAnimationConstraintState(child) and restoredAll
		end
	end
	for _, child in stateFolder:GetChildren() do
		if child:IsA("Folder") and child.Name == PART_STATE_NAME then
			restoredAll = restorePartState(child) and restoredAll
		end
	end

	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Attachment") and descendant:GetAttribute(GENERATED_ATTRIBUTE) == true then
			descendant:Destroy()
		end
	end
	restoredAll = restoreHumanoidState(stateFolder) and restoredAll
	stateFolder:Destroy()
	return restoredAll
end

return table.freeze(RagdollUtility)
