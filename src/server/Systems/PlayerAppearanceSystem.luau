--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

type ResolvedAppearance = {
	classicFaceId: number?,
	dynamicHeadTemplate: MeshPart?,
	hairTemplates: { Accessory },
	fallbackReason: string?,
}

type PlayerState = {
	appearance: ResolvedAppearance?,
	characterAddedConnection: RBXScriptConnection?,
}

local APPEARANCE = GameConfig.PLAYER_APPEARANCE
local FACE_DECAL_NAME = "face"
local DYNAMIC_HEAD_ATTRIBUTE = "UsesPlayerDynamicFace"
local APPLICATION_STARTED_ATTRIBUTE = "PlayerAppearanceApplicationStarted"
local PLAYER_HAIR_ATTRIBUTE = "AstronautPlayerHair"
local TEMPORARY_HEAD_NAME = "__PlayerDynamicHead"
local USING_DEFAULT_ATTRIBUTE = "UsingDefaultAstronautAppearance"
local FALLBACK_REASON_ATTRIBUTE = "AstronautAppearanceFallbackReason"

local PlayerAppearanceSystem = {
	Priority = 69,
}

local statesByPlayer: { [Player]: PlayerState } = {}

local function makeFallback(reason: string): ResolvedAppearance
	return {
		classicFaceId = nil,
		dynamicHeadTemplate = nil,
		hairTemplates = {},
		fallbackReason = reason,
	}
end

local function destroyAppearance(appearance: ResolvedAppearance)
	if appearance.dynamicHeadTemplate then
		appearance.dynamicHeadTemplate:Destroy()
	end
	for _, hair in appearance.hairTemplates do
		hair:Destroy()
	end
end

local function setFallbackState(player: Player, reason: string?)
	player:SetAttribute(USING_DEFAULT_ATTRIBUTE, reason ~= nil)
	player:SetAttribute(FALLBACK_REASON_ATTRIBUTE, reason)
end

local function findFaceDecal(head: BasePart): Decal?
	local namedFace = head:FindFirstChild("face") or head:FindFirstChild("Face")
	if namedFace and namedFace:IsA("Decal") then
		return namedFace
	end

	for _, child in head:GetChildren() do
		if child:IsA("Decal") and child.Face == Enum.NormalId.Front then
			return child
		end
	end
	return nil
end

local function getAuthoredCharacter(): Model?
	local character = StarterPlayer:FindFirstChild("StarterCharacter")
	return if character and character:IsA("Model") then character else nil
end

local function getAuthoredHairFit(): (CFrame?, Vector3?)
	local character = getAuthoredCharacter()
	local head = if character then character:FindFirstChild("Head") else nil
	if not head or not head:IsA("BasePart") then
		return nil, nil
	end
	local cap = head:FindFirstChild(APPEARANCE.COMMUNICATIONS_CAP_NAME)
	local bounds = if cap then cap:FindFirstChild(APPEARANCE.HAIR_FIT_BOUNDS_NAME) else nil
	if not bounds or not bounds:IsA("BasePart") then
		return nil, nil
	end
	return head.CFrame:ToObjectSpace(bounds.CFrame), bounds.Size
end

local function isGeneratedRigObject(instance: Instance): boolean
	return instance:IsA("JointInstance")
		or instance:IsA("WeldConstraint")
		or instance:IsA("Constraint")
		or instance:IsA("NoCollisionConstraint")
end

local function sanitizeDetachedTemplate(instance: Instance)
	for _, descendant in instance:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") or isGeneratedRigObject(descendant) then
			descendant:Destroy()
		elseif descendant:IsA("BasePart") then
			descendant.Anchored = false
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			descendant.Massless = true
			descendant.AssemblyLinearVelocity = Vector3.zero
			descendant.AssemblyAngularVelocity = Vector3.zero
		end
	end
	instance.Archivable = true
end

