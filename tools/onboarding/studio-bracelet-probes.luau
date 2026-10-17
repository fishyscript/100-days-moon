--!strict
-- Temporary Studio QA helper. Copy to src/server/Tests/OnboardingBraceletProbes.luau
-- beside OnboardingPlayProbe.server.luau, then remove both copies after Play QA.
-- This module never initializes systems or grants player materials/equipment.
-- TrayFixtures creates and cleans up explicitly labeled world pickup fixtures.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local Systems = ServerScriptService.Server.Systems
local Bracelet = require(Systems.BraceletOnboardingSystem)
local Crafting = require(Systems.CraftingSystem)
local RunState = require(Systems.RunState)
local Shield = require(Systems.ShieldGenerator)
local WorldItems = require(Systems.WorldItemSystem)
local CONFIG = GameConfig.BRACELET_ONBOARDING
local CRAFTING = GameConfig.CRAFTING

type Request = { [string]: any }
local Probes = {}
local ACTIONS = {
	BraceletSnapshot = true,
	BraceletCraft = true,
	BraceletEquip = true,
	BraceletRecover = true,
	BraceletTrayRelease = true,
	BraceletGrindExisting = true,
	TrayFixtures = true,
}

local function vector(value: Vector3): { number }
	return { value.X, value.Y, value.Z }
end

local function getTray(): (BasePart, BasePart, BasePart)
	local map = assert(Workspace:FindFirstChild(CRAFTING.GAME_MAP_NAME), "GameMap missing")
	local area = assert(map:FindFirstChild(CRAFTING.CRAFT_AREA_NAME), "CraftArea missing")
	local fabricator = assert(area:FindFirstChild(CRAFTING.FABRICATOR_NAME), "Fabricator missing")
	local plate = fabricator:FindFirstChild(CRAFTING.BUILD_PLATE_NAME, true)
	local collision = fabricator:FindFirstChild(CRAFTING.COLLISION_CONTAINER_NAME)
	local support = if collision then collision:FindFirstChild(CRAFTING.BUILD_PLATE_SUPPORT_NAME) else nil
	local hover = fabricator:FindFirstChild(CRAFTING.OUTPUT.HOVER_PART_NAME)
	assert(plate and plate:IsA("BasePart"), "Authored build plate missing")
	assert(support and support:IsA("BasePart"), "Runtime build plate support missing")
	assert(hover and hover:IsA("BasePart"), "HoverPart missing")
	return plate, support, hover
end

local function getItemSummary(item: BasePart): Request
	return {
		fullName = item:GetFullName(),
		itemType = item:GetAttribute("ItemType"),
		outputId = item:GetAttribute("CraftedOutputId"),
		receiptId = item:GetAttribute(CONFIG.RECEIPT_ATTRIBUTE_NAME),
		recipeId = item:GetAttribute("CraftedRecipeId"),
		revision = item:GetAttribute("Revision"),
		state = item:GetAttribute("State"),
		pickupOwnerUserId = item:GetAttribute("PickupOwnerUserId"),
		position = vector(item.Position),
		size = vector(item.Size),
		anchored = item.Anchored,
		canCollide = item.CanCollide,
		locked = WorldItems.IsWorldItemLocked(item),
		openingRequired = item:GetAttribute(CONFIG.REQUIRED_COAL_ATTRIBUTE_NAME),
	}
end

local function findItem(request: Request, defaultBracelet: boolean?): BasePart?
	for _, candidate in CollectionService:GetTagged("WorldItem") do
		if not candidate:IsA("BasePart") or not candidate:IsDescendantOf(Workspace) then
			continue
		end
		if
			(request.outputId ~= nil and candidate:GetAttribute("CraftedOutputId") == request.outputId)
			or (request.receiptId ~= nil and candidate:GetAttribute(CONFIG.RECEIPT_ATTRIBUTE_NAME) == request.receiptId)
			or (request.fullName ~= nil and candidate:GetFullName() == request.fullName)
		then
			return candidate
		end
		if
			defaultBracelet
			and request.outputId == nil
			and request.receiptId == nil
			and request.fullName == nil
			and candidate:GetAttribute("ItemType") == CONFIG.ITEM_TYPE
		then
			return candidate
		end
	end
	return nil
end

