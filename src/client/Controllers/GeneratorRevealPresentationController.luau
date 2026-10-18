--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)
local Surface = require(script.Parent.Parent.Modules.RevealBoundarySurface)
local Boundary = require(script.Parent.RevealBoundaryController)

local Controller = { Priority = 36 }
local CONFIG = GameConfig.MAP_GENERATION.DECOR.VFX.REVEAL
local FRONTIER = GameConfig.MAP_REVEAL.PRESENTATION
local player = Players.LocalPlayer
local serial = 0
local activeFolder: Folder? = nil

local function cancel()
	serial += 1
	if activeFolder then
		activeFolder:Destroy()
		activeFolder = nil
	end
end

local function createAudioAndDust(parent: Folder, center: Vector3)
	local anchor = Instance.new("Part")
	anchor.Name = "RevealAudioDust"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = center
	anchor.Parent = parent
	local dust = Instance.new("ParticleEmitter")
	dust.Name = "ExpansionDust"
	dust.Texture = FRONTIER.DUST_TEXTURE
	dust.Enabled = false
	dust.Rate = 0
	dust.Lifetime = NumberRange.new(CONFIG.DUST_LIFETIME_SECONDS)
	dust.Speed = NumberRange.new(FRONTIER.DUST_SPEED_MIN, FRONTIER.DUST_SPEED_MAX)
	dust.Acceleration = FRONTIER.DUST_WIND
	dust.SpreadAngle = Vector2.new(180, 180)
	dust.LightInfluence = 0
	dust.Color = ColorSequence.new(CONFIG.COLOR)
	dust.Size = NumberSequence.new(FRONTIER.DUST_SIZE_MIN, FRONTIER.DUST_SIZE_MAX)
	dust.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, FRONTIER.DUST_TRANSPARENCY),
		NumberSequenceKeypoint.new(1, 1),
	})
	dust.Parent = anchor
	if FRONTIER.DUST_ENABLED then
		dust:Emit(GraphicsQuality.ScaleParticleCount(CONFIG.DUST_EMIT_COUNT))
	end
	local source = SoundService:FindFirstChild(CONFIG.AUDIO_HOOK, true)
	if source and source:IsA("Sound") and source.Archivable and source.SoundId ~= "" then
		local sound = source:Clone()
		sound.Looped = false
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = CONFIG.AUDIO_ROLL_OFF_MIN_DISTANCE_STUDS
		sound.RollOffMaxDistance = CONFIG.AUDIO_ROLL_OFF_MAX_DISTANCE_STUDS
		sound.Parent = anchor
		sound:Play()
	end
end

local function play(center: Vector3, fromRadius: number, targetRadius: number)
	cancel()
	if player:GetAttribute("IsAlive") == false or Workspace:GetAttribute("RunState") ~= "Active" then
		return
	end
	local currentSerial = serial
	local folder = Instance.new("Folder")
	folder.Name = CONFIG.RUNTIME_FOLDER_NAME
	folder:SetAttribute(CONFIG.RUNTIME_OWNED_ATTRIBUTE, true)
	folder:SetAttribute("FromRadius", fromRadius)
	folder:SetAttribute("TargetRadius", targetRadius)
	folder.Parent = Workspace
	activeFolder = folder
	local wave = Surface.Create(
		folder,
		CONFIG.ENERGY_WAVE_SEGMENT_COUNT,
		CONFIG.COLOR,
		CONFIG.ENERGY_WAVE_THICKNESS_STUDS,
		CONFIG.ENERGY_WAVE_HEIGHT_STUDS
	)
	createAudioAndDust(folder, center)
	task.spawn(function()
		local began = os.clock()
		-- A brief capped task loop samples the actual ground; no per-frame raycasts or allocations.
		while currentSerial == serial and folder.Parent ~= nil do
			local elapsed = os.clock() - began
			if elapsed >= CONFIG.ENERGY_WAVE_DURATION_SECONDS then
				break
			end
			local alpha = math.clamp(elapsed / CONFIG.ENERGY_WAVE_DURATION_SECONDS, 0, 1)
			local radius = fromRadius + (targetRadius - fromRadius) * alpha
			local camera = Workspace.CurrentCamera
			if camera then
				local offset = camera.CFrame.Position - center
				local distance = math.abs(Vector2.new(offset.X, offset.Z).Magnitude - radius)
				if distance <= FRONTIER.VIEW_DISTANCE_STUDS and not Surface.HasTerrainAbove(camera.CFrame.Position) then
					Surface.Sample(
						wave,
						center,
						radius,
						math.atan2(offset.Z, offset.X),
						CONFIG.ENERGY_WAVE_SAMPLE_SPACING_STUDS
					)
					Surface.Render(
						wave,
						CONFIG.ENERGY_WAVE_START_TRANSPARENCY + (1 - CONFIG.ENERGY_WAVE_START_TRANSPARENCY) * alpha,
						CONFIG.ENERGY_WAVE_THICKNESS_STUDS,
						true
					)
				else
					Surface.Hide(wave)
				end
			end
			task.wait(CONFIG.UPDATE_SECONDS)
		end
		if currentSerial ~= serial or folder.Parent == nil then
			return
		end
		Surface.Hide(wave)
		task.wait(math.max(0, CONFIG.MAX_PRESENTATION_SECONDS - (os.clock() - began)))
		if currentSerial == serial then
			cancel()
		end
	end)
end

function Controller.Init()
	local old = Workspace:FindFirstChild(CONFIG.RUNTIME_FOLDER_NAME)
	if old and old:GetAttribute(CONFIG.RUNTIME_OWNED_ATTRIBUTE) == true then
		old:Destroy()
	end
	Boundary.OnExpanded(play)
	player.CharacterRemoving:Connect(cancel)
	Workspace:GetAttributeChangedSignal("RunState"):Connect(function()
		if Workspace:GetAttribute("RunState") ~= "Active" then
			cancel()
		end
	end)
end

return Controller