local function isHairAccessory(accessory: Accessory): boolean
	if accessory.AccessoryType == Enum.AccessoryType.Hair then
		return true
	end
	local handle = accessory:FindFirstChild("Handle")
	return handle ~= nil and handle:IsA("BasePart") and handle:FindFirstChild("HairAttachment") ~= nil
end

local function getHairSpecifications(description: HumanoidDescription): ({ any }?, string?)
	local succeeded, result = pcall(function(): { any }
		return description:GetAccessories(true)
	end)
	if not succeeded then
		return nil, tostring(result)
	end

	local hairSpecifications = {}
	for _, specification in result :: { any } do
		if specification.AccessoryType == Enum.AccessoryType.Hair then
			if specification.IsLayered == true and not APPEARANCE.ALLOW_LAYERED_HAIR then
				return nil, "LayeredHairDisabled"
			end
			table.insert(hairSpecifications, specification)
		end
	end
	return hairSpecifications, nil
end

local function createPreviewModel(description: HumanoidDescription, hairSpecifications: { any }): (Model?, string?)
	local previewDescription = Instance.new("HumanoidDescription")
	previewDescription.Head = description.Head
	previewDescription.Face = description.Face
	previewDescription.HeadColor = description.HeadColor
	previewDescription.MoodAnimation = description.MoodAnimation
	previewDescription.StaticFacialAnimation = description.StaticFacialAnimation
	previewDescription.HeadScale = description.HeadScale
	previewDescription.HeightScale = description.HeightScale
	previewDescription.WidthScale = description.WidthScale
	previewDescription.DepthScale = description.DepthScale
	previewDescription.BodyTypeScale = description.BodyTypeScale
	previewDescription.ProportionScale = description.ProportionScale

	local setSucceeded, setMessage = pcall(function()
		previewDescription:SetAccessories(hairSpecifications, true)
	end)
	if not setSucceeded then
		previewDescription:Destroy()
		return nil, tostring(setMessage)
	end

	local createSucceeded, result = pcall(function(): Model
		return Players:CreateHumanoidModelFromDescriptionAsync(previewDescription, Enum.HumanoidRigType.R15)
	end)
	previewDescription:Destroy()
	if not createSucceeded then
		return nil, tostring(result)
	end

	local preview = result :: Model
	preview.Name = "__PlayerAppearancePreview"
	for _, descendant in preview:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") then
			descendant:Destroy()
		elseif descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
		end
	end
	preview:PivotTo(CFrame.new(APPEARANCE.PREVIEW_POSITION))
	preview.Parent = Workspace
	task.wait(APPEARANCE.PREVIEW_SETTLE_SECONDS)
	return preview, nil
end

local function isSizeWithinBounds(size: Vector3): boolean
	local minimum = APPEARANCE.MIN_HEAD_SIZE
	local maximum = APPEARANCE.MAX_HEAD_SIZE
	return size.X >= minimum.X
		and size.Y >= minimum.Y
		and size.Z >= minimum.Z
		and size.X <= maximum.X
		and size.Y <= maximum.Y
		and size.Z <= maximum.Z
end