local function balance(player: Player): Request
	return {
		coal = Crafting.GetMaterialCount(player, "Coal"),
		reservedCoal = Bracelet.GetReservedCoal(),
		unacquired = Workspace:GetAttribute(CONFIG.UNACQUIRED_COUNT_ATTRIBUTE_NAME),
		unfunded = Workspace:GetAttribute(CONFIG.UNFUNDED_COUNT_ATTRIBUTE_NAME),
		outstanding = Workspace:GetAttribute(CONFIG.OUTSTANDING_COUNT_ATTRIBUTE_NAME),
		stock = Crafting.GetRemainingStock(CONFIG.RECIPE_ID),
		acquired = player:GetAttribute(CONFIG.ACQUIRED_ATTRIBUTE_NAME),
		crafted = player:GetAttribute(CONFIG.CRAFTED_ATTRIBUTE_NAME),
		slot2 = player:GetAttribute(`HotbarSlot{GameConfig.LOADOUT.STORAGE_SLOT}ItemType`),
		storageItem = player:GetAttribute(`HotbarSlot{GameConfig.LOADOUT.STORAGE_SLOT}ItemType`),
		storageCapacity = player:GetAttribute("SackCapacity"),
	}
end

local function snapshot(player: Player): Request
	local outputs, coalItems, coalNodes, recipes = {}, {}, {}, {}
	local remainingOpeningYield = 0
	for _, instance in CollectionService:GetTagged("OreNode") do
		if instance:GetAttribute(CONFIG.REQUIRED_COAL_ATTRIBUTE_NAME) == true then
			local remaining = instance:GetAttribute("RemainingMaterialYield")
			remainingOpeningYield += if type(remaining) == "number" then remaining else 0
			table.insert(coalNodes, {
				id = instance:GetAttribute("NodeId"),
				nodeId = instance:GetAttribute("NodeId"),
				depositId = instance:GetAttribute("DepositId"),
				currentStage = instance:GetAttribute("Stage"),
				originalSize = instance:GetAttribute("OriginalSize"),
				remainingYield = remaining,
				position = if instance:IsA("Model") then vector(instance:GetPivot().Position) else nil,
			})
		end
	end
	for _, instance in CollectionService:GetTagged("WorldItem") do
		if instance:IsA("BasePart") and instance:IsDescendantOf(Workspace) then
			if instance:GetAttribute("CraftedOutputId") ~= nil then
				table.insert(outputs, getItemSummary(instance))
			elseif string.find(tostring(instance:GetAttribute("ItemType")), "Coal", 1, true) == 1 then
				table.insert(coalItems, getItemSummary(instance))
			end
		end
	end
	for _, recipe in CraftingCatalog.GetOrderedRecipes() do
		table.insert(recipes, {
			id = recipe.id,
			allowed = Bracelet.IsRecipeAllowed(player, recipe.id),
			affordable = Crafting.CanAfford(player, recipe.id),
			stock = Crafting.GetRemainingStock(recipe.id),
			levelUnlocked = Shield.GetLevel() >= recipe.requiredShieldLevel,
		})
	end
	local plate, support, hover = getTray()
	local authoredTop = plate.CFrame * Vector3.new(0, plate.Size.Y / 2, 0)
	local supportTop = support.CFrame * Vector3.new(0, support.Size.Y / 2, 0)
	return {
		balance = balance(player),
		phase = Workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE),
		originalCrew = RunState.GetOriginalCrewSize(),
		alive = RunState.IsPlayerAliveInRun(player),
		craftingContext = player:GetAttribute(CRAFTING.ACTIVE_ATTRIBUTE_NAME),
		shieldActive = Shield.IsActive(),
		shieldLevel = Shield.GetLevel(),
		missingReceipt = Bracelet.GetNextMissingReceiptId(),
		outputs = outputs,
		coalItems = coalItems,
		coalNodes = coalNodes,
		remainingOpeningYield = remainingOpeningYield,
		recipes = recipes,
		tray = {
			authoredTop = vector(authoredTop),
			supportTop = vector(supportTop),
			topMismatch = (authoredTop - supportTop).Magnitude,
			supportSize = vector(support.Size),
			authoredSize = vector(plate.Size),
			canCollide = support.CanCollide,
			hoverPosition = vector(hover.Position),
			hoverCanCollide = hover.CanCollide,
		},
	}
end

