--!strict
-- Extra service doubles for the game menu. No Studio or network is involved.
services.GuiService = { SelectedObject = nil }
services.TextService = {
	GetTextSize = function(_self: any, text: string, size: number, _font: any, bounds: any): any
		return Vector2.new(bounds.X, math.ceil(#text * size * 0.5 / bounds.X) * size)
	end,
}
services.Workspace = Instance.new("Workspace")
services.Workspace.GetServerTimeNow = function(): number
	return clock
end
services.Workspace.CurrentCamera = { ViewportSize = Vector2.new(1200, 800) }
services.SoundService = Instance.new("SoundService")
local input = services.UserInputService
input.PreferredInput = Enum.PreferredInput.KeyboardAndMouse
local inputPropertySignals = {}
input.GetPropertyChangedSignal = function(_self: any, key: string): any
	if not inputPropertySignals[key] then
		inputPropertySignals[key] = signal()
	end
	return inputPropertySignals[key]
end
host.NumberRange = {
	new = function(...: any): any
		return { ... }
	end,
}
host.NumberSequence = host.NumberRange
host.NumberSequenceKeypoint = host.NumberRange
host.ColorSequence = host.NumberRange
host.ColorSequenceKeypoint = host.NumberRange
host.Rect = host.NumberRange
host.Font = {
	new = function(...: any): any
		return { ... }
	end,
}
Color3.fromHSV = Color3.new
Color3.fromHex = function(_value: string): any
	return Color3.new(1, 1, 1)
end
Vector3.one = Vector3.new(1, 1, 1)
CFrame.identity = CFrame.new()
function methods:IsDescendantOf(parent: any): boolean
	local ancestor = self.Parent
	while ancestor do
		if ancestor == parent then
			return true
		end
		ancestor = ancestor.Parent
	end
	return false
end
methods.FindFirstChildWhichIsA = methods.FindFirstChildOfClass
-- Tutorial guidance walks up to the menu's LayerCollector to read Enabled.
local layerCollectorKinds = { ScreenGui = true, SurfaceGui = true, BillboardGui = true }
local baseIsA = methods.IsA
function methods:IsA(kind: string): boolean
	return baseIsA(self, kind) or (kind == "LayerCollector" and layerCollectorKinds[self._kind] == true)
end
eventNames.ChildAdded, eventNames.ChildRemoved = true, true
eventNames.SelectionGained, eventNames.SelectionLost = true, true
for _, item in gui:GetDescendants() do
	if item:IsA("TextLabel") then
		item.TextSize, item.Font = 14, Enum.Font.SourceSans
	end
end

local baseTypeof = typeof
host.typeof = function(value: any): string
	if type(value) == "table" then
		local meta = getmetatable(value)
		if meta == colorMt then
			return "Color3"
		end
		if meta == Vector2._mt then
			return "Vector2"
		end
		if meta == Vector3._mt then
			return "Vector3"
		end
		if meta == udim2Mt then
			return "UDim2"
		end
		if value.EnumType then
			return "EnumItem"
		end
		if value._kind then
			return "Instance"
		end
	end
	return baseTypeof(value)
end

local baseNew = Instance.new
Instance.new = function(kind: string): any
	local item = baseNew(kind)
	if kind == "UISizeConstraint" then
		item.MinSize = Vector2.zero
		item.MaxSize = Vector2.new(math.huge, math.huge)
	end
	return item
end

local baseIndex = instanceMt.__index
instanceMt.__index = function(self: any, key: string): any
	if key == "TextBounds" then
		return Vector2.new(#self.Text * (self.TextSize or 14) * 0.5, self.TextSize or 14)
	end
	return baseIndex(self, key)
end

-- Font-service approximation and a small layout solver. These exercise native
-- sizing contracts; exact Inter glyphs, scrollbar clipping and rasterization
-- still require Studio. Word breaks are measured, not guessed by the builder.
local function measureText(copy: string, size: number, width: number): any
	local glyph = size * 0.55
	local line, longest, lines = 0, 0, 1
	for word in string.gmatch(copy .. " ", "([^ ]*) ") do
		local wordWidth = (utf8.len(word) or #word) * glyph
		if line > 0 and line + glyph + wordWidth > width then
			longest = math.max(longest, line)
			line = 0
			lines += 1
		end
		if wordWidth > width then
			local extra = math.max(0, math.ceil(wordWidth / math.max(1, width)) - 1)
			lines += extra
			wordWidth -= extra * math.max(1, width)
		end
		line += (if line > 0 then glyph else 0) + wordWidth
	end
	return Vector2.new(math.max(longest, line), lines * size)
end
services.TextService.GetTextBoundsAsync = function(_self: any, params: any): any
	return measureText(params.Text, params.Size, params.Width)
end
local function padOf(object: any, key: string): number
	local p = object:FindFirstChildOfClass("UIPadding")
	return if p and p[key] then p[key].Offset else 0
end
local function layoutChildren(object: any): { any }
	local children = {}
	for _, child in object:GetChildren() do
		if child:IsA("GuiObject") and child.Visible then
			table.insert(children, child)
		end
	end
	table.sort(children, function(a: any, b: any): boolean
		return (a.LayoutOrder or 0) < (b.LayoutOrder or 0)
	end)
	return children
end
local axisSize: (any, string) -> number
axisSize = function(object: any, axis: string): number
	if object:IsA("ScreenGui") or object:IsA("PlayerGui") then
		return offlineViewport[axis]
	end
	local raw = object.Size[axis]
	local size = raw.Offset
	if raw.Scale ~= 0 then
		local first, last =
			if axis == "X" then "PaddingLeft" else "PaddingTop", if axis == "X" then "PaddingRight" else "PaddingBottom"
		size += (axisSize(object.Parent, axis) - padOf(object.Parent, first) - padOf(object.Parent, last)) * raw.Scale
	end
	local auto = object.AutomaticSize
	if auto == Enum.AutomaticSize[axis] or auto == Enum.AutomaticSize.XY then
		local first, last =
			if axis == "Y" then "PaddingTop" else "PaddingLeft", if axis == "Y" then "PaddingBottom" else "PaddingRight"
		local inset = padOf(object, first) + padOf(object, last)
		if object:IsA("TextLabel") then
			local width = if axis == "X"
				then 100000
				else math.max(
					1,
					axisSize(object, "X") - padOf(object, "PaddingLeft") - padOf(object, "PaddingRight")
				)
			size = math.max(size, measureText(object.Text, object.TextSize, width)[axis] + inset)
		else
			local layout = object:FindFirstChildOfClass("UIListLayout")
			if layout then
				local total, count = 0, 0
				for _, child in layoutChildren(object) do
					total += axisSize(child, axis)
					count += 1
				end
				size = math.max(
					size,
					total + math.max(0, count - 1) * (if layout.Padding then layout.Padding.Offset else 0) + inset
				)
			end
		end
	end
	return size
end
local previousIndex = instanceMt.__index
instanceMt.__index = function(self: any, key: string): any
	if key == "AbsoluteSize" then
		return Vector2.new(axisSize(self, "X"), axisSize(self, "Y"))
	end
	if key == "AbsolutePosition" and self.Parent and self.Parent:IsA("GuiObject") then
		local parent = self.Parent
		local origin = parent.AbsolutePosition
		local left, top = padOf(parent, "PaddingLeft"), padOf(parent, "PaddingTop")
		local layout = parent:FindFirstChildOfClass("UIListLayout")
		if layout and self.Visible then
			local offset = 0
			for _, child in layoutChildren(parent) do
				if child == self then
					break
				end
				offset += axisSize(child, if layout.FillDirection == Enum.FillDirection.Horizontal then "X" else "Y") + (if layout.Padding
					then layout.Padding.Offset
					else 0)
			end
			return origin
				+ Vector2.new(
					left + (if layout.FillDirection == Enum.FillDirection.Horizontal then offset else 0),
					top + (if layout.FillDirection == Enum.FillDirection.Horizontal then 0 else offset)
				)
		end
		local size, own = parent.AbsoluteSize, self.AbsoluteSize
		return origin
			+ Vector2.new(
				left
					+ (size.X - left - padOf(parent, "PaddingRight")) * self.Position.X.Scale
					+ self.Position.X.Offset
					- own.X * self.AnchorPoint.X,
				top
					+ (size.Y - top - padOf(parent, "PaddingBottom")) * self.Position.Y.Scale
					+ self.Position.Y.Offset
					- own.Y * self.AnchorPoint.Y
			)
	end
	return previousIndex(self, key)
end

local originalSignal = signal
signal = function(): any
	local event = originalSignal()
	function event:Once(callback: (...any) -> ()): any
		local connection
		connection = self:Connect(function(...: any)
			connection:Disconnect()
			callback(...)
		end)
		return connection
	end
	return event
end

-- CLI has codepoints but not Roblox's grapheme iterator; fixtures below use
-- ASCII and a single-codepoint non-ASCII suffix (native combining marks verify).
local utf8Double = table.clone(utf8)
utf8Double.graphemes = function(copy: string): () -> (number?, number?)
	local iterator, state, cursor = utf8.codes(copy)
	return function(): (number?, number?)
		local start, codepoint = iterator(state, cursor)
		if not start then
			return nil, nil
		end
		cursor = start
		return start, start + #utf8.char(codepoint) - 1
	end
end
host.utf8 = utf8Double
