--!strict
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
type Config = typeof(require(ReplicatedStorage.Shared.Config.ClassMenuConfig))
type Baseline = { [string]: any }
type Visual = { scale: UIScale, baseline: number, selected: boolean, hovered: boolean, pressed: boolean }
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
	_reduced = false,
	_destroyed = false,
	_balanceValue = nil :: NumberValue?,
	_balanceLabel = nil :: TextLabel?,
	_balanceTarget = 0,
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
local function tween(
	self: Reveal,
	object: Instance,
	channel: string,
	goals: { [string]: any },
	duration: number,
	delay: number?,
	spring: boolean?
): Tween
	local channels = self._tweens[object]
	if not channels then
		channels = {}
		self._tweens[object] = channels
	end
	local old = channels[channel]
	if old then
		old:Cancel()
	end
	local animation = TweenService:Create(
		object,
		TweenInfo.new(
			duration,
			if spring and not self._reduced then Enum.EasingStyle.Back else Enum.EasingStyle.Quad,
			Enum.EasingDirection.Out,
			0,
			false,
			delay or 0
		),
		goals
	)
	channels[channel] = animation
	animation:Play()
	return animation
end
local function fade(self: Reveal, root: Instance, hidden: boolean, seconds: number, delay: number?)
	local objects = root:GetDescendants()
	table.insert(objects, root)
	for _, object in objects do
		local properties = alphaProperties(object)
		if #properties > 0 then
			local baseline = remember(self, object, properties)
			local goals = {}
			for _, property in properties do
				goals[property] = if hidden then 1 else baseline[property]
			end
			tween(self, object, "alpha", goals, seconds, delay)
		end
	end
end
local function setHidden(self: Reveal, root: Instance)
	local objects = root:GetDescendants()
	table.insert(objects, root)
	for _, object in objects do
		for _, property in alphaProperties(object) do
			remember(self, object, { property })
			local target: any = object
			target[property] = 1
		end
	end
end
local function scaleFor(self: Reveal, object: GuiObject): Visual
	local existing = self._visuals[object]
	if existing then
		return existing
	end
	local scale = object:FindFirstChildOfClass("UIScale")
	if not scale then
		local created = Instance.new("UIScale")
		scale = created
		created.Name = "ClassMenuMotionScale"
		created.Parent = object
		table.insert(self._owned, created)
	end
	assert(scale)
	local visual = { scale = scale, baseline = scale.Scale, selected = false, hovered = false, pressed = false }
	self._visuals[object] = visual
	remember(self, scale, { "Scale" })
	return visual
end
local function retarget(self: Reveal, object: GuiObject)
	local visual = scaleFor(self, object)
	local factor = if self._reduced
		then 1
		elseif visual.pressed then self._config.UI.PRESS_SCALE
		elseif visual.selected or visual.hovered then self._config.UI.SELECTION_SCALE
		else 1
	tween(
		self,
		visual.scale,
		"scale",
		{ Scale = visual.baseline * factor },
		if visual.pressed then self._config.UI.PRESS_IN_SECONDS else self._config.UI.HOVER_SECONDS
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
		_reduced = false,
		_destroyed = false,
		_balanceValue = nil,
		_balanceLabel = nil,
		_balanceTarget = 0,
	}, Reveal) :: any
	for _, name in { "ClassesF", "PerksF", "BottomButtons", "TopInfoH", "CurrencyH", "OddsF" } do
		local group = gui:FindFirstChild(name)
		assert(group and group:IsA("GuiObject"), `[ClassMenuReveal] Missing {name}`)
		remember(self, group, { "Position" })
	end
	return self
end
function Reveal.BindButton(self: Reveal, button: GuiButton, visualObject: GuiObject?)
	local object = visualObject or button
	scaleFor(self, object)
	local function update(hovered: boolean?, pressed: boolean?)
		if self._destroyed then
			return
		end
		local visual = scaleFor(self, object)
		if hovered ~= nil then
			visual.hovered = hovered
		end
		if pressed ~= nil then
			visual.pressed = pressed
		end
		retarget(self, object)
	end
	table.insert(
		self._connections,
		button.MouseEnter:Connect(function()
			if not button.Interactable then
				return
			end
			update(true, nil)
			local property = if object:IsA("ImageLabel") or object:IsA("ImageButton")
				then "ImageColor3"
				else "BackgroundColor3"
			local baseline = remember(self, object, { property })
			tween(
				self,
				object,
				"color",
				{ [property] = baseline[property]:Lerp(Color3.new(1, 1, 1), self._config.UI.HOVER_BRIGHTEN) },
				self._config.UI.HOVER_SECONDS
			)
		end)
	)
	table.insert(
		self._connections,
		button.MouseLeave:Connect(function()
			update(false, false)
			local baseline = self._baselines[object]
			if baseline then
				local goals = {}
				for _, property in { "ImageColor3", "BackgroundColor3" } do
					if baseline[property] then
						goals[property] = baseline[property]
					end
				end
				if next(goals) then
					tween(self, object, "color", goals, self._config.UI.HOVER_SECONDS)
				end
			end
		end)
	)
	table.insert(
		self._connections,
		button.InputBegan:Connect(function(input)
			if
				button.Interactable
				and (
					input.UserInputType == Enum.UserInputType.Touch
					or input.UserInputType == Enum.UserInputType.MouseButton1
				)
			then
				update(nil, true)
			end
		end)
	)
	table.insert(
		self._connections,
		button.InputEnded:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				update(nil, false)
			end
		end)
	)
