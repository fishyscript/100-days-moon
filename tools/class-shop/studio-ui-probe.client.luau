--!strict
-- Finite Studio-only runtime QA. No evaluation, script writes, or capability changes.
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
if not RunService:IsStudio() or Workspace:GetAttribute("ClassUIQAEnabled") ~= true then
	return
end
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local player = Players.LocalPlayer
local scripts = player:WaitForChild("PlayerScripts")
local config = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig).LOBBY_CLASSES
player:SetAttribute("ClassUIQAReady", false)
local startupDeadline = os.clock() + config.INSTANCE_WAIT_SECONDS
local function lobbyReady(): boolean
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local gui = playerGui and playerGui:FindFirstChild(config.GUI_NAME)
	local character = player.Character
	return gui ~= nil
		and gui:IsA("ScreenGui")
		and character ~= nil
		and character:FindFirstChild("HumanoidRootPart") ~= nil
		and type(player:GetAttribute(config.STATE_ATTRIBUTE)) == "string"
end
while not lobbyReady() and os.clock() < startupDeadline do
	task.wait()
end
if not lobbyReady() then
	player:SetAttribute("ClassUIQAStartupError", "Lobby controller, character or ClassUI did not become ready")
	return
end
local lastId: any = nil
local running = false
local function command()
	local raw = player:GetAttribute("ClassUIQACommand")
	if type(raw) ~= "string" or running then
		return
	end
	local parsed, request = pcall(HttpService.JSONDecode, HttpService, raw)
	if not parsed or type(request) ~= "table" or request.id == nil or request.id == lastId then
		return
	end
	lastId = request.id
	running = true
	local ok, result = pcall(function()
		if request.action == "viewTests" then
			return require(scripts:WaitForChild("Client"):WaitForChild("Tests"):WaitForChild("ClassShopViewTests")).Run()
		end

		if request.action == "shopSnapshot" or request.action == "shopAction" or request.action == "shopReroll" then
			local shop =
				require(scripts:WaitForChild("Client"):WaitForChild("Controllers"):WaitForChild("ClassShopController"))
			if request.action == "shopSnapshot" then
				return { snapshot = shop.GetSnapshot() }
			elseif request.action == "shopAction" then
				assert(request.classId == "Astronaut" or request.classId == "Prospector", "Unsupported QA class")
				return { accepted = shop.RequestAction(request.classId), snapshot = shop.GetSnapshot() }
			else
				assert(type(request.lucky) == "boolean", "Explicit lucky boolean required")
				return { accepted = shop.RequestReroll(request.lucky), snapshot = shop.GetSnapshot() }
			end
		end
		local controller =
			require(scripts:WaitForChild("Client"):WaitForChild("Controllers"):WaitForChild("ClassMenuController"))
		if request.action == "flowTests" then
			return require(scripts.Client.Tests.ClassMenuFlowTests).Run()
		elseif request.action == "open" then
			return { accepted = controller.Open(), state = controller.GetState() }
		elseif request.action == "close" then
			controller.Close(request.immediate == true)
			return { state = controller.GetState() }
		elseif request.action == "select" and (request.classId == "Astronaut" or request.classId == "Prospector") then
			return { accepted = controller.SelectClass(request.classId), state = controller.GetState() }
		elseif request.action == "getState" then
			return { state = controller.GetState() }
		end
		error("Unsupported finite QA command")
	end)
	player:SetAttribute(
		"ClassUIQAResult",
		HttpService:JSONEncode({
			id = request.id,
			action = request.action,
			ok = ok,
			result = if ok then result else tostring(result),
		})
	)
	running = false
end
player:GetAttributeChangedSignal("ClassUIQACommand"):Connect(command)
player:SetAttribute("ClassUIQAReady", true)
command()
