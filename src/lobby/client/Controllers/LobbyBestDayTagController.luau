--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Formatter = require(script.Parent.Parent.Modules.LobbyBestDayTagFormatter)
local CONFIG = GameConfig.LOBBY_BEST_DAY_TAG

type PlayerBinding = {
	playerConnections: { RBXScriptConnection },
	characterConnections: { RBXScriptConnection },
	character: Model?,
	tag: BillboardGui?,
	label: TextLabel?,
}

local LobbyBestDayTagController = {
	Priority = 100,
}

local bindings: { [Player]: PlayerBinding } = {}
local initialized = false
local template: BillboardGui

local function disconnectAll(connections: { RBXScriptConnection })
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function destroyTag(binding: PlayerBinding)
	if binding.tag then
		binding.tag:Destroy()
	end
	binding.tag = nil
	binding.label = nil
end

local function createTag(root: BasePart): (BillboardGui, TextLabel)
	local tag = template:Clone()
	tag.Name = CONFIG.GUI_NAME
	tag.Adornee = root
	local background = tag:FindFirstChild("Background")
	local label = background and background:FindFirstChild(CONFIG.LABEL_NAME)
	assert(label and label:IsA("TextLabel"), "PlayerBestDayTag.Background.BestDayLabel must be a TextLabel")
	-- The authored template owns appearance, sizing, distance, and overhead offset.
	tag.Enabled = true
	tag.Parent = root

	return tag, label
end

local function clearCharacter(binding: PlayerBinding)
	disconnectAll(binding.characterConnections)
	binding.character = nil
	destroyTag(binding)
end

local function refreshTag(player: Player, binding: PlayerBinding)
	if player:GetAttribute(CONFIG.PROFILE_READY_ATTRIBUTE_NAME) ~= true then
		destroyTag(binding)
		return
	end

	local text = Formatter.GetText(player:GetAttribute(CONFIG.BEST_DAY_ATTRIBUTE_NAME))
	if text == nil then
		destroyTag(binding)
		return
	end

	local character = binding.character
	if character == nil then
		return
	end

	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		destroyTag(binding)
		return
	end
	for _, child in root:GetChildren() do
		if
			child:IsA("BillboardGui")
			and child ~= binding.tag
			and (child.Name == CONFIG.GUI_NAME or child.Name == CONFIG.LEGACY_GUI_NAME)
		then
			child:Destroy()
		end
	end

	if binding.tag == nil or binding.label == nil then
		binding.tag, binding.label = createTag(root)
	elseif binding.tag.Adornee ~= root or binding.tag.Parent ~= root then
		binding.tag.Adornee = root
		binding.tag.Parent = root
	end
	local label = binding.label
	if label ~= nil then
		label.Text = text
	end
end

local function bindCharacter(player: Player, binding: PlayerBinding, character: Model)
	clearCharacter(binding)
	binding.character = character

	table.insert(
		binding.characterConnections,
		character.ChildAdded:Connect(function(child)
			if child.Name == "HumanoidRootPart" then
				refreshTag(player, binding)
			end
		end)
	)
	table.insert(
		binding.characterConnections,
		character.ChildRemoved:Connect(function(child)
			if child.Name == "HumanoidRootPart" then
				destroyTag(binding)
			end
		end)
	)
	table.insert(
		binding.characterConnections,
		character.AncestryChanged:Connect(function(_, parent)
			if parent == nil and binding.character == character then
				clearCharacter(binding)
			end
		end)
	)

	refreshTag(player, binding)
end

local function cleanupPlayer(player: Player)
	local binding = bindings[player]
	if binding == nil then
		return
	end

	clearCharacter(binding)
	disconnectAll(binding.playerConnections)
	bindings[player] = nil
end

local function bindPlayer(player: Player)
	if bindings[player] ~= nil then
		return
	end

	local binding: PlayerBinding = {
		playerConnections = {},
		characterConnections = {},
		character = nil,
		tag = nil,
		label = nil,
	}
	bindings[player] = binding

	table.insert(
		binding.playerConnections,
		player.CharacterAdded:Connect(function(character)
			bindCharacter(player, binding, character)
		end)
	)
	table.insert(
		binding.playerConnections,
		player.CharacterRemoving:Connect(function(character)
			if binding.character == character then
				clearCharacter(binding)
			end
		end)
	)
	table.insert(
		binding.playerConnections,
		player:GetAttributeChangedSignal(CONFIG.PROFILE_READY_ATTRIBUTE_NAME):Connect(function()
			refreshTag(player, binding)
		end)
	)
	table.insert(
		binding.playerConnections,
		player:GetAttributeChangedSignal(CONFIG.BEST_DAY_ATTRIBUTE_NAME):Connect(function()
			refreshTag(player, binding)
		end)
	)

	local character = player.Character
	if character then
		bindCharacter(player, binding, character)
	end
end

local function validateConfig()
	if
		CONFIG.MAX_DISTANCE_STUDS <= 0
		or CONFIG.SIZE_STUDS.X <= 0
		or CONFIG.SIZE_STUDS.Y <= 0
		or CONFIG.TEXT_CONTENT_SCALE.X <= 0
		or CONFIG.TEXT_CONTENT_SCALE.X >= 1
		or CONFIG.TEXT_CONTENT_SCALE.Y <= 0
		or CONFIG.TEXT_CONTENT_SCALE.Y >= 1
	then
		error("[LobbyBestDayTagController] Lobby best-day tag configuration is invalid", 2)
	end
end

function LobbyBestDayTagController.Init()
	if initialized then
		return
	end
	initialized = true
	validateConfig()
	local folder = ReplicatedStorage:WaitForChild(CONFIG.TEMPLATE_FOLDER_NAME)
	local authored = folder:WaitForChild(CONFIG.GUI_NAME)
	assert(authored:IsA("BillboardGui"), "PlayerBestDayTag template must be a BillboardGui")
	template = authored

	Players.PlayerAdded:Connect(bindPlayer)
	Players.PlayerRemoving:Connect(cleanupPlayer)
	for _, player in Players:GetPlayers() do
		bindPlayer(player)
	end
end

return LobbyBestDayTagController
