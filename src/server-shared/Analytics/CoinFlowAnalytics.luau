--!strict
-- Logs every change in a player's Coins once, with its reason
-- (docs/specs/analytics-funnel.md "Economy"). It watches the balance in profile
-- snapshots, so no grant or purchase path can be missed; the code that changes the
-- balance only says why, with Tag, just before or just after it does so. A change
-- nobody explains within the grace period is logged as "Other".

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)

export type Flow = "Source" | "Sink"
export type Log = (
	userId: number,
	flow: Flow,
	amount: number,
	endingBalance: number,
	transactionType: string,
	sku: string
) -> ()

type Reason = { transactionType: string, sku: string, at: number }
type Held = { delta: number, balance: number, at: number }
type State = { balance: number, reason: Reason?, held: Held? }

export type Tracker = {
	Observe: (userId: number, balance: number) -> (),
	Tag: (userId: number, transactionType: string, sku: string) -> (),
	-- Logs changes whose grace period has run out. Returns whether any are still held.
	Flush: () -> boolean,
	Forget: (userId: number) -> (),
	-- Sets the starting balance if none is known yet.
	Baseline: (userId: number, balance: number) -> (),
	-- Gives the reason for a change that has already been seen. Unlike Tag it never
	-- waits for a later change, so it is safe when the action may have cost nothing.
	Explain: (userId: number, transactionType: string, sku: string) -> (),
}

local ECONOMY = AnalyticsConfig.ECONOMY

local CoinFlowAnalytics = {}

local function isFinite(value: number): boolean
	return value == value and value ~= math.huge and value ~= -math.huge
end

-- The rules, with the clock and the log injected so tests can drive them.
function CoinFlowAnalytics.New(log: Log, clock: () -> number, graceSeconds: number): Tracker
	local states: { [number]: State } = {}

	local function emit(userId: number, delta: number, balance: number, transactionType: string, sku: string)
		log(userId, if delta > 0 then "Source" else "Sink", math.abs(delta), balance, transactionType, sku)
	end

	local function emitUnexplained(userId: number, held: Held)
		emit(userId, held.delta, held.balance, ECONOMY.TRANSACTION_TYPES.Other, ECONOMY.SKUS.Other)
	end

	local tracker = {}

	function tracker.Observe(userId: number, balance: number)
		if not isFinite(balance) or balance < 0 then
			return
		end
		local state = states[userId]
		if state == nil then
			-- The first balance seen is the baseline, not a change.
			states[userId] = { balance = balance }
			return
		end
		local delta = balance - state.balance
		if delta == 0 then
			return
		end
		state.balance = balance
		local reason = state.reason
		if reason ~= nil and clock() - reason.at <= graceSeconds then
			state.reason = nil
			emit(userId, delta, balance, reason.transactionType, reason.sku)
			return
		end
		state.reason = nil
		local held = state.held
		if held ~= nil then
			emitUnexplained(userId, held)
		end
		state.held = { delta = delta, balance = balance, at = clock() }
	end

	function tracker.Tag(userId: number, transactionType: string, sku: string)
		local state = states[userId]
		if state == nil then
			return
		end
		local held = state.held
		if held ~= nil then
			state.held = nil
			if clock() - held.at <= graceSeconds then
				emit(userId, held.delta, held.balance, transactionType, sku)
				return
			end
			emitUnexplained(userId, held)
		end
		state.reason = { transactionType = transactionType, sku = sku, at = clock() }
	end

	function tracker.Flush(): boolean
		local anyHeld = false
		local now = clock()
		for userId, state in states do
			local held = state.held
			if held ~= nil then
				if now - held.at > graceSeconds then
					state.held = nil
					emitUnexplained(userId, held)
				else
					anyHeld = true
				end
			end
		end
		return anyHeld
	end

	function tracker.Baseline(userId: number, balance: number)
		if states[userId] == nil and isFinite(balance) and balance >= 0 then
			states[userId] = { balance = balance }
		end
	end

	function tracker.Explain(userId: number, transactionType: string, sku: string)
		local state = states[userId]
		local held = if state then state.held else nil
		if state == nil or held == nil then
			return
		end
		state.held = nil
		if clock() - held.at <= graceSeconds then
			emit(userId, held.delta, held.balance, transactionType, sku)
		else
			emitUnexplained(userId, held)
		end
	end

	function tracker.Forget(userId: number)
		local state = states[userId]
		if state ~= nil and state.held ~= nil then
			emitUnexplained(userId, state.held)
		end
		states[userId] = nil
	end

	return tracker
end

local active: Tracker? = nil

-- Says why a player's Coins are about to change, or just changed. Safe to call before
-- Start and in a place that never starts the tracker: it then does nothing.
function CoinFlowAnalytics.Tag(player: Player, transactionType: string, sku: string)
	local tracker = active
	if tracker ~= nil then
		tracker.Tag(player.UserId, transactionType, sku)
	end
end

-- Says why a player's Coins just changed (the new balance is already published). Does
-- nothing if they didn't change.
function CoinFlowAnalytics.Explain(player: Player, transactionType: string, sku: string)
	local tracker = active
	if tracker ~= nil then
		tracker.Explain(player.UserId, transactionType, sku)
	end
end

-- Records a loading profile's balance before anything is applied to it, so coins from
-- messages waiting for the player are seen as a change.
function CoinFlowAnalytics.Baseline(player: Player, balance: number)
	local tracker = active
	if tracker ~= nil then
		tracker.Baseline(player.UserId, balance)
	end
end

-- Starts watching balances. `onSnapshotChanged` is PlayerDataService.OnSnapshotChanged,
-- passed in because PlayerDataService itself calls Tag.
function CoinFlowAnalytics.Start(
	onSnapshotChanged: (callback: (Player, { ready: boolean, starDust: number }) -> ()) -> any
)
	if active ~= nil then
		return
	end
	local Players = game:GetService("Players")
	local ServerScriptService = game:GetService("ServerScriptService")
	local GameAnalytics = require(ServerScriptService.ServerShared.Analytics.GameAnalytics)
	local grace = ECONOMY.REASON_GRACE_SECONDS
	local flushScheduled = false
	local tracker: Tracker
	local function scheduleFlush()
		if flushScheduled then
			return
		end
		flushScheduled = true
		task.delay(grace + ECONOMY.FLUSH_MARGIN_SECONDS, function()
			flushScheduled = false
			if tracker.Flush() then
				scheduleFlush()
			end
		end)
	end
	tracker = CoinFlowAnalytics.New(
		function(userId: number, flow: Flow, amount: number, balance: number, transactionType: string, sku: string)
			local player = Players:GetPlayerByUserId(userId)
			if player ~= nil then
				GameAnalytics.LogEconomy(player, flow, amount, balance, transactionType, sku)
			end
		end,
		os.clock,
		grace
	)
	active = tracker
	onSnapshotChanged(function(player: Player, snapshot: { ready: boolean, starDust: number })
		if snapshot.ready then
			tracker.Observe(player.UserId, snapshot.starDust)
			scheduleFlush()
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		tracker.Forget(player.UserId)
	end)
end

return CoinFlowAnalytics
