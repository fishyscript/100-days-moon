--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)

type Controller = {
	GetRoot: () -> Frame?,
	RegisterPiece: (HUDConfig.Group, GuiObject) -> () -> (),
	Changed: RBXScriptSignal,
}
type Vital = {
	fill: Frame,
	size: UDim2,
	position: UDim2,
	anchor: Vector2,
	color: Color3,
	originalIsLow: boolean?,
	isLow: boolean,
}

local CONFIG = HUDConfig.VITALS
local LOW_COLOR = Color3.fromRGB(CONFIG.LOW_COLOR.R, CONFIG.LOW_COLOR.G, CONFIG.LOW_COLOR.B)
local localPlayer = Players.LocalPlayer
local HUDVitals = {}
local partNames: { [string]: boolean } = {
	[CONFIG.HEALTH_NAME] = true,
	[CONFIG.HUNGER_NAME] = true,
	[CONFIG.OXYGEN_NAME] = true,
	[CONFIG.FILL_NAME] = true,
	[CONFIG.NUMBER_NAME] = true,
}

local function disconnectAll(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function finiteNumber(value: unknown, fallback: number): number
	return if type(value) == "number" and value == value and math.abs(value) < math.huge then value else fallback
end

local function ratio(value: number, maximum: number): number
	return if maximum > 0 then math.clamp(value / maximum, 0, 1) else 1
end

local function attributeVital(valueName: string, maximumName: string, fallback: number): (number, number)
	local maximum = finiteNumber(localPlayer:GetAttribute(maximumName), fallback)
	local value = finiteNumber(localPlayer:GetAttribute(valueName), maximum)
	return value, ratio(value, maximum)
end

local function findFill(bar: Frame, name: string): Frame?
	local holder = bar:FindFirstChild(name)
	local fill = if holder then holder:FindFirstChild(CONFIG.FILL_NAME) else nil
	return if fill and fill:IsA("Frame") then fill else nil
end

local function capture(fill: Frame): Vital
	return {
		fill = fill,
		size = fill.Size,
		position = fill.Position,
		anchor = fill.AnchorPoint,
		color = fill.BackgroundColor3,
		originalIsLow = fill:GetAttribute(CONFIG.IS_LOW_ATTRIBUTE) :: boolean?,
		isLow = false,
	}
end

local function renderVital(vital: Vital, fraction: number, lowRatio: number, horizontal: boolean): ()
	local size = vital.size
	local position = vital.position
	if horizontal then
		local xScale = size.X.Scale * fraction
		local xOffset = size.X.Offset * fraction
		vital.fill.Size = UDim2.new(xScale, xOffset, size.Y.Scale, size.Y.Offset)
		-- Preserve both scale and offset components of the authored left edge.
		vital.fill.Position = UDim2.new(
			position.X.Scale + (xScale - size.X.Scale) * vital.anchor.X,
			position.X.Offset + (xOffset - size.X.Offset) * vital.anchor.X,
			position.Y.Scale,
			position.Y.Offset
		)
	else
		vital.fill.Size = UDim2.new(size.X.Scale, size.X.Offset, size.Y.Scale * fraction, size.Y.Offset * fraction)
	end
	vital.isLow = fraction < lowRatio
	vital.fill:SetAttribute(CONFIG.IS_LOW_ATTRIBUTE, vital.isLow)
	vital.fill.BackgroundColor3 = if vital.isLow
		then vital.color:Lerp(LOW_COLOR, CONFIG.LOW_TINT_ALPHA)
		else vital.color
end

function HUDVitals.Start(controller: Controller): () -> ()
	local alive = true
	local main: Frame? = nil
	local bars: Frame? = nil
	local health: Vital? = nil
	local hunger: Vital? = nil
	local oxygen: Vital? = nil
	local oxygenNumber: TextLabel? = nil
	local oxygenText: string? = nil
	local character: Model? = nil
	local humanoid: Humanoid? = nil
	local unregister: (() -> ())? = nil
	local generation = 0
	local renderQueued = false
	local bindQueued = false
	local connections: { RBXScriptConnection } = {}
	local rootConnections: { RBXScriptConnection } = {}
	local bindingConnections: { RBXScriptConnection } = {}
	local characterConnections: { RBXScriptConnection } = {}
	local humanoidConnections: { RBXScriptConnection } = {}
	local boundParts: { [Instance]: boolean } = {}
	local reconcile: () -> ()

	local function render(): ()
		local healthVital, hungerVital, oxygenVital = health, hunger, oxygen
		local numberLabel = oxygenNumber
		if not alive or healthVital == nil or hungerVital == nil or oxygenVital == nil or numberLabel == nil then
			return
		end
		local healthRatio = 1
		local current = humanoid
		if current then
			local maximum = finiteNumber(current.MaxHealth, 0)
			healthRatio = ratio(finiteNumber(current.Health, maximum), maximum)
		end
		local _, hungerRatio =
			attributeVital(CONFIG.HUNGER_ATTRIBUTE, CONFIG.MAX_HUNGER_ATTRIBUTE, GameConfig.HUNGER.MAX)
		local oxygenValue, oxygenRatio =
			attributeVital(CONFIG.OXYGEN_ATTRIBUTE, CONFIG.MAX_OXYGEN_ATTRIBUTE, GameConfig.OXYGEN.MAX)
		renderVital(healthVital, healthRatio, CONFIG.HEALTH_LOW_RATIO, false)
		renderVital(hungerVital, hungerRatio, GameConfig.HUNGER.LOW_WARNING_RATIO, false)
		renderVital(oxygenVital, oxygenRatio, GameConfig.OXYGEN.LOW_WARNING_RATIO, true)
		numberLabel.Text = tostring(math.floor(oxygenValue))
	end

	local function queueRender(): ()
		if renderQueued or not alive then
			return
		end
		renderQueued = true
		local revision = generation
		task.defer(function(): ()
			if not alive or revision ~= generation then
				return
			end
			renderQueued = false
			render()
		end)
	end

	local function bindHumanoid(nextHumanoid: Humanoid?): ()
		disconnectAll(humanoidConnections)
		humanoid = nextHumanoid
		if nextHumanoid then
			table.insert(humanoidConnections, nextHumanoid.HealthChanged:Connect(queueRender))
			table.insert(humanoidConnections, nextHumanoid:GetPropertyChangedSignal("MaxHealth"):Connect(queueRender))
		end
		queueRender()
	end

	local function bindCharacter(nextCharacter: Model?): ()
		disconnectAll(characterConnections)
		character = nextCharacter
		bindHumanoid(if nextCharacter then nextCharacter:FindFirstChildOfClass("Humanoid") else nil)
		if nextCharacter then
			table.insert(
				characterConnections,
				nextCharacter.ChildAdded:Connect(function(child: Instance): ()
					if character == nextCharacter and humanoid == nil and child:IsA("Humanoid") then
						bindHumanoid(child)
					end
				end)
			)
			table.insert(
				characterConnections,
				nextCharacter.ChildRemoved:Connect(function(child: Instance): ()
					if character == nextCharacter and child == humanoid then
						bindHumanoid(nextCharacter:FindFirstChildOfClass("Humanoid"))
					end
				end)
			)
		end
	end

	local function unbind(): ()
		generation += 1
		renderQueued = false
		bindQueued = false
		disconnectAll(bindingConnections)
		disconnectAll(characterConnections)
		disconnectAll(humanoidConnections)
		table.clear(boundParts)
		character = nil
		humanoid = nil
		if unregister then
			unregister()
			unregister = nil
		end
		for _, vital in { health, hunger, oxygen } do
			vital.fill.Size = vital.size
			vital.fill.Position = vital.position
			vital.fill.AnchorPoint = vital.anchor
			vital.fill.BackgroundColor3 = vital.color
			vital.fill:SetAttribute(CONFIG.IS_LOW_ATTRIBUTE, vital.originalIsLow)
		end
		if oxygenNumber and oxygenText then
			oxygenNumber.Text = oxygenText
		end
		health, hunger, oxygen = nil, nil, nil
		oxygenNumber = nil
		oxygenText = nil
		bars = nil
	end

	local function bind(root: Frame): ()
		local bar = root:FindFirstChild(CONFIG.NAME)
		if bar == nil or not bar:IsA("Frame") then
			return
		end
		local healthFill = findFill(bar, CONFIG.HEALTH_NAME)
		local hungerFill = findFill(bar, CONFIG.HUNGER_NAME)
		local oxygenFill = findFill(bar, CONFIG.OXYGEN_NAME)
		local oxygenHolder = bar:FindFirstChild(CONFIG.OXYGEN_NAME)
		local numberLabel = if oxygenHolder then oxygenHolder:FindFirstChild(CONFIG.NUMBER_NAME) else nil
		if
			healthFill == nil
			or hungerFill == nil
			or oxygenFill == nil
			or numberLabel == nil
			or not numberLabel:IsA("TextLabel")
		then
			return
		end
		bars = bar
		health, hunger, oxygen = capture(healthFill), capture(hungerFill), capture(oxygenFill)
		boundParts[bar] = true
		boundParts[numberLabel] = true
		for _, fill in { healthFill, hungerFill, oxygenFill } do
			boundParts[fill] = true
			local holder = fill.Parent
			if holder then
				boundParts[holder] = true
			end
		end
		oxygenNumber = numberLabel
		oxygenText = numberLabel.Text
		for _, attribute in
			{
				CONFIG.HUNGER_ATTRIBUTE,
				CONFIG.MAX_HUNGER_ATTRIBUTE,
				CONFIG.OXYGEN_ATTRIBUTE,
				CONFIG.MAX_OXYGEN_ATTRIBUTE,
			}
		do
			table.insert(bindingConnections, localPlayer:GetAttributeChangedSignal(attribute):Connect(queueRender))
		end
		table.insert(bindingConnections, localPlayer.CharacterAdded:Connect(bindCharacter))
		table.insert(
			bindingConnections,
			localPlayer.CharacterRemoving:Connect(function(removing: Model): ()
				if removing == character then
					bindCharacter(nil)
				end
			end)
		)
		bindCharacter(localPlayer.Character)
		render()
		unregister = controller.RegisterPiece("vitals", bar)
	end

	local function structureChanged(instance: Instance): ()
		if bindQueued or not alive or not instance:IsA("GuiObject") then
			return
		end
		-- Deferred removals have lost their ancestry; recognize bound parts by identity.
		if not boundParts[instance] then
			-- Other views can clone Fill/SlotNumberT too; only the Bars branch matters.
			local root = main
			local top: Instance? = instance
			while top ~= nil and top.Parent ~= root do
				top = top.Parent
			end
			if top == nil or top.Name ~= CONFIG.NAME or (top ~= instance and partNames[instance.Name] ~= true) then
				return
			end
		end
		bindQueued = true
		local revision = generation
		task.defer(function(): ()
			if not alive or revision ~= generation then
				return
			end
			bindQueued = false
			unbind()
			reconcile()
		end)
	end

	reconcile = function(): ()
		if not alive then
			return
		end
		local root = controller.GetRoot()
		if main ~= root then
			disconnectAll(rootConnections)
			unbind()
			main = root
			if root then
				table.insert(rootConnections, root.DescendantAdded:Connect(structureChanged))
				table.insert(rootConnections, root.DescendantRemoving:Connect(structureChanged))
			end
		end
		if bars == nil and root then
			bind(root)
		else
			render()
		end
	end

	table.insert(connections, controller.Changed:Connect(reconcile))
	reconcile()
	return function(): ()
		alive = false
		disconnectAll(connections)
		disconnectAll(rootConnections)
		unbind()
		main = nil
	end
end

return HUDVitals
