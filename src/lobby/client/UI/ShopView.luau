--!strict

-- Binds the lobby's StarterGui.ShopUI by name (docs/specs/lobby-shop.md "UI
-- handoff"; built by tools/ui/build-shop-ui.luau) and draws a
-- ShopPresentation model into it. It never restructures the tree: it fills
-- text and images, toggles visibility, clones the hidden templates, and adds
-- UIScales for the Motion-table tweens. ShopView.new returns nil when a
-- required piece is missing, and the shop then does nothing.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopConfig = require(ReplicatedStorage.Shared.Config.ShopConfig)
local ShopUIConfig = require(ReplicatedStorage.Shared.Config.ShopUIConfig)
local ShopPresentation = require(ReplicatedStorage.Shared.Modules.ShopPresentation)
local ShopMotion = require(script.Parent.ShopMotion)

type Model = ShopPresentation.Model
type Card = ShopPresentation.Card
type Group = ShopMotion.Group

local UI = ShopUIConfig.UI
local MOTION = ShopUIConfig.MOTION
local COPY = ShopUIConfig.COPY
local ART = ShopConfig.ART

export type Callbacks = {
	onTab: (string) -> (),
	onClose: () -> (),
	onBuyProduct: (string) -> (),
	onBuyPass: (string) -> (),
	onRedeem: (string) -> (),
	-- Gifting (docs/specs/lobby-shop-gifting.md): a card's Gift button, then
	-- the picker's player rows, Send and close.
	onGift: (string) -> (),
	onPickPlayer: (number) -> (),
	onSendGift: () -> (),
	onClosePicker: () -> (),
}

-- One player in the gift picker.
export type PickerRow = {
	userId: number,
	name: string,
	headshot: string,
	-- "Idle", "Selected" or "Unavailable" (with a reason).
	state: string,
	reason: string?,
}

export type PickerInfo = {
	icon: string,
	nameText: string,
	contentsText: string,
}

export type PickerConfirm = {
	lineText: string,
	-- nil hides the Robux price (before a player is picked).
	priceText: string?,
	canSend: boolean,
}

export type View = {
	SetFit: (self: View, scale: number) -> (),
	Open: (self: View, tab: string) -> (),
	Close: (self: View, done: (() -> ())?) -> (),
	SetTab: (self: View, tab: string) -> (),
	GetTab: (self: View) -> string,
	IsOpen: (self: View) -> boolean,
	Render: (self: View, model: Model) -> (),
	ShowToast: (self: View, icon: string, text: string) -> (),
	SetCodeResult: (self: View, text: string, ok: boolean) -> (),
	ClearCode: (self: View) -> (),
	CountUp: (self: View, from: number, to: number) -> (),
	HoldCoins: (self: View, value: number) -> (),
	ReleaseCoins: (self: View) -> (),
	PopLucky: (self: View) -> (),
	-- The gift picker; all no-ops when ShopUI has no GiftH.
	HasPicker: (self: View) -> boolean,
	OpenPicker: (self: View, info: PickerInfo) -> (),
	ClosePicker: (self: View) -> (),
	IsPickerOpen: (self: View) -> boolean,
	SetPickerRows: (self: View, rows: { PickerRow }) -> (),
	SetPickerConfirm: (self: View, confirm: PickerConfirm) -> (),
	SetPickerStatus: (self: View, text: string) -> (),
	Destroy: (self: View) -> (),
}

-- One card's nodes: StarterH, DealH or a clone of a list template.
type CardNodes = {
	frame: any,
	icon: any,
	rays: any?,
	shadow: any?,
	buy: any?,
	buyText: any?,
	robux: any?,
	sweep: any?,
	glints: { any },
	burst: any?,
	ribbon: any?,
	alert: any?,
	gift: any?,
	key: string,
	enabled: boolean,
	giftEnabled: boolean,
	-- A bought Starter Pack: its button reads PURCHASED and doesn't sweep.
	purchased: boolean,
}

local ShopView = {}

local SINE = Enum.EasingStyle.Sine
local BACK = Enum.EasingStyle.Back
local LINEAR = Enum.EasingStyle.Linear
local QUAD = Enum.EasingStyle.Quad
local IN = Enum.EasingDirection.In
local OUT = Enum.EasingDirection.Out
local IN_OUT = Enum.EasingDirection.InOut

local function find(parent: Instance?, path: string): any
	local current: Instance? = parent
	for name in string.gmatch(path, "[^%.]+") do
		if current == nil then
			return nil
		end
		current = current:FindFirstChild(name)
	end
	return current
end

local function scaleOf(parent: Instance, name: string): UIScale
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("UIScale") then
		return existing
	end
	local scale = Instance.new("UIScale")
	scale.Name = name
	scale.Parent = parent
	return scale
end

-- Pulses and pops scale around the middle: move the anchor to the centre
-- without moving the object on screen.
local function centerAnchor(object: any)
	local anchor: Vector2 = object.AnchorPoint
	if anchor.X == 0.5 and anchor.Y == 0.5 then
		return
	end
	local size: UDim2, position: UDim2 = object.Size, object.Position
	object.AnchorPoint = Vector2.new(0.5, 0.5)
	object.Position = UDim2.new(
		position.X.Scale + size.X.Scale * (0.5 - anchor.X),
		position.X.Offset + size.X.Offset * (0.5 - anchor.X),
		position.Y.Scale + size.Y.Scale * (0.5 - anchor.Y),
		position.Y.Offset + size.Y.Offset * (0.5 - anchor.Y)
	)
end

local function offsetBy(position: UDim2, x: number, y: number): UDim2
	return UDim2.new(position.X.Scale, position.X.Offset + x, position.Y.Scale, position.Y.Offset + y)
end

