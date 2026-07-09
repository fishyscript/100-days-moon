--!strict
-- Client bootstrap. Same pattern as the server: loads every ModuleScript
-- in Controllers/, calls optional Init() then optional Start().

local controllersFolder = script:WaitForChild("Controllers")

local controllers: { [string]: any } = {}

for _, child in controllersFolder:GetChildren() do
	if child:IsA("ModuleScript") then
		local ok, result = pcall(require, child)
		if ok then
			controllers[child.Name] = result
		else
			warn(`[Client] Failed to load controller {child.Name}: {result}`)
		end
	end
end

for name, controller in controllers do
	if type(controller.Init) == "function" then
		controller.Init()
	end
end

for name, controller in controllers do
	if type(controller.Start) == "function" then
		task.spawn(controller.Start)
	end
end

print("[Client] Controllers running")
