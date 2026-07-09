--!strict
-- Server bootstrap. Loads every ModuleScript in Systems/, calls optional
-- Init() on each (setup, in order), then optional Start() (long-running loops).
-- To add a system: drop a ModuleScript in src/server/Systems — no edits here.

local systemsFolder = script:WaitForChild("Systems")

local systems: { [string]: any } = {}

for _, child in systemsFolder:GetChildren() do
	if child:IsA("ModuleScript") then
		local ok, result = pcall(require, child)
		if ok then
			systems[child.Name] = result
		else
			warn(`[Server] Failed to load system {child.Name}: {result}`)
		end
	end
end

for name, system in systems do
	if type(system.Init) == "function" then
		system.Init()
		print(`[Server] Initialized {name}`)
	end
end

for name, system in systems do
	if type(system.Start) == "function" then
		task.spawn(system.Start)
		print(`[Server] Started {name}`)
	end
end
