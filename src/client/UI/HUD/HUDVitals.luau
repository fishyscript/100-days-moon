--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local HUDMotion = require(script.Parent.HUDMotion)
local GuidancePayoffs = require(ReplicatedStorage.Shared.UI.GuidancePayoffs)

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
	fraction: number?,
	icon: GuiObject?,
	back: ImageLabel?,
	backColor: Color3?,
	pulse: HUDMotion.Handle?,
	iconPulse: HUDMotion.Handle?,
	flash: HUDMotion.Handle?,
	backFlash: HUDMotion.Handle?,
	reduced: boolean?,
}

local CONFIG = HUDConfig.VITALS
local LOW_COLOR = Color3.fromRGB(
	HUDConfig.MOTION.VITAL_LOW.COLOR.R,
	HUDConfig.MOTION.VITAL_LOW.COLOR.G,
	HUDConfig.MOTION.VITAL_LOW.COLOR.B
)
local MOTION = HUDConfig.MOTION
local FLASH_COLOR =
	Color3.fromRGB(MOTION.HEALTH_FLASH.COLOR.R, MOTION.HEALTH_FLASH.COLOR.G, MOTION.HEALTH_FLASH.COLOR.B)
local localPlayer = Players.LocalPlayer
local HUDVitals = {}
local partNames: { [string]: boolean } = {
	[CONFIG.HEALTH_NAME] = true,
	[CONFIG.HUNGER_NAME] = true,
	[CONFIG.OXYGEN_NAME] = true,
	[CONFIG.FILL_NAME] = true,
	[CONFIG.NUMBER_NAME] = true,
	[CONFIG.ICON_NAME] = true,
	[CONFIG.BACK_NAME] = true,
}

