--!strict

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.BraceletOnboardingRules)

local CONFIG = GameConfig.BRACELET_ONBOARDING
local state = Rules.NewState({})
local rosterFrozen = false
local initialized = false
local departedBeforeStart: { [number]: boolean } = {}
local outputByReceipt: { [string]: BasePart } = {}
local destructionByReceipt: { [string]: RBXScriptConnection } = {}
local redemptionInProgress: { [number]: boolean } = {}

local BraceletOnboardingSystem = { Priority = 39 }

-- With the starter bracelet granted on arrival nobody pays for one, so no coal is held
-- back and no bracelet is unfunded.
local function getReservedCoal(counts: Rules.Counts): number
	return if CONFIG.GRANT_ON_ARRIVAL
		then 0
		else Rules.GetReservedCoal(counts.unacquired, counts.outstanding, CONFIG.COAL_COST)
end

local function publish()
	local counts = Rules.GetCounts(state)
	Workspace:SetAttribute(CONFIG.UNACQUIRED_COUNT_ATTRIBUTE_NAME, counts.unacquired)
	Workspace:SetAttribute(CONFIG.OUTSTANDING_COUNT_ATTRIBUTE_NAME, counts.outstanding)
	Workspace:SetAttribute(CONFIG.UNFUNDED_COUNT_ATTRIBUTE_NAME, if CONFIG.GRANT_ON_ARRIVAL then 0 else counts.unfunded)
	Workspace:SetAttribute(CONFIG.RESERVED_COAL_ATTRIBUTE_NAME, getReservedCoal(counts))
end

local function clearOutputBinding(receiptId: string)
	local connection = destructionByReceipt[receiptId]
	if connection then
		connection:Disconnect()
	end
	destructionByReceipt[receiptId] = nil
	outputByReceipt[receiptId] = nil
end

local function trackOutput(receiptId: string, item: BasePart, physicalId: string)
	clearOutputBinding(receiptId)
	outputByReceipt[receiptId] = item
	item:SetAttribute(CONFIG.RECEIPT_ATTRIBUTE_NAME, receiptId)
	destructionByReceipt[receiptId] = item.Destroying:Connect(function()
		if Rules.MarkOutputMissing(state, receiptId, physicalId) then
			clearOutputBinding(receiptId)
			publish()
		end
	end)
end

local function getOutputIdentity(item: BasePart): (string?, string?)
	local receiptId = item:GetAttribute(CONFIG.RECEIPT_ATTRIBUTE_NAME)
	local physicalId = item:GetAttribute("CraftedOutputId")
	return if type(receiptId) == "string" then receiptId else nil,
		if type(physicalId) == "string" then physicalId else nil
end

function BraceletOnboardingSystem.IsRecipeAllowed(player: Player, recipeId: string): boolean
	return Rules.IsRecipeAllowed(
		player:GetAttribute(CONFIG.ACQUIRED_ATTRIBUTE_NAME) == true,
		recipeId,
		CONFIG.RECIPE_ID,
		CONFIG.GRANT_ON_ARRIVAL
	)
end

function BraceletOnboardingSystem.GetReservedCoal(): number
	return getReservedCoal(Rules.GetCounts(state))
end

function BraceletOnboardingSystem.HasUnfundedDemand(): boolean
	return not CONFIG.GRANT_ON_ARRIVAL and rosterFrozen and Rules.GetCounts(state).unfunded > 0
end

function BraceletOnboardingSystem.CanFundBracelet(): boolean
	return BraceletOnboardingSystem.HasUnfundedDemand()
end

function BraceletOnboardingSystem.RecordAcquired(player: Player, itemType: string): boolean
	if itemType ~= CONFIG.ITEM_TYPE or player.Parent ~= Players or not Rules.RecordAcquired(state, player.UserId) then
		return false
	end
	player:SetAttribute(CONFIG.ACQUIRED_ATTRIBUTE_NAME, true)
	publish()
	return true
end

function BraceletOnboardingSystem.MarkFinallyDeparted(userId: number)
	if not rosterFrozen then
		departedBeforeStart[userId] = true
	elseif Rules.RemoveParticipant(state, userId) then
		publish()
	end
end

-- The callback must not yield: materials and the paid obligation commit in the
-- same craft transaction, after a physical output was created successfully.
function BraceletOnboardingSystem.TryPurchaseOutput(
	player: Player,
	item: BasePart,
	spendMaterials: () -> boolean
): boolean
	local physicalId = item:GetAttribute("CraftedOutputId")
	local participant = state.participants[player.UserId]
	if
		player.Parent ~= Players
		or participant == nil
		or participant.departed
		or item:GetAttribute("ItemType") ~= CONFIG.ITEM_TYPE
		or type(physicalId) ~= "string"
		or physicalId == ""
		or item:GetAttribute(CONFIG.RECEIPT_ATTRIBUTE_NAME) ~= nil
		or not BraceletOnboardingSystem.CanFundBracelet()
	then
		return false
	end
	local receiptId = HttpService:GenerateGUID(false)
	if not spendMaterials() then
		return false
	end
	assert(
		Rules.TryPurchase(state, receiptId, player.UserId, physicalId),
		"[BraceletOnboardingSystem] Purchase changed during non-yielding material spend"
	)
	trackOutput(receiptId, item, physicalId)
	publish()
	return true