local function calculateHairBounds(
	head: BasePart,
	hairAccessories: { Accessory },
	fitRelativeCFrame: CFrame
): (Vector3?, Vector3?, number, string?)
	local fitWorldCFrame = head.CFrame * fitRelativeCFrame
	local minimum = Vector3.new(math.huge, math.huge, math.huge)
	local maximum = Vector3.new(-math.huge, -math.huge, -math.huge)
	local partCount = 0

	for _, accessory in hairAccessories do
		local handle = accessory:FindFirstChild("Handle")
		if not handle or not handle:IsA("BasePart") or not handle:FindFirstChild("HairAttachment") then
			return nil, nil, partCount, "HairAttachmentMissing"
		end

		for _, descendant in accessory:GetDescendants() do
			if descendant:IsA("BasePart") then
				if descendant:FindFirstChildOfClass("SpecialMesh") then
					return nil, nil, partCount, "LegacyHairBoundsUnsupported"
				end
				partCount += 1
				for xSign = -1, 1, 2 do
					for ySign = -1, 1, 2 do
						for zSign = -1, 1, 2 do
							local corner = Vector3.new(
								descendant.Size.X * xSign,
								descendant.Size.Y * ySign,
								descendant.Size.Z * zSign
							) * 0.5
							local worldPoint = descendant.CFrame:PointToWorldSpace(corner)
							local fitPoint = fitWorldCFrame:PointToObjectSpace(worldPoint)
							minimum = Vector3.new(
								math.min(minimum.X, fitPoint.X),
								math.min(minimum.Y, fitPoint.Y),
								math.min(minimum.Z, fitPoint.Z)
							)
							maximum = Vector3.new(
								math.max(maximum.X, fitPoint.X),
								math.max(maximum.Y, fitPoint.Y),
								math.max(maximum.Z, fitPoint.Z)
							)
						end
					end
				end
			end
		end
	end

	if partCount == 0 and #hairAccessories > 0 then
		return nil, nil, 0, "HairPartsMissing"
	end
	return minimum, maximum, partCount, nil
end

local function hairFitsBounds(minimum: Vector3, maximum: Vector3, fitSize: Vector3): boolean
	local margin = APPEARANCE.HAIR_BOUNDS_MARGIN
	local halfSize = fitSize * 0.5 - Vector3.new(margin, margin, margin)
	return minimum.X >= -halfSize.X
		and minimum.Y >= -halfSize.Y
		and minimum.Z >= -halfSize.Z
		and maximum.X <= halfSize.X
		and maximum.Y <= halfSize.Y
		and maximum.Z <= halfSize.Z
end

local function buildResolvedAppearance(
	description: HumanoidDescription,
	hairSpecifications: { any }
): (ResolvedAppearance, string?)
	if #hairSpecifications > APPEARANCE.MAX_HAIR_ACCESSORIES then
		return makeFallback("TooManyHairAccessories"), nil
	end

	local fitRelativeCFrame, fitSize = getAuthoredHairFit()
	if not fitRelativeCFrame or not fitSize then
		return makeFallback("HairFitBoundsMissing"), "The authored helmet hair fit volume is missing"
	end

	local preview, previewMessage = createPreviewModel(description, hairSpecifications)
	if not preview then
		return makeFallback("PreviewGenerationFailed"), previewMessage
	end

	local head = preview:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		preview:Destroy()
		return makeFallback("GeneratedHeadMissing"), nil
	end
	if not isSizeWithinBounds(head.Size) or head.Transparency > APPEARANCE.MAX_HEAD_TRANSPARENCY then
		preview:Destroy()
		return makeFallback("AbnormalHeadGeometry"), nil
	end

	local generatedHair = {}
	for _, child in preview:GetChildren() do
		if child:IsA("Accessory") and isHairAccessory(child) then
			table.insert(generatedHair, child)
		end
	end
	if #generatedHair ~= #hairSpecifications then
		preview:Destroy()
		return makeFallback("HairAssetMismatch"), nil
	end

	if #generatedHair > 0 then
		local minimum, maximum, partCount, boundsMessage = calculateHairBounds(head, generatedHair, fitRelativeCFrame)
		if boundsMessage or not minimum or not maximum then
			preview:Destroy()
			return makeFallback(boundsMessage or "HairBoundsUnavailable"), nil
		end
		if partCount > APPEARANCE.MAX_HAIR_BASE_PARTS then
			preview:Destroy()
			return makeFallback("HairGeometryTooComplex"), nil
		end
		if not hairFitsBounds(minimum, maximum, fitSize) then
			preview:Destroy()
			return makeFallback("HairOutsideHelmetBounds"), nil
		end
	end

	local usesDynamicHead = head:IsA("MeshPart")
		and head:FindFirstChildOfClass("FaceControls") ~= nil
		and head.MeshId ~= ""
	if not usesDynamicHead and description.Face <= 0 then
		preview:Destroy()
		return makeFallback("SupportedFaceMissing"), nil
	end

	local dynamicHeadTemplate: MeshPart? = nil
	if usesDynamicHead then
		local meshHead = head :: MeshPart
		meshHead.Parent = nil
		meshHead.Name = "Head"
		sanitizeDetachedTemplate(meshHead)
		dynamicHeadTemplate = meshHead
	end

	local hairTemplates = {}
	for _, hair in generatedHair do
		hair.Parent = nil
		sanitizeDetachedTemplate(hair)
		table.insert(hairTemplates, hair)
	end
	preview:Destroy()

	return {
		classicFaceId = if usesDynamicHead then nil else description.Face,
		dynamicHeadTemplate = dynamicHeadTemplate,
		hairTemplates = hairTemplates,
		fallbackReason = nil,
	},
		nil
