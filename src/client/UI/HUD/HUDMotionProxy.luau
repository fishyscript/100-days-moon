--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local HUDMotion = require(script.Parent.HUDMotion)

type Properties = { [string]: any }
type Saved = { instance: Instance, values: Properties }
export type Token = {
	row: GuiObject,
	visual: GuiObject,
	saved: { Saved },
	connections: { RBXScriptConnection },
	handle: HUDMotion.Handle?,
	active: boolean,
}
export type Scope = {
	prepare: (self: Scope, row: GuiObject) -> Token?,
	reveal: (self: Scope, token: Token, key: string, x: number, y: number, delay: number?) -> (),
	pop: (self: Scope, token: Token, key: string, fromScale: number, toScale: number, delay: number?) -> (),
	cancel: (self: Scope, row: GuiObject) -> (),
	destroy: (self: Scope) -> (),
}
local HUDMotionProxy = {}

local function transparencies(instance: Instance): { string }
	local properties = {}
	if instance:IsA("GuiObject") then
		table.insert(properties, "BackgroundTransparency")
	end
	if instance:IsA("ImageLabel") or instance:IsA("ImageButton") then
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

local function mirroredProperties(instance: Instance, root: boolean): { string }
	local properties = {}
	if instance:IsA("GuiObject") then
		for _, property in { "BackgroundColor3", "BorderColor3", "Visible", "ZIndex" } do
			table.insert(properties, property)
		end
		if not root then
			for _, property in { "Position", "Size", "AnchorPoint", "Rotation" } do
				table.insert(properties, property)
			end
		end
	end
	if instance:IsA("ImageLabel") or instance:IsA("ImageButton") then
		for _, property in { "Image", "ImageColor3", "ImageRectOffset", "ImageRectSize" } do
			table.insert(properties, property)
		end
	end
	if instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox") then
		for _, property in
			{
				"Text",
				"TextColor3",
				"TextStrokeColor3",
				"FontFace",
				"TextSize",
				"TextScaled",
				"RichText",
				"MaxVisibleGraphemes",
			}
		do
			table.insert(properties, property)
		end
	end
	if instance:IsA("UIScale") then
		table.insert(properties, "Scale")
	end
	if instance:IsA("UIStroke") then
		for _, property in { "Color", "Thickness", "Enabled" } do
			table.insert(properties, property)
		end
	end
	return properties
end

