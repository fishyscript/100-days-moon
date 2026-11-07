--!strict

-- Whether each player may buy paid random items (docs/specs/lobby-shop.md
-- "Regions that ban paid random items"). Runs in both places: the lobby hides
-- rerolls and the Lucky tab, and receipts in either place turn Lucky Rerolls
-- into coins. Until the check succeeds a player counts as restricted.

local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ShopConfig = require(ReplicatedStorage.Shared.Config.ShopConfig)

local ShopPolicy = {}

-- nil while the check is still running.
local restrictedByPlayer: { [Player]: boolean } = {}
local changed = Instance.new("BindableEvent")
local started = false

local function check(player: Player)
	local restricted = true
	if RunService:IsStudio() and ShopConfig.STUDIO_FORCE_RANDOM_RESTRICTED then
		restricted = true
	else
		for attempt = 1, ShopConfig.POLICY.RETRIES do
			local ok, info = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, player)
			if ok and type(info) == "table" then
				restricted = info.ArePaidRandomItemsRestricted ~= false
				break
			end
			if attempt < ShopConfig.POLICY.RETRIES then
				task.wait(ShopConfig.POLICY.RETRY_SECONDS)
			end
		end
	end
	if player.Parent == Players then
		restrictedByPlayer[player] = restricted
		changed:Fire(player)
	end
end

function ShopPolicy.Start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(function(player: Player)
		task.spawn(check, player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		restrictedByPlayer[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(check, player)
	end
end

function ShopPolicy.IsKnown(player: Player): boolean
	return restrictedByPlayer[player] ~= nil
end

-- True while the check hasn't finished, and when it failed.
function ShopPolicy.IsRestricted(player: Player): boolean
	return restrictedByPlayer[player] ~= false
end

-- Waits up to `timeoutSeconds` for the check, then answers like IsRestricted.
function ShopPolicy.AwaitRestricted(player: Player, timeoutSeconds: number): boolean
	local deadline = os.clock() + timeoutSeconds
	while restrictedByPlayer[player] == nil and player.Parent == Players and os.clock() < deadline do
		task.wait(0.1)
	end
	return ShopPolicy.IsRestricted(player)
end

function ShopPolicy.OnChanged(callback: (Player) -> ()): RBXScriptConnection
	return changed.Event:Connect(callback)
end

return ShopPolicy
