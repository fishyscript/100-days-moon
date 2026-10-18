--!strict

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local CONFIG = HUDConfig.MOTION

type Properties = { [string]: any }
export type Options = { delay: number?, repeatCount: number?, reverses: boolean?, duration: number? }
export type Handle = {
	Cancel: (self: Handle) -> (),
	Finish: (self: Handle) -> (),
	OnComplete: (self: Handle, callback: () -> ()) -> Handle,
}
type Record = { handle: Handle, instance: Instance?, properties: Properties }
export type Motion = {
	play: (self: Motion, instance: Instance, props: Properties, key: string, options: Options?) -> Handle,
	after: (self: Motion, seconds: number, callback: () -> ()) -> Handle,
	offset: (self: Motion, position: UDim2, x: number, y: number) -> UDim2,
	basePosition: (self: Motion, instance: GuiObject) -> UDim2,
	scale: (self: Motion, instance: GuiObject) -> UIScale,
	capture: (self: Motion, instance: Instance, properties: { string }) -> (),
	captureGroup: (self: Motion, group: Instance) -> (),
	setFade: (self: Motion, group: Instance, alpha: number) -> (),
	fade: (self: Motion, group: Instance, alpha: number, key: string, options: Options?) -> Handle,
	restoreGroup: (self: Motion, group: Instance) -> (),
	cancel: (self: Motion, instance: Instance) -> (),
	forget: (self: Motion, group: Instance, restore: boolean?) -> (),
	isReduced: (self: Motion) -> boolean,
	destroy: (self: Motion) -> (),
}
export type Scope = Motion

-- Separate property channels let a fill glide and tint pulse coexist. A new
-- owner of any overlapping property cancels the superseded tween as a unit.
local channels: { [Instance]: { [string]: Handle } } = setmetatable({}, { __mode = "k" }) :: any
local appearanceGoals: { [Instance]: Properties } = setmetatable({}, { __mode = "k" }) :: any
type OriginalProperty = { value: any, owners: { [Motion]: boolean } }
type SharedScale = { value: UIScale, owned: boolean, original: number, owners: { [Motion]: boolean } }
local originals: { [Instance]: { [string]: OriginalProperty } } = setmetatable({}, { __mode = "k" }) :: any
local fadeBases: { [Instance]: Properties } = setmetatable({}, { __mode = "k" }) :: any
local sharedScales: { [GuiObject]: SharedScale } = setmetatable({}, { __mode = "k" }) :: any
local HUDMotion = {}

local function assign(instance: Instance, props: Properties): ()
	-- TweenService has the same dynamic property boundary.
	local target = instance :: any
	for property, value in props do
		target[property] = value
	end
end

local function members(group: Instance): { Instance }
	local result = group:GetDescendants()
	table.insert(result, 1, group)
	return result
end

local function transparencyProperties(instance: Instance): { string }
	local properties = {}
	if instance:IsA("GuiObject") then
		table.insert(properties, "BackgroundTransparency")
	end
	if instance:IsA("ImageLabel") or instance:IsA("ImageButton") or instance:IsA("ViewportFrame") then
		table.insert(properties, "ImageTransparency")
	end
	if instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox") then
		table.insert(properties, "TextTransparency")
		table.insert(properties, "TextStrokeTransparency")
	end
	if instance:IsA("UIStroke") then
		table.insert(properties, "Transparency")
	end
	return properties
end

