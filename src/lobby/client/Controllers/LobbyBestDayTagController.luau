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
	local tag = Instance.new("BillboardGui")
	tag.Name = CONFIG.GUI_NAME
	tag.Adornee = root
	tag.AlwaysOnTop = false
	tag.LightInfluence = 0
	tag.MaxDistance = CONFIG.MAX_DISTANCE_STUDS
	-- Billboard scale components are studs, so the tag keeps its proportion to the character.
	tag.Size = UDim2.fromScale(CONFIG.SIZE_STUDS.X, CONFIG.SIZE_STUDS.Y)
	tag.StudsOffsetWorldSpace = CONFIG.ROOT_OFFSET_STUDS
	tag.Parent = root

	local background = Instance.new("Frame")
	background.Name = "Background"
	background.BackgroundColor3 = CONFIG.BACKGROUND_COLOR
	background.BackgroundTransparency = CONFIG.BACKGROUND_TRANSPARENCY
	background.BorderSizePixel = 0
	background.Size = UDim2.fromScale(1, 1)
	background.Parent = tag

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, CONFIG.CORNER_RADIUS_PIXELS)
	corner.Parent = background

	local stroke = Instance.new("UIStroke")
	stroke.Color = CONFIG.STROKE_COLOR
	stroke.Transparency = CONFIG.STROKE_TRANSPARENCY
	stroke.Thickness = CONFIG.STROKE_THICKNESS_PIXELS
	stroke.Parent = background

	local label = Instance.new("TextLabel")
	label.Name = CONFIG.LABEL_NAME
	label.BackgroundTransparency = 1
	label.FontFace = CONFIG.FONT
	label.RichText = false
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(CONFIG.TEXT_CONTENT_SCALE.X, CONFIG.TEXT_CONTENT_SCALE.Y)
	label.TextColor3 = CONFIG.TEXT_COLOR
	label.TextScaled = true
	label.TextStrokeColor3 = CONFIG.TEXT_STROKE_COLOR
	label.TextStrokeTransparency = CONFIG.TEXT_STROKE_TRANSPARENCY
	-- Disabling wrapping also disables TextScaled in Roblox.
	label.TextWrapped = true
	label.Parent = background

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
		or CONFIG.STROKE_THICKNESS_PIXELS <= 0
		or CONFIG.CORNER_RADIUS_PIXELS < 0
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

	Players.PlayerAdded:Connect(bindPlayer)
	Players.PlayerRemoving:Connect(cleanupPlayer)
	for _, player in Players:GetPlayers() do
		bindPlayer(player)
	end
end

return LobbyBestDayTagController
