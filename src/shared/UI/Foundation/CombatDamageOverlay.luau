--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local React = require(Packages:WaitForChild("React")) :: any

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Moon = require(ReplicatedStorage.Shared.Config.MoonUIConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local CombatDirectionRules = require(ReplicatedStorage.Shared.Modules.CombatDirectionRules)
local ResponsiveUIRules = require(ReplicatedStorage.Shared.Modules.ResponsiveUIRules)
local CombatDamageStore = require(script.Parent.CombatDamageStore)

local e = React.createElement
local localPlayer = Players.LocalPlayer
local CONFIG = GameConfig.HUD.DIRECTIONAL_DAMAGE

local function noop() end

local function useDamageState(): CombatDamageStore.State
	local snapshot, setSnapshot = React.useState(CombatDamageStore.GetSnapshot())

	React.useEffect(function()
		local unsubscribe = CombatDamageStore.Subscribe(function(nextSnapshot: CombatDamageStore.State)
			setSnapshot(nextSnapshot)
		end)
		setSnapshot(CombatDamageStore.GetSnapshot())
		return unsubscribe
	end, {})

	return snapshot
end

local function useReducedMotion(): boolean
	local reducedMotion, setReducedMotion = React.useState(localPlayer:GetAttribute("ReducedHudMotion") == true)

	React.useEffect(function()
		local connection = localPlayer:GetAttributeChangedSignal("ReducedHudMotion"):Connect(function()
			setReducedMotion(localPlayer:GetAttribute("ReducedHudMotion") == true)
		end)
		return function()
			connection:Disconnect()
		end
	end, {})

	return reducedMotion
end

local function useDesktopScale(): number
	local initialCamera = Workspace.CurrentCamera
	local initialViewport = if initialCamera ~= nil then initialCamera.ViewportSize else Vector2.zero
	local desktopScale, setDesktopScale = React.useState(ResponsiveUIRules.GetDesktopContentScale(initialViewport))

	React.useEffect(function()
		local viewportConnection: RBXScriptConnection? = nil
		local function bindCamera()
			if viewportConnection ~= nil then
				viewportConnection:Disconnect()
				viewportConnection = nil
			end
			local camera = Workspace.CurrentCamera
			if camera == nil then
				setDesktopScale(1)
				return
			end
			local function update()
				setDesktopScale(ResponsiveUIRules.GetDesktopContentScale(camera.ViewportSize))
			end
			update()
			viewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
		end
		bindCamera()
		local cameraConnection = Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCamera)
		return function()
			cameraConnection:Disconnect()
			if viewportConnection ~= nil then
				viewportConnection:Disconnect()
			end
		end
	end, {})

	return desktopScale
end

local function resolveColor(kind: number): Color3
	return if kind == Network.CombatDamageKind.Projectile then CONFIG.PROJECTILE_COLOR else CONFIG.MELEE_COLOR
end

local function CombatDamageOverlay()
	local snapshot = useDamageState()
	local reducedMotion = useReducedMotion()
	local desktopScale = useDesktopScale()
	local cueRef = React.useRef(nil)

	React.useEffect(function()
		local cue = cueRef.current :: CanvasGroup?
		if cue == nil or not snapshot.active then
			return noop
		end

		local fadeInTween: Tween? = nil
		local fadeOutTween: Tween? = nil
		local fadeTimer: thread? = nil
		local completedConnection: RBXScriptConnection? = nil
		if reducedMotion then
			cue.GroupTransparency = 0
		end

		if not reducedMotion then
			fadeInTween = TweenService:Create(
				cue,
				TweenInfo.new(CONFIG.FADE_IN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ GroupTransparency = 0 }
			)
			fadeInTween:Play()
		end

		local holdDelay = if reducedMotion then CONFIG.HOLD_SECONDS else CONFIG.FADE_IN_SECONDS + CONFIG.HOLD_SECONDS
		fadeTimer = task.delay(holdDelay, function()
			if reducedMotion then
				CombatDamageStore.Hide(snapshot.revision)
				return
			end
			fadeOutTween = TweenService:Create(
				cue,
				TweenInfo.new(CONFIG.FADE_OUT_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ GroupTransparency = 1 }
			)
			completedConnection = fadeOutTween.Completed:Connect(function(playbackState)
				if playbackState == Enum.PlaybackState.Completed then
					CombatDamageStore.Hide(snapshot.revision)
				end
			end)
			fadeOutTween:Play()
		end)

		return function()
			if fadeTimer ~= nil and coroutine.status(fadeTimer) ~= "dead" then
				task.cancel(fadeTimer)
			end
			if completedConnection ~= nil then
				completedConnection:Disconnect()
			end
			if fadeInTween ~= nil then
				fadeInTween:Cancel()
			end
			if fadeOutTween ~= nil then
				fadeOutTween:Cancel()
			end
		end
	end, { snapshot.revision, reducedMotion })

	local position = CombatDirectionRules.ResolveScreenPosition(
		snapshot.angleRadians,
		CONFIG.EDGE_X_SCALE,
		CONFIG.EDGE_Y_SCALE
	) or UDim2.fromScale(0.5, 0.5)

	return e("CanvasGroup", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		GroupTransparency = 1,
		Position = position,
		Rotation = math.deg(snapshot.angleRadians) - 90,
		Size = UDim2.fromOffset(Moon.DAMAGE_ARC_SIZE.X, Moon.DAMAGE_ARC_SIZE.Y),
		Visible = snapshot.active,
		ZIndex = CONFIG.Z_INDEX,
		ref = cueRef,
	}, {
		DesktopContentScale = if desktopScale ~= 1 then e("UIScale", { Scale = desktopScale }) else nil,
		Arc = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = Moon.ASSETS.DamageArc,
			Size = UDim2.fromScale(1, 1),
			ImageColor3 = resolveColor(snapshot.kind),
			ZIndex = CONFIG.Z_INDEX + 1,
		}),
	})
end

return CombatDamageOverlay
