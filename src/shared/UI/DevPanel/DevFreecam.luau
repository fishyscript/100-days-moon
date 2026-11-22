--!strict

-- The dev panel's free camera (docs/specs/dev-panel.md "Camera tab"): fly with WASD (E up, Q down,
-- Shift faster, Ctrl slower, scroll for speed) or a gamepad, look with the right mouse button held
-- or the right stick. Smoothing and FOV come from the panel. It also plays the panel's camera
-- moves: a glide between two marks, and an orbit around a point.
--
-- Each place gives it a host that owns the camera. In the game that is CameraModeController's
-- yieldable cinematic token, so a cutscene takes the camera and the free camera comes back after.

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local DevPanelConfig = require(ReplicatedStorage.Shared.Config.DevPanelConfig)
local DevPanelMath = require(ReplicatedStorage.Shared.Modules.DevPanelMath)

local CONFIG = DevPanelConfig.FREECAM
local SINK_ACTION = "DevFreecamInput"
local RENDER_STEP = "DevFreecam"
local RESUME_POLL_SECONDS = 0.5

export type Host = {
	-- Takes the camera; false when another owner holds it. `onPreempted` runs if a cutscene or
	-- other owner takes it back later.
	acquire: (onPreempted: () -> ()) -> boolean,
	set: (cframe: CFrame, fieldOfView: number) -> (),
	release: () -> (),
	-- True when nothing else holds the camera, so a preempted free camera can come back.
	isFree: () -> boolean,
}

export type Mark = {
	cframe: CFrame,
	fieldOfView: number,
}

type Move =
	{
		kind: "Glide",
		from: Mark,
		to: Mark,
		duration: number,
		elapsed: number,
	}
	| {
		kind: "Orbit",
		center: Vector3,
		radius: number,
		height: number,
		angle: number,
		radiansPerSecond: number,
	}

local DevFreecam = {}

local host: Host? = nil
local active = false
local wantsResume = false
local resumeGeneration = 0
local speed = CONFIG.SPEED_DEFAULT
local smoothing = CONFIG.SMOOTHING_DEFAULT
local fieldOfView = CONFIG.FOV_DEFAULT
local targetPosition = Vector3.zero
local currentPosition = Vector3.zero
local targetYaw, targetPitch = 0, 0
local currentYaw, currentPitch = 0, 0
local currentFov = CONFIG.FOV_DEFAULT
local looking = false
local leftStick = Vector2.zero
local rightStick = Vector2.zero
local triggerUp, triggerDown = 0, 0
local pendingLookX, pendingLookY = 0, 0
local move: Move? = nil
local lastGlide: Move? = nil
local speedListeners: { (number) -> () } = {}
local stateListeners: { (boolean) -> () } = {}

local MOVE_KEYS: { Enum.KeyCode } = {
	Enum.KeyCode.W,
	Enum.KeyCode.A,
	Enum.KeyCode.S,
	Enum.KeyCode.D,
	Enum.KeyCode.Q,
	Enum.KeyCode.E,
}
-- Sunk while flying so the game's binds (drop, interact, hotbar, sprint, attacks) don't fire.
local SUNK_INPUTS: { Enum.KeyCode | Enum.UserInputType } = {
	Enum.KeyCode.W,
	Enum.KeyCode.A,
	Enum.KeyCode.S,
	Enum.KeyCode.D,
	Enum.KeyCode.Q,
	Enum.KeyCode.E,
	Enum.KeyCode.F,
	Enum.KeyCode.G,
	Enum.KeyCode.R,
	Enum.KeyCode.T,
	Enum.KeyCode.C,
	Enum.KeyCode.V,
	Enum.KeyCode.Space,
	Enum.KeyCode.LeftShift,
	Enum.KeyCode.LeftControl,
	Enum.KeyCode.One,
	Enum.KeyCode.Two,
	Enum.KeyCode.Three,
	Enum.KeyCode.Four,
	Enum.KeyCode.Five,
	Enum.KeyCode.Thumbstick1,
	Enum.KeyCode.Thumbstick2,
	Enum.KeyCode.ButtonL1,
	Enum.KeyCode.ButtonR1,
	Enum.KeyCode.ButtonL2,
	Enum.KeyCode.ButtonR2,
	Enum.KeyCode.ButtonA,
	Enum.KeyCode.ButtonB,
	Enum.KeyCode.ButtonX,
	Enum.KeyCode.ButtonY,
	Enum.UserInputType.MouseButton1,
	Enum.UserInputType.MouseButton2,
	Enum.UserInputType.MouseWheel,
	Enum.UserInputType.MouseMovement,
}

