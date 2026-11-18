--!strict

-- Looks and sounds for the field items (docs/assets/field-items.md). Cosmetic only, and it reads
-- replicated state only, so it needs no remote:
-- - Flare: a part under Workspace.Runtime.Flares (FieldItemSystem). A throw cue when it appears,
--   the template's flight trail while it flies, then its burn effect and a burn loop once the
--   server sets FlareLanded. Everything is parented to the flare part, so it goes with it.
-- - Med Gel: a player's MedGelHealing attribute. A heal cue and the heal effect on their root
--   part while it is true.
-- - Scanner: the local player's ScannerPingExpiresAt. A ping cue each time it changes.
--
-- Effect templates are Folders in ReplicatedStorage.Shared.Assets.VFX (instances in the place,
-- not Rojo). Each holds Attachments (with ParticleEmitters, Trails and Lights inside) and Trails;
-- an emitter with an EmitCount attribute bursts once when its phase starts, the rest run at
-- their Rate while the phase is on. A missing template or empty sound ID only warns once.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local SoundCueConfig = require(ReplicatedStorage.Shared.Config.SoundCueConfig)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)

local FIELD_ITEMS = GameConfig.FIELD_ITEMS
local FLARE = FIELD_ITEMS.FLARE
local MED_GEL = FIELD_ITEMS.MED_GEL
local SCANNER = FIELD_ITEMS.SCANNER
local PRESENTATION = FIELD_ITEMS.PRESENTATION
local RUNTIME_FOLDER_NAME = "Runtime"
local ROOT_PART_NAME = "HumanoidRootPart"

-- Attribute on a template emitter: burst this many particles when its phase starts.
local EMIT_COUNT_ATTRIBUTE = "EmitCount"
-- Attribute on a template emitter or light: off in Performance Mode.
local OPTIONAL_ATTRIBUTE = "PerformanceOptional"

type Phase = {
	instances: { Instance },
}

local FieldItemPresentationController = {
	Priority = 60,
}

local started = false
local warned: { [string]: boolean } = {}
local healEffects: { [Player]: Phase } = {}
local healCuePlayed: { [Player]: boolean } = {}

local function warnOnce(key: string, message: string): ()
	if warned[key] then
		return
	end
	warned[key] = true
	warn(`[FieldItemPresentationController] {message}`)
end

local function getTemplate(name: string): Instance?
	local assets = ReplicatedStorage.Shared:FindFirstChild("Assets")
	local vfx = if assets then assets:FindFirstChild("VFX") else nil
	local template = if vfx then vfx:FindFirstChild(name) else nil
	if template == nil or not template.Archivable then
		warnOnce(`Template:{name}`, `Missing Archivable ReplicatedStorage.Shared.Assets.VFX.{name}; no effect`)
		return nil
	end
	return template
end

-- Clones one phase (a child Folder of the template, or the whole template) onto `parent`.
-- Rate emitters, trails and lights start off; `setPhase` turns them on.
local function mountPhase(template: Instance, phaseName: string?, parent: BasePart): Phase?
	local source = if phaseName then template:FindFirstChild(phaseName) else template
	if source == nil then
		warnOnce(`Phase:{template.Name}:{phaseName}`, `{template:GetFullName()} has no {phaseName} folder`)
		return nil
	end
	local copy = source:Clone()
	local phase: Phase = { instances = copy:GetChildren() }
	local effects: { Instance } = {}
	-- Off before parenting, so nothing emits for a frame from a template saved enabled.
	for _, root in phase.instances do
		local list = root:GetDescendants()
		table.insert(list, root)
		for _, item in list do
			if item:IsA("ParticleEmitter") or item:IsA("Trail") or item:IsA("Beam") or item:IsA("Light") then
				(item :: any).Enabled = false
				table.insert(effects, item)
			end
		end
	end
	for _, child in phase.instances do
		child.Parent = parent
	end
	copy:Destroy()
	for _, item in effects do
		if item:GetAttribute(OPTIONAL_ATTRIBUTE) == true then
			GraphicsQuality.SuppressInPerformanceMode(item)
		end
	end
	return phase
end

local function eachEffect(phase: Phase, callback: (Instance) -> ()): ()
	for _, root in phase.instances do
		if root.Parent == nil then
			continue
		end
		callback(root)
		for _, item in root:GetDescendants() do
			callback(item)
		end
	end
