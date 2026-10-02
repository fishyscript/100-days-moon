--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local React = require(Packages:WaitForChild("React")) :: any
local ReactRoblox = require(Packages:WaitForChild("ReactRoblox")) :: any

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RaidCutsceneStore = require(script.Parent.RaidCutsceneStore)

local e = React.createElement
local CUTSCENE = GameConfig.RAIDS.PRESENTATION.UFO.CUTSCENE

local EDGE_TRANSPARENCY = NumberSequence.new(CUTSCENE.VIGNETTE_MAX_TRANSPARENCY, 1)

local function noop() end

local function useCutsceneState(): RaidCutsceneStore.State
	local snapshot, setSnapshot = React.useState(RaidCutsceneStore.GetSnapshot())

	React.useEffect(function()
		local unsubscribe = RaidCutsceneStore.Subscribe(function(nextSnapshot: RaidCutsceneStore.State)
			setSnapshot(nextSnapshot)
		end)
		setSnapshot(RaidCutsceneStore.GetSnapshot())
		return unsubscribe
	end, {})

	return snapshot
end

local function edgeGradient(rotation: number)
	return e("UIGradient", {
		Color = ColorSequence.new(Color3.new(0, 0, 0)),
		Rotation = rotation,
		Transparency = EDGE_TRANSPARENCY,
	})
end

local function RaidCutsceneOverlay(props: { portalTarget: ScreenGui })
	local snapshot = useCutsceneState()
	local blackRef = React.useRef(nil)
	local vignetteRef = React.useRef(nil)
	local initialBlackTransparencyRef = React.useRef(1 - snapshot.blackAlpha)
	local initialVignetteTransparencyRef = React.useRef(1 - snapshot.vignetteAlpha)

	React.useEffect(function()
		props.portalTarget.Enabled = snapshot.active
		return noop
	end, { props.portalTarget, snapshot.active })

	React.useEffect(function()
		local blackFrame = blackRef.current :: Frame?
		local vignette = vignetteRef.current :: CanvasGroup?
		if blackFrame == nil or vignette == nil then
			return noop
		end

		local blackTarget = 1 - snapshot.blackAlpha
		local vignetteTarget = 1 - snapshot.vignetteAlpha
		if snapshot.transitionSeconds <= 0 then
			blackFrame.BackgroundTransparency = blackTarget
			vignette.GroupTransparency = vignetteTarget
			return noop
		end

		local tweenInfo = TweenInfo.new(snapshot.transitionSeconds, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut)
		local blackTween = TweenService:Create(blackFrame, tweenInfo, {
			BackgroundTransparency = blackTarget,
		})
		local vignetteTween = TweenService:Create(vignette, tweenInfo, {
			GroupTransparency = vignetteTarget,
		})
		blackTween:Play()
		vignetteTween:Play()
		return function()
			blackTween:Cancel()
			vignetteTween:Cancel()
		end
	end, { snapshot.revision })

	React.useEffect(function()
		return function()
			props.portalTarget.Enabled = false
		end
	end, { props.portalTarget })

	local overlay = e("Frame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0, 0),
		Size = UDim2.fromScale(1, 1),
		Visible = snapshot.active,
		ZIndex = 1,
	}, {
		Black = e("Frame", {
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = initialBlackTransparencyRef.current,
			BorderSizePixel = 0,
			Position = UDim2.fromScale(0, 0),
			Size = UDim2.fromScale(1, 1),
			ZIndex = 10,
			ref = blackRef,
		}),
		Vignette = e("CanvasGroup", {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			GroupTransparency = initialVignetteTransparencyRef.current,
			Position = UDim2.fromScale(0, 0),
			Size = UDim2.fromScale(1, 1),
			ZIndex = 20,
			ref = vignetteRef,
		}, {
			Top = e("Frame", {
				BackgroundColor3 = Color3.new(0, 0, 0),
				BorderSizePixel = 0,
				Position = UDim2.fromScale(0, 0),
				Size = UDim2.fromScale(1, CUTSCENE.VIGNETTE_EDGE_RATIO),
				ZIndex = 20,
			}, {
				Gradient = edgeGradient(90),
			}),
			Bottom = e("Frame", {
				AnchorPoint = Vector2.new(0, 1),
				BackgroundColor3 = Color3.new(0, 0, 0),
				BorderSizePixel = 0,
				Position = UDim2.fromScale(0, 1),
				Size = UDim2.fromScale(1, CUTSCENE.VIGNETTE_EDGE_RATIO),
				ZIndex = 20,
			}, {
				Gradient = edgeGradient(-90),
			}),
			Left = e("Frame", {
				BackgroundColor3 = Color3.new(0, 0, 0),
				BorderSizePixel = 0,
				Position = UDim2.fromScale(0, 0),
				Size = UDim2.fromScale(CUTSCENE.VIGNETTE_EDGE_RATIO, 1),
				ZIndex = 21,
			}, {
				Gradient = edgeGradient(0),
			}),
			Right = e("Frame", {
				AnchorPoint = Vector2.new(1, 0),
				BackgroundColor3 = Color3.new(0, 0, 0),
				BorderSizePixel = 0,
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromScale(CUTSCENE.VIGNETTE_EDGE_RATIO, 1),
				ZIndex = 21,
			}, {
				Gradient = edgeGradient(180),
			}),
		}),
		InputBlocker = e("TextButton", {
			Active = snapshot.inputBlocked,
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Modal = snapshot.inputBlocked,
			Position = UDim2.fromScale(0, 0),
			Selectable = false,
			Size = UDim2.fromScale(1, 1),
			Text = "",
			Visible = snapshot.inputBlocked,
			ZIndex = 30,
		}),
	})

	return ReactRoblox.createPortal(overlay, props.portalTarget)
end

return RaidCutsceneOverlay
