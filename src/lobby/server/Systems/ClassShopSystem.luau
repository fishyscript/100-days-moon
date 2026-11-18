--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassNetwork = require(ReplicatedStorage.Shared.Modules.ClassNetwork)
local ClassRules = require(ReplicatedStorage.Shared.Modules.ClassRules)
local StockRules = require(ReplicatedStorage.Shared.Modules.ClassStockRules)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local CoinFlowAnalytics = require(ServerScriptService.ServerShared.Analytics.CoinFlowAnalytics)
local ShopPolicy = require(ServerScriptService.ServerShared.Shop.ShopPolicy)
local ShopRules = require(ReplicatedStorage.Shared.Modules.ShopRules)
local CLASS_CONFIG = GameConfig.CLASSES
local MENU_CONFIG = GameConfig.LOBBY_CLASSES
local QUEUE_CONFIG = GameConfig.LOBBY_QUEUE
local Packets = ClassNetwork.Packets
local random = Random.new()
local function sample(): number
	return random:NextNumber()
end
local ClassShopSystem = { Priority = 20 }
type Pending = { sessionId: number, revision: number, requestId: number, code: string }
type State = {
	profile: {}?,
	confirmed: ClassNetwork.Snapshot,
	linked: boolean,
	open: boolean,
	busy: boolean,
	pending: Pending?,
	wake: thread?,
	sequence: number,
	lastCommand: number,
	lastSync: number,
	resultRequestId: number,
	resultCode: string,
}
local states: { [Player]: State } = {}
local initialized = false
local MESSAGES: { [string]: string } = {
	Unlocked = "CLASS UNLOCKED",
	Equipped = "CLASS EQUIPPED",
	Rerolled = "STOCK REROLLED",
	LuckyRerolled = "LUCKY STOCK REROLLED",
	StockExpired = "STOCK REFRESHED — PLEASE TRY AGAIN",
	StockRefreshed = "STOCK REFRESHED",
	InvalidProfile = "PROFILE NOT READY",
	InvalidClass = "CLASS UNAVAILABLE",
	InvalidAction = "INVALID ACTION",
	InvalidRequest = "INVALID REQUEST",
	StaleRevision = "SHOP UPDATED — PLEASE TRY AGAIN",
	NoStock = "OUT OF STOCK",
	LuckyUnavailable = "GET LUCKY REROLLS IN THE SHOP",
	RandomRestricted = "REROLLS AREN'T AVAILABLE IN YOUR REGION",
	AlreadyOwned = "CLASS ALREADY OWNED",
	InsufficientFunds = "INSUFFICIENT COINS",
	NotOwned = "UNLOCK THIS CLASS FIRST",
	AlreadyEquipped = "CLASS ALREADY EQUIPPED",
	Busy = "CLASS CHANGE STILL SAVING",
	Queued = "LEAVE THE EXPEDITION QUEUE FIRST",
	TravelPending = "EXPEDITION DEPARTURE IN PROGRESS",
	TooFar = "MOVE CLOSER TO THE CLASS SPECIALIST",
	Wait = "PLEASE WAIT",
}
local function capture(player: Player): ClassNetwork.Snapshot
	local profile = PlayerDataService.GetProfileData(player)
	local overview = PlayerDataService.GetSnapshot(player)
	local classes = PlayerDataService.GetClassSnapshot(player)
	local stock = StockRules.Normalize(if profile then profile.ClassShop else nil)
	-- The saved stock only; applyLucky opens every class where rerolls are banned.
	local available = {}
	for _, id in CLASS_CONFIG.SHOP_ORDER do
		if stock.Available[id] then
			table.insert(available, id)
		end
	end
	return {
		requestId = 0,
		snapshotSequence = 0,
		revision = classes.revision,
		ready = overview.ready,
		starDust = overview.starDust,
		equippedClassId = classes.equippedClassId,
		ownedClassIds = table.clone(classes.ownedClassIds),
		busy = false,
		message = "",
		stockReady = stock.Day == StockRules.GetDay(os.time()),
		stockDay = stock.Day,
		stockRollSerial = stock.RollSerial,
		inStockClassIds = available,
		resetAt = if stock.Day >= 0 then (stock.Day + 1) * CLASS_CONFIG.SHOP.RESET_INTERVAL_SECONDS else 0,
		luckyAvailable = false,
		luckyRerolls = 0,
		randomRestricted = true,
		resultRequestId = 0,
		resultCode = "",
	}
end
-- Rerolls are banned for this player: the region check said so, or failed.
local function knownRestricted(player: Player): boolean
	return ShopPolicy.IsKnown(player) and ShopPolicy.IsRestricted(player)