local function disconnectAll(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

-- The Health bar replaces Roblox's topbar health bar, which appears whenever Health < MaxHealth.
-- CoreGui state survives respawns, and the ReplicatedFirst loader exempts Health from its restore.
local function disableDefaultHealthBar(): ()
	local success, message = pcall(function(): nil
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
		return nil
	end)
	if not success then
		warn(`[HUDVitals] Could not disable the default health bar: {tostring(message)}`)
	end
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
	local holder = fill.Parent
	local icon = if holder then holder:FindFirstChild(CONFIG.ICON_NAME) else nil
	local back = if holder then holder:FindFirstChild(CONFIG.BACK_NAME) else nil
	local backImage = if back and back:IsA("ImageLabel") then back else nil
	return {
		fill = fill,
		size = fill.Size,
		position = fill.Position,
		anchor = fill.AnchorPoint,
		color = fill.BackgroundColor3,
		originalIsLow = fill:GetAttribute(CONFIG.IS_LOW_ATTRIBUTE) :: boolean?,
		isLow = false,
		fraction = nil,
		icon = if icon and icon:IsA("GuiObject") then icon else nil,
		back = backImage,
		backColor = if backImage then backImage.ImageColor3 else nil,
		pulse = nil,
		iconPulse = nil,
		flash = nil,
		backFlash = nil,
		reduced = nil,
	}
end

local function stopPulse(vital: Vital): ()
	if vital.pulse then
		vital.pulse:Cancel()
		vital.pulse = nil
	end
	if vital.iconPulse then
		vital.iconPulse:Cancel()
		vital.iconPulse = nil
	end
end

local function renderPulse(motion: HUDMotion.Motion, vital: Vital): ()
	stopPulse(vital)
	local tint = vital.color:Lerp(LOW_COLOR, MOTION.VITAL_LOW.TINT_ALPHA)
	motion:capture(vital.fill, { "BackgroundColor3" })
	vital.fill.BackgroundColor3 = if vital.isLow and motion:isReduced() then tint else vital.color
	if vital.icon then
		motion:scale(vital.icon).Scale = 1
	end
	if not vital.isLow or motion:isReduced() then
		return
	end
	vital.pulse = motion:play(vital.fill, { BackgroundColor3 = tint }, "VITAL_LOW")
	if vital.icon then
		vital.iconPulse = motion:play(motion:scale(vital.icon), { Scale = MOTION.VITAL_LOW.SCALE }, "VITAL_LOW")
	end
end

local function renderVital(
	motion: HUDMotion.Motion,
	vital: Vital,
	fraction: number,
	lowRatio: number,
	horizontal: boolean,
	flashOnDrop: boolean
): ()
	local size = vital.size
	local position = vital.position
	local nextSize: UDim2
	local nextPosition = position
	if horizontal then
		local xScale = size.X.Scale * fraction
		local xOffset = size.X.Offset * fraction
		nextSize = UDim2.new(xScale, xOffset, size.Y.Scale, size.Y.Offset)
		-- Preserve both scale and offset components of the authored left edge.
		nextPosition = UDim2.new(
			position.X.Scale + (xScale - size.X.Scale) * vital.anchor.X,
			position.X.Offset + (xOffset - size.X.Offset) * vital.anchor.X,
			position.Y.Scale,
			position.Y.Offset
		)
	else
		nextSize = UDim2.new(size.X.Scale, size.X.Offset, size.Y.Scale * fraction, size.Y.Offset * fraction)
	end
	local previousFraction = vital.fraction
	if previousFraction ~= fraction then
		motion:play(vital.fill, { Size = nextSize, Position = nextPosition }, "VITAL_FILL")
		vital.fraction = fraction
	end
	local wasLow = vital.isLow
	vital.isLow = fraction < lowRatio
	vital.fill:SetAttribute(CONFIG.IS_LOW_ATTRIBUTE, vital.isLow)
	local reduced = motion:isReduced()
	if wasLow ~= vital.isLow or vital.reduced ~= reduced then
		vital.reduced = reduced
		if vital.flash then
			vital.flash:Cancel()
			vital.flash = nil
		end
		renderPulse(motion, vital)
	end
	if flashOnDrop and previousFraction ~= nil and fraction < previousFraction and not reduced then
		stopPulse(vital)
		if vital.flash then
			vital.flash:Cancel()
		end
		vital.fill.BackgroundColor3 = FLASH_COLOR
		local target = if vital.isLow then vital.color:Lerp(LOW_COLOR, MOTION.VITAL_LOW.TINT_ALPHA) else vital.color
		local flash = motion:play(vital.fill, { BackgroundColor3 = target }, "HEALTH_FLASH")
		vital.flash = flash
		flash:OnComplete(function(): ()
			vital.flash = nil
			renderPulse(motion, vital)
		end)
		-- The authored Back covers the full square even when the remaining fill is tiny.
		local back, backColor = vital.back, vital.backColor
		if back and backColor then
			if vital.backFlash then
				vital.backFlash:Cancel()
			end
			motion:capture(back, { "ImageColor3" })
			back.ImageColor3 = FLASH_COLOR
			local backFlash = motion:play(back, { ImageColor3 = backColor }, "HEALTH_FLASH")
			vital.backFlash = backFlash
			backFlash:OnComplete(function(): ()
				vital.backFlash = nil
			end)
		end
	end
end

function HUDVitals.Start(controller: Controller): () -> ()
	disableDefaultHealthBar()
	local alive = true
	local main: Frame? = nil
	local bars: Frame? = nil
	local motion: HUDMotion.Motion? = nil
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
		local animator = motion
		if
			not alive
			or healthVital == nil
			or hungerVital == nil
			or oxygenVital == nil
			or numberLabel == nil
			or animator == nil
		then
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
		renderVital(animator, healthVital, healthRatio, CONFIG.HEALTH_LOW_RATIO, false, true)
		renderVital(animator, hungerVital, hungerRatio, GameConfig.HUNGER.LOW_WARNING_RATIO, false, false)
		renderVital(animator, oxygenVital, oxygenRatio, GameConfig.OXYGEN.LOW_WARNING_RATIO, true, false)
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
		if motion then
			motion:destroy()
			motion = nil
		end
		if unregister then
			unregister()
			unregister = nil
		end
		for _, vital in { health, hunger, oxygen } do
			if vital then
				vital.fill.Size = vital.size
				vital.fill.Position = vital.position
				vital.fill.AnchorPoint = vital.anchor
				vital.fill.BackgroundColor3 = vital.color
				vital.fill:SetAttribute(CONFIG.IS_LOW_ATTRIBUTE, vital.originalIsLow)
			end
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
		motion = HUDMotion.new(root, localPlayer)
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
		table.insert(
			bindingConnections,
			localPlayer:GetAttributeChangedSignal(MOTION.REDUCED_MOTION_ATTRIBUTE):Connect(render)
		)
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
				-- HUDController's motion presentation clones Fill/SlotNumberT under each vital whenever the
				-- piece registers; treating those as structure changes rebinds, re-registers and loops forever.
				if top.Name == MOTION.PROXY_NAME then
					return
				end
				top = top.Parent
			end
			if top == nil or top.Name ~= CONFIG.NAME or (top ~= instance and partNames[instance.Name] ~= true) then
				return
			end
		end
		bindQueued = true
		local revision = generation
		-- task.defer silently drops callbacks at Roblox's re-entrancy cap; delay resumes from the scheduler.
		task.delay(0, function(): ()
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
	-- Day 1 lesson payoffs about air point at the oxygen bar: its icon bumps and its fill
	-- flashes the tutorial colour (DayOneLessons).
	local disconnectPayoffs = GuidancePayoffs.Connect(function(payoffId: string): ()
		local vital, animator = oxygen, motion
		if
			not alive
			or vital == nil
			or animator == nil
			or animator:isReduced()
			or vital.isLow
			or GameConfig.FOUNDATION.TUTORIAL.DAY_ONE_LESSONS.OXYGEN_BAR_PAYOFFS[payoffId] ~= true
		then
			return
		end
		animator:play(
			vital.fill,
			{ BackgroundColor3 = GameConfig.FOUNDATION.TUTORIAL.GUIDANCE_STYLE.COLOR },
			"ATTENTION"
		)
		local icon = vital.icon
		if icon ~= nil then
			animator:play(animator:scale(icon), { Scale = MOTION.ATTENTION.SCALE }, "ATTENTION")
		end
	end)
	reconcile()
	return function(): ()
		alive = false
		disconnectPayoffs()
		disconnectAll(connections)
		disconnectAll(rootConnections)
		unbind()
		main = nil
	end
end

return HUDVitals