end

local function setPhase(phase: Phase, enabled: boolean): ()
	eachEffect(phase, function(item: Instance): ()
		if item:IsA("ParticleEmitter") then
			local count = item:GetAttribute(EMIT_COUNT_ATTRIBUTE)
			if type(count) == "number" then
				if enabled then
					item:Emit(GraphicsQuality.ScaleParticleCount(count))
				end
			else
				GraphicsQuality.SetEnabled(item, enabled)
			end
		elseif item:IsA("Trail") or item:IsA("Beam") or item:IsA("Light") then
			GraphicsQuality.SetEnabled(item, enabled)
		end
	end)
end

-- Stops a phase and destroys it after its longest particle or trail has faded. It writes Enabled
-- directly: GraphicsQuality.SetEnabled(false) clears emitters and trails at once, and its change
-- handler takes a direct write as the new desired state without clearing.
local function retirePhase(phase: Phase): ()
	local linger = 0
	eachEffect(phase, function(item: Instance): ()
		if item:IsA("ParticleEmitter") then
			item.Enabled = false
			linger = math.max(linger, item.Lifetime.Max)
		elseif item:IsA("Trail") then
			item.Enabled = false
			linger = math.max(linger, item.Lifetime)
		elseif item:IsA("Beam") or item:IsA("Light") then
			(item :: any).Enabled = false
		end
	end)
	task.delay(linger, function(): ()
		for _, root in phase.instances do
			root:Destroy()
		end
	end)
end

local function makeLoop(name: string, parent: BasePart, rollOffMin: number, rollOffMax: number): Sound?
	local loop = SoundCueConfig.LOOPS[name]
	if loop == nil or loop.assetId == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = loop.assetId
	sound.Looped = true
	sound.Volume = 0
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = rollOffMin
	sound.RollOffMaxDistance = rollOffMax
	-- Under a part in Workspace it is 3D, and AudioMixer routes it to the SFX group.
	sound.Parent = parent
	sound:Play()
	TweenService:Create(sound, TweenInfo.new(PRESENTATION.LOOP_FADE_SECONDS), { Volume = loop.volume }):Play()
	return sound
end

-- Flare --------------------------------------------------------------------------------------

local function onFlareLanded(part: BasePart, flight: Phase?): ()
	if flight then
		retirePhase(flight)
	end
	local template = getTemplate(PRESENTATION.FLARE_FX_NAME)
	if template ~= nil then
		local burn = mountPhase(template, PRESENTATION.FLARE_BURN_PHASE, part)
		if burn then
			setPhase(burn, true)
		end
	end
	makeLoop(
		PRESENTATION.FLARE_BURN_LOOP,
		part,
		PRESENTATION.FLARE_LOOP_ROLL_OFF_MIN,
		PRESENTATION.FLARE_LOOP_ROLL_OFF_MAX
	)
end

local function addFlare(child: Instance): ()
	if not child:IsA("BasePart") or child.Name ~= FLARE.PART_NAME then
		return
	end
	local part = child
	local flight: Phase? = nil
	local landed = part:GetAttribute(FLARE.LANDED_ATTRIBUTE_NAME) == true
	if not landed then
		SoundCues.playAt(PRESENTATION.FLARE_THROW_CUE, part.Position)
		local template = getTemplate(PRESENTATION.FLARE_FX_NAME)
		if template ~= nil then
			flight = mountPhase(template, PRESENTATION.FLARE_FLIGHT_PHASE, part)
			if flight then
				setPhase(flight, true)
			end
		end
	end
	if landed then
		onFlareLanded(part, nil)
		return
	end
	local connection: RBXScriptConnection? = nil
	connection = part:GetAttributeChangedSignal(FLARE.LANDED_ATTRIBUTE_NAME):Connect(function(): ()
		if part:GetAttribute(FLARE.LANDED_ATTRIBUTE_NAME) == true and connection ~= nil then
			connection:Disconnect()
			connection = nil
			onFlareLanded(part, flight)
		end
	end)
end

local function bindFlareFolder(folder: Instance): ()
	folder.ChildAdded:Connect(addFlare)
	for _, child in folder:GetChildren() do
		addFlare(child)
	end
end