end
function Reveal.Select(self: Reveal, object: GuiObject, selected: boolean)
	if self._destroyed then
		return
	end
	scaleFor(self, object).selected = selected
	retarget(self, object)
end
function Reveal.Details(self: Reveal, objects: { GuiObject })
	if self._destroyed then
		return
	end
	for index, object in objects do
		local baseline = remember(self, object, { "Position" })
		setHidden(self, object)
		if not self._reduced then
			object.Position = baseline.Position + UDim2.fromOffset(0, self._config.UI.SHAKE_PIXELS)
			tween(
				self,
				object,
				"position",
				{ Position = baseline.Position },
				self._config.UI.DETAILS_SECONDS,
				(index - 1) * self._config.UI.OPEN_STAGGER_SECONDS
			)
		end
		fade(
			self,
			object,
			false,
			if self._reduced then self._config.REDUCED_REVEAL_SECONDS else self._config.UI.DETAILS_SECONDS,
			if self._reduced then 0 else (index - 1) * self._config.UI.OPEN_STAGGER_SECONDS
		)
	end
end
function Reveal.Odds(self: Reveal, object: GuiObject, opening: boolean, complete: () -> ())
	if self._destroyed then
		return
	end
	self._channels.odds = (self._channels.odds or 0) + 1
	local token, generation = self._channels.odds, self._generation
	local visual = scaleFor(self, object)
	local seconds = if self._reduced
		then self._config.REDUCED_REVEAL_SECONDS
		elseif opening then self._config.UI.ODDS_OPEN_SECONDS
		else self._config.UI.ODDS_CLOSE_SECONDS
	if opening then
		setHidden(self, object)
		visual.scale.Scale = if self._reduced
			then visual.baseline
			else visual.baseline * self._config.UI.ODDS_OPEN_SCALE
	end
	fade(self, object, not opening, seconds)
	tween(self, visual.scale, "scale", {
		Scale = if self._reduced or opening then visual.baseline else visual.baseline * self._config.UI.ODDS_OPEN_SCALE,
	}, seconds, nil, opening)
	task.delay(seconds, function()
		if not self._destroyed and self._generation == generation and self._channels.odds == token then
			complete()
		end
	end)
end
function Reveal.Balance(self: Reveal, label: TextLabel, target: number, snap: boolean)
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
			created.Changed:Connect(function(number)
				if not self._destroyed and label.Parent then
					label.Text = tostring(math.round(number))
				end
			end)
		)
	end
	assert(value)
	if previousTarget ~= target then
		local channels = self._tweens[value]
		if channels and channels.balance then
			channels.balance:Cancel()
		end
	end
	if snap or self._reduced then
		local channels = self._tweens[value]
		if channels and channels.balance then
			channels.balance:Cancel()
		end
		value.Value = target
		label.Text = tostring(target)
	elseif previousTarget ~= target and value.Value ~= target then
		tween(self, value, "balance", { Value = target }, self._config.UI.BALANCE_SECONDS)
	else
		label.Text = tostring(math.round(value.Value))
	end
end
function Reveal.Pulse(self: Reveal, object: GuiObject, color: Color3, seconds: number)
	if self._destroyed then
		return
	end
	local property = if object:IsA("TextLabel")
		then "TextColor3"
		elseif object:IsA("ImageButton") or object:IsA("ImageLabel") then "ImageColor3"
		else "BackgroundColor3"
	local baseline = remember(self, object, { property })
	local target: any = object
	target[property] = color
	tween(self, object, "color", { [property] = baseline[property] }, seconds)
end
function Reveal.Feedback(self: Reveal, label: TextLabel)
	if self._destroyed then
		return
	end
	self._channels.feedback = (self._channels.feedback or 0) + 1
	local token, generation = self._channels.feedback, self._generation
	local baseline = remember(self, label, { "Position", "TextColor3" })
	self:Pulse(label, self._config.UI.FAILURE_COLOR, self._config.UI.FEEDBACK_SECONDS)
	if self._reduced then
		return
	end
	local steps = self._config.UI.SHAKE_STEPS
	for index = 1, steps do
		task.delay((index - 1) * self._config.UI.FEEDBACK_SECONDS / steps, function()
			if
				self._destroyed
				or self._generation ~= generation
				or self._channels.feedback ~= token
				or self._reduced
			then
				return
			end
			local offset = if index == steps
				then 0
				elseif index % 2 == 0 then -self._config.UI.SHAKE_PIXELS
				else self._config.UI.SHAKE_PIXELS
			tween(
				self,
				label,
				"position",
				{ Position = baseline.Position + UDim2.fromOffset(offset, 0) },
				self._config.UI.FEEDBACK_SECONDS / steps
			)
		end)
	end
