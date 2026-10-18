--!strict
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

type Config = typeof(require(ReplicatedStorage.Shared.Config.ClassMenuConfig))
type Baseline = { [string]: any }
type Visual = {
	scale: UIScale,
	baseline: number,
	enabled: boolean,
	selected: boolean,
	hovered: boolean,
	pressed: boolean,
}
local Reveal = {}
Reveal.__index = Reveal
export type Reveal = typeof(setmetatable({
	_gui = nil :: any,
	_config = nil :: any,
	_baselines = {} :: { [Instance]: Baseline },
	_tweens = {} :: { [Instance]: { [string]: Tween } },
	_visuals = {} :: { [GuiObject]: Visual },
	_owned = {} :: { Instance },
	_connections = {} :: { RBXScriptConnection },
	_generation = 0,
	_channels = {} :: { [string]: number },
	_epochs = setmetatable({}, { __mode = "k" }) :: { [Instance]: number },
	_reduced = false,
	_destroyed = false,
	_balanceValue = nil :: NumberValue?,
	_balanceLabel = nil :: TextLabel?,
	_balanceTarget = 0,
	_feedbackObject = nil :: GuiObject?,
	_readyCallback = nil :: (() -> ())?,
}, Reveal))

local function remember(self: Reveal, object: Instance, properties: { string }): Baseline
	local baseline = self._baselines[object]
	if not baseline then
		baseline = {}
		self._baselines[object] = baseline
	end
	for _, property in properties do
		if baseline[property] == nil then
			baseline[property] = (object :: any)[property]
		end
	end
	return baseline
end

local function stopProperty(self: Reveal, object: Instance, property: string): ()
	local properties = self._tweens[object]
	if properties and properties[property] then
		properties[property]:Cancel()
		properties[property] = nil
	end
end

local function tween(
	self: Reveal,
	object: Instance,
	goals: { [string]: any },
	seconds: number,
	style: Enum.EasingStyle,
	direction: Enum.EasingDirection
): ()
	local properties = self._tweens[object]
	if not properties then
		properties = {}
		self._tweens[object] = properties
	end
	-- Track actual properties so unrelated effects cannot race an alpha/position channel.
	for property, value in goals do
		stopProperty(self, object, property)
		local animation = TweenService:Create(object, TweenInfo.new(seconds, style, direction), { [property] = value })
		properties[property] = animation
		animation:Play()
	end
end

local function later(self: Reveal, channel: string, seconds: number, callback: () -> (), root: Instance?): ()
	local generation, token = self._generation, self._channels[channel]
	local epoch = if root then self._epochs[root] else nil
	task.delay(seconds, function()
		if self._destroyed or self._generation ~= generation or self._channels[channel] ~= token then
			return
		end
		if root and (not root.Parent or self._epochs[root] ~= epoch) then
			return
		end
		callback()
	end)
end

local function begin(self: Reveal, channel: string): ()
	self._channels[channel] = (self._channels[channel] or 0) + 1
end

local function alphaProperties(object: Instance): { string }
	if object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox") then
		return { "BackgroundTransparency", "TextTransparency", "TextStrokeTransparency" }
	elseif object:IsA("ImageLabel") or object:IsA("ImageButton") then
		return { "BackgroundTransparency", "ImageTransparency" }
	elseif object:IsA("GuiObject") then
		return { "BackgroundTransparency" }
	elseif object:IsA("UIStroke") then
		return { "Transparency" }
	end
	return {}
end

local function visitAlpha(
	self: Reveal,
	root: Instance,
	excluded: { [Instance]: boolean }?,
	callback: (Instance, Baseline, { string }) -> ()
): ()
	local function visit(object: Instance): ()
		if excluded and excluded[object] then
			return
		end
		-- Hidden templates must keep their authored alpha so clones made during a
		-- content swap do not inherit an animation's transparent state.
		if object:IsA("GuiObject") and not object.Visible then
			return
		end
		local properties = alphaProperties(object)
		if #properties > 0 then
			callback(object, remember(self, object, properties), properties)
		end
		for _, child in object:GetChildren() do
			visit(child)
		end
	end
	visit(root)
