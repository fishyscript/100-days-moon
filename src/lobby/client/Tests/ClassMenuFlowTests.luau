--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Tests = {}

function Tests.TestCameraRules(controller: any): number
	local cases = 0
	local function check(condition: boolean, message: string): ()
		assert(condition, message)
		cases += 1
	end
	local direction = controller.GetPreviewDirection(Vector3.new(1, 4, 0), Vector3.zAxis, 8, 0)
	check(direction:Dot(Vector3.xAxis) > 0.99, "Front camera did not follow +X NPC facing")
	check(math.abs(direction.Y - math.sin(math.rad(8))) < 0.00001, "Facing was not flattened before elevation")
	local yaw = controller.GetPreviewDirection(Vector3.xAxis, Vector3.zAxis, 0, 90)
	check(yaw:Dot(-Vector3.zAxis) > 0.999, "Yaw did not rotate the front camera")
	local fallback = controller.GetPreviewDirection(nil, Vector3.new(0, 7, 1), 0, 0)
	check(fallback:Dot(Vector3.zAxis) > 0.999, "Missing NPC root did not use marker direction")
	local degenerate = controller.GetPreviewDirection(Vector3.yAxis, Vector3.yAxis, 0, 0)
	check(degenerate:Dot(-Vector3.zAxis) > 0.999, "Degenerate facing did not use a finite direction")
	local target = controller.GetPreviewTarget(CFrame.new(3, 10, 5), Vector3.new(4, 10, 2), 0.62)
	check((target - Vector3.new(3, 11.2, 5)).Magnitude < 0.00001, "Camera target is not 62% up the bounds")
	check(not controller.IsVisibleCameraBlocker(1), "Invisible barrier blocked camera")
	check(not controller.IsVisibleCameraBlocker(0.95), "Transparency threshold blocked camera")
	check(controller.IsVisibleCameraBlocker(0.94), "Visible obstacle was ignored")
	local candidates = {}
	for _ = 1, 17 do
		table.insert(candidates, { Transparency = 1 })
	end
	local visible = { Transparency = 0.94 }
	table.insert(candidates, visible)
	local excluded = {}
	controller.AppendTransparentCameraParts(excluded, candidates)
	check(#excluded == 17, "Transparent candidate filtering stopped at a fixed skip budget")
	check(table.find(excluded, visible) == nil, "Visible blocker entered the transparent exclusion filter")
	check(controller.GetVisibleCameraDistance(10, nil, 0.25, 0.1) == 10, "Clear shot changed distance")
	check(controller.GetVisibleCameraDistance(10, 3.4, 0.25, 0.1) == 3.15, "Obstruction padding was not applied")
	check(controller.GetVisibleCameraDistance(10, 0.05, 0.25, 0.1) == 0.1, "Obstruction crossed the target")
	return cases
end

function Tests.TestMouseRestore(controller: {
	GetRestoredMouseState: (Enum.MouseBehavior, boolean) -> (Enum.MouseBehavior, boolean),
}): number
	local cases = 0
	for _, snapshot in
		{ Enum.MouseBehavior.LockCurrentPosition, Enum.MouseBehavior.Default, Enum.MouseBehavior.LockCenter }
	do
		for _, iconEnabled in { false, true } do
			local behavior, icon = controller.GetRestoredMouseState(snapshot, iconEnabled)
			local expected = if snapshot == Enum.MouseBehavior.LockCenter
				then Enum.MouseBehavior.LockCenter
				else Enum.MouseBehavior.Default
			assert(behavior == expected, `Mouse restore retained an unsafe lock for {snapshot}`)
			assert(
				icon == (expected == Enum.MouseBehavior.Default or iconEnabled),
				`Incorrect restored cursor for {snapshot}`
			)
			cases += 1
		end
	end
	return cases
end

function Tests.Run(): { casesTested: number }
	local player = Players.LocalPlayer
	local controllerScript = script.Parent.Parent.Controllers:FindFirstChild("ClassMenuController")
	assert(controllerScript and controllerScript:IsA("ModuleScript"), "Class menu flow is not installed")
	local controller = require(controllerScript)
	local config = require(ReplicatedStorage.Shared.Config.GameConfig).LOBBY_CLASSES
	local guiInstance = player.PlayerGui:WaitForChild(config.GUI_NAME, config.INSTANCE_WAIT_SECONDS)
	assert(guiInstance and guiInstance:IsA("ScreenGui"), "Flow fixture timed out waiting for authored ClassUI")
	local gui = guiInstance
	local npc = Workspace:WaitForChild(config.NPC_NAME) :: Model
	local torso = npc:WaitForChild(config.PROMPT_PARENT_NAME) :: BasePart
	local prompt = torso:WaitForChild(config.PROMPT_NAME) :: ProximityPrompt
	local character = player.Character
	assert(character, "Flow fixture requires a spawned character")
	local characterPivot = character:GetPivot()
	local characterRoot = character:FindFirstChild("HumanoidRootPart") :: BasePart
	local linearVelocity, angularVelocity = characterRoot.AssemblyLinearVelocity, characterRoot.AssemblyAngularVelocity
	local marker = Workspace.GameMap.Cams.ClassesCam :: BasePart
	local originalMarker = marker.CFrame
	local camera = Workspace.CurrentCamera :: Camera
	local className = gui:WaitForChild("TopInfoH"):WaitForChild("ClassH"):WaitForChild("ClassT") :: TextLabel
	local originalPivot = npc:GetPivot()
	local originalScale = npc:GetScale()
	local originalMotion = player:GetAttribute("ReducedHudMotion")
	local originalCameraParent = camera.Parent
	local originalFov = camera.FieldOfView
	local originalType = camera.CameraType
	local originalMouseBehavior = UserInputService.MouseBehavior
	local originalMouseIconEnabled = UserInputService.MouseIconEnabled
	local temporary: { Instance } = {}
	local stage = "fixture setup"
	local cases = Tests.TestMouseRestore(controller) + Tests.TestCameraRules(controller)
	local function check(condition: boolean, message: string)
		assert(condition, message)
		cases += 1
	end
	local function waitFor(state: string)
		local deadline = os.clock() + 5
		repeat
			task.wait()
		until controller.GetState() == state or os.clock() >= deadline
		check(controller.GetState() == state, `{stage}: expected {state}, got {controller.GetState()}`)
	end
	local ok, err = pcall(function()
		-- Arrange within the same production prompt range used by an ordinary interaction.
		local fixturePosition = torso.Position + torso.CFrame.LookVector * (prompt.MaxActivationDistance * 0.5)
		character:PivotTo(CFrame.new(fixturePosition) * characterPivot.Rotation)
		characterRoot.AssemblyLinearVelocity = Vector3.zero
		characterRoot.AssemblyAngularVelocity = Vector3.zero
		player:SetAttribute("ReducedHudMotion", true)
		stage = "reduced open"
		check(controller.Open(), "First open was rejected")
		check(npc:GetPivot():FuzzyEq(originalPivot, 0.001), "Opening teleported the NPC")
		check(math.abs(npc:GetScale() - originalScale) < 0.001, "Opening resized the NPC")
		check(not controller.Open(), "Duplicate open started another transition")
		waitFor("Open")
		check(gui.Enabled, "Open did not reveal GUI then light")
		check(player.PlayerGui:FindFirstChild("ClassMenuTouchExit") == nil, "Duplicate mobile exit overlay remains")
		for _, mouseLock in { Enum.MouseBehavior.LockCenter, Enum.MouseBehavior.LockCurrentPosition } do
			UserInputService.MouseBehavior = mouseLock
			UserInputService.MouseIconEnabled = false
			RunService.RenderStepped:Wait()
			RunService.RenderStepped:Wait()
			check(UserInputService.MouseBehavior == Enum.MouseBehavior.Default, "Open menu retained a mouse lock")
			check(UserInputService.MouseIconEnabled, "Open menu hid the cursor")
		end
		local bounds, boundsSize = npc:GetBoundingBox()
		check(marker.CFrame == originalMarker, "Preview fit moved the authored camera marker")
		local npcRoot = npc:FindFirstChild("HumanoidRootPart") :: BasePart
		local previewTarget = controller.GetPreviewTarget(bounds, boundsSize, config.CAMERA_TARGET_HEIGHT_RATIO)
		local frontDirection = controller.GetPreviewDirection(
			npcRoot.CFrame.LookVector,
			marker.Position - bounds.Position,
			config.CAMERA_ELEVATION_DEGREES,
			config.CAMERA_YAW_DEGREES
		)
		check(
			(camera.CFrame.Position - previewTarget).Unit:Dot(frontDirection) > 0.999,
			"Preview camera did not face the front of the NPC"
		)
		for _, x in { -1, 1 } do
			for _, y in { -1, 1 } do
				for _, z in { -1, 1 } do
					local corner = bounds:PointToWorldSpace(boundsSize * Vector3.new(x, y, z) * 0.5)
					local projected, visible = camera:WorldToViewportPoint(corner)
					local relative =
						Vector2.new(projected.X / camera.ViewportSize.X, projected.Y / camera.ViewportSize.Y)
					check(
						visible
							and relative.X >= config.UI.PREVIEW_MIN.X
							and relative.X <= config.UI.PREVIEW_MAX.X
							and relative.Y >= config.UI.PREVIEW_MIN.Y
							and relative.Y <= config.UI.PREVIEW_MAX.Y,
						"Full astronaut bounds escaped the safe preview"
					)
				end
			end
		end
		check(
			math.abs(camera.FieldOfView - config.CAMERA_FIELD_OF_VIEW) < 0.01,
			"Class shop changed zoom for this device"
		)
		check(controller.SelectClass("Prospector"), "Salvager could not be previewed")
		check(className.Text == config.DEFINITIONS.Prospector.displayName, "Selected class details did not update")
		check(not controller.SelectClass("InvalidClass"), "Unknown class was accepted")
		stage = "reduced close"
		controller.Close()
		waitFor("Closed")
		check(not gui.Enabled, "Closed menu remained visible")
		local restoredBehavior, restoredIcon =
			controller.GetRestoredMouseState(originalMouseBehavior, originalMouseIconEnabled)
		check(UserInputService.MouseBehavior == restoredBehavior, "Safe mouse behavior was not restored")
		check(UserInputService.MouseIconEnabled == restoredIcon, "Safe cursor visibility was not restored")
		check(npc:GetPivot():FuzzyEq(originalPivot, 0.001), "Closing moved the NPC")
		check(math.abs(npc:GetScale() - originalScale) < 0.001, "Closing resized the NPC")
		check(camera.CameraType == originalType, "Original camera type was not restored")
		check(math.abs(camera.FieldOfView - originalFov) < 0.01, "Original field of view was not restored")
		stage = "mouse snapshot cleanup"
		for _, snapshot in
			{ Enum.MouseBehavior.LockCurrentPosition, Enum.MouseBehavior.Default, Enum.MouseBehavior.LockCenter }
		do
			UserInputService.MouseBehavior = snapshot
			UserInputService.MouseIconEnabled = false
			check(controller.Open(), "Mouse snapshot test could not open")
			controller.Close(true)
			local expectedBehavior, expectedIcon = controller.GetRestoredMouseState(snapshot, false)
			check(
				UserInputService.MouseBehavior == expectedBehavior,
				`Cleanup restored an unsafe mouse state for {snapshot}`
			)
			check(
				UserInputService.MouseIconEnabled == expectedIcon,
				`Cleanup restored incorrect cursor visibility for {snapshot}`
			)
		end
		stage = "cancelled opening cleanup"
		check(controller.Open(), "Reopen was rejected")
		controller.Close(true)
		waitFor("Closed")
		task.wait(config.CAMERA_ENTER_SECONDS + 0.2)
		check(not gui.Enabled, "Cancelled open completed after cleanup")
		check(npc:GetPivot():FuzzyEq(originalPivot, 0.001), "Cancelling moved the NPC")
		player:SetAttribute("ReducedHudMotion", false)
		stage = "ordinary open and settle"
		check(controller.Open(), "Animated opening was rejected")
		task.wait(0.44)
		check(controller.SelectClass("Prospector"), "Class cards were not interactive within 0.45 seconds")
		waitFor("Open")
		task.wait(config.UI.HOVER_SECONDS + 0.05)
		for _, item in gui:GetDescendants() do
			if item:IsA("UIScale") and item.Name == "ClassMenuMotionScale" then
				check(
					math.abs(item.Scale - 1) < 0.0001 or math.abs(item.Scale - config.UI.SELECTION_SCALE) < 0.0001,
					`Motion baseline mismatch at {item:GetFullName()}: {item.Scale}, expected 1 or {config.UI.SELECTION_SCALE}`
				)
			end
		end
		controller.Close()
		stage = "immediate reopen during closing"
		check(controller.Open(), "Immediate reopen during close was rejected")
		waitFor("Open")
		task.wait(config.CAMERA_EXIT_SECONDS + 0.2)
		check(
			gui.Enabled and camera.CameraType == Enum.CameraType.Scriptable,
			"Old close callback reset reopened session"
		)
		controller.Close(true)
		waitFor("Closed")
		local clone = gui:Clone()
		clone.Name = "ClassUIRevealQAClone"
		clone.Parent = player.PlayerGui
		local motion = require(script.Parent.Parent.UI.ClassMenuReveal).new(clone, config)
		local baseline = {}
		for _, name in { "ClassesF", "PerksF", "BottomButtons", "TopInfoH", "CurrencyH" } do
			local group = clone:FindFirstChild(name) :: GuiObject
			baseline[group] = group.Position
		end
		local current = true
		task.spawn(function()
			motion:Open(function()
				return current
			end, false)
		end)
		task.wait(0.05)
		current = false
		motion:Cancel()
		for group, position in baseline do
			check(group.Position == position, "Cancelled opening retained displacement")
		end
		current = true
		task.spawn(function()
			motion:Close(function()
				return current
			end, false)
		end)
		task.wait(0.03)
		check(
			motion:Open(function()
				return current
			end, true),
			"Reopen could not cancel old close"
		)
		task.wait(config.UI.CLOSE_SECONDS + 0.05)
		for group, position in baseline do
			check(group.Position == position, "Stale close changed reopened geometry")
		end
		task.spawn(function()
			motion:Open(function()
				return true
			end, false)
		end)
		task.wait(0.05)
		motion:SetReducedMotion(true)
		for group, position in baseline do
			check(group.Position == position, "Reduced motion toggle retained entry displacement")
		end
		motion:Destroy()
		clone:Destroy()
		stage = "camera replacement open"
		check(controller.Open(), "Camera replacement test could not open")
		waitFor("Open")
		-- CurrentCamera swaps destroy other direct Workspace cameras; preserve both below a Folder.
		local cameraFolder = Instance.new("Folder")
		cameraFolder.Name = "ClassUIFlowCameras"
		cameraFolder.Parent = Workspace
		table.insert(temporary, cameraFolder)
		camera.Parent = cameraFolder
		local replacement = Instance.new("Camera")
		-- Isolate replacement state from the default PlayerModule camera writer.
		replacement.CameraType = Enum.CameraType.Scriptable
		replacement.CFrame = CFrame.new(10, 20, 30)
		replacement.FieldOfView = 55
		replacement.Parent = cameraFolder
		table.insert(temporary, replacement)
		stage = "camera replacement cleanup"
		Workspace.CurrentCamera = replacement
		waitFor("Closed")
		check(
			replacement.CFrame == CFrame.new(10, 20, 30) and replacement.FieldOfView == 55,
			"Cleanup reset replacement camera"
		)
		Workspace.CurrentCamera = camera
		camera.Parent = originalCameraParent
		check(
			Workspace.CurrentCamera == camera and camera.Parent == originalCameraParent,
			"Protected original camera identity was not restored"
		)
		camera.CameraType = originalType
		camera.FieldOfView = originalFov
		stage = "original GUI open before replacement"
		check(controller.Open(), "GUI replacement test could not open")
		waitFor("Open")
		stage = "removed GUI cleanup"
		gui.Parent = nil
		waitFor("Closed")
		local replacementGui = game:GetService("StarterGui"):FindFirstChild(config.GUI_NAME):Clone() :: ScreenGui
		table.insert(temporary, replacementGui)
		replacementGui.Parent = player.PlayerGui
		stage = "replacement GUI open"
		check(controller.Open(), "Replacement GUI could not open")
		waitFor("Open")
		task.wait(config.CAMERA_EXIT_SECONDS + 0.1)
		check(replacementGui.Enabled, "Old GUI completion hid replacement GUI")
		controller.Close(true)
		replacementGui:Destroy()
		gui.Parent = player.PlayerGui
		stage = "normal reopen after destroyed replacement"
		check(controller.Open(), "Destroyed replacement view prevented normal reopen")
		waitFor("Open")
		check(gui.Enabled, "Normal original GUI was not reopened")
		controller.Close(true)
	end)
	controller.Close(true)
	if gui.Parent == nil then
		gui.Parent = player.PlayerGui
	end
	Workspace.CurrentCamera = camera
	camera.Parent = originalCameraParent
	for _, instance in temporary do
		instance:Destroy()
	end
	if character.Parent then
		character:PivotTo(characterPivot)
		characterRoot.AssemblyLinearVelocity = linearVelocity
		characterRoot.AssemblyAngularVelocity = angularVelocity
	end
	player:SetAttribute("ReducedHudMotion", originalMotion)
	if not ok then
		error(err)
	end
	return { casesTested = cases }
end

return Tests
