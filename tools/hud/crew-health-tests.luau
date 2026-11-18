--!strict
-- Executes PlayerLifeSystem and the production rejoin restoration against engine doubles.
local sources: { [string]: string } = {}
-- LOAD_PRODUCTION_SOURCES
local Color3 = {
	fromRGB = function(r: number, g: number, b: number): any
		return { R = r, G = g, B = b }
	end,
}
-- LOAD_CREW_CONFIG
local assertions = 0
local function expect(condition: boolean, message: string): ()
	assert(condition, message)
	assertions += 1
end
local function signal(): any
	local result: any = { connections = {} }
	function result:Connect(callback: (...any) -> ()): any
		local connection: any = { Connected = true, callback = callback }
		function connection:Disconnect(): ()
			self.Connected = false
		end
		table.insert(self.connections, connection)
		return connection
	end
	function result:Fire(...: any): ()
		for _, connection in table.clone(self.connections) do
			if connection.Connected then
				connection.callback(...)
			end
		end
	end
	function result:Count(): number
		local count = 0
		for _, connection in self.connections do
			if connection.Connected then
				count += 1
			end
		end
		return count
	end
	return result
end
local pending: { () -> () } = {}
local task: any = {}
function task.defer(callback: () -> ()): ()
	table.insert(pending, callback)
end
function task.spawn(callback: (...any) -> (), ...: any): ()
	callback(...)
end
function task.delay(_seconds: number, callback: () -> ()): ()
	table.insert(pending, callback)
end
local function flush(): ()
	local work = pending
	pending = {}
	for _, callback in work do
		callback()
	end
end
local function token(name: string): any
	return setmetatable({ name = name }, {
		__index = function(_self: any, key: string): any
			return token(key)
		end,
	})
end
local Players: any = { PlayerAdded = signal(), PlayerRemoving = signal(), list = {} }
function Players:GetPlayers(): { any }
	return table.clone(self.list)
end
local deaths = 0
local RunState: any = {}
function RunState.GetState(): string
	return "Waiting"
end
function RunState.IsActive(): boolean
	return true
end
function RunState.IsPlayerAliveInRun(player: any): boolean
	return player:GetAttribute("IsAlive") == true
end
function RunState.IsParticipant(player: any): boolean
	return player:GetAttribute("RunParticipant") == true
end
function RunState.CanPlayerTakeDamage(_player: any): boolean
	return true
end
function RunState.ReportAlive(player: any): ()
	player:SetAttribute("IsAlive", true)
end
function RunState.ReportDeath(_player: any): ()
	deaths += 1
end
function RunState.RestoreParticipant(player: any, alive: boolean): boolean
	player:SetAttribute("IsAlive", alive)
	player:SetAttribute("RunParticipant", true)
	return true
end
local RunOpeningSystem: any = {}
function RunOpeningSystem.IsRecoveringUserId(_userId: number): boolean
	return false
end
function RunOpeningSystem.IsVitalsProtected(): boolean
	return false
end
function RunOpeningSystem.TryBeginRecovery(_player: any): boolean
	return false
end
function RunOpeningSystem.ResolveRecovery(_player: any, _success: boolean): () end
local ClassState: any = {}
function ClassState.ApplyHumanoid(player: any, humanoid: any): ()
	humanoid.MaxHealth = player.classMax
	if humanoid.Health > humanoid.MaxHealth then
		humanoid.Health = humanoid.MaxHealth
	end
end
function ClassState.CloseKit(_player: any): () end
local function makeHumanoid(health: number): any
	local properties: any = { Health = health, MaxHealth = 100 }
	local methods: any = { HealthChanged = signal(), Died = signal(), maxChanged = signal() }
	function methods:GetPropertyChangedSignal(name: string): any
		assert(name == "MaxHealth")
		return self.maxChanged
	end
	function methods:FindFirstChildOfClass(name: string): any
		return if name == "Animator" then {} else nil
	end
	return setmetatable({}, {
		__index = function(_self: any, key: string): any
			return methods[key] or properties[key]
		end,
		__newindex = function(_self: any, key: string, value: any): ()
			local previous = properties[key]
			properties[key] = value
			if previous == value then
				return
			end
			if key == "Health" then
				methods.HealthChanged:Fire(value)
			elseif key == "MaxHealth" then
				methods.maxChanged:Fire()
			end
		end,
	})