local function notifyState()
	for _, listener in stateListeners do
		task.spawn(listener, active)
	end
end

local function setSpeed(value: number)
	speed = math.clamp(value, CONFIG.SPEED_MIN, CONFIG.SPEED_MAX)
	for _, listener in speedListeners do
		task.spawn(listener, speed)
	end
end

local function deadzone(value: number): number
	return if math.abs(value) < CONFIG.GAMEPAD_DEADZONE then 0 else value
end

local function syncFromCFrame(cframe: CFrame, fov: number)
	local look = cframe.LookVector
	local yaw, pitch = DevPanelMath.YawPitch(look.X, look.Y, look.Z, CONFIG.PITCH_LIMIT_RADIANS)
	targetPosition = cframe.Position
	currentPosition = targetPosition
	targetYaw, targetPitch = yaw, pitch
	currentYaw, currentPitch = yaw, pitch
	currentFov = fov
end

local function handleInput(_action: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	local inputType = input.UserInputType
	if inputType == Enum.UserInputType.MouseButton2 then
		looking = state == Enum.UserInputState.Begin
		UserInputService.MouseBehavior = if looking
			then Enum.MouseBehavior.LockCurrentPosition
			else Enum.MouseBehavior.Default
	elseif inputType == Enum.UserInputType.MouseMovement then
		if looking then
			pendingLookX += input.Delta.X
			pendingLookY += input.Delta.Y
		end
		-- Let the mouse still move over GUI and the world when not looking.
		return if looking then Enum.ContextActionResult.Sink else Enum.ContextActionResult.Pass
	elseif inputType == Enum.UserInputType.MouseWheel then
		if input.Position.Z > 0 then
			setSpeed(speed * CONFIG.SPEED_SCROLL_FACTOR)
		elseif input.Position.Z < 0 then
			setSpeed(speed / CONFIG.SPEED_SCROLL_FACTOR)
		end
	elseif input.KeyCode == Enum.KeyCode.Thumbstick1 then
		leftStick = if state == Enum.UserInputState.End
			then Vector2.zero
			else Vector2.new(input.Position.X, input.Position.Y)
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		rightStick = if state == Enum.UserInputState.End
			then Vector2.zero
			else Vector2.new(input.Position.X, input.Position.Y)
	elseif input.KeyCode == Enum.KeyCode.ButtonR2 then
		triggerUp = if state == Enum.UserInputState.End then 0 else input.Position.Z
	elseif input.KeyCode == Enum.KeyCode.ButtonL2 then
		triggerDown = if state == Enum.UserInputState.End then 0 else input.Position.Z
	elseif input.KeyCode == Enum.KeyCode.ButtonR1 and state == Enum.UserInputState.Begin then
		setSpeed(speed * CONFIG.SPEED_SCROLL_FACTOR * CONFIG.SPEED_SCROLL_FACTOR)
	elseif input.KeyCode == Enum.KeyCode.ButtonL1 and state == Enum.UserInputState.Begin then
		setSpeed(speed / (CONFIG.SPEED_SCROLL_FACTOR * CONFIG.SPEED_SCROLL_FACTOR))
	end
	return Enum.ContextActionResult.Sink
end

local function anyMoveInput(): boolean
	for _, key in MOVE_KEYS do
		if UserInputService:IsKeyDown(key) then
			return true
		end
	end
	return leftStick.Magnitude > CONFIG.GAMEPAD_DEADZONE or triggerUp > 0 or triggerDown > 0
end

-- Runs every frame while flying: the camera has to follow input and moves frame by frame. It
-- reads key state and a few stored stick values; the CFrame and Vector3 values it makes are
-- engine value types, not tables.
local function step(deltaTime: number)
	local currentHost = host
	if not active or currentHost == nil then
		return
	end
	local current = move
	if current ~= nil then
		-- Mouse look doesn't queue up behind a move and jump when it ends.
		pendingLookX, pendingLookY = 0, 0
	end
	if current ~= nil and anyMoveInput() then
		-- Any flying input takes over from a playing move.
		move = nil
		current = nil
	end
	if current ~= nil then
		if current.kind == "Glide" then
			current.elapsed += deltaTime
			local t = DevPanelMath.Ease(DevPanelMath.MoveProgress(current.elapsed, current.duration))
			local cframe = current.from.cframe:Lerp(current.to.cframe, t)
			local fov = current.from.fieldOfView + (current.to.fieldOfView - current.from.fieldOfView) * t
			currentHost.set(cframe, fov)
			if current.elapsed >= current.duration then
				move = nil
				syncFromCFrame(current.to.cframe, current.to.fieldOfView)
				fieldOfView = current.to.fieldOfView
			end
		else
			current.angle += current.radiansPerSecond * deltaTime
			local x, y, z = DevPanelMath.OrbitOffset(current.angle, current.radius, current.height)
			local position = current.center + Vector3.new(x, y, z)
			local cframe = CFrame.lookAt(position, current.center)
			currentHost.set(cframe, fieldOfView)
			syncFromCFrame(cframe, fieldOfView)
		end
		return
	end

	local look = CONFIG.LOOK_MOUSE_SENSITIVITY
	targetYaw -= pendingLookX * look + deadzone(rightStick.X) * CONFIG.LOOK_GAMEPAD_SPEED * deltaTime
	targetPitch -= pendingLookY * look - deadzone(rightStick.Y) * CONFIG.LOOK_GAMEPAD_SPEED * deltaTime
	targetPitch = math.clamp(targetPitch, -CONFIG.PITCH_LIMIT_RADIANS, CONFIG.PITCH_LIMIT_RADIANS)
	pendingLookX, pendingLookY = 0, 0

	local forward = 0
	local right = 0
	local up = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.W) then
		forward += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) then
		forward -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then
		right += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then
		right -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.E) then
		up += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.Q) then
		up -= 1
	end
	forward += deadzone(leftStick.Y)
	right += deadzone(leftStick.X)
	up += triggerUp - triggerDown

	local multiplier = 1
	if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then
		multiplier *= CONFIG.FAST_MULTIPLIER
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
		multiplier *= CONFIG.SLOW_MULTIPLIER
	end
	local rotation = CFrame.fromEulerAnglesYXZ(targetPitch, targetYaw, 0)
	local direction = rotation.LookVector * forward + rotation.RightVector * right + Vector3.yAxis * up
	if direction.Magnitude > 1 then
		direction = direction.Unit
	end
	targetPosition += direction * speed * multiplier * deltaTime

	local halfLife = DevPanelMath.SmoothingHalfLife(smoothing, CONFIG.MAX_HALF_LIFE_SECONDS)
	local alpha = DevPanelMath.DampAlpha(halfLife, deltaTime)
	currentPosition = currentPosition:Lerp(targetPosition, alpha)
	currentYaw += (targetYaw - currentYaw) * alpha
	currentPitch += (targetPitch - currentPitch) * alpha
	currentFov += (fieldOfView - currentFov) * alpha
	currentHost.set(CFrame.new(currentPosition) * CFrame.fromEulerAnglesYXZ(currentPitch, currentYaw, 0), currentFov)
