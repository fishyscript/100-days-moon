--!strict

-- The dev panel's Camera tab (docs/specs/dev-panel.md "Camera tab"), shared by both places. It
-- changes only this player's screen and sends nothing to the server: Hide UI, camera mode
-- (normal, third person, free), the free camera's speed, smoothing and FOV, hiding the player's
-- own character, camera marks with glides and orbits, time of day and depth of field.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DevPanelConfig = require(ReplicatedStorage.Shared.Config.DevPanelConfig)
local DevFreecam = require(script.Parent.DevFreecam)
local DevHideUI = require(script.Parent.DevHideUI)
local DevPanelView = require(script.Parent.DevPanelView)

local FREECAM = DevPanelConfig.FREECAM
local MOVES = DevPanelConfig.MOVES
local THIRD = DevPanelConfig.THIRD_PERSON
local DOF = DevPanelConfig.DEPTH_OF_FIELD
local ATTRIBUTES = DevPanelConfig.ATTRIBUTES
local HIDE_CHARACTER_STEP = "DevHideCharacter"
local DOF_NAME = "DevPanelDepthOfField"

export type ThirdPersonHost = {
	acquire: (zoom: number, onPreempted: () -> ()) -> boolean,
	setZoom: (zoom: number) -> (),
	release: () -> (),
}

export type Options = {
	freecamHost: DevFreecam.Host,
	-- Nil where the place has no first-person lock to leave (the lobby).
	thirdPerson: ThirdPersonHost?,
	-- The game place's lighting follows a local clock override; the lobby's sky has no sun.
	timeOfDay: boolean,
	externalHideActive: (() -> boolean)?,
}

export type CameraTab = {
	toggleUi: () -> (),
	toggleFreecam: () -> (),
	destroy: () -> (),
}

type Mode = "Normal" | "Third person" | "Free"

local DevCameraTab = {}

local function fixed(decimals: number): (number) -> string
	return function(value: number): string
		return string.format(`%.{decimals}f`, value)
	end
end

local function clockText(value: number): string
	local hours = math.floor(value) % 24
	local minutes = math.floor((value % 1) * 60 + 0.5) % 60
	return string.format("%02d:%02d", hours, minutes)
end

