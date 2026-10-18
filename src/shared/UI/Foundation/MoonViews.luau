--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local React = require(ReplicatedStorage.Packages.React) :: any
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local C = require(ReplicatedStorage.Shared.Config.MoonUIConfig)
local Components = require(script.Parent.Components)
local useRecapReveal = require(script.Parent.useRecapReveal)
local e = React.createElement
local Views = {}

function Views.Text(props: any)
	return e("TextLabel", {
		Name = props.name,
		BackgroundTransparency = 1,
		FontFace = if props.heading then C.TITLE_FONT else C.BODY_FONT,
		Position = props.position,
		Size = props.size,
		Text = props.text or "",
		TextColor3 = props.color or C.ICE,
		TextSize = props.textSize or C.BODY_SIZE,
		TextWrapped = props.wrap == true,
		TextXAlignment = props.align or Enum.TextXAlignment.Left,
		TextYAlignment = props.vertical or Enum.TextYAlignment.Center,
		ZIndex = props.zIndex or 112,
	})
end

function Views.Icon(props: any)
	return e("ImageLabel", {
		BackgroundTransparency = 1,
		Image = props.asset,
		ImageColor3 = props.color or Color3.new(1, 1, 1),
		Position = props.position,
		Size = props.size or UDim2.fromOffset(32, 32),
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = props.zIndex or 112,
	})
end

function Views.Action(props: any)
	local hovered, setHovered = React.useState(false)
	local pressed, setPressed = React.useState(false)
	local enabled = props.enabled ~= false
	return e("TextButton", {
		Name = props.name,
		Active = enabled,
		Selectable = enabled,
		AutoButtonColor = false,
		BackgroundColor3 = if not enabled then C.TRACK elseif pressed then C.CYAN elseif hovered then C.TRACK else C.ROW,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		Position = props.position,
		Size = props.size,
		Text = if props.asset then "" else props.text or "",
		TextColor3 = if pressed and enabled then C.NAVY elseif enabled then C.CYAN else C.MUTED,
		FontFace = C.TITLE_FONT,
		TextSize = props.textSize or 18,
		ZIndex = props.zIndex or 114,
		ref = props.buttonRef,
		[React.Event.MouseEnter] = function()
			setHovered(true)
		end,
		[React.Event.MouseLeave] = function()
			setHovered(false)
			setPressed(false)
		end,
		[React.Event.MouseButton1Down] = function()
			setPressed(true)
		end,
		[React.Event.MouseButton1Up] = function()
			setPressed(false)
		end,
		[React.Event.Activated] = function()
			if enabled and props.onActivated then
				props.onActivated()
			end
		end,
	}, {
		Stroke = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = if enabled then C.CYAN else C.TRACK,
			Thickness = 1,
		}),
		Icon = if props.asset
			then e(Views.Icon, {
				asset = props.asset,
				position = UDim2.new(0.5, -12, 0.5, -12),
				size = UDim2.fromOffset(24, 24),
				zIndex = (props.zIndex or 114) + 1,
			})
			else nil,
	})
end

function Views.ManualSection(props: any)
	local icons = { C.ASSETS.Target, C.ASSETS.Users, GameConfig.HUD.CONTROLS.ASSETS.PICKAXE, C.ASSETS.Warning }
	return e("Frame", {
		BackgroundColor3 = C.ROW,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, -6, 0, C.MANUAL_ROW_HEIGHT),
		ZIndex = 109,
	}, {
		Rule = e("Frame", {
			BackgroundColor3 = C.TRACK,
			BorderSizePixel = 0,
			Position = UDim2.new(0, 0, 1, -1),
			Size = UDim2.new(1, 0, 0, 1),
			ZIndex = 110,
		}),
		Icon = e(Views.Icon, { asset = icons[props.layoutOrder], position = UDim2.fromOffset(12, 14) }),
		Title = e(Views.Text, {
			text = props.section.title,
			heading = true,
			textSize = 20,
			position = UDim2.fromOffset(54, 10),
			size = UDim2.new(1, -66, 0, 28),
		}),
		Body = e(Views.Text, {
			text = props.section.body,
			color = C.MUTED,
			wrap = true,
			vertical = Enum.TextYAlignment.Top,
			position = UDim2.fromOffset(14, 48),
			size = UDim2.new(1, -28, 0, 88),
		}),
	})
end