function HUDMotionProxy.new(motion: HUDMotion.Motion): Scope
	local tokens: { [GuiObject]: Token } = {}
	local scope = {} :: Scope

	function scope:cancel(row: GuiObject): ()
		local token = tokens[row]
		if token == nil then
			return
		end
		tokens[row] = nil
		token.active = false
		if token.handle then
			token.handle:Cancel()
		end
		for _, connection in token.connections do
			connection:Disconnect()
		end
		for _, entry in token.saved do
			for property, value in entry.values do
				(entry.instance :: any)[property] = value
			end
		end
		motion:forget(token.visual)
		token.visual:Destroy()
	end

	function scope:prepare(row: GuiObject): Token?
		self:cancel(row)
		local visual = row:Clone()
		if not visual then
			return nil
		end
		local token: Token = { row = row, visual = visual, saved = {}, connections = {}, handle = nil, active = true }
		tokens[row] = token
		visual.Name = HUDConfig.MOTION.PROXY_NAME
		visual.AnchorPoint = Vector2.zero
		visual.Size = UDim2.fromScale(1, 1)
		visual.Position = UDim2.fromScale(0, 0)
		visual.Rotation = 0
		table.insert(
			token.saved,
			{ instance = row :: Instance, values = { ClipsDescendants = row.ClipsDescendants } :: Properties }
		)
		motion:capture(row, { "ClipsDescendants" })
		row.ClipsDescendants = false
		local function pair(source: Instance, copy: Instance, root: boolean): ()
			local sourceObject, copyObject = source :: any, copy :: any
			-- The source already transforms the whole presentation subtree; copying its own scale doubles it.
			if source.Parent == row and source:IsA("UIScale") then
				copy:Destroy()
				return
			end
			if source:IsA("LuaSourceContainer") then
				copy:Destroy()
				return
			end
			if copy:IsA("GuiObject") then
				copy.Active, copy.Interactable, copy.Selectable = false, false, false
			end
			if copy:IsA("GuiButton") then
				copy.Modal = false
			end
			local values: Properties = {}
			local properties = transparencies(source)
			motion:capture(source, properties)
			for _, property in properties do
				values[property] = sourceObject[property]
				sourceObject[property] = 1
			end
			table.insert(token.saved, { instance = source, values = values })
			for _, property in properties do
				local hiding = false
				table.insert(
					token.connections,
					source:GetPropertyChangedSignal(property):Connect(function(): ()
						if not token.active or hiding then
							return
						end
						local nextValue = sourceObject[property]
						-- Deferred property signals can report our own forced-hidden assignment later.
						if nextValue == 1 then
							return
						end
						local previous = values[property]
						local alpha = if previous < 1
							then math.clamp((copyObject[property] - previous) / (1 - previous), 0, 1)
							else 0
						values[property] = nextValue
						copyObject[property] = nextValue + (1 - nextValue) * alpha
						hiding = true
						sourceObject[property] = 1
						hiding = false
					end)
				)
			end
			for _, property in mirroredProperties(source, root) do
				table.insert(
					token.connections,
					source:GetPropertyChangedSignal(property):Connect(function(): ()
						if token.active then
							copyObject[property] = sourceObject[property]
						end
					end)
				)
			end
			local sourceChildren, copiedChildren = source:GetChildren(), copy:GetChildren()
			for index, child in sourceChildren do
				local childCopy = copiedChildren[index]
				if childCopy then
					pair(child, childCopy, false)
				end
			end
		end
		pair(row, visual, true)
		motion:setFade(visual, 1)
		visual.Parent = row
		if row:IsA("GuiButton") then
			table.insert(
				token.connections,
				row.InputBegan:Connect(function(input: InputObject): ()
					if
						input.UserInputType == Enum.UserInputType.MouseButton1
						or input.UserInputType == Enum.UserInputType.Touch
					then
						self:cancel(row)
					end
				end)
			)
			table.insert(
				token.connections,
				row.Activated:Connect(function(): ()
					self:cancel(row)
				end)
			)
		end
		return token
	end

	function scope:reveal(token: Token, key: string, x: number, y: number, delay: number?): ()
		if not token.active then
			return
		end
		token.visual.Position = motion:offset(UDim2.fromScale(0, 0), x, y)
		local definition = (HUDConfig.MOTION :: any)[key]
		local options = { delay = delay or 0 }
		motion:fade(token.visual, 0, key, options)
		motion:play(token.visual, { Position = UDim2.fromScale(0, 0) }, key, options)
		-- Lifetime remains bounded even if a wider HUD fade supersedes a property tween.
		token.handle = motion:after((delay or 0) + definition.DURATION, function(): ()
			if token.active then
				self:cancel(token.row)
			end
		end)
	end

	function scope:pop(token: Token, key: string, fromScale: number, toScale: number, delay: number?): ()
		if not token.active then
			return
		end
		local definition = (HUDConfig.MOTION :: any)[key]
		motion:setFade(token.visual, 0)
		token.visual.AnchorPoint = Vector2.new(0.5, 0.5)
		token.visual.Position = UDim2.fromScale(0.5, 0.5)
		local scale = motion:scale(token.visual)
		scale.Scale = fromScale
		motion:play(scale, { Scale = toScale }, key, { delay = delay or 0 })
		token.handle = motion:after((delay or 0) + definition.DURATION, function(): ()
			if token.active then
				self:cancel(token.row)
			end
		end)
	end

	function scope:destroy(): ()
		for row in table.clone(tokens) do
			self:cancel(row)
		end
	end
	return scope
end

return HUDMotionProxy
