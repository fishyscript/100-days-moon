--!strict
-- The one place that sends the analytics funnel's events (docs/specs/analytics-funnel.md).
-- Used by both places' servers. A failed or dropped event never affects play: every send
-- is wrapped, rate-limited and skipped in Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local DevRun = require(script.Parent.Parent.DevPanel.DevRun)

export type Step = AnalyticsConfig.Step
export type Fields = { string }
export type Flow = "Source" | "Sink"

-- The slice of AnalyticsService this module uses, so tests can pass a fake.
export type Service = {
	LogOnboardingFunnelStepEvent: (Service, Player, number, string?, { [string]: string }?) -> (),
	LogFunnelStepEvent: (Service, Player, string, string?, number, string?, { [string]: string }?) -> (),
	LogCustomEvent: (Service, Player, string, number?, { [string]: string }?) -> (),
	LogEconomyEvent: (
		Service,
		Player,
		any,
		string,
		number,
		number,
		string,
		string?,
		{ [string]: string }?
	) -> (),
}

export type Environment = {
	service: Service,
	isStudio: () -> boolean,
	clock: () -> number,
	playerCount: () -> number,
	isConnected: (Player) -> boolean,
	fieldKeys: { string },
	flowTypes: { Source: any, Sink: any },
	warn: (string) -> (),
}

local GameAnalytics = {}

local RATE = AnalyticsConfig.RATE
local environment: Environment? = nil
local tokens = 0
local lastRefillAt: number? = nil
local dropped = 0
local lastDropWarningAt = -math.huge

local function defaultEnvironment(): Environment
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	return {
		service = game:GetService("AnalyticsService") :: any,
		isStudio = function(): boolean
			return RunService:IsStudio()
		end,
		clock = os.clock,
		playerCount = function(): number
			return #Players:GetPlayers()
		end,
		isConnected = function(player: Player): boolean
			return player.Parent == Players
		end,
		fieldKeys = {
			Enum.AnalyticsCustomFieldKeys.CustomField01.Name,
			Enum.AnalyticsCustomFieldKeys.CustomField02.Name,
			Enum.AnalyticsCustomFieldKeys.CustomField03.Name,
		},
		flowTypes = {
			Source = Enum.AnalyticsEconomyFlowType.Source,
			Sink = Enum.AnalyticsEconomyFlowType.Sink,
		},
		warn = function(message: string)
			warn(message)
		end,
	}
end

local function getEnvironment(): Environment
	local current = environment
	if current ~= nil then
		return current
	end
	local created = defaultEnvironment()
	environment = created
	return created
end

local function isFinite(value: number): boolean
	return value == value and value ~= math.huge and value ~= -math.huge
end

local function perMinuteLimit(env: Environment): number
	return (RATE.BASE_PER_MINUTE + RATE.PER_PLAYER_PER_MINUTE * math.max(0, env.playerCount())) * RATE.SAFETY
end

-- A token bucket refilled at the per-minute rate, holding a quarter-minute burst.
local function takeToken(env: Environment): boolean
	local now = env.clock()
	local limit = perMinuteLimit(env)
	local last = lastRefillAt
	local capacity = math.max(1, limit * RATE.BURST_SHARE)
	if last == nil then
		tokens = capacity
	else
		tokens = math.min(capacity, tokens + math.max(0, now - last) * limit / 60)
	end
	lastRefillAt = now
	if tokens >= 1 then
		tokens -= 1
		return true
	end
	dropped += 1
	if now - lastDropWarningAt >= RATE.DROP_WARNING_INTERVAL_SECONDS then
		lastDropWarningAt = now
		env.warn(`[GameAnalytics] Dropped {dropped} events over the rate limit`)
		dropped = 0
	end
	return false
end

local function canSend(env: Environment, player: Player): boolean
	if not AnalyticsConfig.ENABLED then
		return false
	elseif env.isStudio() and not AnalyticsConfig.LOG_IN_STUDIO then
		return false
	elseif DevRun.IsActive() then
		-- A dev run sends no analytics (docs/specs/dev-panel.md).
		return false
	elseif not env.isConnected(player) then
		return false
	end
	return takeToken(env)
end

local function wireFields(env: Environment, fields: Fields?): { [string]: string }
	local wire: { [string]: string } = {}
	if fields ~= nil then
		for index, key in env.fieldKeys do
			local value = fields[index]
			if type(value) == "string" and value ~= "" then
				wire[key] = value
			end
		end
	end
	return wire
end

local function send(env: Environment, label: string, call: () -> ())
	local ok, failure = pcall(call :: () -> ...any)
	if not ok then
		env.warn(`[GameAnalytics] {label} failed: {failure}`)
	end
end

-- Tests replace the service, clock and Studio check; nil restores the real ones.
function GameAnalytics.Configure(nextEnvironment: Environment?)
	environment = nextEnvironment
	tokens = 0
	lastRefillAt = nil
	dropped = 0
	lastDropWarningAt = -math.huge
end

-- A step of the one-time onboarding funnel. Roblox counts each step once per player.
function GameAnalytics.LogOnboardingStep(player: Player, definition: Step, fields: Fields?)
	local env = getEnvironment()
	if not canSend(env, player) then
		return
	end
	send(env, `Onboarding step {definition.name}`, function()
		env.service:LogOnboardingFunnelStepEvent(player, definition.step, definition.name, wireFields(env, fields))
	end)
end

-- A step of a recurring funnel. Steps repeated under one session id are ignored by Roblox.
function GameAnalytics.LogFunnelStep(
	player: Player,
	funnelName: string,
	sessionId: string,
	definition: Step,
	fields: Fields?
)
	if sessionId == "" then
		return
	end
	local env = getEnvironment()
	if not canSend(env, player) then
		return
	end
	send(env, `Funnel {funnelName} step {definition.name}`, function()
		env.service:LogFunnelStepEvent(
			player,
			funnelName,
			sessionId,
			definition.step,
			definition.name,
			wireFields(env, fields)
		)
	end)
end

function GameAnalytics.LogCustom(player: Player, eventName: string, value: number, fields: Fields?)
	if not isFinite(value) then
		return
	end
	local env = getEnvironment()
	if not canSend(env, player) then
		return
	end
	send(env, `Event {eventName}`, function()
		env.service:LogCustomEvent(player, eventName, value, wireFields(env, fields))
	end)
end

-- A change in the player's Coins. Call it only after the new balance is saved.
function GameAnalytics.LogEconomy(
	player: Player,
	flow: Flow,
	amount: number,
	endingBalance: number,
	transactionType: string,
	sku: string
)
	if not isFinite(amount) or amount <= 0 or not isFinite(endingBalance) or endingBalance < 0 then
		return
	end
	local env = getEnvironment()
	if not canSend(env, player) then
		return
	end
	send(env, `Economy {flow} {sku}`, function()
		env.service:LogEconomyEvent(
			player,
			env.flowTypes[flow],
			AnalyticsConfig.ECONOMY.CURRENCY,
			amount,
			endingBalance,
			transactionType,
			sku,
			{}
		)
	end)
end

return GameAnalytics
