--!strict
-- Scoped Studio QA only; deliberately absent from default.project.json.
local RunService = game:GetService("RunService")
if not RunService:IsStudio() or game.PlaceId ~= 114300851838412 then
	return
end
local Players = game:GetService("Players")
local player = Players.LocalPlayer
local bridge = Instance.new("BindableFunction")
bridge.Name = "TerrainChunk5ClientReviewBridge"
bridge:SetAttribute("TerrainChunk5Review", true)
local CAMERA_BIND = "TerrainChunk5ReviewCamera"
local savedCamera: { cameraType: Enum.CameraType, subject: Instance?, cframe: CFrame }? = nil
local measuring = false

local function restoreCamera()
	RunService:UnbindFromRenderStep(CAMERA_BIND)
	local camera = workspace.CurrentCamera
	local saved = savedCamera
	if camera and saved then
		camera.CameraType = saved.cameraType
		camera.CameraSubject = saved.subject
		camera.CFrame = saved.cframe
	end
	savedCamera = nil
end

bridge.OnInvoke = function(action: string, options: any): any
	local request = options or {}
	local camera = workspace.CurrentCamera
	assert(camera ~= nil)
	if action == "camera" then
		assert(typeof(request.position) == "Vector3" and typeof(request.target) == "Vector3")
		if savedCamera == nil then
			savedCamera = { cameraType = camera.CameraType, subject = camera.CameraSubject, cframe = camera.CFrame }
		end
		local fixed = CFrame.lookAt(request.position, request.target)
		RunService:UnbindFromRenderStep(CAMERA_BIND)
		-- Temporary QA camera: fixed CFrame was computed once, outside the frame callback.
		RunService:BindToRenderStep(CAMERA_BIND, Enum.RenderPriority.Last.Value, function()
			local current = workspace.CurrentCamera
			if current then
				current.CameraType = Enum.CameraType.Scriptable
				current.CFrame = fixed
			end
		end)
		return true
	elseif action == "restore" then
		restoreCamera()
		return true
	elseif action == "measure" then
		assert(not measuring, "Measurement already running")
		local duration = request.seconds or 8
		assert(type(duration) == "number" and duration >= 2 and duration <= 20)
		measuring = true
		local maximumSamples = 10000
		local samples: { number } = table.create(maximumSamples, 0)
		local count = 0
		local elapsed = 0
		-- QA only: preallocated numeric sample buffer; no instance/table allocation per frame.
		local connection = RunService.RenderStepped:Connect(function(delta)
			if count < maximumSamples then
				count += 1
				samples[count] = delta
				elapsed += delta
			end
		end)
		task.wait(duration)
		connection:Disconnect()
		measuring = false
		for index = maximumSamples, count + 1, -1 do
			samples[index] = nil :: any
		end
		table.sort(samples)
		assert(count > 0, "No rendered frames")
		return {
			frames = count,
			seconds = elapsed,
			meanFrameMs = elapsed / count * 1000,
			meanFps = count / elapsed,
			p95FrameMs = samples[math.max(1, math.ceil(count * 0.95))] * 1000,
			p99FrameMs = samples[math.max(1, math.ceil(count * 0.99))] * 1000,
			worstFrameMs = samples[count] * 1000,
			viewport = { camera.ViewportSize.X, camera.ViewportSize.Y },
			touchEnabled = game:GetService("UserInputService").TouchEnabled,
		}
	end
	error("Unknown chunk-5 client action")
end
bridge.Parent = player:WaitForChild("PlayerScripts")
script.Destroying:Connect(function()
	restoreCamera()
	bridge:Destroy()
end)