end
-- Lucky and region state are read fresh on every publish: the shop can grant
-- rerolls at any time, and the region check can answer late. Until it answers,
-- rerolls are hidden but the stock still applies.
local function applyLucky(player: Player, value: ClassNetwork.Snapshot)
	local profile = PlayerDataService.GetProfileData(player)
	local rollsHidden = ShopPolicy.IsRestricted(player)
	local rerolls = if profile then ShopRules.Normalize(profile.Shop).LuckyRerolls else 0
	local studio = RunService:IsStudio()
	value.randomRestricted = rollsHidden
	-- Studio's Lucky roll is free and spends nothing, so its button reads TEST.
	value.luckyRerolls = if studio then 0 else rerolls
	value.luckyAvailable = not rollsHidden and (studio or rerolls > 0)
	if knownRestricted(player) then
		value.inStockClassIds = table.clone(CLASS_CONFIG.SHOP_ORDER)
	end
end
local function cancelWake(state: State)
	if state.wake then
		task.cancel(state.wake)
		state.wake = nil
	end
end
local function getState(player: Player): State
	local profile = PlayerDataService.GetProfileData(player)
	local state = states[player]
	if state == nil then
		state = {
			profile = profile,
			confirmed = capture(player),
			linked = false,
			open = false,
			busy = false,
			pending = nil,
			wake = nil,
			sequence = 0,
			lastCommand = -math.huge,
			lastSync = -math.huge,
			resultRequestId = 0,
			resultCode = "",
		}
		states[player] = state
	elseif state.profile ~= profile then
		cancelWake(state)
		state.profile = profile
		state.pending = nil
		state.busy = false
		state.confirmed = capture(player)
		state.resultRequestId = 0
		state.resultCode = ""
	end
	return state
end
local function publish(player: Player, state: State, requestId: number, code: string?)
	if player.Parent ~= Players or states[player] ~= state or not state.linked then
		return
	end
	local value = table.clone(state.confirmed)
	value.ownedClassIds = table.clone(value.ownedClassIds)
	value.inStockClassIds = table.clone(value.inStockClassIds)
	state.sequence = (state.sequence + 1) % 4294967296
	value.snapshotSequence = state.sequence
	value.requestId = requestId
	value.busy = state.busy or player:GetAttribute(CLASS_CONFIG.ATTRIBUTES.MUTATION_PENDING) == true
	value.stockReady = value.ready and value.stockDay == StockRules.GetDay(os.time())
	applyLucky(player, value)
	value.resultRequestId = state.resultRequestId
	value.resultCode = state.resultCode
	value.message = MESSAGES[code or state.resultCode] or ""
	Packets.ClassSnapshot.sendTo(value, player)
end
local function isQueued(player: Player): boolean
	local zoneIndex = player:GetAttribute(QUEUE_CONFIG.ZONE_INDEX_ATTRIBUTE_NAME)
	return type(zoneIndex) == "number" and zoneIndex > 0
end

local function isNearOriginalNpc(player: Player): boolean
	local npc = Workspace:FindFirstChild(MENU_CONFIG.NPC_NAME)
	local promptParent = npc and npc:FindFirstChild(MENU_CONFIG.PROMPT_PARENT_NAME)
	local prompt = promptParent and promptParent:FindFirstChild(MENU_CONFIG.PROMPT_NAME)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		not (
			npc
			and npc:IsA("Model")
			and promptParent
			and promptParent:IsA("BasePart")
			and prompt
			and prompt:IsA("ProximityPrompt")
			and prompt.Enabled
			and root
			and root:IsA("BasePart")
			and humanoid
			and humanoid.Health > 0
		)
	then
		return false
	end
	-- Validate proximity against the authored NPC on the server.
	return (root.Position - promptParent.Position).Magnitude
		<= prompt.MaxActivationDistance + MENU_CONFIG.PROMPT_DISTANCE_TOLERANCE
end

local function invalidSession(player: Player, state: State): string?
	if
		player.Parent ~= Players
		or states[player] ~= state
		or not PlayerDataService.IsReady(player)
		or state.profile ~= PlayerDataService.GetProfileData(player)
	then
		return "InvalidProfile"
	end
	if isQueued(player) then
		return "Queued"
	end
	if player:GetAttribute(CLASS_CONFIG.ATTRIBUTES.TRAVEL_PENDING) == true then
		return "TravelPending"
	end
	if not isNearOriginalNpc(player) then
		return "TooFar"
	end
	return nil