end
local function makeCharacter(health: number): any
	local humanoid = makeHumanoid(health)
	local root: any = {
		Destroying = signal(),
		Position = {},
		IsA = function(_self: any, class: string): boolean
			return class == "BasePart"
		end,
	}
	local character: any = { Parent = {}, humanoid = humanoid, root = root, waitHook = nil }
	function character:WaitForChild(name: string): any
		if self.waitHook then
			self.waitHook()
		end
		assert(name == "Humanoid")
		return self.humanoid
	end
	function character:FindFirstChildOfClass(name: string): any
		return if name == "Humanoid" then self.humanoid else nil
	end
	function character:FindFirstChild(name: string): any
		return if name == "HumanoidRootPart" then self.root else nil
	end
	return character
end
local function makePlayer(id: number): any
	local player: any = {
		UserId = id,
		Name = tostring(id),
		Parent = Players,
		classMax = 80,
		CharacterAdded = signal(),
		CharacterRemoving = signal(),
		attributes = {},
	}
	function player:SetAttribute(name: string, value: any): ()
		self.attributes[name] = value
	end
	function player:GetAttribute(name: string): any
		return self.attributes[name]
	end
	function player:LoadCharacterAsync(): ()
		self.Character = makeCharacter(100)
		self.CharacterAdded:Fire(self.Character)
	end
	return player
end
local GameConfig = {
	OXYGEN = { SUFFOCATION_DAMAGE_PER_SECOND = 10, UPDATE_INTERVAL_SECONDS = 1 },
	PLAYER_ANIMATIONS = { ACTION_FADE_SECONDS = 0.1, DEATH_RAGDOLL_DELAY_SECONDS = 1 },
}
local modules: any = {
	GameConfig = GameConfig,
	AnalyticsConfig = { LAST_DAMAGE_CAUSE_ATTRIBUTE = "LastDamageCause" },
	HUDConfig = { CREWMATES = CrewConfig },
	ExpeditionClassState = ClassState,
	PlayerAnimationConfig = {
		GetCustom = function(_name: string): any
			return nil
		end,
	},
	RagdollUtility = { Apply = function(_character: any): () end },
	OnboardingAnalyticsSystem = { RecordDeath = function(_player: any): () end },
	RunOpeningSystem = RunOpeningSystem,
	RunState = RunState,
	SackSystem = { SpillContents = function(_player: any, _position: any): () end },
}
local environment: any = setmetatable({
	script = token("script"),
	task = task,
	Vector3 = { zero = {} },
	-- PlayerLifeSystem's death event; nothing here listens to it.
	Instance = {
		new = function(_className: string): any
			return { Fire = function(): () end, Event = { Connect = function(): () end } }
		end,
	},
	game = {
		GetService = function(_self: any, name: string): any
			if name == "Players" then
				return Players
			end
			if name == "ReplicatedStorage" then
				return token(name)
			end
			error("Unexpected service: " .. name)
		end,
	},
	require = function(module: any): any
		return assert(modules[module.name], "Unexpected dependency: " .. module.name)
	end,
}, { __index = getfenv() })
local function load(name: string, env: any): any
	local chunk, message = loadstring(assert(sources[name]), "@" .. name)
	assert(chunk, message)
	setfenv(chunk, env)
	return chunk()
end
local Life = load("PlayerLifeSystem", environment)
local player = makePlayer(1)
table.insert(Players.list, player)
Life.Init()
local first = player.Character
expect(player:GetAttribute("CrewHealth") == 80, "initial health must publish after class stats clamp it")
expect(player:GetAttribute("CrewMaxHealth") == 80, "initial max health must publish class stats")
first.humanoid.Health = 37.75
expect(player:GetAttribute("CrewHealth") == 37.75, "damage must update the raw server mirror")
first.humanoid.MaxHealth = 150
expect(player:GetAttribute("CrewMaxHealth") == 150, "max-health-only changes must update the mirror")
first.humanoid.Died:Fire()
expect(
	player:GetAttribute("CrewHealth") == 0 and player:GetAttribute("IsAlive") == false,
	"death must force zero even before the final HealthChanged"
)
first.humanoid.Health = 45
expect(player:GetAttribute("CrewHealth") == 0, "dead humanoid updates must not resurrect the mirror")
player.classMax = 125
player:LoadCharacterAsync()
local second = player.Character
expect(
	player:GetAttribute("CrewHealth") == 100 and player:GetAttribute("CrewMaxHealth") == 125,
	"respawn must replace health and max health"
)
first.humanoid.Health = 3
first.humanoid.MaxHealth = 2
first.humanoid.Died:Fire()
first.root.Destroying:Fire()
flush()
expect(
	player:GetAttribute("CrewHealth") == 100 and player:GetAttribute("IsAlive") == true,
	"old character callbacks must not affect a replacement"
)
expect(
	first.humanoid.HealthChanged:Count() == 0 and first.humanoid.maxChanged:Count() == 0,
	"old humanoid mirror connections must disconnect"
)
expect(
	first.humanoid.Died:Count() == 0 and first.root.Destroying:Count() == 0,
	"old character life connections must disconnect"
)