end

local function resolveAppearance(player: Player): (ResolvedAppearance, string?)
	local succeeded, result = pcall(function(): HumanoidDescription
		return Players:GetHumanoidDescriptionFromUserIdAsync(player.UserId)
	end)
	if not succeeded then
		return makeFallback("AvatarLookupFailed"), tostring(result)
	end

	local description = result :: HumanoidDescription
	local hairSpecifications, hairMessage = getHairSpecifications(description)
	if not hairSpecifications then
		description:Destroy()
		return makeFallback(hairMessage or "HairDescriptionFailed"), hairMessage
	end

	local appearance, message = buildResolvedAppearance(description, hairSpecifications)
	description:Destroy()
	return appearance, message
end

local function applyClassicFace(character: Model, faceId: number): BasePart?
	local head = character:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return nil
	end

	local face = findFaceDecal(head)
	if not face then
		face = Instance.new("Decal")
		face.Name = FACE_DECAL_NAME
		face.Face = Enum.NormalId.Front
		face.Parent = head
	end
	face.Texture = `rbxassetid://{faceId}`
	return head
end

local function findNeck(character: Model, head: BasePart): Motor6D?
	for _, descendant in character:GetDescendants() do
		if
			descendant:IsA("Motor6D")
			and descendant.Name == "Neck"
			and (descendant.Part0 == head or descendant.Part1 == head)
		then
			return descendant
		end
	end
	return nil
end

local function replaceHeadReferences(character: Model, oldHead: BasePart, newHead: BasePart)
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("JointInstance") then
			if descendant.Part0 == oldHead then
				descendant.Part0 = newHead
			end
			if descendant.Part1 == oldHead then
				descendant.Part1 = newHead
			end
		elseif descendant:IsA("WeldConstraint") then
			if descendant.Part0 == oldHead then
				descendant.Part0 = newHead
			end
			if descendant.Part1 == oldHead then
				descendant.Part1 = newHead
			end
		end
	end
end

local function applyDynamicHead(character: Model, headTemplate: MeshPart): BasePart?
	local oldHead = character:FindFirstChild("Head")
	if not oldHead or not oldHead:IsA("BasePart") then
		return nil
	end
	if oldHead:GetAttribute(DYNAMIC_HEAD_ATTRIBUTE) == true then
		return oldHead
	end
	if not findNeck(character, oldHead) then
		return nil
	end

	local newHead = headTemplate:Clone()
	newHead.Name = TEMPORARY_HEAD_NAME
	newHead.CFrame = oldHead.CFrame
	newHead.Anchored = oldHead.Anchored
	newHead.CanCollide = oldHead.CanCollide
	newHead.CanTouch = oldHead.CanTouch
	newHead.CanQuery = oldHead.CanQuery
	newHead.Massless = oldHead.Massless
	newHead.CollisionGroup = oldHead.CollisionGroup
	newHead.RootPriority = oldHead.RootPriority
	newHead.AssemblyLinearVelocity = oldHead.AssemblyLinearVelocity
	newHead.AssemblyAngularVelocity = oldHead.AssemblyAngularVelocity
	newHead:SetAttribute(DYNAMIC_HEAD_ATTRIBUTE, true)
	newHead.Parent = character

	for _, child in oldHead:GetChildren() do
		if child:IsA("Model") or child:IsA("JointInstance") or child:IsA("WeldConstraint") then
			child.Parent = newHead
		end
	end
	replaceHeadReferences(character, oldHead, newHead)
	oldHead:Destroy()
	newHead.Name = "Head"
	return newHead
