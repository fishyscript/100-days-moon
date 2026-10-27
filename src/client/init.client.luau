--!strict

type LifecycleModule = {
	Priority: number?,
	Init: (() -> ())?,
	Start: (() -> ())?,
}

type LoadedModule = {
	name: string,
	module: LifecycleModule,
}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local loadingConfig = GameConfig.HUD.LOADING_SCREEN

-- ByteNet begins listening as soon as its package is first required. Register every
-- client namespace before loading controllers so an unrelated controller failure
-- cannot leave incoming profile packets without a reader.
require(ReplicatedStorage.Shared.Modules.FoundationNetwork)
require(ReplicatedStorage.Shared.Modules.Network)

-- Install local settings overlays before controllers create or play effects.
local AudioMixer = require(ReplicatedStorage.Shared.Modules.AudioMixer)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)
AudioMixer.Start()
GraphicsQuality.Start()
-- Load UI and frequent cues now so the first press or hit is not silent.
require(ReplicatedStorage.Shared.Modules.SoundCues).preload()

script:SetAttribute(loadingConfig.CLIENT_LIFECYCLE_READY_ATTRIBUTE, false)

local controllersFolder = script:WaitForChild("Controllers")
local controllers: { LoadedModule } = {}

local function runLifecycle(callback: () -> ()): string?
	local failure: string? = nil
	local ok = xpcall(callback, function(message)
		failure = debug.traceback(tostring(message), 2)
		return message
	end)
	return if ok then nil else failure or "Unknown lifecycle error"
end

for _, child in controllersFolder:GetChildren() do
	if child:IsA("ModuleScript") then
		local ok, result = xpcall(require, debug.traceback, child)
		if not ok then
			error(`[Client] Failed to load controller {child.Name}:\n{result}`)
		end
		if type(result) ~= "table" then
			error(`[Client] Controller {child.Name} must return a table`)
		end
		table.insert(controllers, {
			name = child.Name,
			module = result :: LifecycleModule,
		})
	end
end

table.sort(controllers, function(a, b)
	local aPriority = a.module.Priority or 100
	local bPriority = b.module.Priority or 100
	if aPriority == bPriority then
		return a.name < b.name
	end
	return aPriority < bPriority
end)

for _, controller in controllers do
	local init = controller.module.Init
	if init then
		local message = runLifecycle(init)
		if message then
			error(`[Client] Failed to initialize {controller.name}:\n{message}`)
		end
	end
end

for _, controller in controllers do
	local start = controller.module.Start
	if start then
		task.spawn(function()
			local message = runLifecycle(start)
			if message then
				warn(`[Client] Controller {controller.name} stopped with an error:\n{message}`)
			end
		end)
	end
end

script:SetAttribute(loadingConfig.CLIENT_LIFECYCLE_READY_ATTRIBUTE, true)

print("[Client] Controllers running")
