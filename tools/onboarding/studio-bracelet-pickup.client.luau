--!strict
-- Temporary ordinary-client QA. Targets a settled, paid output through the real
-- hover ray and invokes the same contextual action as desktop E.
local RunService = game:GetService("RunService")
if not RunService:IsStudio() or workspace:GetAttribute("BraceletPickupProbe") ~= true then
	return
end
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local player = Players.LocalPlayer
local Interaction = require(script.Parent.Controllers.InteractionController)
local CameraMode = require(script.Parent.Controllers.CameraModeController)
local function run()
	local deadline = os.clock() + 150
	repeat
		task.wait(0.1)
	until workspace:GetAttribute("BraceletPickupProbeReady") == true or os.clock() > deadline
	assert(workspace:GetAttribute("BraceletPickupProbeReady") == true, "No paid tray fixture")
	task.wait(6)
	local item: BasePart? = nil
	for _, candidate in CollectionService:GetTagged("WorldItem") do
		if candidate:IsA("BasePart") and candidate:GetAttribute("BraceletPickupProbeOutput") == true then
			item = candidate
		end
	end
	local output = assert(item)
	local area = workspace.GameMap.CraftArea
	local ordinary = RaycastParams.new()
	ordinary.FilterType = Enum.RaycastFilterType.Exclude
	ordinary.FilterDescendantsInstances = { assert(player.Character) }
	local filtered = RaycastParams.new()
	filtered.FilterType = Enum.RaycastFilterType.Exclude
	filtered.FilterDescendantsInstances =
		{ assert(player.Character), area.Fabricator, area.Grinder, area.Organic_Processor }
	local camera = assert(workspace.CurrentCamera)
	local originalFrame, originalType = camera.CFrame, camera.CameraType
	local frame: CFrame? = nil
	local blockedBy: string? = nil
	for _, y in { 2, 4, 6 } do
		for index = 0, 11 do
			local angle = math.rad(index * 30)
			local origin = output.Position + Vector3.new(math.cos(angle) * 9, y, math.sin(angle) * 9)
			local direction = output.Position - origin
			local before = workspace:Raycast(origin, direction.Unit * (direction.Magnitude + 2), ordinary)
			local after = workspace:Raycast(origin, direction.Unit * (direction.Magnitude + 2), filtered)
			if
				before
				and before.Instance:IsDescendantOf(area.Fabricator)
				and after
				and (after.Instance == output or after.Instance:IsDescendantOf(output.Parent))
			then
				frame, blockedBy = CFrame.lookAt(origin, output.Position), before.Instance:GetFullName()
				break
			end
		end
		if frame then
			break
		end
	end
	assert(frame, "No authored blocking angle found")
	CameraMode.SetCursorUnlocked(false)
	RunService:BindToRenderStep("BraceletPickupProbeCamera", Enum.RenderPriority.Last.Value + 1, function()
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = frame :: CFrame
	end)
	task.wait(0.5)
	local prompt = player.PlayerGui:FindFirstChild("EatPrompt", true)
	local before = {
		slot2 = player:GetAttribute("HotbarSlot2ItemType"),
		capacity = player:GetAttribute("SackCapacity"),
		targeted = Interaction.IsPrimaryWorldItemTargeted(),
		canEquip = Interaction._canUseUpgradeItem(output),
		action = Interaction._getUpgradeActionText(output),
		prompt = if prompt and prompt:IsA("TextLabel") then prompt.Text else nil,
		blockerWithoutFilter = blockedBy,
		state = output:GetAttribute("State"),
	}
	Interaction._requestContextHoveredItem()
	local finish = os.clock() + 5
	repeat
		task.wait(0.1)
	until player:GetAttribute("OpeningBraceletAcquired") == true or os.clock() > finish
	RunService:UnbindFromRenderStep("BraceletPickupProbeCamera")
	camera.CameraType, camera.CFrame = originalType, originalFrame
	return {
		before = before,
		after = {
			slot2 = player:GetAttribute("HotbarSlot2ItemType"),
			capacity = player:GetAttribute("SackCapacity"),
			acquired = player:GetAttribute("OpeningBraceletAcquired"),
			consumed = not output:IsDescendantOf(workspace),
		},
	}
end
local ok, result = xpcall(run, debug.traceback)
RunService:UnbindFromRenderStep("BraceletPickupProbeCamera")
player:SetAttribute("BraceletPickupProbeResult", HttpService:JSONEncode({ ok = ok, result = result }))