end

local function removeAuthoredFaceCover(character: Model)
	local faceCover = character:FindFirstChild(APPEARANCE.FACE_COVER_NAME)
	if faceCover and faceCover:IsA("Accessory") then
		faceCover:Destroy()
	end
end

local function restoreAuthoredFaceCover(character: Model, humanoid: Humanoid)
	if character:FindFirstChild(APPEARANCE.FACE_COVER_NAME) then
		return
	end
	local authoredCharacter = getAuthoredCharacter()
	local authoredCover = if authoredCharacter
		then authoredCharacter:FindFirstChild(APPEARANCE.FACE_COVER_NAME)
		else nil
	if not authoredCover or not authoredCover:IsA("Accessory") then
		warn("[PlayerAppearanceSystem] Cannot restore the authored face cover")
		return
	end

	local clone = authoredCover:Clone()
	sanitizeDetachedTemplate(clone)
	local succeeded, message = pcall(function()
		humanoid:AddAccessory(clone)
	end)
	if not succeeded then
		clone:Destroy()
		warn(`[PlayerAppearanceSystem] Failed to restore the authored face cover: {message}`)
	end
end

local function removeCommunicationsCap(head: BasePart)
	local cap = head:FindFirstChild(APPEARANCE.COMMUNICATIONS_CAP_NAME)
	if cap then
		cap:Destroy()
	end
end

local function removeAppliedHair(character: Model)
	for _, child in character:GetChildren() do
		if child:IsA("Accessory") and child:GetAttribute(PLAYER_HAIR_ATTRIBUTE) == true then
			child:Destroy()
		end
	end
end

local function attachHairTemplates(character: Model, humanoid: Humanoid, hairTemplates: { Accessory }): { Accessory }?
	local head = character:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") or not head:FindFirstChild("HairAttachment") then
		return nil
	end

	removeAppliedHair(character)
	local appliedHair = {}
	for _, template in hairTemplates do
		local hair = template:Clone()
		local handle = hair:FindFirstChild("Handle")
		if not handle or not handle:IsA("BasePart") or not handle:FindFirstChild("HairAttachment") then
			hair:Destroy()
			for _, applied in appliedHair do
				applied:Destroy()
			end
			return nil
		end
		hair:SetAttribute(PLAYER_HAIR_ATTRIBUTE, true)
		local succeeded = pcall(function()
			humanoid:AddAccessory(hair)
		end)
		if not succeeded then
			hair:Destroy()
			for _, applied in appliedHair do
				applied:Destroy()
			end
			return nil
		end
		table.insert(appliedHair, hair)
	end
	return appliedHair
end

local function verifyAppliedHair(head: BasePart, hairAccessories: { Accessory }): boolean
	local fitRelativeCFrame, fitSize = getAuthoredHairFit()
	if not fitRelativeCFrame or not fitSize then
		return false
	end
	local minimum, maximum, partCount, message = calculateHairBounds(head, hairAccessories, fitRelativeCFrame)
	if message or not minimum or not maximum or partCount > APPEARANCE.MAX_HAIR_BASE_PARTS then
		return false
	end
	if not hairFitsBounds(minimum, maximum, fitSize) then
		return false
	end

	for _, accessory in hairAccessories do
		for _, descendant in accessory:GetDescendants() do
			if descendant:IsA("BasePart") and descendant.AssemblyRootPart ~= head.AssemblyRootPart then
				return false
			end
		end
	end
	return true