end

local function bindInput()
	ContextActionService:BindActionAtPriority(
		SINK_ACTION,
		handleInput,
		false,
		Enum.ContextActionPriority.High.Value + CONFIG.INPUT_PRIORITY_OFFSET,
		table.unpack(SUNK_INPUTS)
	)
	RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value + 8, step)
end

local function unbindInput()
	ContextActionService:UnbindAction(SINK_ACTION)
	RunService:UnbindFromRenderStep(RENDER_STEP)
	looking = false
	leftStick, rightStick = Vector2.zero, Vector2.zero
	triggerUp, triggerDown = 0, 0
	pendingLookX, pendingLookY = 0, 0
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
end

local function watchForResume()
	resumeGeneration += 1
	local generation = resumeGeneration
	task.spawn(function()
		while generation == resumeGeneration and wantsResume do
			task.wait(RESUME_POLL_SECONDS)
			local currentHost = host
			if generation == resumeGeneration and wantsResume and currentHost ~= nil and currentHost.isFree() then
				wantsResume = false
				if not DevFreecam.Start() then
					-- Taken again in between: keep waiting.
					wantsResume = true
				end
			end
		end
	end)
end

local function onPreempted()
	if not active then
		return
	end
	active = false
	move = nil
	unbindInput()
	wantsResume = true
	notifyState()
	watchForResume()