function DevCameraTab.Build(view: DevPanelView.View, options: Options): CameraTab
	local player = Players.LocalPlayer
	local tab = "Camera"
	view.addTab(tab)
	DevFreecam.Configure(options.freecamHost)
	DevHideUI.Configure({ externalHideActive = options.externalHideActive })

	local modes: { Mode } = if options.thirdPerson ~= nil
		then { "Normal", "Third person", "Free" }
		else { "Normal", "Free" }
	local mode: Mode = "Normal"
	local zoom = THIRD.ZOOM_DEFAULT
	local hideCharacter = false
	local marks: { DevFreecam.Mark } = {}
	local connections: { RBXScriptConnection } = {}
	local hiddenParts: { [Instance]: boolean } = {}

	-- Hide UI ------------------------------------------------------------------------------
	view.section(tab, "Screen")
	local hideToggle: DevPanelView.Toggle
	local function setUiHidden(hidden: boolean)
		DevHideUI.SetHidden(hidden)
		hideToggle.set(hidden)
		view.setUiHidden(hidden)
	end
	hideToggle = view.toggle(tab, "Hide UI (F7)", false, setUiHidden)
	view.onDevButtonWhileHidden(function()
		setUiHidden(false)
	end)

	-- Character hiding -------------------------------------------------------------------
	local addedConnection: RBXScriptConnection? = nil
	local function hidePart(descendant: Instance)
		if descendant:IsA("BasePart") or descendant:IsA("Decal") then
			(descendant :: any).LocalTransparencyModifier = 1
			hiddenParts[descendant] = true
		end
	end
	local function setCharacterHidden(hidden: boolean)
		if addedConnection ~= nil then
			addedConnection:Disconnect()
			addedConnection = nil
		end
		if not hidden then
			-- Only parts this tab hid go back; the game's camera owns the rest.
			for part in hiddenParts do
				if part.Parent ~= nil then
					(part :: any).LocalTransparencyModifier = 0
				end
			end
			table.clear(hiddenParts)
			return
		end
		local character = player.Character
		if character == nil then
			return
		end
		for _, descendant in character:GetDescendants() do
			hidePart(descendant)
		end
		-- Accessories that load late and tools equipped later are hidden too.
		addedConnection = character.DescendantAdded:Connect(hidePart)
	end
	-- Runs every frame while the character is hidden in a non-normal camera: the game's camera
	-- controller rewrites LocalTransparencyModifier, so this keeps it at 1 over that.
	local function hideCharacterStep()
		for part in hiddenParts do
			if part.Parent ~= nil and (part :: any).LocalTransparencyModifier ~= 1 then
				(part :: any).LocalTransparencyModifier = 1
			end
		end
	end
	local function refreshCharacterHiding()
		-- Not while a cutscene holds the camera: the free camera is waiting, not flying.
		local cameraActive = mode == "Third person" or (mode == "Free" and DevFreecam.IsActive())
		local wanted = hideCharacter and cameraActive
		RunService:UnbindFromRenderStep(HIDE_CHARACTER_STEP)
		setCharacterHidden(wanted)
		if wanted then
			RunService:BindToRenderStep(HIDE_CHARACTER_STEP, Enum.RenderPriority.Camera.Value + 9, hideCharacterStep)
		end
	end
	table.insert(
		connections,
		player.CharacterAdded:Connect(function()
			table.clear(hiddenParts)
			task.defer(refreshCharacterHiding)
		end)
	)

	-- Camera mode --------------------------------------------------------------------------
	view.section(tab, "Camera")
	local modeChoice: DevPanelView.Choice
	local function modeIndex(name: Mode): number
		return table.find(modes, name) or 1
	end
	local function applyMode(nextMode: Mode)
		if nextMode == mode then
			return
		end
		local thirdPerson = options.thirdPerson
		-- Leave the current mode first.
		if mode == "Free" then
			DevFreecam.Stop()
		elseif mode == "Third person" and thirdPerson ~= nil then
			thirdPerson.release()
		end
		mode = "Normal"
		if nextMode == "Free" then
			if DevFreecam.Start() then
				mode = "Free"
			else
				view.setStatus("The camera is busy (a cutscene or the fabricator). Try again after.")
			end
		elseif nextMode == "Third person" and thirdPerson ~= nil then
			if
				thirdPerson.acquire(zoom, function()
					-- A cutscene took the camera: go back to normal.
					mode = "Normal"
					modeChoice.set(modeIndex("Normal"))
					refreshCharacterHiding()
				end)
			then
				mode = "Third person"
			else
				view.setStatus("The camera is busy (a cutscene or the fabricator). Try again after.")
			end
		end
		modeChoice.set(modeIndex(mode))
		refreshCharacterHiding()
	end
	local modeLabels: { string } = {}
	for _, name in modes do
		table.insert(modeLabels, name)
	end
	modeChoice = view.choice(tab, "Mode", modeLabels, function(index: number)
		applyMode(modes[index])
	end)
	DevFreecam.OnActiveChanged(function(isActive: boolean)
		if not isActive and mode == "Free" and not DevFreecam.IsWaitingToResume() then
			mode = "Normal"
			modeChoice.set(modeIndex("Normal"))
		end
		refreshCharacterHiding()
	end)
	view.note(tab, "Free: WASD, E up, Q down, Shift fast, Ctrl slow, scroll speed, hold right mouse to look.")
	local speedSlider = view.slider(
		tab,
		"Free speed",
		FREECAM.SPEED_MIN,
		FREECAM.SPEED_MAX,
		1,
		FREECAM.SPEED_DEFAULT,
		fixed(0),
		DevFreecam.SetSpeed
	)
	DevFreecam.OnSpeedChanged(function(value: number)
		speedSlider.set(value)
	end)
	view.slider(tab, "Smoothing", 0, 1, 0.05, FREECAM.SMOOTHING_DEFAULT, fixed(2), DevFreecam.SetSmoothing)
	view.slider(
		tab,
		"Field of view",
		FREECAM.FOV_MIN,
		FREECAM.FOV_MAX,
		1,
		FREECAM.FOV_DEFAULT,
		fixed(0),
		DevFreecam.SetFieldOfView
	)
	if options.thirdPerson ~= nil then
		view.slider(tab, "Third person zoom", THIRD.ZOOM_MIN, THIRD.ZOOM_MAX, 1, zoom, fixed(0), function(value: number)
			zoom = value
			local thirdPerson = options.thirdPerson
			if mode == "Third person" and thirdPerson ~= nil then
				thirdPerson.setZoom(value)
			end
		end)
	end
	view.toggle(tab, "Hide my character", false, function(value: boolean)
		hideCharacter = value
		refreshCharacterHiding()
	end)

	-- Marks and moves ------------------------------------------------------------------------
	view.section(tab, "Marks and moves")
	local markNote = view.note(tab, "No marks yet. Fly the free camera somewhere and save a mark.")
	local function markLabels(): { string }
		local labels: { string } = {}
		for index in marks do
			table.insert(labels, `Mark {index}`)
		end
		return labels
	end
	local goChoice = view.choice(tab, "Go to", {})
	local fromChoice = view.choice(tab, "Glide from", {})
	local toChoice = view.choice(tab, "Glide to", {})
	local function refreshMarks()
		local labels = markLabels()
		goChoice.setOptions(labels)
		fromChoice.setOptions(labels)
		toChoice.setOptions(labels)
		if #marks >= 2 and toChoice.get() == fromChoice.get() then
			toChoice.set(#marks)
		end
		markNote.set(
			if #marks == 0
				then "No marks yet. Fly the free camera somewhere and save a mark."
				else `{#marks}/{MOVES.MAX_MARKS} marks saved.`
		)
	end
	local function useFree(): boolean
		if mode ~= "Free" then
			applyMode("Free")
		end
		return mode == "Free"
	end
	view.button(tab, "Save mark here", function()
		local mark = DevFreecam.GetMark()
		if mark == nil then
			local camera = Workspace.CurrentCamera
			if camera == nil then
				return
			end
			mark = { cframe = camera.CFrame, fieldOfView = camera.FieldOfView }
		end
		if #marks >= MOVES.MAX_MARKS then
			table.remove(marks, 1)
		end
		table.insert(marks, mark :: DevFreecam.Mark)
		refreshMarks()
		view.setStatus(`Saved mark {#marks}.`)
	end)
	view.button(tab, "Go to mark", function()
		local mark = marks[goChoice.get()]
		if mark ~= nil and useFree() then
			DevFreecam.GoTo(mark)
		end
	end)
	local duration = MOVES.DURATION_DEFAULT
	view.slider(tab, "Glide time (s)", MOVES.DURATION_MIN, MOVES.DURATION_MAX, 0.5, duration, fixed(1), function(value)
		duration = value
	end)
	view.button(tab, "Play glide", function()
		local from, to = marks[fromChoice.get()], marks[toChoice.get()]
		if from == nil or to == nil or from == to then
			view.setStatus("Save two marks, then pick different From and To marks.")
			return
		end
		if useFree() then
			DevFreecam.PlayGlide(from, to, duration)
			view.setStatus(`Gliding over {string.format("%.1f", duration)} s. Any fly key stops it.`)
		end
	end)
	view.button(tab, "Replay last glide", function()
		if useFree() and not DevFreecam.ReplayGlide() then
			view.setStatus("No glide played yet.")
		end
	end)
	local orbitRadius = MOVES.ORBIT_RADIUS_DEFAULT
	local orbitSpeed = MOVES.ORBIT_SPEED_DEFAULT
	local clockwise = false
	view.slider(
		tab,
		"Orbit radius",
		MOVES.ORBIT_RADIUS_MIN,
		MOVES.ORBIT_RADIUS_MAX,
		1,
		orbitRadius,
		fixed(0),
		function(value)
			orbitRadius = value
		end
	)
	view.slider(
		tab,
		"Orbit speed (deg/s)",
		MOVES.ORBIT_SPEED_MIN,
		MOVES.ORBIT_SPEED_MAX,
		1,
		orbitSpeed,
		fixed(0),
		function(value)
			orbitSpeed = value
		end
	)
	view.toggle(tab, "Orbit clockwise", false, function(value)
		clockwise = value
	end)
	view.button(tab, "Orbit what I'm looking at", function()
		local camera = Workspace.CurrentCamera
		if camera == nil or not useFree() then
			return
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = if player.Character then { player.Character } else {}
		local origin = camera.CFrame.Position
		local look = camera.CFrame.LookVector
		local hit = Workspace:Raycast(origin, look * MOVES.AIM_RAY_DISTANCE, params)
		local center = if hit then hit.Position else origin + look * MOVES.ORBIT_FALLBACK_DISTANCE
		DevFreecam.PlayOrbit(center, orbitRadius, orbitSpeed, clockwise)
		view.setStatus("Orbiting. Any fly key stops it.")
	end)
	view.button(tab, "Stop move", DevFreecam.StopMove)
	view.button(tab, "Clear marks", function()
		table.clear(marks)
		refreshMarks()
	end)

	-- Time of day ---------------------------------------------------------------------------
	local clockOverride: number? = nil
	if options.timeOfDay then
		view.section(tab, "Time of day (your screen only)")
		local clock = 12
		local overrideOn = false
		local function applyClock()
			clockOverride = if overrideOn then clock else nil
			Lighting:SetAttribute(ATTRIBUTES.CLOCK_OVERRIDE, clockOverride)
		end
		view.toggle(tab, "Set the time", false, function(value: boolean)
			overrideOn = value
			applyClock()
		end)
		view.slider(tab, "Time", 0, 24, 0.25, clock, clockText, function(value: number)
			clock = value
			applyClock()
		end)
	end

	-- Depth of field ------------------------------------------------------------------------
	view.section(tab, "Depth of field")
	local dofEffect: DepthOfFieldEffect? = nil
	local otherDof: { [DepthOfFieldEffect]: boolean } = {}
	local focus = DOF.FOCUS_DEFAULT
	local strength = DOF.STRENGTH_DEFAULT
	local function applyDof()
		local effect = dofEffect
		if effect ~= nil then
			effect.FocusDistance = focus
			effect.FarIntensity = strength
			effect.NearIntensity = strength
			effect.InFocusRadius = DOF.IN_FOCUS_RADIUS
		end
	end
	local function setDof(on: boolean)
		if on then
			if dofEffect ~= nil then
				return
			end
			-- The world's own depth of field is switched off here while ours is on.
			for _, child in Lighting:GetChildren() do
				if child:IsA("DepthOfFieldEffect") and child.Enabled then
					otherDof[child] = true
					child.Enabled = false
				end
			end
			local effect = Instance.new("DepthOfFieldEffect")
			effect.Name = DOF_NAME
			dofEffect = effect
			applyDof()
			effect.Parent = Lighting
			return
		end
		local current: DepthOfFieldEffect? = dofEffect
		dofEffect = nil
		if current == nil then
			return
		end
		current:Destroy()
		for effect in otherDof do
			if effect.Parent ~= nil then
				effect.Enabled = true
			end
		end
		table.clear(otherDof)
	end
	view.toggle(tab, "Depth of field", false, setDof)
	view.slider(tab, "Focus distance", DOF.FOCUS_MIN, DOF.FOCUS_MAX, 1, focus, fixed(0), function(value)
		focus = value
		applyDof()
	end)
	view.slider(tab, "Blur strength", 0, 1, 0.05, strength, fixed(2), function(value)
		strength = value
		applyDof()
	end)

	refreshMarks()

	local cameraTab = {} :: CameraTab
	function cameraTab.toggleUi()
		setUiHidden(not DevHideUI.IsHidden())
	end
	function cameraTab.toggleFreecam()
		applyMode(if mode == "Free" then "Normal" else "Free")
	end
	function cameraTab.destroy()
		applyMode("Normal")
		setUiHidden(false)
		setDof(false)
		if clockOverride ~= nil then
			Lighting:SetAttribute(ATTRIBUTES.CLOCK_OVERRIDE, nil)
		end
		RunService:UnbindFromRenderStep(HIDE_CHARACTER_STEP)
		for _, connection in connections do
			connection:Disconnect()
		end
	end
	return cameraTab
end

return DevCameraTab
