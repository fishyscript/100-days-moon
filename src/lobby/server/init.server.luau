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

local systemsFolder = script:WaitForChild("Systems")
local systems: { LoadedModule } = {}

local function runLifecycle(callback: () -> ()): string?
	local failure: string? = nil
	local ok = xpcall(callback, function(message)
		failure = debug.traceback(tostring(message), 2)
		return message
	end)
	return if ok then nil else failure or "Unknown lifecycle error"
end

for _, child in systemsFolder:GetChildren() do
	if child:IsA("ModuleScript") then
		local ok, result = xpcall(require, debug.traceback, child)
		if not ok then
			error(`[Lobby Server] Failed to load system {child.Name}:\n{result}`)
		end
		if type(result) ~= "table" then
			error(`[Lobby Server] System {child.Name} must return a table`)
		end
		table.insert(systems, {
			name = child.Name,
			module = result :: LifecycleModule,
		})
	end
end

table.sort(systems, function(a, b)
	local aPriority = a.module.Priority or 100
	local bPriority = b.module.Priority or 100
	if aPriority == bPriority then
		return a.name < b.name
	end
	return aPriority < bPriority
end)

for _, system in systems do
	local init = system.module.Init
	if init then
		local message = runLifecycle(init)
		if message then
			error(`[Lobby Server] Failed to initialize {system.name}:\n{message}`)
		end
	end
	print(`[Lobby Server] Initialized {system.name}`)
end

for _, system in systems do
	local start = system.module.Start
	if start then
		task.spawn(function()
			local message = runLifecycle(start)
			if message then
				warn(`[Lobby Server] System {system.name} stopped with an error:\n{message}`)
			end
		end)
	end
	print(`[Lobby Server] Started {system.name}`)
end