local function craft(player: Player, request: Request): Request
	local recipeId = if type(request.recipeId) == "string" then request.recipeId else CONFIG.RECIPE_ID
	local before = balance(player)
	local previous = player:GetAttribute(CRAFTING.ACTIVE_ATTRIBUTE_NAME)
	if request.simulateCraftingContext == true then
		player:SetAttribute(CRAFTING.ACTIVE_ATTRIBUTE_NAME, true)
	end
	local ok, accepted, reason, outputId = pcall(Crafting.TryCraft, player, recipeId)
	if request.simulateCraftingContext == true then
		player:SetAttribute(CRAFTING.ACTIVE_ATTRIBUTE_NAME, previous)
	end
	assert(ok, tostring(accepted))
	if accepted then
		task.wait(CRAFTING.OUTPUT.REVEAL_SECONDS + 0.1)
	end
	local item = if outputId then findItem({ outputId = outputId }) else nil
	return {
		accepted = accepted,
		reason = reason,
		outputId = outputId,
		syntheticServiceContext = request.simulateCraftingContext == true,
		before = before,
		after = balance(player),
		output = if item then getItemSummary(item) else nil,
	}
end

local function equip(player: Player, request: Request): Request
	local item = assert(findItem(request, true), "No matching bracelet output")
	local revision = item:GetAttribute("Revision")
	assert(type(revision) == "number", "Output has no interaction revision")
	local before = balance(player)
	local accepted, reason = WorldItems.TryUseUpgradeItem(player, item, revision)
	local duplicateAccepted, duplicateReason = nil, nil
	if request.testDuplicate == true then
		duplicateAccepted, duplicateReason = WorldItems.TryUseUpgradeItem(player, item, revision)
	end
	return {
		accepted = accepted,
		reason = reason,
		duplicateAccepted = duplicateAccepted,
		duplicateReason = duplicateReason,
		destroyed = item.Parent == nil,
		before = before,
		after = balance(player),
	}
end

local function recover(player: Player, request: Request): Request
	local item = assert(findItem(request, true), "No matching paid output")
	local receipt = item:GetAttribute(CONFIG.RECEIPT_ATTRIBUTE_NAME)
	assert(type(receipt) == "string", "Recovery probe requires a paid receipt")
	local oldOutputId = item:GetAttribute("CraftedOutputId")
	local before = balance(player)
	if request.lossMode == "belowWorld" then
		assert(WorldItems.SetItemCFrame(item, CFrame.new(0, CONFIG.OUTPUT_RECOVERY_MIN_Y - 10, 0)))
	else
		assert(WorldItems.DestroyItem(item), "Failed to destroy output")
	end
	local deadline = os.clock() + math.clamp(tonumber(request.timeoutSeconds) or 8, 1, 15)
	local restored: BasePart? = nil
	repeat
		task.wait(0.1)
		local candidate = findItem({ receiptId = receipt })
		if candidate and candidate:GetAttribute("CraftedOutputId") ~= oldOutputId then
			restored = candidate
		end
	until restored ~= nil or os.clock() >= deadline
	return {
		restored = restored ~= nil,
		receiptId = receipt,
		oldOutputId = oldOutputId,
		output = if restored then getItemSummary(restored) else nil,
		before = before,
		after = balance(player),
	}
end

local function partBottomAboveTray(item: BasePart, support: BasePart): number
	local minimum = math.huge
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			for _, z in { -1, 1 } do
				local corner = item.CFrame * (item.Size * Vector3.new(x, y, z) / 2)
				minimum = math.min(minimum, support.CFrame:PointToObjectSpace(corner).Y - support.Size.Y / 2)
			end
		end
	end
	return minimum
end

local function releaseOnTray(player: Player, request: Request): Request
	local item = assert(findItem(request), "Specify an existing outputId or fullName")
	local _, support = getTray()
	local accepted, revision, reason = WorldItems.TryBeginDrag(player, item)
	if not accepted then
		return { accepted = false, reason = reason, item = getItemSummary(item) }
	end
	local target = support.CFrame * Vector3.new(0, support.Size.Y / 2 + item.Size.Magnitude / 2 + 0.2, 0)
	WorldItems.EndDrag(player, revision, target)
	local minimumBottom = math.huge
	local deadline = os.clock() + math.clamp(tonumber(request.settleSeconds) or 2, 0.25, 5)
	while item.Parent ~= nil and os.clock() < deadline do
		minimumBottom = math.min(minimumBottom, partBottomAboveTray(item, support))
		task.wait(0.1)
	end
	return {
		accepted = true,
		destroyed = item.Parent == nil,
		requestedReleasePosition = vector(target),
		minimumHandleBottomAboveSupport = if minimumBottom < math.huge then minimumBottom else nil,
		finalHandleBottomAboveSupport = if item.Parent then partBottomAboveTray(item, support) else nil,
		item = if item.Parent then getItemSummary(item) else nil,
		balance = balance(player),
	}