end
local function reject(player: Player, state: State, requestId: number, code: string)
	state.resultRequestId = requestId
	state.resultCode = code
	publish(player, state, requestId, code)
end
local classBought = Instance.new("BindableEvent")
local refreshIfDue: (Player, State, number?) -> boolean
local scheduleMidnight: (Player, State) -> ()
local function beginMutation(
	player: Player,
	state: State,
	action: ClassRules.ShopAction,
	classId: string,
	expectedRevision: number,
	requestId: number,
	terminalCode: string?
)
	-- The data boundary publishes synchronously. Freeze presentation before entering it.
	state.confirmed = capture(player)
	state.busy = true
	cancelWake(state)
	local changed, code, revision, session = PlayerDataService.MutateClassShop(
		player,
		action,
		classId,
		expectedRevision,
		os.time(),
		RunService:IsStudio(),
		sample,
		knownRestricted(player)
	)
	if not changed or session == nil then
		state.busy = false
		if requestId ~= 0 then
			reject(player, state, requestId, code)
		else
			publish(player, state, 0, code)
		end
		scheduleMidnight(player, state)
		return
	end
	-- MutateClassShop has already published the new balance; this says why it changed
	-- (and does nothing for a class that cost nothing).
	if action == "Unlock" then
		CoinFlowAnalytics.Explain(player, AnalyticsConfig.ECONOMY.TRANSACTION_TYPES.Shop, classId)
		classBought:Fire(player, classId)
	elseif action == "Reroll" then
		CoinFlowAnalytics.Explain(
			player,
			AnalyticsConfig.ECONOMY.TRANSACTION_TYPES.Shop,
			AnalyticsConfig.ECONOMY.SKUS.ClassReroll
		)
	end
	local pending: Pending =
		{ sessionId = session, revision = revision, requestId = requestId, code = terminalCode or code }
	state.pending = pending
	publish(player, state, requestId, "Busy")
	task.spawn(function()
		while
			states[player] == state
			and state.pending == pending
			and PlayerDataService.IsClassMutationCurrent(player, pending.sessionId, pending.revision)
		do
			if PlayerDataService.ConfirmClassRevision(player, pending.sessionId, pending.revision) then
				if states[player] ~= state or state.pending ~= pending then
					return
				end
				state.pending = nil
				state.busy = false
				state.confirmed = capture(player)
				if pending.requestId ~= 0 then
					state.resultRequestId = pending.requestId
					state.resultCode = pending.code
				end
				-- A save crossing midnight confirms that exact roll before any next draw.
				if not refreshIfDue(player, state, nil) then
					publish(player, state, pending.requestId, pending.code)
					scheduleMidnight(player, state)
				end
				return
			end
			task.wait(CLASS_CONFIG.SHOP.SAVE_RETRY_SECONDS)
		end
		if states[player] == state and state.pending == pending then
			state.pending = nil
			state.busy = false
			getState(player)
			publish(player, state, 0, "InvalidProfile")
		end
	end)
end
refreshIfDue = function(player: Player, state: State, requestId: number?): boolean
	if
		(not state.open and requestId == nil)
		or state.busy
		or player:GetAttribute(CLASS_CONFIG.ATTRIBUTES.MUTATION_PENDING) == true
		or invalidSession(player, state) ~= nil
	then
		return false
	end
	local profile = PlayerDataService.GetProfileData(player)
	if profile == nil or StockRules.IsCurrent(profile.ClassShop, os.time()) then
		return false
	end
	beginMutation(
		player,
		state,
		"Refresh",
		"",
		profile.Classes.Revision,
		requestId or 0,
		if requestId then "StockExpired" else nil
	)
	return true
end
scheduleMidnight = function(player: Player, state: State)
	cancelWake(state)
	if not state.open or state.busy or invalidSession(player, state) ~= nil then
		return
	end
	state.wake = task.delay(StockRules.GetResetAt(os.time()) - os.time(), function()
		state.wake = nil
		if states[player] ~= state then
			return
		end
		if not refreshIfDue(player, state, nil) then
			scheduleMidnight(player, state)
		end
	end)
end
local function uint32(value: any): boolean
	return type(value) == "number" and value == value and value >= 0 and value <= 4294967295 and value % 1 == 0
