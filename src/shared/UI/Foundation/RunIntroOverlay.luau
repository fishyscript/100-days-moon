--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local React = require(Packages:WaitForChild("React")) :: any
local ReactRoblox = require(Packages:WaitForChild("ReactRoblox")) :: any

local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local RunIntroStore = require(script.Parent.RunIntroStore)

local e = React.createElement
local CONFIG = HUDConfig.RUN_INTRO

local function noop() end

local function RunIntroOverlay(props: { portalTarget: ScreenGui })
	local snapshot, setSnapshot = React.useState(RunIntroStore.GetSnapshot())

	React.useEffect(function()
		local unsubscribe = RunIntroStore.Subscribe(function(nextSnapshot: RunIntroStore.State)
			setSnapshot(nextSnapshot)
		end)
		setSnapshot(RunIntroStore.GetSnapshot())
		return unsubscribe
	end, {})

	React.useEffect(function()
		props.portalTarget.Enabled = snapshot.active
		return noop
	end, { props.portalTarget, snapshot.active })

	local font = Font.new(CONFIG.FONT_ASSET, Enum.FontWeight.SemiBold)
	local overlay = e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = snapshot.active,
	}, {
		Caption = e("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 1),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = CONFIG.CAPTION_BACKGROUND_TRANSPARENCY,
			BorderSizePixel = 0,
			FontFace = font,
			Position = UDim2.new(0.5, 0, 1, -CONFIG.CAPTION_BOTTOM_OFFSET),
			Size = UDim2.new(1, -CONFIG.CAPTION_SIDE_INSET * 2, CONFIG.CAPTION_HEIGHT_SCALE, 0),
			Text = snapshot.caption,
			TextColor3 = Color3.new(1, 1, 1),
			TextScaled = true,
			TextWrapped = true,
			Visible = snapshot.caption ~= "",
		}, {
			Constraint = e("UITextSizeConstraint", {
				MaxTextSize = CONFIG.CAPTION_MAX_TEXT_SIZE,
				MinTextSize = CONFIG.CAPTION_MIN_TEXT_SIZE,
			}),
			Corner = e("UICorner", { CornerRadius = UDim.new(0, CONFIG.CAPTION_CORNER_RADIUS) }),
			MaxWidth = e("UISizeConstraint", { MaxSize = Vector2.new(CONFIG.CAPTION_MAX_WIDTH, math.huge) }),
			Padding = e("UIPadding", {
				PaddingBottom = UDim.new(0, CONFIG.CAPTION_PADDING),
				PaddingLeft = UDim.new(0, CONFIG.CAPTION_PADDING),
				PaddingRight = UDim.new(0, CONFIG.CAPTION_PADDING),
				PaddingTop = UDim.new(0, CONFIG.CAPTION_PADDING),
			}),
		}),
		Skip = e("TextButton", {
			AnchorPoint = Vector2.new(1, 1),
			AutoButtonColor = true,
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = CONFIG.SKIP_BACKGROUND_TRANSPARENCY,
			BorderSizePixel = 0,
			FontFace = font,
			Position = UDim2.new(1, -CONFIG.SKIP_MARGIN, 1, -CONFIG.SKIP_MARGIN),
			Size = UDim2.fromOffset(CONFIG.SKIP_WIDTH, CONFIG.SKIP_HEIGHT),
			Text = snapshot.skipLabel,
			TextColor3 = Color3.new(1, 1, 1),
			TextSize = CONFIG.SKIP_TEXT_SIZE,
			TextWrapped = true,
			Visible = snapshot.skipVisible,
			[React.Event.Activated] = function()
				RunIntroStore.PressSkip()
			end,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, CONFIG.CAPTION_CORNER_RADIUS) }),
		}),
	})

	return ReactRoblox.createPortal(overlay, props.portalTarget)
end

return RunIntroOverlay