end

local function grindExisting(player: Player, request: Request): Request
	local item = assert(findItem(request), "Specify fullName of an existing Coal pickup from BraceletSnapshot")
	local itemType = WorldItems.GetItemType(item)
	local definition = if itemType then CRAFTING.GRINDER.ITEMS[itemType] else nil
	assert(definition and definition.materialId == "Coal", "Only existing grindable Coal pickups are supported")
	assert(not WorldItems.IsWorldItemLocked(item), "Pickup is already locked")
	local map = assert(Workspace:FindFirstChild(CRAFTING.GAME_MAP_NAME))
	local grinder = assert(map:FindFirstChild(CRAFTING.GRINDER.MODEL_NAME, true), "Grinder missing")
	local intake = grinder:FindFirstChild(CRAFTING.GRINDER.VISUAL_HITBOX_NAME, true)
	assert(intake and intake:IsA("BasePart"), "Grinder intake missing")
	local before = balance(player)
	assert(WorldItems.SetLastInteractor(item, player))
	assert(WorldItems.SetItemCFrame(item, intake.CFrame * item.CFrame.Rotation))
	item.AssemblyLinearVelocity = Vector3.zero
	item.AssemblyAngularVelocity = Vector3.zero
	local deadline = os.clock() + math.clamp(tonumber(request.timeoutSeconds) or 8, 1, 15)
	repeat
		task.wait(0.1)
	until item.Parent == nil or os.clock() >= deadline
	return {
		setup = "Existing pickup placed inside real physical intake; real Grinder scan/process ran; no client drag proof",
		processed = item:GetAttribute("OpeningCoalProcessed") == true,
		destroyed = item.Parent == nil,
		expectedYield = definition.yieldCount,
		before = before,
		after = balance(player),
	}
end

local function trayVolume(item: BasePart, support: BasePart, player: Player): Request
	local root = WorldItems.GetItemRoot(item) or item
	local boxCFrame, boxSize = item.CFrame, item.Size
	if root:IsA("Model") then
		boxCFrame, boxSize = root:GetBoundingBox()
	end
	local minX, minY, minZ = math.huge, math.huge, math.huge
	local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			for _, z in { -1, 1 } do
				local point = support.CFrame:PointToObjectSpace(boxCFrame * (boxSize * Vector3.new(x, y, z) / 2))
				minX, minY, minZ = math.min(minX, point.X), math.min(minY, point.Y), math.min(minZ, point.Z)
				maxX, maxY, maxZ = math.max(maxX, point.X), math.max(maxY, point.Y), math.max(maxZ, point.Z)
			end
		end
	end
	local filters: { Instance } = { root }
	if player.Character then
		table.insert(filters, player.Character)
	end
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = filters
	overlap.RespectCanCollide = true
	overlap.MaxParts = 8
	local contacts: { string } = {}
	for _, part in Workspace:GetPartBoundsInBox(boxCFrame, boxSize, overlap) do
		table.insert(contacts, part:GetFullName())
	end
	local localCenter = support.CFrame:PointToObjectSpace(item.Position)
	return {
		position = vector(item.Position),
		cframe = { item.CFrame:GetComponents() },
		linearVelocity = vector(item.AssemblyLinearVelocity),
		angularVelocity = vector(item.AssemblyAngularVelocity),
		anchored = item.Anchored,
		canCollide = item.CanCollide,
		handleSize = vector(item.Size),
		boundsSize = vector(boxSize),
		localCenter = vector(localCenter),
		localBounds = { minX, minY, minZ, maxX, maxY, maxZ },
		bottomAboveSupport = minY - support.Size.Y / 2,
		centerInsideFootprint = math.abs(localCenter.X) <= support.Size.X / 2
			and math.abs(localCenter.Z) <= support.Size.Z / 2,
		boundsInsideFootprint = minX >= -support.Size.X / 2
			and maxX <= support.Size.X / 2
			and minZ >= -support.Size.Z / 2
			and maxZ <= support.Size.Z / 2,
		overlapCount = #contacts,
		overlapParts = contacts,
	}
end