function ShopView.new(gui: ScreenGui, callbacks: Callbacks, reducedMotion: () -> boolean): View?
	local shop = find(gui, "ShopF")
	local fitScale = find(shop, "FitScale")
	local dim = find(gui, "DimF")
	local tabsH = find(shop, "TabsF.Holder.TabsH")
	local pageHolder = find(shop, "PageF.Holder")
	local title = find(pageHolder, "Top.T")
	local closeB = find(pageHolder, "CloseB")
	local pagesH = find(pageHolder, "PagesH")
	local featuredF = find(pagesH, "FeaturedF")
	local starterH = find(featuredF, "StarterH")
	local dealH = find(featuredF, "DealH")
	local coinsF = find(pagesH, "CoinsF")
	local coinTemplate = find(coinsF, "ItemTemplateH")
	local passesF = find(pagesH, "PassesF")
	local passTemplate = find(passesF, "PassTemplateH")
	local luckyF = find(pagesH, "LuckyF")
	local luckyTemplate = find(luckyF, "RowH.ItemsHolder.LuckyTemplateH")
	local oddsH = find(luckyF, "RowH.OddsH")
	local chanceTemplate = find(oddsH, "ChanceTemplateH")
	local codesF = find(pagesH, "CodesF")
	local codeBox = find(codesF, "InputH.CodeFrame.CodeBox")
	local redeemB = find(codesF, "InputH.RedeemB")
	local resultT = find(codesF, "ResultT")
	local coinsH = find(shop, "CurrencyH.CoinsH")
	local coinsValue = find(coinsH, "CoinsValueT")
	local plusB = find(coinsH, "PlusB")
	local luckyH = find(shop, "CurrencyH.LuckyH")
	local luckyValue = find(luckyH, "LuckyValueT")
	local toast = find(shop, "ToastH")
	local required = {
		shop,
		fitScale,
		dim,
		tabsH,
		title,
		closeB,
		starterH,
		dealH,
		coinsF,
		coinTemplate,
		passesF,
		passTemplate,
		luckyF,
		luckyTemplate,
		oddsH,
		chanceTemplate,
		codesF,
		codeBox,
		redeemB,
		resultT,
		coinsValue,
		luckyH,
		luckyValue,
		toast,
	}
	for index = 1, #required do
		if required[index] == nil then
			return nil
		end
	end
	local pages: { [string]: any } = {
		Featured = featuredF,
		Coins = coinsF,
		Passes = passesF,
		Lucky = luckyF,
		Codes = codesF,
	}
	local tabButtons: { [string]: any } = {}
	for _, tab in ShopConfig.TABS do
		local button = find(tabsH, tab .. "B")
		if button == nil or find(button, "IdleV") == nil or find(button, "SelectedV") == nil then
			return nil
		end
		tabButtons[tab] = button
	end

	local loops = ShopMotion.new(reducedMotion)
	local feedback = ShopMotion.new(reducedMotion)
	local connections: { RBXScriptConnection } = {}
	-- Each animated property's resting value, restored when loops stop.
	local bases: { [any]: { [string]: any } } = {}
	-- Card button positions from the tree, for the Gift button's layouts.
	local layoutBases: { [any]: UDim2 } = {}
	local pickerOpen = false
	-- Each price label's number layout; words like "Delivering..." widen it.
	local textLayouts: { [any]: { Position: UDim2, Size: UDim2, TextXAlignment: Enum.TextXAlignment } } = {}
	-- The text each contents list was last built from.
	local lineKeys: { [any]: string } = {}
	local currentTab = ShopConfig.TABS[1]
	local open = false
	local closeToken = 0
	local toastToken = 0
	local fit = 1
	local model: Model? = nil
	local counting = false
	local countToken = 0
	local oddsBuilt = false

	local function remember(object: any, properties: { string })
		local base = bases[object] or {}
		for _, property in properties do
			if base[property] == nil then
				base[property] = object[property]
			end
		end
		bases[object] = base
	end

	local function restoreAll()
		for object, base in bases do
			for property, value in base do
				object[property] = value
			end
		end
	end

	local function connect(signal: RBXScriptSignal, callback: (...any) -> ())
		table.insert(connections, signal:Connect(callback))
	end

	-- 11: buttons squeeze while held. GuiState leaves Press even when the
	-- finger slides off before release, so the squeeze can't stick.
	local function pressable(button: any)
		local scale = scaleOf(button, "PressScale")
		connect(button:GetPropertyChangedSignal("GuiState"), function()
			local pressed = button.GuiState == Enum.GuiState.Press
			feedback:Tween(scale, UI.PRESS_SECONDS, QUAD, OUT, { Scale = if pressed then UI.PRESS_SCALE else 1 })
		end)
	end

	local function prepareAlert(alert: any)
		centerAnchor(alert)
		scaleOf(alert, "PulseScale")
		remember(alert, { "Rotation" })
	end

	local function bindCard(frame: any, key: string, onBuy: ((string) -> ())?): CardNodes
		local nodes: CardNodes = {
			gift = nil,
			giftEnabled = false,
			frame = frame,
			icon = find(frame, "MidH.Icon") or find(frame, "Body.Icon"),
			rays = find(frame, "BackH.Rays"),
			shadow = find(frame, "BackH.Shadow"),
			buy = find(frame, "BuyB"),
			buyText = find(frame, "BuyB.T"),
			robux = find(frame, "BuyB.Robux"),
			sweep = find(frame, "BuyB.Sweep.UIGradient"),
			glints = {},
			burst = find(frame, "BurstH"),
			ribbon = find(frame, "RibbonH"),
			alert = find(frame, "AlertF"),
			key = key,
			enabled = false,
			purchased = false,
		}
		for index = 1, 3 do
			local glint = find(frame, `GlintH.Glint{index}`)
			if glint then
				centerAnchor(glint)
				remember(glint, { "Size", "Rotation" })
				table.insert(nodes.glints, glint)
			end
		end
		if nodes.icon then
			remember(nodes.icon, { "Position" })
		end
		if nodes.shadow then
			centerAnchor(nodes.shadow)
			remember(nodes.shadow, { "Size" })
		end
		if nodes.rays then
			remember(nodes.rays, { "Rotation" })
		end
		if nodes.burst then
			centerAnchor(nodes.burst)
			remember(scaleOf(nodes.burst, "PopScale"), { "Scale" })
			remember(nodes.burst, { "Rotation" })
		end
		if nodes.ribbon then
			remember(nodes.ribbon, { "Position" })
		end
		if nodes.sweep then
			remember(nodes.sweep, { "Offset" })
		end
		if nodes.alert then
			prepareAlert(nodes.alert)
		end
		local buyText = nodes.buyText
		if buyText then
			textLayouts[buyText] = {
				Position = buyText.Position,
				Size = buyText.Size,
				TextXAlignment = buyText.TextXAlignment,
			}
		end
		local buy = nodes.buy
		if buy and onBuy then
			pressable(buy)
			connect(buy.Activated, function()
				if nodes.enabled and open then
					onBuy(nodes.key)
				end
			end)
		end
		local gift = find(frame, "GiftB")
		if gift then
			nodes.gift = gift
			-- Where Buy, Owned and Gift sit when the item can be gifted.
			for _, child in { gift, buy, find(frame, "OwnedT") } do
				if child then
					layoutBases[child] = child.Position
				end
			end
			pressable(gift)
			connect(gift.Activated, function()
				if nodes.giftEnabled and open and not pickerOpen then
					callbacks.onGift(nodes.key)
				end
			end)
		end
		return nodes
	end

	local starterNodes = bindCard(starterH, ShopConfig.STARTER_PACK, callbacks.onBuyProduct)
	local dealNodes = bindCard(dealH, "", callbacks.onBuyProduct)
	local dealBase: UDim2 = dealH.Position
	local starterBase: UDim2 = starterH.Position
	-- Resting places of the featured cards; a lone deal moves to the middle.
	local function placeFeatured()
		starterH.Position = starterBase
		dealH.Position = if model ~= nil and model.starter == nil
			then UDim2.new(
				dealBase.X.Scale,
				(featuredF.Size.X.Offset - dealH.Size.X.Offset) / 2,
				dealBase.Y.Scale,
				dealBase.Y.Offset
			)
			else dealBase
	end
	local starterLines = find(starterH, "MidH.TextH.ContentsH")
	local dealLines = find(dealH, "MidH.TextH.ContentsH")
	local timerH = find(dealH, "HeadH.TimerH")
	local timerT = find(timerH, "TimerT")
	local boughtT = find(dealH, "BoughtT")
	local timerScale = if timerH then scaleOf(timerH, "PulseScale") else nil
	if timerH then
		centerAnchor(timerH)
	end

	-- The first LineH of each contents list is the big line; the deal's second
	-- (small) one is its comparison line. Both become hidden templates.
	local function lineTemplates(contents: any): (any, any)
		local big, small = nil, nil
		if contents then
			for _, child in contents:GetChildren() do
				if child.Name == "LineH" and child:IsA("GuiObject") then
					if child.LayoutOrder == 1 then
						big = child
					elseif child.LayoutOrder == 2 then
						small = child
					end
					child.Visible = false
				end
			end
		end
		return big, small
	end
	local starterBig, _ = lineTemplates(starterLines)
	local dealBig, dealSmall = lineTemplates(dealLines)

	local coinCards: { [string]: CardNodes } = {}
	local passCards: { [string]: CardNodes } = {}
	local luckyCards: { [string]: CardNodes } = {}
	coinTemplate.Visible = false
	passTemplate.Visible = false
	luckyTemplate.Visible = false
	chanceTemplate.Visible = false

	for tab, button in tabButtons do
		pressable(button)
		local alert = find(button, "AlertF")
		if alert then
			prepareAlert(alert)
		end
		local icon = find(button, "Icon")
		if icon then
			scaleOf(icon, "PopScale")
		end
		connect(button.Activated, function()
			if open then
				callbacks.onTab(tab)
			end
		end)
	end
	pressable(closeB)
	connect(closeB.Activated, function()
		if open then
			callbacks.onClose()
		end
	end)
	if plusB then
		pressable(plusB)
		connect(plusB.Activated, function()
			if open then
				callbacks.onTab("Coins")
			end
		end)
	end
	pressable(redeemB)
	connect(redeemB.Activated, function()
		if open then
			callbacks.onRedeem(codeBox.Text)
		end
	end)
	connect(codeBox.FocusLost, function(enterPressed: boolean)
		if enterPressed and open then
			callbacks.onRedeem(codeBox.Text)
		end
	end)
	local redeemSweep = find(redeemB, "Sweep.UIGradient")
	if redeemSweep then
		remember(redeemSweep, { "Offset" })
	end
	local coinIconScale = scaleOf(find(coinsH, "Icon") or coinsH, "PopScale")
	local luckyIconScale = scaleOf(find(luckyH, "Icon") or luckyH, "PopScale")
	local toastScale = scaleOf(toast, "PopScale")
	local toastIcon = find(toast, "Icon")
	local toastText = find(toast, "T")
	local counter = Instance.new("NumberValue")
	connect(counter.Changed, function(value: number)
		if counting then
			coinsValue.Text = ShopPresentation.FormatNumber(value)
		end
	end)

	local function cloneCard(template: any, parent: any, key: string, onBuy: (string) -> ()): CardNodes
		local frame = template:Clone()
		frame.Name = "Item_" .. key
		frame.Visible = true
		frame.Parent = parent
		return bindCard(frame, key, onBuy)
	end

	local function setPrice(nodes: CardNodes, price: ShopPresentation.Price)
		nodes.enabled = price.enabled
		local text, robux = nodes.buyText, nodes.robux
		if text == nil then
			return
		end
		text.Text = price.text
		local base = textLayouts[text]
		local numeric = tonumber(price.text) ~= nil
		if robux then
			robux.Visible = numeric
		end
		if numeric then
			text.Position, text.Size, text.TextXAlignment = base.Position, base.Size, base.TextXAlignment
		else
			-- Words ("Delivering...") take the whole button.
			text.Position = UDim2.new(0, 0, base.Position.Y.Scale, base.Position.Y.Offset)
			text.Size = UDim2.new(1, 0, base.Size.Y.Scale, base.Size.Y.Offset)
			text.TextXAlignment = Enum.TextXAlignment.Center
		end
	end

	-- Shows or hides the Gift button. Without it, a stacked Buy (coin and Lucky
	-- packs) drops into the Gift button's place, and a side-by-side Buy or
	-- Owned (Starter Pack, passes) moves to the middle.
	local function setGift(nodes: CardNodes, card: Card)
		local gift = nodes.gift
		if gift == nil then
			return
		end
		gift.Visible = card.giftable
		nodes.giftEnabled = card.giftable and not card.giftBusy
		gift.BackgroundTransparency = if card.giftBusy then UI.GIFT_BUSY_TRANSPARENCY else 0
		local giftBase: UDim2 = layoutBases[gift]
		for _, child in { nodes.buy, find(nodes.frame, "OwnedT") } do
			local base: UDim2? = if child then layoutBases[child] else nil
			if child and base then
				if card.giftable then
					child.Position = base
				elseif giftBase.Y.Offset > base.Y.Offset then
					child.Position = giftBase
				else
					local width = nodes.frame.Size.X.Offset
					child.Position = UDim2.new(0, (width - child.Size.X.Offset) / 2, base.Y.Scale, base.Y.Offset)
				end
			end
		end
	end

	local function setRibbon(nodes: CardNodes, card: Card)
		local ribbon = nodes.ribbon
		if ribbon == nil then
			return
		end
		ribbon.Visible = card.ribbonText ~= nil
		local label = find(ribbon, "T")
		if card.ribbonText and label then
			label.Text = card.ribbonText
			ribbon.BackgroundColor3 = if card.ribbonGold then UI.RIBBON_GOLD else UI.RIBBON_RED
			label.TextColor3 = if card.ribbonGold then UI.RIBBON_TEXT_DARK else UI.RIBBON_TEXT_LIGHT
		end
	end

	local function setBurst(nodes: CardNodes, text: string?)
		local burst = nodes.burst
		if burst == nil then
			return
		end
		burst.Visible = text ~= nil
		local label = find(burst, "T")
		if text and label then
			label.Text = text
		end
	end

	local function setStyle(nodes: CardNodes, best: boolean)
		local style = if best then UI.CARD_BEST else UI.CARD_NORMAL
		local gradient = nodes.frame:FindFirstChildOfClass("UIGradient")
		local stroke = nodes.frame:FindFirstChildOfClass("UIStroke")
		if gradient then
			gradient.Color = ColorSequence.new(style[1], style[2])
		end
		if stroke then
			stroke.Color = style[3]
		end
		if nodes.rays then
			nodes.rays.Visible = best
		end
	end

	local function fillLines(contents: any, big: any, small: any, card: Card)
		if contents == nil or big == nil then
			return
		end
		local parts = {}
		for _, line in card.lines do
			table.insert(parts, line.kind .. "=" .. line.text)
		end
		table.insert(parts, card.compareText or "")
		local key = table.concat(parts, "|")
		if lineKeys[contents] == key then
			return
		end
		lineKeys[contents] = key
		for _, child in contents:GetChildren() do
			if child:GetAttribute("ShopLine") == true then
				child:Destroy()
			end
		end
		local order = 10
		local function add(template: any, bullet: string, value: string)
			local line = template:Clone()
			line:SetAttribute("ShopLine", true)
			line.Visible = true
			line.LayoutOrder = order
			order += 1
			local bulletImage, label = find(line, "Bullet"), find(line, "T")
			if bulletImage then
				bulletImage.Image = bullet
			end
			if label then
				label.Text = value
			end
			line.Parent = contents
		end
		for _, line in card.lines do
			add(big, if line.kind == "Lucky" then ART.LUCKY else ART.COIN, line.text)
		end
		if card.compareText and small then
			add(small, ART.STAR, card.compareText)
		end
	end

	local function visibleCards(tab: string): { CardNodes }
		local result: { CardNodes } = {}
		local function collect(cards: { [string]: CardNodes })
			for _, nodes in cards do
				if nodes.frame.Visible then
					table.insert(result, nodes)
				end
			end
			table.sort(result, function(a, b)
				return a.frame.LayoutOrder < b.frame.LayoutOrder
			end)
		end
		if tab == "Featured" then
			for _, nodes in { starterNodes, dealNodes } do
				if nodes.frame.Visible then
					table.insert(result, nodes)
				end
			end
		elseif tab == "Coins" then
			collect(coinCards)
		elseif tab == "Passes" then
			collect(passCards)
		elseif tab == "Lucky" then
			collect(luckyCards)
		end
		return result
	end

	local function pulseAlert(alert: any)
		local scale = alert:FindFirstChild("PulseScale")
		if scale == nil then
			return
		end
		loops:Loop(function()
			while true do
				loops:Tween(scale, MOTION.ALERT_SECONDS, BACK, OUT, { Scale = MOTION.ALERT_SCALE })
				loops:Tween(alert, MOTION.ALERT_SECONDS, SINE, OUT, { Rotation = MOTION.ALERT_WIGGLE_DEGREES })
				task.wait(MOTION.ALERT_SECONDS)
				loops:Tween(scale, MOTION.ALERT_SECONDS, BACK, OUT, { Scale = 1 })
				loops:Tween(alert, MOTION.ALERT_SECONDS, SINE, OUT, { Rotation = 0 })
				task.wait(MOTION.ALERT_PERIOD_SECONDS - MOTION.ALERT_SECONDS)
			end
		end)
	end

	local function animateCard(nodes: CardNodes, index: number, featured: boolean)
		-- 9: featured cards rise into place one after another. Pack cards sit in
		-- a UIListLayout, which owns their position, so they appear in place.
		if featured and not loops:IsReduced() then
			local resting: UDim2 = nodes.frame.Position
			nodes.frame.Position = offsetBy(resting, 0, MOTION.CARD_RISE_PIXELS)
			loops:Tween(
				nodes.frame,
				MOTION.CARD_SECONDS,
				BACK,
				OUT,
				{ Position = resting },
				nil,
				nil,
				(index - 1) * MOTION.CARD_STAGGER_SECONDS
			)
		end
		-- 7: ribbons drop in.
		local ribbon = nodes.ribbon
		if ribbon and ribbon.Visible and not loops:IsReduced() then
			local base = bases[ribbon].Position
			ribbon.Position = offsetBy(base, 0, -MOTION.RIBBON_DROP_PIXELS)
			loops:Tween(ribbon, MOTION.RIBBON_SECONDS, BACK, OUT, { Position = base })
		end
		-- 5: stickers pop, then wobble.
		local burst = nodes.burst
		if burst and burst.Visible then
			local pop = burst:FindFirstChild("PopScale") :: UIScale
			if not loops:IsReduced() then
				pop.Scale = 0
				loops:Loop(function()
					local half = MOTION.BURST_POP_SECONDS / 2
					loops:Tween(pop, half, QUAD, OUT, { Scale = MOTION.BURST_POP_SCALE })
					task.wait(half)
					loops:Tween(pop, half, QUAD, IN_OUT, { Scale = 1 })
				end)
			end
			burst.Rotation = MOTION.BURST_FROM_DEGREES
			loops:Tween(
				burst,
				MOTION.BURST_WOBBLE_SECONDS,
				SINE,
				IN_OUT,
				{ Rotation = MOTION.BURST_TO_DEGREES },
				-1,
				true
			)
		end
		-- 2: rays turn; 3: the hero icon bobs over its shrinking shadow.
		local hero = featured or (nodes.rays ~= nil and nodes.rays.Visible)
		if nodes.rays and nodes.rays.Visible then
			local base = bases[nodes.rays].Rotation
			loops:Tween(nodes.rays, MOTION.RAYS_SPIN_SECONDS, LINEAR, IN, { Rotation = base + 360 }, -1)
		end
		if hero and nodes.icon then
			local base = bases[nodes.icon].Position
			loops:Tween(
				nodes.icon,
				MOTION.BOB_SECONDS / 2,
				SINE,
				IN_OUT,
				{ Position = offsetBy(base, 0, -MOTION.BOB_PIXELS) },
				-1,
				true
			)
			if nodes.shadow then
				local size: UDim2 = bases[nodes.shadow].Size
				loops:Tween(nodes.shadow, MOTION.BOB_SECONDS / 2, SINE, IN_OUT, {
					Size = UDim2.new(
						size.X.Scale * MOTION.SHADOW_SCALE,
						size.X.Offset * MOTION.SHADOW_SCALE,
						size.Y.Scale * MOTION.SHADOW_SCALE,
						size.Y.Offset * MOTION.SHADOW_SCALE
					),
				}, -1, true)
			end
		end
		-- 4: glints twinkle at random.
		for _, glint in nodes.glints do
			loops:Loop(function()
				local full: UDim2 = bases[glint].Size
				glint.Size = UDim2.fromOffset(0, 0)
				while true do
					task.wait(
						MOTION.GLINT_WAIT_MIN_SECONDS
							+ math.random() * (MOTION.GLINT_WAIT_MAX_SECONDS - MOTION.GLINT_WAIT_MIN_SECONDS)
					)
					local half = MOTION.GLINT_SECONDS / 2
					glint.Rotation = 0
					local turn = MOTION.GLINT_TURN_DEGREES
					loops:Tween(glint, half, QUAD, OUT, { Size = full, Rotation = turn / 2 })
					task.wait(half)
					loops:Tween(glint, half, QUAD, IN, { Size = UDim2.fromOffset(0, 0), Rotation = turn })
					task.wait(half)
				end
			end)
		end
		-- 6: a light sweeps across the buy button.
		local sweep = nodes.sweep
		if sweep and nodes.buy and nodes.buy.Visible and not nodes.purchased then
			loops:Loop(function()
				task.wait((index - 1) * MOTION.SWEEP_STAGGER_SECONDS)
				while true do
					sweep.Offset = Vector2.new(-1, 0)
					loops:Tween(sweep, MOTION.SWEEP_SECONDS, QUAD, IN_OUT, { Offset = Vector2.new(1, 0) })
					task.wait(MOTION.SWEEP_PERIOD_SECONDS)
				end
			end)
		end
		if nodes.alert and nodes.alert.Visible then
			pulseAlert(nodes.alert)
		end
	end

	local function stopPage()
		loops:Stop()
		restoreAll()
		placeFeatured()
	end

	local function startPage()
		if not open then
			return
		end
		for index, nodes in visibleCards(currentTab) do
			animateCard(nodes, index, currentTab == "Featured")
		end
		local featuredAlert = find(tabButtons.Featured, "AlertF")
		if featuredAlert and featuredAlert.Visible then
			pulseAlert(featuredAlert)
		end
		if currentTab == "Codes" and redeemSweep then
			loops:Loop(function()
				while true do
					redeemSweep.Offset = Vector2.new(-1, 0)
					loops:Tween(redeemSweep, MOTION.SWEEP_SECONDS, QUAD, IN_OUT, { Offset = Vector2.new(1, 0) })
					task.wait(MOTION.SWEEP_PERIOD_SECONDS)
				end
			end)
		end
	end

	local view = {} :: View

	local function isVisibleTab(tab: string): boolean
		return model == nil or table.find(model.tabs, tab) ~= nil
	end

	function view.SetFit(_self: View, scale: number)
		local changed = math.abs(scale - fit) > UI.FIT_EPSILON
		fit = scale
		-- While open, ease to the new fit; a direct write fought the open tween, which then
		-- finished on the old size (QA hotfix 8).
		if open and changed then
			feedback:Tween(fitScale, UI.REFIT_SECONDS, QUAD, OUT, { Scale = scale })
		end
	end

	function view.GetTab(_self: View): string
		return currentTab
	end

	function view.IsOpen(_self: View): boolean
		return open
	end

	function view.SetTab(self: View, tab: string)
		if pages[tab] == nil or not isVisibleTab(tab) then
			tab = ShopConfig.TABS[1]
		end
		local changed = tab ~= currentTab
		currentTab = tab
		stopPage()
		for name, button in tabButtons do
			local selected = name == tab
			button:SetAttribute("Selected", selected)
			button.Image = find(button, if selected then "SelectedV" else "IdleV").Value
		end
		for name, page in pages do
			page.Visible = name == tab
		end
		title.Text = COPY.TITLES[tab] or string.upper(tab)
		if changed and open then
			local icon = find(tabButtons[tab], "Icon")
			local pop = icon and icon:FindFirstChild("PopScale")
			if pop and not loops:IsReduced() then
				pop.Scale = MOTION.TAB_ICON_POP_SCALE
				feedback:Tween(pop, MOTION.TAB_ICON_POP_SECONDS, BACK, OUT, { Scale = 1 })
			end
		end
		startPage()
	end

	function view.Open(self: View, tab: string)
		closeToken += 1
		open = true
		gui.Enabled = true
		dim.BackgroundTransparency = 1
		fitScale.Scale = fit * UI.OPEN_FROM_SCALE
		feedback:Tween(dim, UI.OPEN_SECONDS, QUAD, OUT, { BackgroundTransparency = UI.DIM_TRANSPARENCY })
		feedback:Tween(fitScale, UI.OPEN_SECONDS, BACK, OUT, { Scale = fit })
		currentTab = ""
		self:SetTab(tab)
	end

	function view.Close(_self: View, done: (() -> ())?)
		if not open then
			if done then
				done()
			end
			return
		end
		open = false
		stopPage()
		view:ClosePicker()
		closeToken += 1
		local token = closeToken
		feedback:Tween(dim, UI.CLOSE_SECONDS, QUAD, IN, { BackgroundTransparency = 1 })
		feedback:Tween(fitScale, UI.CLOSE_SECONDS, QUAD, IN, { Scale = fit * UI.OPEN_FROM_SCALE })
		local function finish()
			if closeToken == token then
				gui.Enabled = false
				fitScale.Scale = fit
			end
			if done then
				done()
			end
		end
		if feedback:IsReduced() then
			finish()
		else
			task.delay(UI.CLOSE_SECONDS, finish)
		end
	end

	local function renderList(
		cards: { Card },
		store: { [string]: CardNodes },
		template: any,
		onBuy: (string) -> (),
		fill: (CardNodes, Card) -> ()
	)
		local shown: { [string]: boolean } = {}
		for index, card in cards do
			local nodes = store[card.key]
			if nodes == nil then
				nodes = cloneCard(template, template.Parent, card.key, onBuy)
				store[card.key] = nodes
			end
			nodes.frame.LayoutOrder = index
			nodes.frame.Visible = true
			shown[card.key] = true
			if nodes.icon then
				nodes.icon.Image = card.icon
			end
			setBurst(nodes, card.burstText)
			setRibbon(nodes, card)
			setPrice(nodes, card.price)
			fill(nodes, card)
			setGift(nodes, card)
		end
		for key, nodes in store do
			if not shown[key] then
				nodes.frame.Visible = false
			end
		end
	end

	function view.Render(self: View, next: Model)
		local before = model
		model = next
		if not counting then
			coinsValue.Text = next.coinsText
		end
		luckyValue.Text = next.luckyText
		luckyH.Visible = not next.restricted
		for name, button in tabButtons do
			button.Visible = table.find(next.tabs, name) ~= nil
			local alert = find(button, "AlertF")
			if alert then
				alert.Visible = name == "Featured" and next.alerts.featured
			end
		end

		local starter = next.starter
		starterH.Visible = starter ~= nil
		if starter then
			starterNodes.icon.Image = starter.icon
			fillLines(starterLines, starterBig, nil, starter)
			setRibbon(starterNodes, starter)
			setPrice(starterNodes, starter.price)
			setGift(starterNodes, starter)
			starterNodes.purchased = starter.owned
		end
		if starterNodes.alert then
			starterNodes.alert.Visible = next.alerts.starter
		end

		local deal = next.deal
		dealH.Visible = deal ~= nil
		if deal then
			dealNodes.key = deal.key
			dealNodes.icon.Image = deal.icon
			fillLines(dealLines, dealBig, dealSmall, deal)
			setRibbon(dealNodes, deal)
			setPrice(dealNodes, deal.price)
			if dealNodes.buy then
				dealNodes.buy.Visible = not deal.bought
			end
			if boughtT then
				boughtT.Visible = deal.bought
				boughtT.Text = deal.boughtText
			end
			if timerH and timerT then
				timerH.Visible = not deal.bought
				timerT.Text = deal.timerText
				timerT.TextColor3 = if deal.urgent then UI.TIMER_URGENT_COLOR else UI.TIMER_COLOR
				-- 8: under an hour the timer pulses with each tick.
				if deal.urgent and open and currentTab == "Featured" and timerScale and not loops:IsReduced() then
					timerScale.Scale = MOTION.TIMER_PULSE_SCALE
					feedback:Tween(timerScale, MOTION.TIMER_PULSE_SECONDS, QUAD, OUT, { Scale = 1 })
				end
			end
		end
		if dealNodes.alert then
			dealNodes.alert.Visible = next.alerts.deal
		end
		if before == nil or (before.starter == nil) ~= (starter == nil) then
			placeFeatured()
		end

		renderList(next.coinPacks, coinCards, coinTemplate, callbacks.onBuyProduct, function(nodes, card)
			local amount = find(nodes.frame, "Body.AmountH.AmountT")
			local name = find(nodes.frame, "Body.NameT")
			if amount then
				amount.Text = card.amountText
			end
			if name then
				name.Text = card.nameText
			end
			setStyle(nodes, card.best)
		end)
		renderList(next.passes, passCards, passTemplate, callbacks.onBuyPass, function(nodes, card)
			local name, desc, owned =
				find(nodes.frame, "Body.NameT"), find(nodes.frame, "Body.DescT"), find(nodes.frame, "OwnedT")
			if name then
				name.Text = card.nameText
			end
			if desc then
				desc.Text = card.descText or ""
			end
			if nodes.buy then
				nodes.buy.Visible = not card.owned
			end
			if owned then
				owned.Visible = card.owned
			end
		end)
		renderList(next.luckyPacks, luckyCards, luckyTemplate, callbacks.onBuyProduct, function(nodes, card)
			local amount = find(nodes.frame, "Body.AmountT")
			if amount then
				amount.Text = card.amountText
			end
		end)
		if not oddsBuilt then
			oddsBuilt = true
			for index, row in next.odds do
				local line = chanceTemplate:Clone()
				line.Name = "Chance_" .. index
				line.LayoutOrder = index
				line.Visible = true
				find(line, "ClassNameT").Text = row.nameText
				find(line, "NormalT").Text = row.normalText
				find(line, "LuckyT").Text = row.luckyText
				line.Parent = chanceTemplate.Parent
			end
		end

		if not isVisibleTab(currentTab) then
			self:SetTab(ShopConfig.TABS[1])
		elseif open and before ~= nil then
			-- A card can appear or vanish (bought, price loaded): restart its loops.
			local function shape(value: Model?): string
				if value == nil then
					return ""
				end
				local parts = {
					tostring(value.starter ~= nil),
					tostring(value.starter ~= nil and value.starter.owned),
					tostring(value.deal ~= nil and value.deal.bought),
					tostring(value.alerts.featured),
					tostring(#value.coinPacks),
					tostring(#value.passes),
					tostring(#value.luckyPacks),
				}
				for _, card in value.passes do
					table.insert(parts, tostring(card.owned))
				end
				return table.concat(parts, ",")
			end
			if shape(before) ~= shape(next) then
				stopPage()
				startPage()
			end
		end
	end

	function view.ShowToast(_self: View, icon: string, text: string)
		toastToken += 1
		local token = toastToken
		if toastIcon then
			toastIcon.Image = icon
		end
		if toastText then
			toastText.Text = text
		end
		toast.Visible = true
		toastScale.Scale = if feedback:IsReduced() then 1 else UI.TOAST_POP_FROM_SCALE
		feedback:Tween(toastScale, UI.TOAST_FADE_SECONDS, BACK, OUT, { Scale = 1 })
		task.delay(UI.TOAST_SECONDS, function()
			if toastToken == token then
				toast.Visible = false
			end
		end)
	end

	function view.SetCodeResult(_self: View, text: string, ok: boolean)
		resultT.Text = text
		resultT.TextColor3 = if ok then UI.RESULT_OK_COLOR else UI.RESULT_BAD_COLOR
	end

	function view.ClearCode(_self: View)
		codeBox.Text = ""
	end

	local function showModelCoins(fallback: number)
		coinsValue.Text = if model then model.coinsText else ShopPresentation.FormatNumber(fallback)
	end

	-- Keeps the header on `value` while a purchase is delivered, so the new
	-- total can count up from it instead of jumping.
	function view.HoldCoins(_self: View, value: number)
		countToken += 1
		counting = true
		coinsValue.Text = ShopPresentation.FormatNumber(value)
	end

	function view.ReleaseCoins(_self: View)
		countToken += 1
		counting = false
		if model then
			coinsValue.Text = model.coinsText
		end
	end

	-- 10: the coin balance counts up and its icon pops.
	function view.CountUp(_self: View, from: number, to: number)
		countToken += 1
		local token = countToken
		if feedback:IsReduced() or not open then
			counting = false
			showModelCoins(to)
			return
		end
		counting = true
		counter.Value = from
		coinsValue.Text = ShopPresentation.FormatNumber(from)
		coinIconScale.Scale = MOTION.ICON_POP_SCALE
		feedback:Tween(coinIconScale, MOTION.ICON_POP_SECONDS, BACK, OUT, { Scale = 1 })
		feedback:Tween(counter, UI.COUNT_UP_SECONDS, QUAD, OUT, { Value = to })
		-- Finish on time whatever the tween's last step was.
		task.delay(UI.COUNT_UP_SECONDS, function()
			if countToken == token then
				counting = false
				showModelCoins(to)
			end
		end)
	end

	function view.PopLucky(_self: View)
		if feedback:IsReduced() or not open then
			return
		end
		luckyIconScale.Scale = MOTION.ICON_POP_SCALE
		feedback:Tween(luckyIconScale, MOTION.ICON_POP_SECONDS, BACK, OUT, { Scale = 1 })
	end

	function view.Destroy(_self: View)
		open = false
		loops:Stop()
		feedback:Stop()
		restoreAll()
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		counter:Destroy()
	end

	-- The gift picker (Figma "Gift picker"). Optional: a ShopUI built before
	-- gifting has no GiftH, and gifting then stays off.
	local giftH = find(shop, "GiftH")
	local giftF = find(giftH, "GiftF")
	local pickerClose = find(giftF, "CloseB")
	local pickerIcon = find(giftF, "ItemH.Icon")
	local pickerName = find(giftF, "ItemH.NameT")
	local pickerContents = find(giftF, "ItemH.ContentsT")
	local pickerList = find(giftF, "ListH")
	local playerTemplate = find(pickerList, "PlayerTemplateH")
	local pickerEmpty = find(giftF, "EmptyT")
	local pickerStatus = find(giftF, "StatusT")
	local confirmLine = find(giftF, "ConfirmH.LineH.T")
	local confirmRobux = find(giftF, "ConfirmH.LineH.Robux")
	local confirmPrice = find(giftF, "ConfirmH.LineH.PriceT")
	local sendB = find(giftF, "ConfirmH.SendB")
	local hasPicker = giftH ~= nil
		and pickerClose ~= nil
		and pickerList ~= nil
		and playerTemplate ~= nil
		and confirmLine ~= nil
		and sendB ~= nil
	local pickerRows: { [number]: any } = {}
	local pickerScale = if giftF then scaleOf(giftF, "PopScale") else nil
	local canSend = false
	if hasPicker then
		giftH.Visible = false
		playerTemplate.Visible = false
		pressable(sendB)
		pressable(pickerClose)
		connect(sendB.Activated, function()
			if pickerOpen and canSend then
				callbacks.onSendGift()
			end
		end)
		connect(pickerClose.Activated, function()
			if pickerOpen then
				callbacks.onClosePicker()
			end
		end)
	end

	function view.HasPicker(_self: View): boolean
		return hasPicker
	end

	function view.IsPickerOpen(_self: View): boolean
		return pickerOpen
	end

	function view.OpenPicker(_self: View, info: PickerInfo)
		if not hasPicker then
			return
		end
		pickerOpen = true
		if pickerIcon then
			pickerIcon.Image = info.icon
		end
		if pickerName then
			pickerName.Text = info.nameText
		end
		if pickerContents then
			pickerContents.Text = info.contentsText
		end
		if pickerStatus then
			pickerStatus.Text = ""
		end
		giftH.Visible = true
		if pickerScale then
			pickerScale.Scale = if feedback:IsReduced() then 1 else UI.OPEN_FROM_SCALE
			feedback:Tween(pickerScale, UI.OPEN_SECONDS, BACK, OUT, { Scale = 1 })
		end
	end

	function view.ClosePicker(_self: View)
		if not hasPicker then
			return
		end
		pickerOpen = false
		giftH.Visible = false
		for userId, row in pickerRows do
			row:Destroy()
			pickerRows[userId] = nil
		end
	end

	function view.SetPickerRows(_self: View, rows: { PickerRow })
		if not hasPicker then
			return
		end
		local shown: { [number]: boolean } = {}
		for index, data in rows do
			local row = pickerRows[data.userId]
			if row == nil then
				row = playerTemplate:Clone()
				row.Name = `Player_{data.userId}`
				row.Parent = pickerList
				pickerRows[data.userId] = row
				local userId = data.userId
				-- Not kept in `connections`: destroying the row disconnects it.
				row.Activated:Connect(function()
					if pickerOpen and row:GetAttribute("Pickable") == true then
						callbacks.onPickPlayer(userId)
					end
				end)
			end
			shown[data.userId] = true
			row.LayoutOrder = index
			row.Visible = true
			local art = find(row, `{data.state}V`) or find(row, "IdleV")
			if art then
				row.Image = art.Value
			end
			row:SetAttribute("Pickable", data.state ~= "Unavailable")
			local name, reason, headshot = find(row, "NameT"), find(row, "ReasonT"), find(row, "Headshot")
			if name then
				name.Text = data.name
				name.TextColor3 = if data.state == "Unavailable"
					then UI.PICKER_UNAVAILABLE_COLOR
					else UI.PICKER_NAME_COLOR
				name.Position = UDim2.fromOffset(
					name.Position.X.Offset,
					if data.reason then UI.PICKER_NAME_Y_WITH_REASON else UI.PICKER_NAME_Y
				)
			end
			if reason then
				reason.Visible = data.reason ~= nil
				reason.Text = data.reason or ""
			end
			if headshot then
				headshot.Image = data.headshot
			end
		end
		for userId, row in pickerRows do
			if not shown[userId] then
				row:Destroy()
				pickerRows[userId] = nil
			end
		end
		if pickerEmpty then
			pickerEmpty.Visible = #rows == 0
			pickerEmpty.Text = COPY.GIFT.EMPTY
		end
	end

	function view.SetPickerConfirm(_self: View, confirm: PickerConfirm)
		if not hasPicker then
			return
		end
		confirmLine.Text = confirm.lineText
		if confirmRobux then
			confirmRobux.Visible = confirm.priceText ~= nil
		end
		if confirmPrice then
			confirmPrice.Visible = confirm.priceText ~= nil
			confirmPrice.Text = confirm.priceText or ""
		end
		canSend = confirm.canSend
		sendB.Interactable = confirm.canSend
		sendB.BackgroundTransparency = if confirm.canSend then 0 else UI.GIFT_BUSY_TRANSPARENCY
	end

	function view.SetPickerStatus(_self: View, statusText: string)
		if pickerStatus then
			pickerStatus.Text = statusText
		end
	end

	-- Start closed on the first tab.
	gui.Enabled = false
	for name, page in pages do
		page.Visible = name == ShopConfig.TABS[1]
	end
	toast.Visible = false
	resultT.Text = ""
	return view
end

return table.freeze(ShopView)