end

local function setHidden(self: Reveal, root: Instance, excluded: { [Instance]: boolean }?): ()
	visitAlpha(self, root, excluded, function(object: Instance, _baseline: Baseline, properties: { string })
		for _, property in properties do
			stopProperty(self, object, property)
			local target: any = object
			target[property] = 1
		end
	end)
end

local function fade(
	self: Reveal,
	root: Instance,
	hidden: boolean,
	seconds: number,
	style: Enum.EasingStyle,
	direction: Enum.EasingDirection,
	excluded: { [Instance]: boolean }?
): ()
	visitAlpha(self, root, excluded, function(object: Instance, baseline: Baseline, properties: { string })
		local goals: { [string]: any } = {}
		for _, property in properties do
			goals[property] = if hidden then 1 else baseline[property]
		end
		tween(self, object, goals, seconds, style, direction)
	end)
end

local function scaleFor(self: Reveal, object: GuiObject): Visual
	local existing = self._visuals[object]
	if existing then
		return existing
	end
	-- Multiple UIScales do not reliably compose. Preserve an authored scale and
	-- use transparency feedback alone for that node instead of adding another.
	local authored = object:FindFirstChildOfClass("UIScale")
	local scale = authored or Instance.new("UIScale")
	if not authored then
		scale.Name = "ClassMenuMotionScale"
		scale.Parent = object
		table.insert(self._owned, scale)
		remember(self, scale, { "Scale" })
	end
	local visual = {
		scale = scale,
		baseline = scale.Scale,
		enabled = authored == nil,
		selected = false,
		hovered = false,
		pressed = false,
	}
	self._visuals[object] = visual
	return visual
end

local function offsetFor(self: Reveal, object: GuiObject, pixels: Vector2): UDim2
	local ancestor: Instance? = object.Parent
	while ancestor and ancestor ~= self._gui.Parent do
		if ancestor:FindFirstChildOfClass("UIScale") then
			return UDim2.fromOffset(pixels.X, pixels.Y)
		end
		ancestor = ancestor.Parent
	end
	local root = object
	while root.Parent and root.Parent:IsA("GuiObject") do
		root = root.Parent
	end
	local factor = 1
	local camera = Workspace.CurrentCamera
	if camera and (root.Size.X.Scale ~= 0 or root.Size.Y.Scale ~= 0) then
		local reference = self._config.MOTION.REFERENCE_VIEWPORT
		factor = math.min(camera.ViewportSize.X / reference.X, camera.ViewportSize.Y / reference.Y)
	end
	return UDim2.fromOffset(pixels.X * factor, pixels.Y * factor)
end

local function retarget(self: Reveal, object: GuiObject, releasing: boolean?): ()
	local visual, motion = scaleFor(self, object), self._config.MOTION
	if not visual.enabled then
		return
	end
	stopProperty(self, visual.scale, "Scale")
	if self._reduced then
		visual.scale.Scale = visual.baseline
		return
	end
	local factor = if visual.pressed
		then motion.PRESS_SCALE
		elseif visual.hovered then motion.HOVER_SCALE
		elseif visual.selected then motion.SELECTION_SCALE
		else 1
	local seconds = if visual.pressed
		then motion.PRESS_IN_SECONDS
		elseif releasing then motion.PRESS_OUT_SECONDS
		else motion.HOVER_SECONDS
	tween(
		self,
		visual.scale,
		{ Scale = visual.baseline * factor },
		seconds,
		if releasing then motion.SPRING_EASING_STYLE else motion.INTERACTION_EASING_STYLE,
		if releasing then motion.SPRING_EASING_DIRECTION else motion.INTERACTION_EASING_DIRECTION
	)
end