end

local function finalizeHair(
	player: Player,
	character: Model,
	humanoid: Humanoid,
	head: BasePart,
	hairAccessories: { Accessory }
)
	task.delay(APPEARANCE.ATTACHMENT_VERIFY_SECONDS, function()
		if player.Character ~= character or character.Parent == nil or head.Parent ~= character then
			return
		end

		if verifyAppliedHair(head, hairAccessories) then
			removeAuthoredFaceCover(character)
			removeCommunicationsCap(head)
			setFallbackState(player, nil)
			return
		end

		for _, hair in hairAccessories do
			hair:Destroy()
		end
		restoreAuthoredFaceCover(character, humanoid)
		setFallbackState(player, "HairAttachmentValidationFailed")
	end)
end

local function applyAppearance(player: Player, state: PlayerState)
	if statesByPlayer[player] ~= state then
		return
	end
	local appearance = state.appearance
	local character = player.Character
	if not appearance or not character or character:GetAttribute(APPLICATION_STARTED_ATTRIBUTE) == true then
		return
	end
	if appearance.fallbackReason then
		character:SetAttribute(APPLICATION_STARTED_ATTRIBUTE, true)
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	character:SetAttribute(APPLICATION_STARTED_ATTRIBUTE, true)

	local head: BasePart?
	if appearance.dynamicHeadTemplate then
		head = applyDynamicHead(character, appearance.dynamicHeadTemplate)
	elseif appearance.classicFaceId then
		head = applyClassicFace(character, appearance.classicFaceId)
	end
	if not head then
		restoreAuthoredFaceCover(character, humanoid)
		setFallbackState(player, "AppearanceCommitFailed")
		return
	end

	if #appearance.hairTemplates == 0 then
		removeAuthoredFaceCover(character)
		setFallbackState(player, nil)
		return
	end

	local appliedHair = attachHairTemplates(character, humanoid, appearance.hairTemplates)
	if not appliedHair then
		restoreAuthoredFaceCover(character, humanoid)
		setFallbackState(player, "HairAttachmentFailed")
		return
	end
	finalizeHair(player, character, humanoid, head, appliedHair)
end

local function resolvePlayer(player: Player, state: PlayerState)
	local appearance, message = resolveAppearance(player)
	if statesByPlayer[player] ~= state then
		destroyAppearance(appearance)
		return
	end

	state.appearance = appearance
	setFallbackState(player, appearance.fallbackReason)
	if message then
		warn(
			`[PlayerAppearanceSystem] Failed to resolve {player.Name}'s appearance; using the authored default: {message}`
		)
	end
	applyAppearance(player, state)
end

local function setupPlayer(player: Player)
	if statesByPlayer[player] then
		return
	end
	if not APPEARANCE.ADAPT_PLAYER_FACES then
		-- The authored character already wears the face cover and cap, so nothing changes.
		setFallbackState(player, "Disabled")
		return
	end

	local state: PlayerState = {
		appearance = nil,
		characterAddedConnection = nil,
	}
	statesByPlayer[player] = state
	setFallbackState(player, "Resolving")
	state.characterAddedConnection = player.CharacterAdded:Connect(function(character)
		task.defer(function()
			if player.Character == character then
				applyAppearance(player, state)
			end
		end)
	end)
	task.spawn(resolvePlayer, player, state)
end

local function removePlayer(player: Player)
	local state = statesByPlayer[player]
	if not state then
		return
	end
	if state.characterAddedConnection then
		state.characterAddedConnection:Disconnect()
	end
	if state.appearance then
		destroyAppearance(state.appearance)
	end
	statesByPlayer[player] = nil
end

function PlayerAppearanceSystem.Init()
	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(removePlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
end

return PlayerAppearanceSystem
