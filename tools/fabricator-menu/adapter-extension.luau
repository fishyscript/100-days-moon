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