end
local actions: { [number]: ClassRules.ShopAction } = {
	[ClassNetwork.Action.Unlock] = "Unlock",
	[ClassNetwork.Action.Equip] = "Equip",
	[ClassNetwork.Action.Reroll] = "Reroll",
	[ClassNetwork.Action.LuckyReroll] = "LuckyReroll",
}
local function handleCommand(request: any, player: Player?)
	if player == nil or player.Parent ~= Players or type(request) ~= "table" then
		return
	end
	if not uint32(request.requestId) or request.requestId == 0 then
		return
	end
	local state = getState(player)
	if
		not uint32(request.action)
		or not uint32(request.expectedRevision)
		or type(request.classId) ~= "string"
		or #request.classId > 64
		or type(request.shopOpen) ~= "boolean"
	then
		reject(player, state, request.requestId, "InvalidRequest")
		return
	end
	local sync = request.action == ClassNetwork.Action.Sync
	if sync then
		state.linked = true
	end
	if not state.linked then
		return
	end
	-- Process close even when a Sync is throttled so it cancels its midnight wake.
	state.open = request.shopOpen
	if not state.open then
		cancelWake(state)
	end
	if not sync and (state.busy or player:GetAttribute(CLASS_CONFIG.ATTRIBUTES.MUTATION_PENDING) == true) then
		-- Only the active transaction is still pending. A different request is
		-- discarded, so retain its rejection for recovery through a later Sync.
		local pending = state.pending
		if pending and pending.requestId == request.requestId then
			publish(player, state, request.requestId, "Busy")
		else
			reject(player, state, request.requestId, "Busy")
		end
		return
	end
	local last = if sync then state.lastSync else state.lastCommand
	local cooldown = if sync
		then CLASS_CONFIG.SHOP.SYNC_COOLDOWN_SECONDS
		else CLASS_CONFIG.SHOP.COMMAND_COOLDOWN_SECONDS
	if os.clock() - last < cooldown then
		if sync then
			scheduleMidnight(player, state)
		end
		if sync or state.busy then
			publish(player, state, request.requestId, "Wait")
		else
			reject(player, state, request.requestId, "Wait")
		end
		return
	end
	if sync then
		state.lastSync = os.clock()
	else
		state.lastCommand = os.clock()
	end
	if not state.busy and player:GetAttribute(CLASS_CONFIG.ATTRIBUTES.MUTATION_PENDING) ~= true then
		state.confirmed = capture(player)
	end
	if sync then
		if not refreshIfDue(player, state, nil) then
			publish(player, state, request.requestId, nil)
			scheduleMidnight(player, state)
		end
		return
	end
	local invalid = invalidSession(player, state)
	if invalid then
		reject(player, state, request.requestId, invalid)
		return
	end
	local action: ClassRules.ShopAction? = actions[request.action]
	if action == nil then
		reject(player, state, request.requestId, "InvalidAction")
		return
	end
	-- Only shop classes can be bought; an owned exclusive class (the Pioneer) can be equipped.
	if
		(action == "Unlock" and not ClassRules.IsShopClassId(request.classId))
		or (action == "Equip" and not ClassRules.IsValidClassId(request.classId))
	then
		reject(player, state, request.requestId, "InvalidClass")
		return
	end
	if (action == "Reroll" or action == "LuckyReroll") and request.classId ~= "" then
		reject(player, state, request.requestId, "InvalidClass")
		return
	end
	-- A roll waits for the region check: it may turn out to be banned.
	if (action == "Reroll" or action == "LuckyReroll") and not ShopPolicy.IsKnown(player) then
		reject(player, state, request.requestId, "Wait")
		return
	end
	if refreshIfDue(player, state, request.requestId) then
		return
	end
	beginMutation(player, state, action, request.classId, request.expectedRevision, request.requestId, nil)
end
-- For analytics only (LobbyAnalyticsSystem): a class was bought with Coins.
function ClassShopSystem.OnClassBought(callback: (Player, string) -> ()): RBXScriptConnection
	return classBought.Event:Connect(callback)
end

function ClassShopSystem.Init()
	if initialized then
		return
	end
	initialized = true
	Packets.ClassCommand.listen(handleCommand)
	PlayerDataService.OnSnapshotChanged(function(player)
		local state = getState(player)
		if not state.busy and player:GetAttribute(CLASS_CONFIG.ATTRIBUTES.MUTATION_PENDING) ~= true then
			state.confirmed = capture(player)
		end
		if not refreshIfDue(player, state, nil) then
			publish(player, state, 0, nil)
		end
	end)
	-- The region check answers after join: show or hide rerolls and the
	-- whole-catalog stock as soon as it does.
	ShopPolicy.OnChanged(function(player: Player)
		local state = states[player]
		if state then
			publish(player, state, 0, nil)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local state = states[player]
		if state then
			cancelWake(state)
		end
		states[player] = nil
	end)
end
return ClassShopSystem