local function safeTrayPlayerPose(player: Player, support: BasePart): CFrame
	local character = assert(player.Character, "Character missing")
	local filters: { Instance } = { character, WorldItems.GetWorldItemsContainer() }
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	ray.FilterDescendantsInstances = filters
	ray.RespectCanCollide = true
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = filters
	overlap.RespectCanCollide = true
	overlap.MaxParts = 1
	for _, fraction in { 0.55, 0.7 } do
		for step = 0, 15 do
			local angle = step * math.pi / 8
			local candidate = support.Position
				+ Vector3.new(math.cos(angle), 0, math.sin(angle)) * GameConfig.WORLD_ITEMS.GRAB_DISTANCE * fraction
			local ground = Workspace:Raycast(candidate + Vector3.yAxis * 24, -Vector3.yAxis * 64, ray)
			if ground and ground.Normal.Y >= 0.7 then
				local position = ground.Position + Vector3.yAxis * 3.2
				local facing = CFrame.lookAt(position, Vector3.new(support.Position.X, position.Y, support.Position.Z))
				if #Workspace:GetPartBoundsInBox(facing, Vector3.new(3.5, 5, 3.5), overlap) == 0 then
					return facing
				end
			end
		end
	end
	error("No clear standing pose near fabricator; no fixture spawned")
end