end

function DevFreecam.Configure(nextHost: Host)
	host = nextHost
end

function DevFreecam.IsActive(): boolean
	return active
end

-- True while stopped only because another camera owner took over.
function DevFreecam.IsWaitingToResume(): boolean
	return wantsResume
end

-- Starts flying from `from` (the current camera when nil). False when the camera is taken.
function DevFreecam.Start(from: CFrame?): boolean
	local currentHost = host
	if active or currentHost == nil then
		return active
	end
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return false
	end
	local startCFrame = from
		or (
			if currentPosition ~= Vector3.zero or wantsResume
				then CFrame.new(currentPosition) * CFrame.fromEulerAnglesYXZ(currentPitch, currentYaw, 0)
				else camera.CFrame
		)
	if not currentHost.acquire(onPreempted) then
		return false
	end
	wantsResume = false
	active = true
	-- Starting from the live camera keeps its FOV and eases to the panel's; a mark or a resume
	-- starts at the panel's.
	syncFromCFrame(
		startCFrame,
		if from == nil and currentPosition == Vector3.zero then camera.FieldOfView else fieldOfView
	)
	bindInput()
	notifyState()
	return true
end

function DevFreecam.Stop()
	wantsResume = false
	resumeGeneration += 1
	move = nil
	currentPosition = Vector3.zero
	if not active then
		notifyState()
		return
	end
	active = false
	unbindInput()
	local currentHost = host
	if currentHost ~= nil then
		currentHost.release()
	end
	notifyState()
end

function DevFreecam.SetSpeed(value: number)
	setSpeed(value)
end

function DevFreecam.SetSmoothing(value: number)
	smoothing = math.clamp(value, 0, 1)
end

function DevFreecam.SetFieldOfView(value: number)
	fieldOfView = math.clamp(value, CONFIG.FOV_MIN, CONFIG.FOV_MAX)
end

function DevFreecam.GetMark(): Mark?
	if not active then
		return nil
	end
	return {
		cframe = CFrame.new(currentPosition) * CFrame.fromEulerAnglesYXZ(currentPitch, currentYaw, 0),
		fieldOfView = currentFov,
	}
end

-- Jumps the free camera to a saved mark.
function DevFreecam.GoTo(mark: Mark): boolean
	if not active and not DevFreecam.Start(mark.cframe) then
		return false
	end
	move = nil
	fieldOfView = mark.fieldOfView
	syncFromCFrame(mark.cframe, mark.fieldOfView)
	return true
end

function DevFreecam.PlayGlide(from: Mark, to: Mark, duration: number): boolean
	if not active and not DevFreecam.Start(from.cframe) then
		return false
	end
	local glide: Move = { kind = "Glide", from = from, to = to, duration = duration, elapsed = 0 }
	lastGlide = glide
	move = glide
	return true
end

-- Plays the last glide again from its start, for another take.
function DevFreecam.ReplayGlide(): boolean
	local last = lastGlide
	if last == nil or last.kind ~= "Glide" then
		return false
	end
	return DevFreecam.PlayGlide(last.from, last.to, last.duration)
end

function DevFreecam.PlayOrbit(center: Vector3, radius: number, degreesPerSecond: number, clockwise: boolean): boolean
	if not active and not DevFreecam.Start() then
		return false
	end
	local offset = currentPosition - center
	local angle = math.atan2(offset.Z, offset.X)
	move = {
		kind = "Orbit",
		center = center,
		radius = radius,
		height = offset.Y,
		angle = angle,
		radiansPerSecond = math.rad(degreesPerSecond) * (if clockwise then -1 else 1),
	}
	return true
end

function DevFreecam.StopMove()
	move = nil
end

function DevFreecam.IsMoving(): boolean
	return move ~= nil
end

function DevFreecam.OnSpeedChanged(listener: (number) -> ())
	table.insert(speedListeners, listener)
end

function DevFreecam.OnActiveChanged(listener: (boolean) -> ())
	table.insert(stateListeners, listener)
end

return DevFreecam