function Reveal.new(gui: ScreenGui, config: Config): Reveal
	assert(gui:IsA("ScreenGui"), "[ClassMenuReveal] ClassUI must be a ScreenGui")
	local self: Reveal = setmetatable({
		_gui = gui,
		_config = config,
		_baselines = {},
		_tweens = {},
		_visuals = {},
		_owned = {},
		_connections = {},
		_generation = 0,
		_channels = {},
		_epochs = setmetatable({}, { __mode = "k" }),
		_reduced = false,
		_destroyed = false,
		_balanceValue = nil,
		_balanceLabel = nil,
		_balanceTarget = 0,
		_feedbackObject = nil,
		_readyCallback = nil,
	}, Reveal) :: any
	for _, panel in config.MOTION.PANELS do
		local group = gui:FindFirstChild(panel.NAME)
		assert(group and group:IsA("GuiObject"), `[ClassMenuReveal] Missing {panel.NAME}`)
		remember(self, group, { "Position" })
	end
	local odds = gui:FindFirstChild("OddsF")
	assert(odds and odds:IsA("GuiObject"), "[ClassMenuReveal] Missing OddsF")
	remember(self, odds, { "Position" })
	return self
end

function Reveal.BindButton(self: Reveal, button: GuiButton, visualObject: GuiObject?): ()
	local object = visualObject or button
	scaleFor(self, object)
	local function update(hovered: boolean?, pressed: boolean?): ()
		if self._destroyed then
			return
		end
		local visual = scaleFor(self, object)
		if (hovered == nil or visual.hovered == hovered) and (pressed == nil or visual.pressed == pressed) then
			return
		end
		local releasing = visual.pressed and pressed == false
		if hovered ~= nil then
			visual.hovered = hovered
		end
		if pressed ~= nil then
			visual.pressed = pressed
		end
		retarget(self, object, releasing)
	end
	table.insert(
		self._connections,
		button.MouseEnter:Connect(function()
			local inputType = UserInputService:GetLastInputType()
			if
				button.Interactable
				and (
					inputType == Enum.UserInputType.MouseMovement
					or inputType == Enum.UserInputType.MouseButton1
					or inputType == Enum.UserInputType.MouseButton2
				)
			then
				update(true, nil)
			end
		end)
	)
	table.insert(
		self._connections,
		button.MouseLeave:Connect(function()
			update(false, false)
		end)
	)
	local function isPress(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
			or input.KeyCode == Enum.KeyCode.ButtonA
			or input.KeyCode == Enum.KeyCode.Return
			or input.KeyCode == Enum.KeyCode.Space
	end
	table.insert(
		self._connections,
		button.InputBegan:Connect(function(input: InputObject)
			if button.Interactable and isPress(input) then
				update(nil, true)
			end
		end)
	)
	table.insert(
		self._connections,
		button.InputEnded:Connect(function(input: InputObject)
			if isPress(input) then
				update(nil, false)
			end
		end)
	)
end

function Reveal.Select(self: Reveal, object: GuiObject, selected: boolean): ()
	if self._destroyed then
		return
	end
	local visual = scaleFor(self, object)
	if visual.selected == selected then
		return
	end
	visual.selected = selected
	retarget(self, object)
end

function Reveal.Details(self: Reveal, objects: { GuiObject }, swap: (() -> ())?): ()
	if self._destroyed then
		return
	end
	begin(self, "details")
	local motion = self._config.MOTION
	local outSeconds = if self._reduced then self._config.REDUCED_REVEAL_SECONDS / 2 else motion.DETAILS_OUT_SECONDS
	local inSeconds = if self._reduced then self._config.REDUCED_REVEAL_SECONDS / 2 else motion.DETAILS_IN_SECONDS
	for _, object in objects do
		remember(self, object, { "Position" })
		fade(self, object, true, outSeconds, motion.DETAILS_EASING_STYLE, motion.DETAILS_EASING_DIRECTION)
	end
	later(self, "details", outSeconds, function()
		if swap then
			swap()
		end
		for _, object in objects do
			if not object.Parent then
				continue
			end
			setHidden(self, object)
			local baseline = remember(self, object, { "Position" })
			if not self._reduced then
				stopProperty(self, object, "Position")
				object.Position = baseline.Position
					+ offsetFor(self, object, Vector2.new(0, -motion.DETAILS_DROP_PIXELS))
				tween(
					self,
					object,
					{ Position = baseline.Position },
					inSeconds,
					motion.DETAILS_EASING_STYLE,
					motion.DETAILS_EASING_DIRECTION
				)
			end
			fade(self, object, false, inSeconds, motion.DETAILS_EASING_STYLE, motion.DETAILS_EASING_DIRECTION)
		end
	end)
end

function Reveal.Odds(
	self: Reveal,
	object: GuiObject,
	opening: boolean,
	complete: () -> (),
	originButton: GuiObject?
): ()
	if self._destroyed then
		return
	end
	begin(self, "odds")
	local motion, visual = self._config.MOTION, scaleFor(self, object)
	local seconds = if self._reduced
		then math.min(
			self._config.REDUCED_REVEAL_SECONDS,
			if opening then motion.ODDS_OPEN_SECONDS else motion.ODDS_CLOSE_SECONDS
		)
		elseif opening then motion.ODDS_OPEN_SECONDS
		else motion.ODDS_CLOSE_SECONDS
	local style = if self._reduced
		then motion.INTERACTION_EASING_STYLE
		elseif opening then motion.SPRING_EASING_STYLE
		else motion.CLOSE_EASING_STYLE
	local direction = if self._reduced
		then motion.INTERACTION_EASING_DIRECTION
		elseif opening then motion.SPRING_EASING_DIRECTION
		else motion.CLOSE_EASING_DIRECTION
	if opening then
		setHidden(self, object)
		if not self._reduced and visual.enabled then
			stopProperty(self, visual.scale, "Scale")
			visual.scale.Scale = visual.baseline * motion.ODDS_OPEN_SCALE
			if originButton then
				local baseline = remember(self, object, { "Position" })
				local center = originButton.AbsolutePosition + originButton.AbsoluteSize / 2
				local objectCenter = object.AbsolutePosition + object.AbsoluteSize / 2
				local delta = (center - objectCenter) * (1 - motion.ODDS_OPEN_SCALE)
				stopProperty(self, object, "Position")
				object.Position = baseline.Position + UDim2.fromOffset(delta.X, delta.Y)
				tween(self, object, { Position = baseline.Position }, seconds, style, direction)
			end
		end
	end
	fade(self, object, not opening, seconds, style, direction)
	if not self._reduced and visual.enabled then
		tween(
			self,
			visual.scale,
			{ Scale = if opening then visual.baseline else visual.baseline * motion.ODDS_OPEN_SCALE },
			seconds,
			style,
			direction
		)
	end
	later(self, "odds", seconds, complete, object)
end

function Reveal.Balance(self: Reveal, label: TextLabel, target: number, snap: boolean): ()
	if self._destroyed then
		return
	end
	local previousTarget = self._balanceTarget
	self._balanceLabel, self._balanceTarget = label, target
	local value = self._balanceValue
	if not value then
		local created = Instance.new("NumberValue")
		value = created
		created.Value = target
		self._balanceValue = value
		table.insert(self._owned, created)
		table.insert(
			self._connections,
			created.Changed:Connect(function(number: number)
				local current = self._balanceLabel
				if not self._destroyed and current and current.Parent then
					current.Text = tostring(math.round(number))
				end
			end)
		)
	end
	assert(value)
	if previousTarget ~= target then
		stopProperty(self, value, "Value")
	end
	if snap or self._reduced then
		stopProperty(self, value, "Value")
		value.Value, label.Text = target, tostring(target)
	elseif previousTarget ~= target and value.Value ~= target then
		local motion = self._config.MOTION
		tween(
			self,
			value,
			{ Value = target },
			self._config.UI.BALANCE_SECONDS,
			motion.INTERACTION_EASING_STYLE,
			motion.INTERACTION_EASING_DIRECTION
		)
	else
		label.Text = tostring(math.round(value.Value))
	end
end

function Reveal.Pulse(self: Reveal, object: GuiObject, _color: Color3?, seconds: number?): ()
	if self._destroyed then
		return
	end
	local motion = self._config.MOTION
	local duration = if self._reduced
		then math.min(seconds or motion.PULSE_SECONDS, self._config.REDUCED_REVEAL_SECONDS)
		else seconds or motion.PULSE_SECONDS
	-- Alpha feedback preserves the artist's colors; color is a legacy API argument.
	visitAlpha(self, object, nil, function(target: Instance, baseline: Baseline, properties: { string })
		local goals: { [string]: any } = {}
		for _, property in properties do
			stopProperty(self, target, property)
			local alphaTarget: any = target
			alphaTarget[property] = baseline[property] + (1 - baseline[property]) * motion.PULSE_ALPHA
			goals[property] = baseline[property]
		end
		tween(self, target, goals, duration, motion.INTERACTION_EASING_STYLE, motion.INTERACTION_EASING_DIRECTION)
	end)
end

function Reveal.Success(self: Reveal, button: GuiObject): ()
	if self._destroyed then
		return
	end
	local visual, motion = scaleFor(self, button), self._config.MOTION
	self:Pulse(button, nil, motion.SUCCESS_SECONDS)
	if self._reduced or not visual.enabled then
		return
	end
	stopProperty(self, visual.scale, "Scale")
	visual.scale.Scale = visual.baseline * motion.SUCCESS_SCALE
	tween(
		self,
		visual.scale,
		{ Scale = visual.baseline },
		motion.SUCCESS_SECONDS,
		motion.SPRING_EASING_STYLE,
		motion.SPRING_EASING_DIRECTION
	)
end

function Reveal.Feedback(self: Reveal, label: TextLabel, button: GuiObject?): ()
	if self._destroyed then
		return
	end
	begin(self, "feedback")
	local previous = self._feedbackObject
	if previous then
		stopProperty(self, previous, "Position")
		local previousBaseline = self._baselines[previous]
		if previous.Parent and previousBaseline then
			previous.Position = previousBaseline.Position
		end
	end
	self._feedbackObject = nil
	local motion = self._config.MOTION
	setHidden(self, label)
	fade(
		self,
		label,
		false,
		math.min(motion.FEEDBACK_SECONDS, self._config.REDUCED_REVEAL_SECONDS),
		motion.INTERACTION_EASING_STYLE,
		motion.INTERACTION_EASING_DIRECTION
	)
	if button then
		self:Pulse(button, nil, motion.FEEDBACK_SECONDS)
	end
	if self._reduced then
		return
	end
	local object = button or label
	self._feedbackObject = object
	local baseline = remember(self, object, { "Position" })
	local steps = motion.SHAKE_CYCLES * 2 + 1
	local stepSeconds = motion.SHAKE_SECONDS / steps
	for index = 1, steps do
		later(self, "feedback", (index - 1) * stepSeconds, function()
			local pixels = if index == steps
				then 0
				elseif index % 2 == 0 then -motion.SHAKE_PIXELS
				else motion.SHAKE_PIXELS
			tween(
				self,
				object,
				{ Position = baseline.Position + offsetFor(self, object, Vector2.new(pixels, 0)) },
				stepSeconds,
				motion.SHAKE_EASING_STYLE,
				motion.SHAKE_EASING_DIRECTION
			)
		end, object)
	end
end

function Reveal.Stock(self: Reveal, badges: { GuiObject }, lucky: boolean, swapBadge: ((GuiObject, number) -> ())?): ()
	if self._destroyed then
		return
	end
	local motion = self._config.MOTION
	local half = (
		if self._reduced
			then math.min(motion.STOCK_SECONDS, self._config.REDUCED_REVEAL_SECONDS)
			else motion.STOCK_SECONDS
	) / 2
	for index, badge in badges do
		-- A newer update replaces this badge only; unrelated pending badge swaps survive.
		self._epochs[badge] = (self._epochs[badge] or 0) + 1
		local delaySeconds = if self._reduced then 0 else (index - 1) * motion.STOCK_STAGGER_SECONDS
		later(self, "stock", delaySeconds, function()
			local visual = scaleFor(self, badge)
			fade(self, badge, true, half, motion.STOCK_EASING_STYLE, motion.STOCK_EASING_DIRECTION)
			-- UIScale is uniform. Collapse/fade is the permitted substitute for a Y-only flip.
			if not self._reduced and visual.enabled then
				tween(
					self,
					visual.scale,
					{ Scale = visual.baseline * motion.STOCK_COLLAPSED_SCALE },
					half,
					motion.STOCK_EASING_STYLE,
					motion.STOCK_EASING_DIRECTION
				)
			end
			later(self, "stock", half, function()
				if swapBadge then
					swapBadge(badge, index)
				end
				setHidden(self, badge)
				fade(self, badge, false, half, motion.STOCK_EASING_STYLE, motion.STOCK_EASING_DIRECTION)
				if not self._reduced and visual.enabled then
					tween(
						self,
						visual.scale,
						{ Scale = visual.baseline },
						half,
						motion.STOCK_EASING_STYLE,
						motion.STOCK_EASING_DIRECTION
					)
				end
				if lucky then
					later(self, "stock", half, function()
						self:Pulse(badge, nil, motion.PULSE_SECONDS)
					end, badge)
				end
			end, badge)
		end, badge)
	end
end

function Reveal.Forget(self: Reveal, root: Instance): ()
	local objects = root:GetDescendants()
	table.insert(objects, root)
	for _, object in objects do
		self._epochs[object] = (self._epochs[object] or 0) + 1
		local properties = self._tweens[object]
		if properties then
			for _, animation in properties do
				animation:Cancel()
			end
		end
		self._tweens[object], self._baselines[object] = nil, nil
		if object:IsA("GuiObject") then
			self._visuals[object] = nil
		end
	end
end

function Reveal.SetReducedMotion(self: Reveal, reduced: boolean): ()
	if self._destroyed or self._reduced == reduced then
		return
	end
	self._reduced = reduced
	if reduced then
		local ready = self._readyCallback
		self:Cancel()
		if ready then
			ready()
		end
	else
		for object, visual in self._visuals do
			if object.Parent and visual.selected then
				retarget(self, object)
			end
		end
	end
end

function Reveal.Cancel(self: Reveal): ()
	if self._destroyed then
		return
	end
	self._generation += 1
	self._feedbackObject = nil
	self._readyCallback = nil
	for _, properties in self._tweens do
		for _, animation in properties do
			animation:Cancel()
		end
	end
	table.clear(self._tweens)
	for object, baseline in self._baselines do
		if object.Parent then
			local target: any = object
			for property, value in baseline do
				target[property] = value
			end
		end
	end
	for _, visual in self._visuals do
		visual.selected, visual.hovered, visual.pressed = false, false, false
	end
	if self._balanceValue and self._balanceLabel then
		self._balanceValue.Value = self._balanceTarget
		self._balanceLabel.Text = tostring(self._balanceTarget)
	end
end

function Reveal.Restore(self: Reveal): ()
	self:Cancel()
end

local function cardsFor(self: Reveal): { GuiObject }
	local result: { GuiObject } = {}
	local classes = self._gui:FindFirstChild("ClassesF")
	if not classes then
		return result
	end
	for _, id in self._config.ORDER do
		local row = classes:FindFirstChild(id, true)
		local holder = if row then row:FindFirstChild("Holder") else nil
		if holder and holder:IsA("GuiObject") then
			table.insert(result, holder)
		end
	end
	return result
end

local function transition(
	self: Reveal,
	opening: boolean,
	isCurrent: () -> boolean,
	reduced: boolean,
	onCardsVisible: (() -> ())?
): boolean
	self:Cancel()
	if self._destroyed or not isCurrent() then
		return false
	end
	self._reduced = reduced
	self._readyCallback = if opening then onCardsVisible else nil
	begin(self, "transition")
	local generation, motion = self._generation, self._config.MOTION
	local cards = cardsFor(self)
	local excluded: { [Instance]: boolean } = {}
	for _, card in cards do
		excluded[card] = true
	end
	local total = if reduced then self._config.REDUCED_REVEAL_SECONDS elseif opening then 0 else motion.CLOSE_SECONDS
	for _, panel in motion.PANELS do
		local object = self._gui:FindFirstChild(panel.NAME) :: GuiObject
		local baseline = remember(self, object, { "Position" })
		local seconds = if reduced
			then self._config.REDUCED_REVEAL_SECONDS
			elseif opening then panel.SECONDS
			else motion.CLOSE_SECONDS
		local delaySeconds = if reduced or not opening then 0 else panel.DELAY
		local style = if reduced
			then motion.INTERACTION_EASING_STYLE
			elseif opening then panel.EASING_STYLE
			else motion.CLOSE_EASING_STYLE
		local direction = if reduced
			then motion.INTERACTION_EASING_DIRECTION
			elseif opening then panel.EASING_DIRECTION
			else motion.CLOSE_EASING_DIRECTION
		local exclusions = if opening and panel.NAME == "ClassesF" then excluded else nil
		total = math.max(total, delaySeconds + seconds)
		if opening then
			setHidden(self, object, exclusions)
			if not reduced then
				object.Position = baseline.Position + offsetFor(self, object, panel.OFFSET)
			end
		end
		later(self, "transition", delaySeconds, function()
			if not isCurrent() then
				return
			end
			if not self._reduced then
				tween(self, object, {
					Position = if opening
						then baseline.Position
						else baseline.Position + offsetFor(
							self,
							object,
							panel.OFFSET * motion.CLOSE_DISTANCE_FACTOR
						),
				}, seconds, style, direction)
			end
			fade(self, object, not opening, seconds, style, direction, exclusions)
		end, object)
	end
	if opening then
		for index, card in cards do
			local baseline = remember(self, card, { "Position" })
			setHidden(self, card)
			if not reduced then
				card.Position = baseline.Position + offsetFor(self, card, Vector2.new(-motion.CARDS_OFFSET_PIXELS, 0))
			end
			local delaySeconds = if reduced then 0 else motion.CARDS_DELAY + (index - 1) * motion.CARDS_STAGGER_SECONDS
			local seconds = if reduced then self._config.REDUCED_REVEAL_SECONDS else motion.CARDS_SECONDS
			total = math.max(total, delaySeconds + seconds)
			later(self, "transition", delaySeconds, function()
				if not isCurrent() then
					return
				end
				if not self._reduced then
					tween(
						self,
						card,
						{ Position = baseline.Position },
						seconds,
						motion.CARDS_EASING_STYLE,
						motion.CARDS_EASING_DIRECTION
					)
				end
				fade(self, card, false, seconds, motion.CARDS_EASING_STYLE, motion.CARDS_EASING_DIRECTION)
			end, card)
		end
		if onCardsVisible then
			later(
				self,
				"transition",
				if reduced then self._config.REDUCED_REVEAL_SECONDS else motion.CARDS_DELAY,
				function()
					if isCurrent() then
						self._readyCallback = nil
						onCardsVisible()
					end
				end
			)
		end
	end
	task.wait(total)
	return not self._destroyed and isCurrent() and self._generation == generation
end

function Reveal.Open(self: Reveal, isCurrent: () -> boolean, reduced: boolean, onCardsVisible: (() -> ())?): boolean
	return transition(self, true, isCurrent, reduced, onCardsVisible)
end

function Reveal.Close(self: Reveal, isCurrent: () -> boolean, reduced: boolean): boolean
	return transition(self, false, isCurrent, reduced, nil)
end

function Reveal.Destroy(self: Reveal): ()
	if self._destroyed then
		return
	end
	self:Cancel()
	self._destroyed = true
	for _, connection in self._connections do
		connection:Disconnect()
	end
	for _, object in self._owned do
		object:Destroy()
	end
	table.clear(self._baselines)
end

return Reveal
