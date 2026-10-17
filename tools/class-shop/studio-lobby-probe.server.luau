--!strict
-- Finite opt-in Studio QA; commands are Workspace JSON attributes, never source.
local RunService = game:GetService("RunService")
if
	not RunService:IsStudio()
	or not RunService:IsServer()
	or workspace:GetAttribute("ClassShopProbeEnabled") ~= true
then
	return
end
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local handled: { [string]: boolean } = {}
local busy = false
local function playerFor(request: any): Player
	local player = Players:GetPlayerByUserId(request.userId)
	assert(player and player.Parent == Players, "Player absent")
	return player :: Player
end
local Data = require(game:GetService("ServerScriptService").ServerShared.Data.PlayerDataService)
local function execute(request: any): any
	local player = playerFor(request)
	assert(Data.IsReady(player), "Profile unready")
	if request.action == "snapshot" then
		return {
			profile = Data.GetSnapshot(player),
			classes = Data.GetClassSnapshot(player),
			pending = player:GetAttribute("ClassMutationPending"),
		}
	end
	-- Explicit finite mock-only test grant; normal transaction comes from the real client packet.
	if request.action == "grant" then
		assert(
			type(request.amount) == "number"
				and request.amount >= 0
				and request.amount <= 200
				and request.amount % 1 == 0,
			"Invalid QA grant"
		)
		return {
			granted = Data.GrantStarDustOnce(player, "ClassShopQA:" .. request.id, request.amount),
			profile = Data.GetSnapshot(player),
		}
	end
	error("Unknown finite lobby action")
end
local function handle()
	if busy then
		return
	end
	local encoded = workspace:GetAttribute("ClassShopProbeCommand")
	if type(encoded) ~= "string" then
		return
	end
	local ok, request = pcall(function()
		return HttpService:JSONDecode(encoded)
	end)
	if
		not ok
		or type(request) ~= "table"
		or type(request.id) ~= "string"
		or #request.id > 80
		or handled[request.id]
	then
		return
	end
	handled[request.id] = true
	busy = true
	local succeeded, result = pcall(execute, request)

	workspace:SetAttribute(
		"ClassShopProbeResult",
		HttpService:JSONEncode({
			id = request.id,
			ok = succeeded,
			result = if succeeded then result else tostring(result),
		})
	)
	busy = false
end
local connection = workspace:GetAttributeChangedSignal("ClassShopProbeCommand"):Connect(function()
	task.spawn(handle)
end)
task.delay(600, function()
	connection:Disconnect()
end)
handle()