end
function Reveal.Stock(self: Reveal, badges: { GuiObject }, lucky: boolean)
	if self._destroyed then
		return
	end
	local duration = if self._reduced then self._config.REDUCED_REVEAL_SECONDS else self._config.UI.STOCK_SECONDS
	for index, badge in badges do
		setHidden(self, badge)
		local delay = if self._reduced then 0 else (index - 1) * self._config.UI.OPEN_STAGGER_SECONDS
		fade(self, badge, false, duration - delay, delay)
		if lucky then
			self:Pulse(badge, self._config.UI.ODDS_LUCKY_COLOR, duration)
		end
	end
end
function Reveal.Forget(self: Reveal, root: Instance)
	local objects = root:GetDescendants()
	table.insert(objects, root)
	for _, object in objects do
		local channels = self._tweens[object]
		if channels then
			for _, animation in channels do
				animation:Cancel()
			end
		end
		self._tweens[object], self._baselines[object] = nil, nil
	end
end
function Reveal.SetReducedMotion(self: Reveal, reduced: boolean)
	if self._destroyed or self._reduced == reduced then
		return
	end
	self._reduced = reduced
	if reduced then
		self:Cancel()
		if self._balanceLabel then
			self:Balance(self._balanceLabel, self._balanceTarget, true)
		end
	end
end
function Reveal.Cancel(self: Reveal)
	if self._destroyed then
		return
	end
	self._generation += 1
	for _, channels in self._tweens do
		for _, animation in channels do
			animation:Cancel()
		end
	end
	table.clear(self._tweens)
	for object, baseline in self._baselines do
		if object.Parent then
			for property, value in baseline do
				local target: any = object
				target[property] = value
			end
		end
	end
	for _, visual in self._visuals do
		visual.hovered, visual.pressed = false, false
	end
	if self._balanceValue and self._balanceLabel then
		self._balanceValue.Value = self._balanceTarget
		self._balanceLabel.Text = tostring(self._balanceTarget)
	end
end
function Reveal.Restore(self: Reveal)
	self:Cancel()
end
local function transition(self: Reveal, opening: boolean, isCurrent: () -> boolean, reduced: boolean): boolean
	self:Cancel()
	if self._destroyed or not isCurrent() then
		return false
	end
	self._reduced = reduced
	local generation = self._generation
	local seconds = if reduced
		then self._config.REDUCED_REVEAL_SECONDS
		elseif opening then self._config.UI.OPEN_SECONDS
		else self._config.UI.CLOSE_SECONDS
	local groups = { "ClassesF", "PerksF", "BottomButtons", "TopInfoH", "CurrencyH" }
	local total = seconds
	for index, name in groups do
		local object = self._gui:FindFirstChild(name) :: GuiObject
		local baseline = remember(self, object, { "Position" })
		local direction = if name == "ClassesF"
			then Vector2.new(-1, 0)
			elseif name == "PerksF" then Vector2.new(1, 0)
			elseif name == "BottomButtons" then Vector2.new(0, 1)
			else Vector2.new(0, -1)
		local offset =
			UDim2.fromScale(direction.X * self._config.UI.OPEN_OFFSET, direction.Y * self._config.UI.OPEN_OFFSET)
		local delay = if reduced or not opening then 0 else (index - 1) * self._config.UI.OPEN_STAGGER_SECONDS
		-- Stagger sits within the configured total reveal duration, overlapping camera entry.
		local duration = math.max(self._config.REDUCED_REVEAL_SECONDS, seconds - delay)
		if opening then
			setHidden(self, object)
		end
		if not reduced then
			if opening then
				object.Position = baseline.Position + offset
			end
			tween(
				self,
				object,
				"position",
				{ Position = if opening then baseline.Position else baseline.Position + offset },
				duration,
				delay,
				opening
			)
		end
		fade(self, object, not opening, duration, delay)
	end
	local deadline = os.clock() + total
	while os.clock() < deadline do
		if self._destroyed or not isCurrent() or self._generation ~= generation then
			return false
		end
		task.wait()
	end
	if self._destroyed or not isCurrent() or self._generation ~= generation then
		return false
	end
	if opening then
		self:Restore()
	end
	return true
end
function Reveal.Open(self: Reveal, isCurrent: () -> boolean, reduced: boolean): boolean
	return transition(self, true, isCurrent, reduced)
end
function Reveal.Close(self: Reveal, isCurrent: () -> boolean, reduced: boolean): boolean
	return transition(self, false, isCurrent, reduced)
end
function Reveal.Destroy(self: Reveal)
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