-- Exercise the real RunSessionSystem assignment, not a copied rejoin implementation.
local restoreEnv: any = setmetatable({
	Players = Players,
	RunState = RunState,
	closing = false,
	loadAliveCharacter = function(_player: any): (any, any)
		return second, second.humanoid
	end,
	LoadoutSystem = {
		RestoreRejoinSnapshot = function(...: any): boolean
			return true
		end,
	},
	RangedWeaponSystem = {
		RestoreRejoinChargeSnapshot = function(...: any): boolean
			return true
		end,
	},
	SackSystem = {
		RestoreRejoinSnapshot = function(...: any): boolean
			return true
		end,
	},
	CraftingSystem = {
		RestoreRejoinSnapshot = function(...: any): boolean
			return true
		end,
	},
	HungerSystem = {
		SetHungerForRejoin = function(...: any): boolean
			return true
		end,
	},
	restoreOxygenCapacityTier = function(...: any): boolean
		return true
	end,
	getMaxOxygen = function(_player: any): number
		return 45
	end,
}, { __index = getfenv() })
local restore = load("RestoreAliveSnapshot", restoreEnv)
expect(
	restore(player, { health = 42.5, oxygen = 30, hunger = 55, pendingStarDust = 0 }) == true,
	"production rejoin snapshot must succeed"
)
expect(player:GetAttribute("CrewHealth") == 42.5, "production rejoin health restoration must update the mirror")

player.CharacterRemoving:Fire(second)
player.Character = nil
expect(player:GetAttribute("CrewHealth") == 0, "character removal must immediately clear health")
second.humanoid.Health = 9
expect(player:GetAttribute("CrewHealth") == 0, "removed humanoid must not republish health")
expect(
	second.humanoid.HealthChanged:Count() == 0 and second.humanoid.maxChanged:Count() == 0,
	"character removal must disconnect the mirror"
)
flush()
expect(deaths == 2, "missing character must retain the existing death-report path")

-- A slow old CharacterAdded completion must not overwrite a newer character.
local stale = makeCharacter(17)
player.Character = stale
stale.waitHook = function(): ()
	stale.waitHook = nil
	player:LoadCharacterAsync()
end
player.CharacterAdded:Fire(stale)
local current = player.Character
expect(
	player:GetAttribute("CrewHealth") == 100 and player:GetAttribute("CrewMaxHealth") == 125,
	"stale character preparation must not replace the current mirror"
)
expect(stale.humanoid.HealthChanged:Count() == 0, "stale preparation must not leave a health subscription")
player.CharacterAdded:Fire(stale)
expect(player:GetAttribute("CrewHealth") == 100, "a late stale character event must not clear the current mirror")
current.humanoid.Health = 91
expect(player:GetAttribute("CrewHealth") == 91, "a late stale character event must preserve the current subscriptions")

Players.PlayerRemoving:Fire(player)
player.Parent = nil
local before = player:GetAttribute("CrewHealth")
current.humanoid.Health = 7
current.humanoid.MaxHealth = 9
current.humanoid.Died:Fire()
expect(player:GetAttribute("CrewHealth") == before, "departed player's humanoid must no longer publish")
expect(
	current.humanoid.HealthChanged:Count() == 0 and current.humanoid.maxChanged:Count() == 0,
	"departure must disconnect all health subscriptions"
)
expect(
	player.CharacterAdded:Count() == 0 and player.CharacterRemoving:Count() == 0,
	"departure must disconnect per-player lifecycle subscriptions"
)
print(`PASS: {assertions} crew server health lifecycle assertions (offline)`)
