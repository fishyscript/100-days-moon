--!strict

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local MoonRuntime = require(script.Parent.Parent.UI.MoonRuntime)

local localPlayer = Players.LocalPlayer

local SpectateController = {
	Priority = 60,
}

local controls: Frame? = nil
local targetLabel: TextLabel? = nil
local targets: { Player } = {}
local targetIndex = 0
local cinematicSuspended = false

local function isValidTarget(player: Player): boolean
	if
		player == localPlayer
		or player:GetAttribute("RunParticipant") ~= true
		or player:GetAttribute("IsAlive") ~= true
	then
		return false
	end
	local character = player.Character
	return character ~= nil and character:FindFirstChildOfClass("Humanoid") ~= nil
end

local function rebuildTargets()
	table.clear(targets)
	for _, player in Players:GetPlayers() do
		if isValidTarget(player) then
			table.insert(targets, player)
		end
	end
	table.sort(targets, function(a, b)
		return a.UserId < b.UserId
	end)
	if #targets == 0 then
		targetIndex = 0
	elseif targetIndex < 1 or targetIndex > #targets then
		targetIndex = 1
	end
end

local function applyTarget()
	if cinematicSuspended then
		return
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	rebuildTargets()
	local target: Player? = targets[targetIndex]
	if controls then
		for _, name in { "PrevButton", "NextButton" } do
			local button = controls:FindFirstChild(name)
			if button and button:IsA("GuiButton") then
				button.Active = target ~= nil
				button.Selectable = target ~= nil
				local glyph = button:FindFirstChild("MoonGlyph")
				if glyph and glyph:IsA("ImageLabel") then
					glyph.ImageTransparency = if target then 0 else 0.65
				end
			end
		end
	end
	if not target then
		if targetLabel then
			targetLabel.Text = "No teammate alive"
		end
		return
	end
	local character = target.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = humanoid
		if targetLabel then
			targetLabel.Text = target.DisplayName
		end
	end
end

local function moveTarget(direction: number)
	if #targets == 0 then
		applyTarget()
		return
	end
	targetIndex = ((targetIndex - 1 + direction) % #targets) + 1
	applyTarget()
end

local function updateMode()
	if cinematicSuspended then
		return
	end
	local isSpectating = localPlayer:GetAttribute("RunParticipant") == true
		and localPlayer:GetAttribute("IsAlive") ~= true
	if controls then
		controls.Visible = isSpectating
	end
	if isSpectating then
		applyTarget()
		return
	end

	local camera = workspace.CurrentCamera
	local character = localPlayer.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if camera and humanoid then
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = humanoid
	end
end

function SpectateController.SetCinematicSuspended(suspended: boolean)
	if cinematicSuspended == suspended then
		return
	end
	cinematicSuspended = suspended
	if not suspended then
		task.defer(updateMode)
	end
end

local function watchPlayer(player: Player)
	player:GetAttributeChangedSignal("IsAlive"):Connect(function()
		if localPlayer:GetAttribute("IsAlive") ~= true then
			applyTarget()
		end
	end)
	player.CharacterAdded:Connect(function()
		if localPlayer:GetAttribute("IsAlive") ~= true then
			task.defer(applyTarget)
		end
	end)
end

function SpectateController.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gameHUD = playerGui:WaitForChild("GameHUD")
	local spectateControls = gameHUD:WaitForChild("SpectateControls") :: Frame
	controls = spectateControls
	targetLabel = spectateControls:WaitForChild("TargetLabel") :: TextLabel

	local previousButton = spectateControls:WaitForChild("PrevButton") :: TextButton
	local nextButton = spectateControls:WaitForChild("NextButton") :: TextButton
	MoonRuntime.Spectate(spectateControls)
	previousButton.Activated:Connect(function()
		moveTarget(-1)
	end)
	nextButton.Activated:Connect(function()
		moveTarget(1)
	end)

	localPlayer:GetAttributeChangedSignal("IsAlive"):Connect(updateMode)
	localPlayer:GetAttributeChangedSignal("RunParticipant"):Connect(updateMode)
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		task.defer(updateMode)
	end)
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(function()
		if localPlayer:GetAttribute("IsAlive") ~= true then
			task.defer(applyTarget)
		end
	end)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	updateMode()
end

return SpectateController
