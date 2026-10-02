--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Tests = {}

function Tests.Run(): { casesTested: number }
	local player = Players.LocalPlayer
	local controllerScript = script.Parent.Parent.Controllers:FindFirstChild("ClassMenuController")
	assert(controllerScript and controllerScript:IsA("ModuleScript"), "Class menu flow is not installed")
	local controller = require(controllerScript)
	local config = require(ReplicatedStorage.Shared.Config.GameConfig).LOBBY_CLASSES
	local gui = player.PlayerGui:WaitForChild(config.GUI_NAME) :: SurfaceGui
	local npc = Workspace:WaitForChild(config.NPC_NAME) :: Model
	local light = (Workspace:WaitForChild(config.DISPLAY_PLANE_NAME)):WaitForChild(config.LIGHT_NAME) :: PointLight
	local marker = Workspace.GameMap.Cams.ClassesCam :: BasePart
	local camera = Workspace.CurrentCamera :: Camera
	local guiRoot = gui:WaitForChild("Root")
	local className = guiRoot:WaitForChild("ClassDetails"):WaitForChild("Classname") :: TextLabel
	local previewPosition = npc:GetAttribute(config.PREVIEW_POSITION_ATTRIBUTE)
	assert(typeof(previewPosition) == "Vector3")
	local originalPivot = npc:GetPivot()
	local originalMotion = player:GetAttribute("ReducedHudMotion")
	local originalFov = camera.FieldOfView
	local originalType = camera.CameraType
	local cases = 0
	local function check(condition: boolean, message: string)
		assert(condition, message)
		cases += 1
	end
	local function waitFor(state: string)
		local deadline = os.clock() + 5
		repeat
			task.wait()
		until controller.GetState() == state or os.clock() >= deadline
		check(controller.GetState() == state, `Expected {state}, got {controller.GetState()}`)
	end
	local ok, err = pcall(function()
		player:SetAttribute("ReducedHudMotion", true)
		check(controller.Open(), "First open was rejected")
		check((npc:GetPivot().Position - previewPosition).Magnitude < 0.01, "NPC was not pivoted before Open returned")
		check(not light.Enabled, "Light enabled before the reveal completed")
		check(not controller.Open(), "Duplicate open started another transition")
		waitFor("Open")
		check(gui.Enabled and light.Enabled, "Open did not reveal GUI then light")
		check((camera.CFrame.Position - marker.Position).Magnitude < 0.02, "Camera missed the authored marker")
		check(controller.SelectClass("Medic"), "Existing class could not be previewed")
		check(className.Text == "MEDIC", "Selected class details did not update")
		check(not controller.SelectClass("InvalidClass"), "Unknown class was accepted")
		controller.Close()
		check(not light.Enabled, "Light was not disabled at start of close")
		waitFor("Closed")
		check(not gui.Enabled and not light.Enabled, "Closed menu remained visible")
		check(npc:GetPivot():FuzzyEq(originalPivot, 0.001), "NPC original pivot was not restored")
		check(camera.CameraType == originalType, "Original camera type was not restored")
		check(math.abs(camera.FieldOfView - originalFov) < 0.01, "Original field of view was not restored")
		check(controller.Open(), "Reopen was rejected")
		controller.Close(true)
		waitFor("Closed")
		task.wait(config.CAMERA_ENTER_SECONDS + 0.2)
		check(not gui.Enabled and not light.Enabled, "Cancelled open completed after cleanup")
		check(npc:GetPivot():FuzzyEq(originalPivot, 0.001), "Cancellation left NPC at preview position")
		player:SetAttribute("ReducedHudMotion", false)
		check(controller.Open(), "Animated opening was rejected")
		waitFor("Open")
		local openingScale = guiRoot:WaitForChild("ClassMenuOpeningScale") :: UIScale
		check(openingScale.Scale == 1, "Glitch reveal did not settle at authored scale")
		controller.Close()
		waitFor("Closed")
		check(openingScale.Scale == 1, "Close did not restore reusable root geometry")
	end)
	controller.Close(true)
	player:SetAttribute("ReducedHudMotion", originalMotion)
	if not ok then
		error(err)
	end
	return { casesTested = cases }
end

return Tests