function HUDMotion.new(root: GuiBase2d, player: Player): Motion
	local alive = true
	local active: { [Handle]: Record } = {}
	local snapshots: { [Instance]: Properties } = setmetatable({}, { __mode = "k" }) :: any
	local fades: { [Instance]: Properties } = setmetatable({}, { __mode = "k" }) :: any
	local scales: { [GuiObject]: SharedScale } = setmetatable({}, { __mode = "k" }) :: any
	local cancellationListeners: { [Handle]: { () -> () } } = {}
	local writingFade = false
	local scope = {} :: Motion

	function scope:isReduced(): boolean
		return player:GetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE) == true
	end

	function scope:capture(instance: Instance, properties: { string }): ()
		local saved = snapshots[instance]
		if not saved then
			saved = {}
			snapshots[instance] = saved
		end
		for _, property in properties do
			if saved[property] == nil then
				local shared = originals[instance] or {}
				originals[instance] = shared
				local original = shared[property]
				if not original then
					original = { value = (instance :: any)[property], owners = {} }
					shared[property] = original
				end
				original.owners[scope] = true
				saved[property] = original.value
			end
		end
	end

	local function newHandle(instance: Instance?, properties: Properties, finish: () -> (), stop: () -> ()): Handle
		local state = "running"
		local callbacks: { () -> () } = {}
		local handle = {} :: Handle
		local function release(): ()
			active[handle] = nil
			local map = if instance then channels[instance] else nil
			if map then
				for property in properties do
					if map[property] == handle then
						map[property] = nil
					end
				end
			end
		end
		function handle:Cancel(): ()
			if state ~= "running" then
				return
			end
			state = "cancelled"
			release()
			stop()
			table.clear(callbacks)
			local listeners = cancellationListeners[self]
			cancellationListeners[self] = nil
			if listeners then
				for _, callback in listeners do
					callback()
				end
			end
		end
		function handle:Finish(): ()
			if state ~= "running" then
				return
			end
			state = "finished"
			cancellationListeners[self] = nil
			release()
			stop()
			finish()
			if alive then
				for _, callback in callbacks do
					callback()
				end
			end
			table.clear(callbacks)
		end
		function handle:OnComplete(callback: () -> ()): Handle
			if state == "finished" and alive then
				callback()
			elseif state == "running" then
				table.insert(callbacks, callback)
			end
			return self
		end
		active[handle] = { handle = handle, instance = instance, properties = properties }
		return handle
	end

	function scope:cancel(instance: Instance): ()
		local map = channels[instance]
		if map then
			for _, handle in table.clone(map) do
				handle:Cancel()
			end
		end
	end

	function scope:play(instance: Instance, props: Properties, key: string, options: Options?): Handle
		local definition = (CONFIG :: any)[key]
		assert(definition and definition.DURATION, "Unknown HUD motion: " .. key)
		local opts: Options = options or {}
		local map = channels[instance] or {}
		channels[instance] = map
		local names = {}
		local initial: Properties = {}
		for property in props do
			table.insert(names, property)
			if map[property] then
				map[property]:Cancel()
			end
			initial[property] = (instance :: any)[property]
		end
		self:capture(instance, names)
		local reverses = if opts.reverses ~= nil then opts.reverses else definition.REVERSES == true
		local repeats = opts.repeatCount or definition.REPEAT_COUNT or 0
		-- Reversible finite animations land back at their starting properties.
		local ending = if reverses and repeats ~= -1 then initial else props
		if not writingFade then
			for property, value in ending do
				if string.find(property, "Transparency") then
					local goals = appearanceGoals[instance] or {}
					appearanceGoals[instance] = goals
					goals[property] = value
				end
			end
		end
		local tween: Tween? = nil
		local connection: RBXScriptConnection? = nil
		local handle = newHandle(instance, props, function(): ()
			assign(instance, ending)
		end, function(): ()
			if connection then
				connection:Disconnect()
				connection = nil
			end
			if tween then
				tween:Cancel()
				tween = nil
			end
		end)
		for property in props do
			map[property] = handle
		end
		if not alive then
			handle:Cancel()
		elseif self:isReduced() then
			handle:Finish()
		else
			local createdTween = TweenService:Create(
				instance,
				TweenInfo.new(
					opts.duration or definition.DURATION,
					(Enum.EasingStyle :: any)[definition.STYLE],
					(Enum.EasingDirection :: any)[definition.DIRECTION],
					repeats,
					reverses,
					opts.delay or 0
				),
				props
			)
			tween = createdTween
			connection = createdTween.Completed:Connect(function(state: Enum.PlaybackState): ()
				if state == Enum.PlaybackState.Completed then
					handle:Finish()
				end
			end)
			createdTween:Play()
		end
		return handle
	end

	function scope:after(seconds: number, callback: () -> ()): Handle
		local thread: thread? = nil
		local handle = newHandle(nil, {}, callback, function(): ()
			if thread then
				task.cancel(thread)
				thread = nil
			end
		end)
		if not alive then
			handle:Cancel()
		elseif self:isReduced() or seconds <= 0 then
			handle:Finish()
		else
			thread = task.delay(seconds, function(): ()
				thread = nil
				handle:Finish()
			end)
		end
		return handle
	end

	function scope:offset(position: UDim2, x: number, y: number): UDim2
		local size = root.AbsoluteSize
		return UDim2.new(
			position.X.Scale,
			position.X.Offset + x * size.X / CONFIG.REFERENCE_SIZE.X,
			position.Y.Scale,
			position.Y.Offset + y * size.Y / CONFIG.REFERENCE_SIZE.Y
		)
	end

	function scope:basePosition(instance: GuiObject): UDim2
		local shared = originals[instance]
		local captured = if shared then shared.Position else nil
		return if captured then captured.value :: UDim2 else instance.Position
	end

	function scope:scale(instance: GuiObject): UIScale
		local existing = scales[instance]
		if existing then
			return existing.value
		end
		local shared = sharedScales[instance]
		if shared then
			shared.owners[scope] = true
			scales[instance] = shared
			self:capture(shared.value, { "Scale" })
			return shared.value
		end
		local candidate = instance:FindFirstChild(CONFIG.SCALE_NAME)
		local value: UIScale
		local owned = false
		if candidate and candidate:IsA("UIScale") then
			value = candidate
		else
			value = Instance.new("UIScale")
			value.Name = CONFIG.SCALE_NAME
			value.Parent = instance
			owned = true
		end
		local record = { value = value, owned = owned, original = value.Scale, owners = { [scope] = true } }
		scales[instance] = record
		sharedScales[instance] = record
		self:capture(value, { "Scale" })
		return value
	end

	function scope:captureGroup(group: Instance): ()
		for _, instance in members(group) do
			local saved = fades[instance] or {}
			fades[instance] = saved
			local names = transparencyProperties(instance)
			self:capture(instance, names)
			for _, property in names do
				if saved[property] == nil then
					local shared = fadeBases[instance] or {}
					fadeBases[instance] = shared
					if shared[property] == nil then
						local goals = appearanceGoals[instance]
						shared[property] = if goals and goals[property] ~= nil
							then goals[property]
							else (instance :: any)[property]
					end
					saved[property] = shared[property]
				end
			end
		end
	end

	local function fadeTargets(group: Instance, alpha: number): { [Instance]: Properties }
		scope:captureGroup(group)
		local targets = {}
		for _, instance in members(group) do
			local props = {}
			for property, authored in fades[instance] do
				local goals = appearanceGoals[instance]
				local base = if goals and goals[property] ~= nil then goals[property] else authored
				props[property] = base + (1 - base) * alpha
			end
			if next(props) then
				targets[instance] = props
			end
		end
		return targets
	end

	function scope:setFade(group: Instance, alpha: number): ()
		for instance, props in fadeTargets(group, alpha) do
			local map = channels[instance]
			for property in props do
				if map and map[property] then
					map[property]:Cancel()
				end
			end
			assign(instance, props)
		end
	end

	function scope:fade(group: Instance, alpha: number, key: string, options: Options?): Handle
		local children: { Handle } = {}
		local aggregate = newHandle(nil, {}, function(): ()
			for _, handle in children do
				handle:Finish()
			end
		end, function(): () end)
		local remaining = 0
		local ready = false
		local cancelAggregate = aggregate.Cancel
		for instance, props in fadeTargets(group, alpha) do
			remaining += 1
			writingFade = true
			local handle = self:play(instance, props, key, options)
			writingFade = false
			table.insert(children, handle)
			if active[handle] then
				cancellationListeners[handle] = {
					function(): ()
						-- Superseding one channel invalidates aggregate completion, while the
						-- unaffected descendants still finish their existing fade.
						cancelAggregate(aggregate)
					end,
				}
			end
			handle:OnComplete(function(): ()
				remaining -= 1
				if ready and remaining == 0 then
					aggregate:Finish()
				end
			end)
		end
		ready = true
		if remaining == 0 then
			aggregate:Finish()
		end
		local cancel = aggregate.Cancel
		function aggregate:Cancel(): ()
			cancel(self)
			for _, handle in children do
				handle:Cancel()
			end
		end
		return aggregate
	end

	local function releaseSnapshot(instance: Instance, restore: boolean): ()
		local saved, shared = snapshots[instance], originals[instance]
		if saved and shared then
			for property in saved do
				local original = shared[property]
				if original then
					original.owners[scope] = nil
					if next(original.owners) == nil then
						if restore then
							(instance :: any)[property] = original.value
						end
						shared[property] = nil
						local base, goals = fadeBases[instance], appearanceGoals[instance]
						if base then
							base[property] = nil
						end
						if goals then
							goals[property] = nil
						end
					end
				end
			end
			if next(shared) == nil then
				originals[instance] = nil
			end
		end
		snapshots[instance] = nil
		fades[instance] = nil
	end

	local function releaseScale(instance: GuiObject, restore: boolean): ()
		local record = scales[instance]
		if not record then
			return
		end
		record.owners[scope] = nil
		if next(record.owners) == nil then
			sharedScales[instance] = nil
			if restore then
				if record.owned then
					record.value:Destroy()
				else
					record.value.Scale = record.original
				end
			end
		end
		scales[instance] = nil
	end

	function scope:restoreGroup(group: Instance): ()
		self:setFade(group, 0)
	end

	function scope:forget(group: Instance, restore: boolean?): ()
		for _, instance in members(group) do
			self:cancel(instance)
			releaseSnapshot(instance, restore == true)
			if instance:IsA("GuiObject") then
				releaseScale(instance, restore == true)
			end
		end
	end

	local reducedConnection = player:GetAttributeChangedSignal(CONFIG.REDUCED_MOTION_ATTRIBUTE):Connect(function(): ()
		if scope:isReduced() then
			for handle in table.clone(active) do
				handle:Finish()
			end
		end
	end)

	function scope:destroy(): ()
		if not alive then
			return
		end
		alive = false
		reducedConnection:Disconnect()
		for handle in table.clone(active) do
			handle:Cancel()
		end
		for instance in snapshots do
			releaseSnapshot(instance, true)
		end
		for instance in scales do
			releaseScale(instance, true)
		end
		table.clear(snapshots)
		table.clear(fades)
		table.clear(scales)
	end
	return scope
end

return HUDMotion
