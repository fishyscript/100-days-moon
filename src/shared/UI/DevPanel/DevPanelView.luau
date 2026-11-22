--!strict

-- The dev panel's code-built screen (docs/specs/dev-panel.md "UI"): a plain dark panel on the
-- right with tabs, and rows of buttons, toggles, sliders and choices. It is a tool one account
-- sees, not a player screen, so it doesn't use the artist's HUD art. Shared by both places.

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local DevPanelConfig = require(script.Parent.Parent.Parent.Config.DevPanelConfig)
local DevPanelMath = require(script.Parent.Parent.Parent.Modules.DevPanelMath)

local UI = DevPanelConfig.UI
local COLORS = UI.COLORS

-- Panel guis carry this attribute so the dev Hide UI leaves them alone.
local GUI_ATTRIBUTE = "DevPanelGui"

export type Toggle = {
	set: (value: boolean) -> (),
	get: () -> boolean,
}

export type Slider = {
	set: (value: number) -> (),
	get: () -> number,
}

export type Choice = {
	set: (index: number) -> (),
	get: () -> number,
	setOptions: (labels: { string }) -> (),
}

export type Label = {
	set: (text: string) -> (),
}

export type View = {
	gui: ScreenGui,
	addTab: (name: string) -> (),
	section: (tab: string, text: string) -> (),
	note: (tab: string, text: string) -> Label,
	button: (tab: string, text: string, onPress: () -> ()) -> TextButton,
	toggle: (tab: string, text: string, initial: boolean, onChange: (boolean) -> ()) -> Toggle,
	slider: (
		tab: string,
		text: string,
		minimum: number,
		maximum: number,
		step: number,
		initial: number,
		format: (number) -> string,
		onChange: (number) -> ()
	) -> Slider,
	choice: (tab: string, text: string, labels: { string }, onChange: ((number) -> ())?) -> Choice,
	selectTab: (name: string) -> (),
	setStatus: (text: string) -> (),
	setBadge: (visible: boolean) -> (),
	setOpen: (open: boolean) -> (),
	isOpen: () -> boolean,
	toggleOpen: () -> (),
	setUiHidden: (hidden: boolean) -> (),
	onOpenChanged: (callback: (boolean) -> ()) -> (),
	onDevButtonWhileHidden: (callback: () -> ()) -> (),
	destroy: () -> (),
}

local DevPanelView = {}

local function corner(parent: Instance)
	local radius = Instance.new("UICorner")
	radius.CornerRadius = UDim.new(0, UI.CORNER_RADIUS)
	radius.Parent = parent
end