function Views.Manual(props: any)
	local sections: { [string]: any } = {
		Layout = e("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	}
	for index, section in GameConfig.FOUNDATION.HUD.FIELD_MANUAL.SECTIONS do
		sections[section.id] = e(Views.ManualSection, { section = section, layoutOrder = index })
	end
	local scale = props.desktopScale or 1
	local viewport = props.viewportSize or Vector2.new(844, 390)
	local width = math.min(C.MANUAL_WIDTH, (viewport.X - C.VIEWPORT_MARGIN * 2) / scale)
	local height = math.min(C.MANUAL_HEIGHT, (viewport.Y - 88) / scale)
	return e(Components.MotionPanel, {
		lunar = true,
		name = "FieldManualPanel",
		clipsDescendants = true,
		position = UDim2.fromOffset(C.VIEWPORT_MARGIN, 64),
		size = UDim2.fromOffset(width, height),
		reducedMotion = props.reducedMotion,
		scale = scale,
		visible = props.visible,
		zIndex = 106,
		children = {
			Kicker = e(Views.Text, {
				text = "LUNAR OPERATIONS // QUICK REFERENCE",
				textSize = 10,
				color = C.CYAN,
				position = UDim2.fromOffset(16, 10),
				size = UDim2.new(1, -74, 0, 18),
			}),
			Title = e(Views.Text, {
				text = "FIELD MANUAL",
				heading = true,
				textSize = 28,
				position = UDim2.fromOffset(16, 29),
				size = UDim2.new(1, -76, 0, 34),
			}),
			Close = e(Views.Action, {
				asset = C.ASSETS.Close,
				position = UDim2.new(1, -56, 0, 12),
				size = UDim2.fromOffset(44, 44),
				onActivated = props.onClose,
				name = "Close",
			}),
			Content = e("ScrollingFrame", {
				Name = "Procedures",
				Active = true,
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				CanvasSize = UDim2.fromOffset(0, 0),
				Position = UDim2.fromOffset(12, 76),
				Size = UDim2.new(1, -24, 1, -146),
				ScrollBarImageColor3 = C.CYAN,
				ScrollBarThickness = 3,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				ZIndex = 108,
			}, sections),
			Guide = e(Views.Action, {
				text = "CLOSE MANUAL",
				name = "CloseManual",
				position = UDim2.new(0, 16, 1, -58),
				size = UDim2.new(1, -32, 0, 44),
				onActivated = props.onClose,
			}),
		},
	})
end

-- Module lifetime keeps the cue consumed across HUD remounts in this client session.
local helpAttentionConsumed = false

function Views.Help(props: any): any
	local config = GameConfig.FOUNDATION.HUD.FIELD_MANUAL
	local narrow = props.viewportSize ~= nil and props.viewportSize.X < config.NARROW_VIEWPORT_WIDTH_PIXELS
	local stopPulseRef = React.useRef(nil)
	React.useEffect(function(): () -> ()
		local function noop(): () end
		-- Wait for the loading screen to exit so the cue isn't spent behind it.
		if not props.visible or not props.attentionReady or helpAttentionConsumed then
			return noop
		end
		helpAttentionConsumed = true
		if props.reducedMotion or props.manualOpen then
			return noop
		end
		local button: GuiButton? = props.buttonRef.current
		if button == nil then
			return noop
		end
		local originalSize = button.Size
		local scale = config.ATTENTION_PULSE_SCALE
		local tween = game:GetService("TweenService"):Create(
			button,
			TweenInfo.new(
				config.ATTENTION_PULSE_SECONDS,
				config.ATTENTION_PULSE_EASING_STYLE,
				config.ATTENTION_PULSE_EASING_DIRECTION,
				config.ATTENTION_PULSE_COUNT - 1,
				true
			),
			{
				Size = UDim2.new(
					originalSize.X.Scale * scale,
					originalSize.X.Offset * scale,
					originalSize.Y.Scale * scale,
					originalSize.Y.Offset * scale
				),
			}
		)
		local completion: RBXScriptConnection? = nil
		local function stopPulse(): ()
			if completion then
				completion:Disconnect()
				completion = nil
			end
			tween:Cancel()
			button.Size = originalSize
			stopPulseRef.current = nil
		end
		stopPulseRef.current = stopPulse
		completion = tween.Completed:Connect(stopPulse)
		tween:Play()
		return stopPulse
	end, { props.visible, props.attentionReady, props.manualOpen, props.reducedMotion })
	return e("Frame", {
		Name = "FieldManualControls",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(
			1,
			-(props.safeRight + 10),
			0,
			props.safeTop + (if narrow then config.NARROW_CONTROLS_TOP_PIXELS else 10)
		),
		Size = UDim2.fromOffset(196, 44),
		Visible = props.visible,
		ZIndex = 100,
	}, {
		Scale = e("UIScale", { Scale = props.desktopScale or 1 }),
		Guide = e(Views.Action, {
			name = "GuideToggle",
			text = if props.guidanceEnabled then "GUIDE ME: ON" else "GUIDE ME: OFF",
			position = UDim2.fromOffset(0, 0),
			size = UDim2.fromOffset(142, 44),
			onActivated = props.onActivated,
			textSize = 16,
			zIndex = 101,
		}),
		Help = e(Views.Action, {
			name = GameConfig.FOUNDATION.HUD.FIELD_MANUAL.BUTTON_NAME,
			asset = C.ASSETS.Help,
			position = UDim2.fromOffset(152, 0),
			size = UDim2.fromOffset(44, 44),
			onActivated = function(): ()
				if stopPulseRef.current then
					stopPulseRef.current()
				end
				props.onHelpActivated()
			end,
			buttonRef = props.buttonRef,
			zIndex = 101,
		}),
	})
end

function Views.CompactNotice(props: any)
	local z = props.zIndex or 94
	return e("Frame", {
		Name = props.name,
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = C.NAVY,
		BackgroundTransparency = 0.28,
		BorderSizePixel = 0,
		Position = props.position,
		Size = props.size,
		Visible = props.visible == true,
		ZIndex = z,
	}, {
		Scale = e("UIScale", { Scale = props.desktopScale or 1 }),
		Icon = e(Views.Icon, {
			asset = props.asset or C.ASSETS.Target,
			position = UDim2.new(0, 8, 0.5, -8),
			size = UDim2.fromOffset(16, 16),
			zIndex = z + 1,
		}),
		Text = e("TextLabel", {
			BackgroundTransparency = 1,
			FontFace = C.TITLE_FONT,
			Text = props.text or "",
			TextColor3 = props.color or C.ICE,
			TextSize = math.max(15, 14 / (props.desktopScale or 1)),
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(32, 0),
			Size = UDim2.new(1, -40, 1, 0),
			ZIndex = z + 1,
		}),
	})
end

function Views.Notice(props: any)
	local z = props.zIndex or 94
	return e(Components.MotionPanel, {
		lunar = true,
		tone = props.tone,
		name = props.name,
		anchorPoint = props.anchorPoint or Vector2.new(0.5, 0),
		position = props.position,
		size = props.size or UDim2.fromOffset(C.NOTICE_WIDTH, C.NOTICE_HEIGHT),
		scale = props.desktopScale,
		reducedMotion = props.reducedMotion,
		visible = props.visible,
		zIndex = z,
		children = {
			Icon = e(
				Views.Icon,
				{ asset = props.asset or C.ASSETS.Target, position = UDim2.fromOffset(16, 20), zIndex = z + 2 }
			),
			Title = e(Views.Text, {
				text = props.title,
				heading = true,
				textSize = props.titleSize or 20,
				color = if props.tone then C.WARNING else C.CYAN,
				position = UDim2.fromOffset(60, 10),
				size = UDim2.new(1, -76, 0, 26),
				zIndex = z + 2,
			}),
			Detail = e(Views.Text, {
				text = props.detail,
				textSize = 12,
				color = C.MUTED,
				wrap = true,
				position = UDim2.fromOffset(60, 36),
				size = UDim2.new(1, -76, 1, -44),
				zIndex = z + 2,
			}),
		},
	})
end

function Views.Recap(props: any)
	local revealValues = { tostring(props.snapshot.dayReached) }
	for _, value in props.values do
		table.insert(revealValues, value)
	end
	local revealed, revealComplete, skipReveal =
		useRecapReveal(revealValues, props.ready, props.reducedMotion == true, props.snapshot.runId or "game")
	local viewport = props.viewportSize
	local scale = props.desktopScale or 1
	local landscape = viewport.Y < C.COMPACT_HEIGHT and viewport.X > viewport.Y
	local portrait = viewport.X < C.COMPACT_HEIGHT
	local width = math.min(
		if landscape then C.RECAP_LANDSCAPE_WIDTH else C.RECAP_WIDTH,
		(viewport.X - C.VIEWPORT_MARGIN * 2) / scale
	)
	local height = math.min(
		if landscape then C.RECAP_LANDSCAPE_HEIGHT else C.RECAP_HEIGHT,
		(viewport.Y - C.VIEWPORT_MARGIN * 2) / scale
	)
	local columns = if portrait then 1 elseif landscape then 3 else 2
	local rowHeight = if portrait then 44 elseif landscape then 60 else 76
	local statsTop = if landscape then 70 else 106
	local recapKicker = props.kicker or (if props.ready then "SEALED TELEMETRY" else "PENDING TELEMETRY")
	if landscape then
		recapKicker = `DAY {revealed[1]} // {recapKicker}`
	end
	local stats: { [string]: any } = {
		Layout = e("UIGridLayout", {
			CellPadding = UDim2.fromOffset(8, 8),
			-- Integer widths keep the last column from wrapping at fractional viewport scales.
			CellSize = UDim2.fromOffset(math.floor((width - 40 - 8 * (columns - 1)) / columns), rowHeight),
			FillDirectionMaxCells = columns,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	local labels = props.labels
		or { "MISSION TIME", "TEAM RESCUES", "HOSTILES DEFEATED", "COINS EARNED", "NEW BALANCE", "CREW READY" }
	local icons = props.icons
		or { C.ASSETS.Timer, C.ASSETS.Users, C.ASSETS.Skull, C.ASSETS.Diamond, C.ASSETS.Diamond, C.ASSETS.Check }
	for index, name in labels do
		stats[name] = e("Frame", { BackgroundColor3 = C.ROW, BorderSizePixel = 0, LayoutOrder = index, ZIndex = 163 }, {
			Icon = e(Views.Icon, {
				asset = icons[index],
				position = UDim2.fromOffset(10, if portrait then 10 else 13),
				size = UDim2.fromOffset(24, 24),
				zIndex = 165,
			}),
			Label = e(Views.Text, {
				text = name,
				textSize = if landscape then 10 else 11,
				color = C.MUTED,
				position = UDim2.fromOffset(44, if portrait then 4 else 9),
				size = UDim2.new(1, -52, 0, 18),
				zIndex = 165,
			}),
			Value = e(Views.Text, {
				text = revealed[index + 1],
				heading = true,
				textSize = if portrait then 18 else 24,
				color = if index == (props.earnedIndex or 4) then C.CYAN else C.ICE,
				position = UDim2.fromOffset(44, if portrait then 20 else 29),
				size = UDim2.new(1, -52, 0, if portrait then 22 else 28),
				zIndex = 165,
			}),
		})
	end
	return e("Frame", {
		Name = "MoonRunRecap",
		BackgroundColor3 = C.NAVY,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 150,
		SelectionGroup = true,
		SelectionBehaviorDown = Enum.SelectionBehavior.Stop,
		SelectionBehaviorUp = Enum.SelectionBehavior.Stop,
		SelectionBehaviorLeft = Enum.SelectionBehavior.Stop,
		SelectionBehaviorRight = Enum.SelectionBehavior.Stop,
	}, {
		Blocker = e("TextButton", {
			Active = true,
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Modal = true,
			Selectable = not props.ready,
			Size = UDim2.fromScale(1, 1),
			Text = "",
			ZIndex = 151,
			ref = props.blockerRef,
		}),
		Card = e(Components.Panel, {
			lunar = true,
			tone = if props.failed then "warning" else nil,
			anchorPoint = Vector2.new(0.5, 0.5),
			position = UDim2.fromScale(0.5, 0.5),
			size = UDim2.fromOffset(width, height),
			scale = scale,
			zIndex = 160,
			children = {
				Kicker = e(Views.Text, {
					text = `RUN RECAP // {recapKicker}`,
					textSize = 10,
					color = C.CYAN,
					position = UDim2.fromOffset(20, 10),
					size = UDim2.new(1, -40, 0, 18),
					zIndex = 164,
				}),
				Title = e(Views.Text, {
					text = props.resultText,
					heading = true,
					textSize = if landscape or portrait then 24 else 30,
					position = UDim2.fromOffset(20, 30),
					size = UDim2.new(1, -40, 0, 34),
					zIndex = 164,
				}),
				Day = if not landscape
					then e(Views.Text, {
						text = `DAY {revealed[1]}`,
						color = C.CYAN,
						textSize = 14,
						position = UDim2.fromOffset(20, 72),
						size = UDim2.new(1, -40, 0, 20),
						zIndex = 164,
					})
					else nil,
				Stats = e("Frame", {
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(20, statsTop),
					Size = UDim2.new(1, -40, 0, math.ceil(#labels / columns) * (rowHeight + 8)),
					ZIndex = 163,
				}, stats),
				Status = e(Views.Text, {
					text = props.statusText,
					textSize = 12,
					color = if props.failed then C.WARNING else C.CYAN,
					position = UDim2.new(0, 20, 1, -108),
					size = UDim2.new(1, -40, 0, 20),
					zIndex = 165,
				}),
				Message = e(Views.Text, {
					text = props.message or (if props.snapshot.message ~= ""
						then props.snapshot.message
						else "Confirming crew records before return."),
					textSize = 11,
					color = C.MUTED,
					wrap = true,
					position = UDim2.new(0, 20, 1, -88),
					size = UDim2.new(1, -40, 0, 24),
					zIndex = 165,
				}),
				Ready = e(Views.Action, {
					name = "ReadyForLobby",
					enabled = props.ready,
					text = if not revealComplete then "SKIP" else props.actionText,
					position = UDim2.new(0, 20, 1, -60),
					size = UDim2.new(1, -40, 0, 44),
					buttonRef = props.readyRef,
					onActivated = if revealComplete then props.onReady else skipReveal,
					zIndex = 168,
				}),
			},
		}),
	})
end

return Views