end

function BraceletOnboardingSystem.GetNextMissingReceiptId(): string?
	return Rules.GetNextMissingReceiptId(state)
end

function BraceletOnboardingSystem.RestoreOutput(receiptId: string, item: BasePart): boolean
	local physicalId = item:GetAttribute("CraftedOutputId")
	if
		item:GetAttribute("ItemType") ~= CONFIG.ITEM_TYPE
		or type(physicalId) ~= "string"
		or not Rules.BindOutput(state, receiptId, physicalId)
	then
		return false
	end
	trackOutput(receiptId, item, physicalId)
	publish()
	return true
end

function BraceletOnboardingSystem.CanRedeemOutput(player: Player, item: BasePart): boolean
	local receiptId, physicalId = getOutputIdentity(item)
	if
		player.Parent ~= Players
		or item:GetAttribute("ItemType") ~= CONFIG.ITEM_TYPE
		or redemptionInProgress[player.UserId]
	then
		return false
	end
	-- Authored or legacy unreceipted pickups still use the same empty-slot check.
	if receiptId == nil then
		local participant = state.participants[player.UserId]
		return participant ~= nil and not participant.departed and not participant.acquired
	end
	return physicalId ~= nil
		and outputByReceipt[receiptId] == item
		and Rules.CanRedeem(state, receiptId, player.UserId, physicalId)
end

-- applyPickup is the already-validated, non-yielding loadout mutation. Keep the
-- receipt live on failure and retire it before WorldItemSystem destroys the item.
function BraceletOnboardingSystem.TryRedeemOutput(player: Player, item: BasePart, applyPickup: () -> boolean): boolean
	if not BraceletOnboardingSystem.CanRedeemOutput(player, item) then
		return false
	end
	local receiptId, physicalId = getOutputIdentity(item)
	redemptionInProgress[player.UserId] = true
	local success, applied = pcall(applyPickup)
	redemptionInProgress[player.UserId] = nil
	if not success then
		warn(`[BraceletOnboardingSystem] Equipment application failed: {tostring(applied)}`)
		return false
	elseif applied ~= true then
		return false
	end
	if receiptId ~= nil and physicalId ~= nil then
		assert(
			Rules.RedeemReceipt(state, receiptId, physicalId),
			"[BraceletOnboardingSystem] Receipt changed during non-yielding equip"
		)
		clearOutputBinding(receiptId)
	end
	BraceletOnboardingSystem.RecordAcquired(player, CONFIG.ITEM_TYPE)
	publish()
	return true
end

-- Audit only the small fixed crew receipt set, never every world item. The
-- fabricator destroys invalid physical items before restoring their paid receipt.
function BraceletOnboardingSystem.GetLostOutputs(campPosition: Vector3): { BasePart }
	local lost: { BasePart } = {}
	for receiptId, item in outputByReceipt do
		local position = item.Position
		if
			not item:IsDescendantOf(Workspace)
			or position.Y < CONFIG.OUTPUT_RECOVERY_MIN_Y
			or (position - campPosition).Magnitude > CONFIG.OUTPUT_RECOVERY_MAX_DISTANCE_STUDS
		then
			local _, physicalId = getOutputIdentity(item)
			if physicalId ~= nil and Rules.MarkOutputMissing(state, receiptId, physicalId) then
				clearOutputBinding(receiptId)
				table.insert(lost, item)
			end
		end
	end
	return lost
end

function BraceletOnboardingSystem.BeginRun(userIds: { number })
	if rosterFrozen then
		return
	end
	state = Rules.NewState(userIds)
	rosterFrozen = true
	for _, userId in userIds do
		local player = Players:GetPlayerByUserId(userId)
		if player and player:GetAttribute(CONFIG.ACQUIRED_ATTRIBUTE_NAME) == true then
			Rules.RecordAcquired(state, userId)
		end
		if departedBeforeStart[userId] then
			Rules.RemoveParticipant(state, userId)
		end
	end
	table.clear(departedBeforeStart)
	publish()
end

function BraceletOnboardingSystem.Init()
	if initialized then
		return
	end
	initialized = true
	local function setupPlayer(player: Player)
		local participant = state.participants[player.UserId]
		player:SetAttribute(CONFIG.ACQUIRED_ATTRIBUTE_NAME, participant ~= nil and participant.acquired)
	end
	Players.PlayerAdded:Connect(setupPlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
	publish()
end

return BraceletOnboardingSystem
