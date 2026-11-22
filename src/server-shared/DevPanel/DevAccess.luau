--!strict

-- Who may use the dev panel, on both places' servers (docs/specs/dev-panel.md "Who gets it").
-- Every panel request is checked here again; the player attribute only tells the client to build
-- the panel.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DevPanelConfig = require(ReplicatedStorage.Shared.Config.DevPanelConfig)
local DevPanelRules = require(ReplicatedStorage.Shared.Modules.DevPanelRules)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local DevAccessConfig = require(script.Parent.DevAccessConfig)
local DevRun = require(script.Parent.DevRun)

local ATTRIBUTES = DevPanelConfig.ATTRIBUTES
local ALLOWLIST = DevAccessConfig.ALLOWED_USER_IDS

local DevAccess = {}

local started = false

local function liveRulesInStudio(): boolean
	return Workspace:GetAttribute(ATTRIBUTES.LIVE_RULES_IN_STUDIO) == true
end

function DevAccess.IsAllowed(player: Player): boolean
	if player.Parent ~= Players then
		return false
	end
	return DevPanelRules.IsAllowed(player.UserId, ALLOWLIST, RunService:IsStudio(), liveRulesInStudio())
end

-- True when everyone in the server, and everyone else the run expects (`rosterUserIds`: members
-- still loading or rejoining), may use the panel: the crew rule for game-changing commands.
function DevAccess.IsCrewAllowed(rosterUserIds: { number }?): boolean
	local userIds: { number } = {}
	for _, player in Players:GetPlayers() do
		table.insert(userIds, player.UserId)
	end
	if rosterUserIds ~= nil then
		for _, userId in rosterUserIds do
			table.insert(userIds, userId)
		end
	end
	return DevPanelRules.IsCrewAllowed(userIds, ALLOWLIST, RunService:IsStudio(), liveRulesInStudio())
end

-- The permission gate for the Studio* debug helpers on other systems: Studio fast mode, as
-- before, or a dev run the panel started. Fast mode's timing changes stay Studio-only; this is
-- only about who may call the helpers.
function DevAccess.CanUseDebugHelpers(): boolean
	if RunService:IsStudio() and Workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true then
		return true
	end
	return DevRun.IsActive()
end

local function publish(player: Player)
	player:SetAttribute(ATTRIBUTES.ALLOWED, if DevAccess.IsAllowed(player) then true else nil)
end

-- Sets DevPanelAllowed on every player. Each place's server calls this once.
function DevAccess.Start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(publish)
	for _, player in Players:GetPlayers() do
		publish(player)
	end
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal(ATTRIBUTES.LIVE_RULES_IN_STUDIO):Connect(function()
			for _, player in Players:GetPlayers() do
				publish(player)
			end
		end)
	end
end

return DevAccess