local function trayFixtures(player: Player, request: Request): Request
	assert(RunState.CanPlayerAct(player), "Player must be alive outside crafting/cinematics")
	assert(WorldItems.GetDraggedItem(player) == nil, "Release the current dragged item first")
	local allowed = { SpaceKnife = true, LunarBraceletT1 = true, EnergyRifle = true, Battery = true }
	local requestedTypes = if type(request.itemTypes) == "table"
		then request.itemTypes
		elseif type(request.itemType) == "string" then { request.itemType }
		else { "SpaceKnife", "LunarBraceletT1", "EnergyRifle", "Battery" }
	assert(#requestedTypes >= 1 and #requestedTypes <= 4, "Choose one through four fixture item types")
	for _, itemType in requestedTypes do
		assert((allowed :: { [string]: boolean })[itemType], "Unsupported fixture item type")
	end
	local offsetNames: { string } = if request.offset == nil
		then { "center", "front" }
		elseif request.offset == "all" then { "center", "left", "right", "front", "back" }
		else { tostring(request.offset) }
	local offsets = {
		center = Vector2.zero,
		left = Vector2.new(-1, 0),
		right = Vector2.new(1, 0),
		front = Vector2.new(0, -1),
		back = Vector2.new(0, 1),
	}
	for _, offsetName in offsetNames do
		assert((offsets :: { [string]: Vector2 })[offsetName], "offset must be center/left/right/front/back/all")
	end
	local _, support = getTray()
	local character = assert(player.Character)
	local root = character:FindFirstChild("HumanoidRootPart")
	assert(root and root:IsA("BasePart"), "Character root missing")
	local originalPivot, originalAnchored = character:GetPivot(), root.Anchored
	local rootToPivot = root.CFrame:ToObjectSpace(originalPivot)
	local playerPose = safeTrayPlayerPose(player, support)
	local before = balance(player)
	character:PivotTo(playerPose * rootToPivot)
	root.Anchored = true
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	local cases = {}
	local settleSeconds = math.clamp(tonumber(request.settleSeconds) or 1.25, 0.5, 2)
	for _, itemType in requestedTypes do
		for _, offsetName in offsetNames do
			local fixture: BasePart? = nil
			local success, result = pcall(function(): Request
				assert(RunState.CanPlayerAct(player), "Run stopped or player became unavailable")
				local spawnAt = support.Position + Vector3.yAxis * 8
				fixture = if itemType == "Battery"
					then WorldItems.SpawnItem(itemType, spawnAt, nil)
					else WorldItems.SpawnLoadoutPickup(itemType, spawnAt, nil)
				local item = assert(fixture, "Actual WorldItem spawn rejected fixture")
				item:SetAttribute("OnboardingTrayFixture", true)
				item.Anchored = true
				local initial = trayVolume(item, support, player)
				local bounds = initial.localBounds
				local halfX, halfZ = (bounds[4] - bounds[1]) / 2, (bounds[6] - bounds[3]) / 2
				local insetX = math.max(0, support.Size.X / 2 - halfX - 0.2)
				local insetZ = math.max(0, support.Size.Z / 2 - halfZ - 0.2)
				local offset = (offsets :: { [string]: Vector2 })[offsetName]
				local downwardExtent = initial.localCenter[2] - bounds[2]
				local releasePoint = support.CFrame
					* Vector3.new(offset.X * insetX, support.Size.Y / 2 + downwardExtent + 0.35, offset.Y * insetZ)
				local orientation = item.CFrame.Rotation
				local clear = false
				for lift = 0, 10 do
					local candidate = releasePoint + support.CFrame.UpVector * lift * 0.35
					assert(WorldItems.SetItemCFrame(item, CFrame.new(candidate) * orientation))
					local volume = trayVolume(item, support, player)
					if volume.overlapCount == 0 then
						releasePoint = candidate
						clear = true
						break
					end
				end
				assert(clear, "No clear fixture release volume above requested tray offset")
				local prepared = trayVolume(item, support, player)
				local accepted, revision, reason = WorldItems.TryBeginDrag(player, item)
				if not accepted then
					return {
						itemType = itemType,
						offset = offsetName,
						accepted = false,
						reason = reason,
						prepared = prepared,
					}
				end
				local afterBegin = trayVolume(item, support, player)
				WorldItems.UpdateDrag(player, revision, releasePoint, true)
				local afterMove = trayVolume(item, support, player)
				-- A stationary sample older than THROW_MAX_SAMPLE_SECONDS rebases the
				-- real release estimator. Do not zero release velocity after EndDrag.
				task.wait(GameConfig.WORLD_ITEMS.THROW_MAX_SAMPLE_SECONDS + 0.05)
				WorldItems.UpdateDrag(player, revision, item.Position, true)
				WorldItems.EndDrag(player, revision, nil)
				local released = trayVolume(item, support, player)
				local minimumBottom = released.bottomAboveSupport
				local deadline = os.clock() + settleSeconds
				while item.Parent and os.clock() < deadline do
					task.wait(0.05)
					minimumBottom = math.min(minimumBottom, trayVolume(item, support, player).bottomAboveSupport)
				end
				assert(item.Parent ~= nil, "Fixture disappeared before settlement")
				local settled = trayVolume(item, support, player)
				local repicked, repickRevision, repickReason = WorldItems.TryBeginDrag(player, item)
				if repicked then
					WorldItems.EndDrag(player, repickRevision, nil)
				end
				return {
					itemType = itemType,
					offset = offsetName,
					accepted = true,
					requestedReleasePosition = vector(releasePoint),
					prepared = prepared,
					afterBegin = afterBegin,
					afterUpdate = afterMove,
					released = released,
					settled = settled,
					minimumBottomAboveSupport = minimumBottom,
					repicked = repicked,
					repickReason = repickReason,
					trayPass = settled.boundsInsideFootprint
						and settled.bottomAboveSupport >= -0.2
						and settled.bottomAboveSupport <= 0.25
						and repicked,
				}
			end)
			local item = fixture
			if item and item.Parent then
				if WorldItems.GetDraggedItem(player) == item then
					local revision = item:GetAttribute("Revision")
					if type(revision) == "number" then
						WorldItems.EndDrag(player, revision, nil)
					end
				end
				WorldItems.DestroyItem(item)
			end
			table.insert(
				cases,
				if success
					then result
					else { itemType = itemType, offset = offsetName, error = tostring(result), trayPass = false }
			)
		end
	end
	if character.Parent and root.Parent then
		character:PivotTo(originalPivot)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		root.Anchored = originalAnchored
	end
	return {
		setup = "Synthetic world pickups from actual assets, real drag/release/repickup; no crafting resources or stock spent; fixtures cleaned up",
		playerPose = { playerPose:GetComponents() },
		stationaryReleaseRebaseSeconds = GameConfig.WORLD_ITEMS.THROW_MAX_SAMPLE_SECONDS + 0.05,
		settleSeconds = settleSeconds,
		cases = cases,
		before = before,
		after = balance(player),
	}
end

function Probes.IsAction(action: string): boolean
	return (ACTIONS :: { [string]: boolean })[action] == true
end

function Probes.Handle(action: string, request: Request, player: Player): any
	assert(RunService:IsStudio() and Workspace:GetAttribute("OnboardingPlayProbeEnabled") == true, "Studio QA disabled")
	if action == "BraceletSnapshot" then
		return snapshot(player)
	elseif action == "BraceletCraft" then
		return craft(player, request)
	elseif action == "BraceletEquip" then
		return equip(player, request)
	elseif action == "BraceletRecover" then
		return recover(player, request)
	elseif action == "BraceletTrayRelease" then
		return releaseOnTray(player, request)
	elseif action == "BraceletGrindExisting" then
		return grindExisting(player, request)
	elseif action == "TrayFixtures" then
		return trayFixtures(player, request)
	end
	error(`Unknown bracelet probe {action}`)
end

return table.freeze(Probes)