local function textLabel(parent: Instance, text: string, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamMedium
	label.TextSize = UI.TEXT_SIZE
	label.TextColor3 = color
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = text
	label.Parent = parent
	return label
end

local function rowButton(parent: Instance, text: string): TextButton
	local button = Instance.new("TextButton")
	button.AutoButtonColor = false
	button.BackgroundColor3 = COLORS.ROW
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamMedium
	button.TextSize = UI.TEXT_SIZE
	button.TextColor3 = COLORS.TEXT
	button.Text = text
	button.Size = UDim2.new(1, 0, 0, UI.ROW_HEIGHT)
	corner(button)
	button.Parent = parent
	return button
end

-- A short colour flash on press; never blocks input.
local function pressFeedback(button: GuiButton, restColor: Color3)
	button.BackgroundColor3 = COLORS.ACCENT
	TweenService:Create(
		button,
		TweenInfo.new(UI.PRESS_TWEEN_SECONDS * 2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundColor3 = restColor }
	):Play()
end

function DevPanelView.new(playerGui: PlayerGui, title: string): View
	local connections: { RBXScriptConnection } = {}
	local gui = Instance.new("ScreenGui")
	gui.Name = "DevPanel"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = UI.DISPLAY_ORDER
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui:SetAttribute(GUI_ATTRIBUTE, true)
	-- The game's cutscene UI lease keeps guis with this attribute, so the panel (and Skip intro)
	-- stays usable during cutscenes. Closed, it shows nothing on desktop.
	gui:SetAttribute("RaidCutsceneOverlay", true)

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(1, 0.5)
	panel.Position = UDim2.new(1, -UI.PADDING, 0.5, 0)
	panel.Size = UDim2.new(0, UI.WIDTH, UI.MAX_HEIGHT_SCALE, 0)
	panel.BackgroundColor3 = COLORS.BACKGROUND
	panel.BackgroundTransparency = UI.BACKGROUND_TRANSPARENCY
	panel.BorderSizePixel = 0
	panel.Visible = false
	corner(panel)
	panel.Parent = gui

	-- A visible Modal button frees the mouse from the game's first-person lock while open.
	local modal = Instance.new("TextButton")
	modal.Name = "MouseRelease"
	modal.Modal = true
	modal.BackgroundTransparency = 1
	modal.Text = ""
	modal.Size = UDim2.fromOffset(0, 0)
	modal.Parent = panel

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, UI.PADDING)
	padding.PaddingBottom = UDim.new(0, UI.PADDING)
	padding.PaddingLeft = UDim.new(0, UI.PADDING)
	padding.PaddingRight = UDim.new(0, UI.PADDING)
	padding.Parent = panel

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.BackgroundTransparency = 1
	header.Size = UDim2.new(1, 0, 0, UI.ROW_HEIGHT)
	header.Parent = panel
	local titleLabel = textLabel(header, title, COLORS.ACCENT)
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.Size = UDim2.new(1, -150, 1, 0)
	local badge = textLabel(header, "DEV RUN", COLORS.TEXT)
	badge.Name = "DevRunBadge"
	badge.Font = Enum.Font.GothamBold
	badge.TextXAlignment = Enum.TextXAlignment.Center
	badge.BackgroundTransparency = 0
	badge.BackgroundColor3 = COLORS.DANGER
	badge.AnchorPoint = Vector2.new(1, 0)
	badge.Position = UDim2.new(1, -UI.ROW_HEIGHT - UI.PADDING, 0, 0)
	badge.Size = UDim2.new(0, 84, 1, 0)
	badge.Visible = false
	corner(badge)
	local close = rowButton(header, "X")
	close.Name = "Close"
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.fromScale(1, 0)
	close.Size = UDim2.fromOffset(UI.ROW_HEIGHT, UI.ROW_HEIGHT)

	local tabBar = Instance.new("Frame")
	tabBar.Name = "Tabs"
	tabBar.BackgroundTransparency = 1
	tabBar.Position = UDim2.fromOffset(0, UI.ROW_HEIGHT + UI.PADDING)
	tabBar.Size = UDim2.new(1, 0, 0, UI.ROW_HEIGHT)
	tabBar.Parent = panel
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 4)
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabBar

	local status = textLabel(panel, "", COLORS.TEXT_DIM)
	status.Name = "Status"
	status.AnchorPoint = Vector2.new(0, 1)
	status.Position = UDim2.fromScale(0, 1)
	status.Size = UDim2.new(1, 0, 0, UI.ROW_HEIGHT * 2)
	status.TextWrapped = true
	status.TextYAlignment = Enum.TextYAlignment.Top
	status.TextSize = UI.TEXT_SIZE - 2

	local contentTop = (UI.ROW_HEIGHT + UI.PADDING) * 2
	-- Height taken by everything but the scrolling rows; set by fitSize for the screen.
	local contentHeight = contentTop + UI.ROW_HEIGHT * 2 + UI.PADDING
	local pages: { [string]: ScrollingFrame } = {}
	local tabButtons: { [string]: TextButton } = {}
	local tabOrder = 0
	local rowOrder = 0
	local selected: string? = nil

	local devButton = Instance.new("TextButton")
	devButton.Name = "DevButton"
	devButton.AnchorPoint = Vector2.new(1, 0.5)
	devButton.Position = UDim2.new(1, -UI.PADDING, 0.5, 0)
	devButton.Size = UDim2.fromOffset(UI.DEV_BUTTON_SIZE, UI.DEV_BUTTON_SIZE)
	devButton.BackgroundColor3 = COLORS.BACKGROUND
	devButton.BackgroundTransparency = UI.BACKGROUND_TRANSPARENCY
	devButton.Font = Enum.Font.GothamBold
	devButton.TextSize = UI.TEXT_SIZE
	devButton.TextColor3 = COLORS.ACCENT
	devButton.Text = "DEV"
	-- Desktop opens the panel with F8; the button is for touch screens only.
	devButton.Visible = UserInputService.TouchEnabled
	corner(devButton)
	devButton.Parent = gui

	local open = false
	local uiHidden = false
	local hiddenCallback: (() -> ())? = nil
	local openCallback: ((boolean) -> ())? = nil
	local openTween: Tween? = nil

	local function refreshDevButton()
		devButton.Visible = UserInputService.TouchEnabled and not open
		local transparency = if uiHidden then UI.DEV_BUTTON_HIDDEN_TRANSPARENCY else UI.BACKGROUND_TRANSPARENCY
		devButton.BackgroundTransparency = transparency
		devButton.TextTransparency = if uiHidden then UI.DEV_BUTTON_HIDDEN_TRANSPARENCY else 0
	end

	local function setOpen(nextOpen: boolean)
		if open == nextOpen then
			return
		end
		open = nextOpen
		if openCallback ~= nil then
			openCallback(nextOpen)
		end
		if openTween then
			openTween:Cancel()
		end
		if nextOpen then
			panel.Visible = true
			panel.Position = UDim2.new(1, UI.WIDTH, 0.5, 0)
			openTween = TweenService:Create(
				panel,
				TweenInfo.new(UI.OPEN_TWEEN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Position = UDim2.new(1, -UI.PADDING, 0.5, 0) }
			);
			(openTween :: Tween):Play()
		else
			local tween = TweenService:Create(
				panel,
				TweenInfo.new(UI.OPEN_TWEEN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Position = UDim2.new(1, UI.WIDTH, 0.5, 0) }
			)
			openTween = tween
			tween.Completed:Connect(function(state: Enum.PlaybackState)
				if state == Enum.PlaybackState.Completed and not open then
					panel.Visible = false
				end
			end)
			tween:Play()
		end
		refreshDevButton()
	end

	local function fitSize()
		local screen = gui.AbsoluteSize
		local small = screen.Y > 0 and screen.Y < UI.SMALL_SCREEN_HEIGHT
		local width = math.min(UI.WIDTH, screen.X - UI.PADDING * 2)
		panel.Size =
			UDim2.new(0, math.max(width, 200), if small then UI.SMALL_MAX_HEIGHT_SCALE else UI.MAX_HEIGHT_SCALE, 0)
		local statusHeight = if small then UI.ROW_HEIGHT else UI.ROW_HEIGHT * 2
		status.Size = UDim2.new(1, 0, 0, statusHeight)
		contentHeight = contentTop + statusHeight + UI.PADDING
		for _, scroll in pages do
			scroll.Size = UDim2.new(1, 0, 1, -contentHeight)
		end
	end
	table.insert(connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitSize))
	table.insert(
		connections,
		close.Activated:Connect(function()
			setOpen(false)
		end)
	)
	table.insert(
		connections,
		devButton.Activated:Connect(function()
			if uiHidden and hiddenCallback then
				hiddenCallback()
				return
			end
			setOpen(true)
		end)
	)

	local function page(tab: string): ScrollingFrame
		return assert(pages[tab], `no dev panel tab {tab}`)
	end

	local function nextOrder(): number
		rowOrder += 1
		return rowOrder
	end

	local view = {} :: View
	view.gui = gui

	function view.addTab(name: string)
		local scroll = Instance.new("ScrollingFrame")
		scroll.Name = name
		scroll.BackgroundTransparency = 1
		scroll.BorderSizePixel = 0
		scroll.Position = UDim2.fromOffset(0, contentTop)
		scroll.Size = UDim2.new(1, 0, 1, -contentHeight)
		scroll.CanvasSize = UDim2.new()
		scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scroll.ScrollBarThickness = 4
		scroll.ScrollingDirection = Enum.ScrollingDirection.Y
		scroll.Visible = false
		local layout = Instance.new("UIListLayout")
		layout.Padding = UDim.new(0, 4)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = scroll
		local scrollPadding = Instance.new("UIPadding")
		scrollPadding.PaddingRight = UDim.new(0, 6)
		scrollPadding.Parent = scroll
		scroll.Parent = panel
		pages[name] = scroll

		tabOrder += 1
		local button = rowButton(tabBar, name)
		button.LayoutOrder = tabOrder
		button.Size = UDim2.new(0.25, -3, 1, 0)
		button.TextSize = UI.TEXT_SIZE - 1
		tabButtons[name] = button
		table.insert(
			connections,
			button.Activated:Connect(function()
				view.selectTab(name)
			end)
		)
		if selected == nil then
			view.selectTab(name)
		end
	end

	function view.selectTab(name: string)
		selected = name
		for tab, scroll in pages do
			scroll.Visible = tab == name
			tabButtons[tab].BackgroundColor3 = if tab == name then COLORS.ROW_ON else COLORS.ROW
		end
	end

	function view.section(tab: string, text: string)
		local label = textLabel(page(tab), string.upper(text), COLORS.ACCENT)
		label.Font = Enum.Font.GothamBold
		label.TextSize = UI.TEXT_SIZE - 2
		label.Size = UDim2.new(1, 0, 0, UI.ROW_HEIGHT - 6)
		label.LayoutOrder = nextOrder()
	end

	function view.note(tab: string, text: string): Label
		local label = textLabel(page(tab), text, COLORS.TEXT_DIM)
		label.TextSize = UI.TEXT_SIZE - 2
		label.TextWrapped = true
		label.AutomaticSize = Enum.AutomaticSize.Y
		label.Size = UDim2.new(1, 0, 0, 0)
		label.LayoutOrder = nextOrder()
		return {
			set = function(value: string)
				label.Text = value
			end,
		}
	end

	function view.button(tab: string, text: string, onPress: () -> ()): TextButton
		local button = rowButton(page(tab), text)
		button.LayoutOrder = nextOrder()
		table.insert(
			connections,
			button.Activated:Connect(function()
				pressFeedback(button, COLORS.ROW)
				onPress()
			end)
		)
		return button
	end

	function view.toggle(tab: string, text: string, initial: boolean, onChange: (boolean) -> ()): Toggle
		local value = initial
		local button = rowButton(page(tab), "")
		button.LayoutOrder = nextOrder()
		local function render()
			button.Text = `{text}: {if value then "ON" else "OFF"}`
			button.BackgroundColor3 = if value then COLORS.ROW_ON else COLORS.ROW
		end
		render()
		table.insert(
			connections,
			button.Activated:Connect(function()
				value = not value
				render()
				onChange(value)
			end)
		)
		return {
			set = function(next: boolean)
				value = next
				render()
			end,
			get = function(): boolean
				return value
			end,
		}
	end

	function view.slider(
		tab: string,
		text: string,
		minimum: number,
		maximum: number,
		step: number,
		initial: number,
		format: (number) -> string,
		onChange: (number) -> ()
	): Slider
		local value = math.clamp(initial, minimum, maximum)
		local row = Instance.new("Frame")
		row.BackgroundTransparency = 1
		row.Size = UDim2.new(1, 0, 0, UI.ROW_HEIGHT + 10)
		row.LayoutOrder = nextOrder()
		row.Parent = page(tab)
		local label = textLabel(row, "", COLORS.TEXT)
		label.Size = UDim2.new(1, 0, 0, UI.ROW_HEIGHT - 10)
		local bar = Instance.new("TextButton")
		bar.AutoButtonColor = false
		bar.Text = ""
		bar.BackgroundColor3 = COLORS.ROW
		bar.BorderSizePixel = 0
		bar.Position = UDim2.new(0, 0, 0, UI.ROW_HEIGHT - 6)
		bar.Size = UDim2.new(1, 0, 0, 14)
		corner(bar)
		bar.Parent = row
		local fill = Instance.new("Frame")
		fill.BackgroundColor3 = COLORS.ACCENT
		fill.BorderSizePixel = 0
		fill.Interactable = false
		corner(fill)
		fill.Parent = bar
		local function render()
			local t = if maximum > minimum then (value - minimum) / (maximum - minimum) else 0
			fill.Size = UDim2.new(t, 0, 1, 0)
			label.Text = `{text}: {format(value)}`
		end
		render()
		local dragging = false
		local function setFromX(x: number)
			local nextValue =
				DevPanelMath.SliderValue(x - bar.AbsolutePosition.X, bar.AbsoluteSize.X, minimum, maximum, step)
			if nextValue ~= value then
				value = nextValue
				render()
				onChange(value)
			end
		end
		table.insert(
			connections,
			bar.InputBegan:Connect(function(input: InputObject)
				if
					input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch
				then
					dragging = true
					setFromX(input.Position.X)
				end
			end)
		)
		table.insert(
			connections,
			UserInputService.InputChanged:Connect(function(input: InputObject)
				if
					dragging
					and (
						input.UserInputType == Enum.UserInputType.MouseMovement
						or input.UserInputType == Enum.UserInputType.Touch
					)
				then
					setFromX(input.Position.X)
				end
			end)
		)
		table.insert(
			connections,
			UserInputService.InputEnded:Connect(function(input: InputObject)
				if
					input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch
				then
					dragging = false
				end
			end)
		)
		return {
			set = function(next: number)
				value = math.clamp(next, minimum, maximum)
				render()
			end,
			get = function(): number
				return value
			end,
		}
	end

	function view.choice(tab: string, text: string, labels: { string }, onChange: ((number) -> ())?): Choice
		local options = table.clone(labels)
		local index = 1
		local row = Instance.new("Frame")
		row.BackgroundTransparency = 1
		row.Size = UDim2.new(1, 0, 0, UI.ROW_HEIGHT)
		row.LayoutOrder = nextOrder()
		row.Parent = page(tab)
		local previous = rowButton(row, "<")
		previous.Size = UDim2.fromOffset(UI.ROW_HEIGHT, UI.ROW_HEIGHT)
		local nextButton = rowButton(row, ">")
		nextButton.AnchorPoint = Vector2.new(1, 0)
		nextButton.Position = UDim2.fromScale(1, 0)
		nextButton.Size = UDim2.fromOffset(UI.ROW_HEIGHT, UI.ROW_HEIGHT)
		local label = textLabel(row, "", COLORS.TEXT)
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.Position = UDim2.fromOffset(UI.ROW_HEIGHT + 4, 0)
		label.Size = UDim2.new(1, -(UI.ROW_HEIGHT + 4) * 2, 1, 0)
		label.TextTruncate = Enum.TextTruncate.AtEnd
		local function render()
			label.Text = `{text}: {options[index] or "-"}`
		end
		render()
		local function shift(delta: number)
			if #options == 0 then
				return
			end
			index = (index - 1 + delta) % #options + 1
			render()
			if onChange then
				onChange(index)
			end
		end
		table.insert(
			connections,
			previous.Activated:Connect(function()
				pressFeedback(previous, COLORS.ROW)
				shift(-1)
			end)
		)
		table.insert(
			connections,
			nextButton.Activated:Connect(function()
				pressFeedback(nextButton, COLORS.ROW)
				shift(1)
			end)
		)
		return {
			set = function(next: number)
				index = math.clamp(next, 1, math.max(1, #options))
				render()
			end,
			get = function(): number
				return index
			end,
			setOptions = function(nextLabels: { string })
				options = table.clone(nextLabels)
				index = math.clamp(index, 1, math.max(1, #options))
				render()
			end,
		}
	end

	function view.setStatus(text: string)
		status.Text = text
	end

	function view.setBadge(visible: boolean)
		badge.Visible = visible
	end

	view.setOpen = setOpen

	function view.isOpen(): boolean
		return open
	end

	function view.toggleOpen()
		setOpen(not open)
	end

	-- While all UI is hidden the panel closes and the touch button fades to a faint corner.
	function view.setUiHidden(hidden: boolean)
		uiHidden = hidden
		if hidden then
			setOpen(false)
		end
		refreshDevButton()
	end

	function view.onDevButtonWhileHidden(callback: () -> ())
		hiddenCallback = callback
	end

	-- The game place frees its first-person cursor while the panel is open.
	function view.onOpenChanged(callback: (boolean) -> ())
		openCallback = callback
	end

	function view.destroy()
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		gui:Destroy()
	end

	fitSize()
	refreshDevButton()
	gui.Parent = playerGui
	return view
end

DevPanelView.GUI_ATTRIBUTE = GUI_ATTRIBUTE

return DevPanelView