-- The server makes the folder on the first throw, under Workspace.Runtime when it exists.
local function watchFlares(): ()
	local function watchParent(parent: Instance): ()
		local existing = parent:FindFirstChild(FLARE.RUNTIME_FOLDER_NAME)
		if existing then
			bindFlareFolder(existing)
			return
		end
		local connection: RBXScriptConnection? = nil
		connection = parent.ChildAdded:Connect(function(child: Instance): ()
			if child.Name == FLARE.RUNTIME_FOLDER_NAME and child:IsA("Folder") and connection ~= nil then
				connection:Disconnect()
				connection = nil
				bindFlareFolder(child)
			end
		end)
	end
	watchParent(Workspace)
	local runtime = Workspace:FindFirstChild(RUNTIME_FOLDER_NAME)
	if runtime then
		watchParent(runtime)
	else
		local connection: RBXScriptConnection? = nil
		connection = Workspace.ChildAdded:Connect(function(child: Instance): ()
			if child.Name == RUNTIME_FOLDER_NAME and connection ~= nil then
				connection:Disconnect()
				connection = nil
				watchParent(child)
			end
		end)
	end
end

-- Med Gel ------------------------------------------------------------------------------------

local function stopHeal(player: Player): ()
	local phase = healEffects[player]
	if phase then
		healEffects[player] = nil
		retirePhase(phase)
	end
end

-- Called on the attribute and whenever the character or its root part arrives, so a heal that
-- started before the character streamed in (or while it was streamed out) still shows. The cue
-- plays once per heal.
local function refreshHeal(player: Player): ()
	local healing = player:GetAttribute(MED_GEL.HEALING_ATTRIBUTE_NAME) == true
	if not healing then
		healCuePlayed[player] = nil
		stopHeal(player)
		return
	end
	if healEffects[player] ~= nil then
		return
	end
	local character = player.Character
	local root = if character then character:FindFirstChild(ROOT_PART_NAME) else nil
	if root == nil or not root:IsA("BasePart") then
		return
	end
	if not healCuePlayed[player] then
		healCuePlayed[player] = true
		SoundCues.playAt(PRESENTATION.MED_GEL_HEAL_CUE, root)
	end
	local template = getTemplate(PRESENTATION.MED_GEL_FX_NAME)
	local phase = if template then mountPhase(template, nil, root) else nil
	if phase then
		healEffects[player] = phase
		setPhase(phase, true)
	end
end

local function watchPlayer(player: Player): ()
	local characterConnections: { RBXScriptConnection } = {}
	local function bindCharacter(character: Model): ()
		for _, connection in characterConnections do
			connection:Disconnect()
		end
		table.clear(characterConnections)
		table.insert(
			characterConnections,
			character.ChildAdded:Connect(function(child: Instance): ()
				if child.Name == ROOT_PART_NAME then
					refreshHeal(player)
				end
			end)
		)
		table.insert(
			characterConnections,
			character.ChildRemoved:Connect(function(child: Instance): ()
				if child.Name == ROOT_PART_NAME then
					stopHeal(player)
				end
			end)
		)
		refreshHeal(player)
	end
	player:GetAttributeChangedSignal(MED_GEL.HEALING_ATTRIBUTE_NAME):Connect(function(): ()
		refreshHeal(player)
	end)
	player.CharacterAdded:Connect(bindCharacter)
	player.CharacterRemoving:Connect(function(): ()
		stopHeal(player)
	end)
	if player.Character then
		bindCharacter(player.Character)
	end
end

-- Scanner ------------------------------------------------------------------------------------

local function watchScanner(): ()
	local player = Players.LocalPlayer
	player:GetAttributeChangedSignal(SCANNER.EXPIRES_AT_ATTRIBUTE_NAME):Connect(function(): ()
		local expiresAt = player:GetAttribute(SCANNER.EXPIRES_AT_ATTRIBUTE_NAME)
		if type(expiresAt) == "number" and expiresAt > Workspace:GetServerTimeNow() then
			SoundCues.play(PRESENTATION.SCANNER_PING_CUE)
		end
	end)
end

function FieldItemPresentationController.Start(): ()
	if started then
		return
	end
	started = true
	watchFlares()
	watchScanner()
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(function(player: Player): ()
		healCuePlayed[player] = nil
		stopHeal(player)
	end)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

return FieldItemPresentationController
