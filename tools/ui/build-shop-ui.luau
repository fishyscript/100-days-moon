--!strict
-- Builds StarterGui.ShopUI in the lobby place from the approved Figma draft
-- ("Lobby Shop (draft)", docs/specs/lobby-shop.md "UI handoff").
-- Run it through the Studio MCP's execute_luau in Edit mode. It replaces any
-- existing ShopUI and creates only GUI instances, never scripts.
--
-- Layout: ShopF is built at the 796 x 374 design size in offsets, matching the
-- Figma phone frame pixel for pixel. Its FitScale (UIScale) is set at runtime by
-- ShopController so the panel fills 94% of the safe area, at most 1400 wide.
-- Lists hold one hidden template each; the controller clones them.

local StarterGui = game:GetService("StarterGui")

local INTER = "rbxassetid://12187365364"
local A = {
	paper = "rbxassetid://139469860453206",
	arrows = "rbxassetid://83328097324165",
	rowIdle = "rbxassetid://75771690708665",
	rowSelected = "rbxassetid://120505663183853",
	rowGrey = "rbxassetid://123622544305852",
	buy = "rbxassetid://70650627845291",
	currency = "rbxassetid://71490030178067",
	toastBar = "rbxassetid://119395564621234",
	coin = "rbxassetid://122702067758564",
	plus = "rbxassetid://93700288202576",
	robux = "rbxassetid://86564482568056",
	lucky = "rbxassetid://131476459944018",
	star = "rbxassetid://106778681920590",
	crown = "rbxassetid://72080051492745",
	ticket = "rbxassetid://136206556053391",
	clock = "rbxassetid://126281429302338",
	burst = "rbxassetid://95126250815973",
	glint = "rbxassetid://119296172898183",
	rays = "rbxassetid://86719103207689",
	pattern = "rbxassetid://119525437042782",
	starterPack = "rbxassetid://113049775651254",
	dailyDeal = "rbxassetid://128092378212953",
	coinsPod = "rbxassetid://76551818692329",
	twoTimesCoins = "rbxassetid://76897957732290",
	lucky5 = "rbxassetid://73711962476448",
	-- The gift icon (assets/ui/icons/shop/png/Gift.png); ShopConfig.ART.GIFT.
	gift = "rbxassetid://119602194634605",
}
local C = {
	white = Color3.fromRGB(255, 255, 255),
	dark = Color3.fromHex("2D2D2C"),
	navy = Color3.fromHex("040435"),
	soft = Color3.fromHex("D7DBE3"),
	gold = Color3.fromHex("FFDE71"),
	okGreen = Color3.fromHex("1E8A1A"),
	alert = Color3.fromHex("FF3B3B"),
	ribbonRed = Color3.fromHex("E5243B"),
	ribbonGold = Color3.fromHex("FFD31F"),
	burstYellow = Color3.fromHex("FFD31F"),
	burstRed = Color3.fromHex("FF3B3B"),
}
local CARD = {
	normal = { Color3.fromHex("40444D"), Color3.fromHex("222429"), Color3.fromHex("C9CDD4") },
	green = { Color3.fromHex("2D6E54"), Color3.fromHex("143327"), Color3.fromHex("33F0A0") },
	gold = { Color3.fromHex("6E5828"), Color3.fromHex("2A2315"), Color3.fromHex("FFD21F") },
}
local WEIGHT = {
	Black = Enum.FontWeight.Heavy,
	ExtraBold = Enum.FontWeight.ExtraBold,
	SemiBold = Enum.FontWeight.SemiBold,
	Regular = Enum.FontWeight.Regular,
}

local function make(className: string, name: string, parent: Instance?, props: { [string]: any }?): any
	local instance: any = Instance.new(className)
	instance.Name = name
	if instance:IsA("GuiObject") then
		instance.BackgroundTransparency = 1
		instance.BorderSizePixel = 0
	end
	for key, value in props or {} do
		instance[key] = value
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

local function rect(x: number, y: number, w: number, h: number): { [string]: any }
	return { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h) }
end

local function with(base: { [string]: any }, extra: { [string]: any }?): { [string]: any }
	for key, value in extra or {} do
		base[key] = value
	end
	return base
end

local function frame(name: string, parent: Instance, x: number, y: number, w: number, h: number, props: any?): any
	return make("Frame", name, parent, with(rect(x, y, w, h), props))
end

local function image(
	name: string,
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	asset: string,
	props: any?
): any
	return make(
		"ImageLabel",
		name,
		parent,
		with(rect(x, y, w, h), with({ Image = asset, ScaleType = Enum.ScaleType.Fit }, props))
	)
end

local function text(
	name: string,
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	value: string,
	size: number,
	weight: string,
	color: Color3,
	align: string?,
	props: any?
): any
	return make(
		"TextLabel",
		name,
		parent,
		with(
			rect(x, y, w, h),
			with({
				Text = value,
				TextSize = size,
				FontFace = Font.new(INTER, WEIGHT[weight]),
				TextColor3 = color,
				TextXAlignment = if align == "L"
					then Enum.TextXAlignment.Left
					elseif align == "R" then Enum.TextXAlignment.Right
					else Enum.TextXAlignment.Center,
				TextYAlignment = Enum.TextYAlignment.Center,
				TextWrapped = string.find(value, "\n") ~= nil,
			}, props)
		)
	)
end

local function stroke(parent: Instance, color: Color3, thickness: number)
	make("UIStroke", "UIStroke", parent, {
		Color = color,
		Thickness = thickness,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

local function corner(parent: Instance, radius: number)
	make("UICorner", "UICorner", parent, { CornerRadius = UDim.new(0, radius) })
end

local function list(parent: Instance, direction: Enum.FillDirection, padding: number)
	make("UIListLayout", "UIListLayout", parent, {
		FillDirection = direction,
		Padding = UDim.new(0, padding),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
end

-- A white sweep band inside a button; ShopController tweens the gradient Offset.
local function sweep(button: Instance)
	local band = frame("Sweep", button, 0, 0, 0, 0, {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.white,
		ZIndex = 3,
	})
	make("UIGradient", "UIGradient", band, {
		Rotation = 70,
		-- At rest the band sits off the button; the sweep tween runs it -1 -> 1.
		Offset = Vector2.new(-1, 0),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.42, 1),
			NumberSequenceKeypoint.new(0.5, 0.6),
			NumberSequenceKeypoint.new(0.58, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})
end

local function buyButton(name: string, parent: Instance, x: number, y: number, w: number, h: number, price: string): any
	local button = make(
		"ImageButton",
		name,
		parent,
		with(rect(x, y, w, h), {
			Image = A.buy,
			ScaleType = Enum.ScaleType.Stretch,
			AutoButtonColor = false,
			ClipsDescendants = true,
		})
	)
	local groupWidth = 20 + 5 + 44
	local left = (w - groupWidth) / 2
	image("Robux", button, left, (h - 20) / 2, 20, 20, A.robux, { ZIndex = 2 })
	text("T", button, left + 25, (h - 21) / 2, 44, 21, price, 17, "Black", C.white, "L", { ZIndex = 2 })
	sweep(button)
	return button
end

-- The pink Gift button (docs/specs/lobby-shop-gifting.md, Figma Shop/GiftB):
-- a square icon button, or a wide one with a label.
local function giftButton(name: string, parent: Instance, x: number, y: number, w: number, label: string?): any
	local button = make(
		"TextButton",
		name,
		parent,
		with(rect(x, y, w, 44), {
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 0,
			BackgroundColor3 = C.white,
			ClipsDescendants = true,
		})
	)
	corner(button, 4)
	stroke(button, Color3.fromHex("2A0F22"), 2)
	make("UIGradient", "UIGradient", button, {
		Rotation = 90,
		Color = ColorSequence.new(Color3.fromHex("FF62C4"), Color3.fromHex("FF4F7A")),
	})
	if label then
		local iconSize = 24
		local labelWidth = if #label > 4 then 86 else 40
		local left = (w - (iconSize + 5 + labelWidth)) / 2
		image("Icon", button, left, 10, iconSize, iconSize, A.gift, { ZIndex = 2 })
		text("T", button, left + iconSize + 5, 11.5, labelWidth, 21, label, 15, "Black", C.white, "L", { ZIndex = 2 })
	else
		image("Icon", button, 8, 8, 28, 28, A.gift, { ZIndex = 2 })
	end
	sweep(button)
	return button
end

local function alert(parent: Instance, x: number, y: number, visible: boolean): any
	local badge = frame("AlertF", parent, x, y, 22, 22, {
		BackgroundTransparency = 0,
		BackgroundColor3 = C.alert,
		Visible = visible,
		ZIndex = 6,
	})
	corner(badge, 11)
	stroke(badge, C.navy, 2)
	text("T", badge, 0, 2, 22, 18, "!", 15, "Black", C.white, nil, { ZIndex = 7 })
	frame("Gloss", badge, 5, 4, 8, 4, { BackgroundTransparency = 0.5, BackgroundColor3 = C.white, ZIndex = 7 })
	corner(badge:FindFirstChild("Gloss") :: Instance, 4)
	return badge
end

local function ribbon(parent: Instance, value: string, gold: boolean, visible: boolean): any
	local tag = make("Frame", "RibbonH", parent, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, -10),
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0,
		BackgroundColor3 = if gold then C.ribbonGold else C.ribbonRed,
		Visible = visible,
		ZIndex = 5,
	})
	corner(tag, 4)
	stroke(tag, C.navy, 2)
	make("UIPadding", "UIPadding", tag, { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) })
	make("TextLabel", "T", tag, {
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		Text = value,
		TextSize = 10,
		FontFace = Font.new(INTER, Enum.FontWeight.Heavy),
		TextColor3 = if gold then C.navy else C.white,
		ZIndex = 6,
	})
	return tag
end

local function burst(
	parent: Instance,
	x: number,
	y: number,
	size: number,
	value: string,
	red: boolean,
	fontSize: number
): any
	local holder = image("BurstH", parent, x, y, size, size, A.burst, {
		ImageColor3 = if red then C.burstRed else C.burstYellow,
		Rotation = -12,
		ZIndex = 5,
	})
	text(
		"T",
		holder,
		size * 0.08,
		size * 0.24,
		size * 0.84,
		size * 0.52,
		value,
		fontSize,
		"Black",
		if red then C.white else C.ribbonRed,
		nil,
		{
			ZIndex = 6,
			LineHeight = 0.95,
			TextWrapped = false,
		}
	)
	return holder
end

-- Glint positions are fractions of the icon box, as in the Figma draft.
local function glints(parent: Instance, x: number, y: number, size: number): any
	local holder = frame("GlintH", parent, x, y, size, size, { ZIndex = 4 })
	for index, spot in { { -0.04, 0.04, 0.2 }, { 0.82, 0.66, 0.14 }, { 0.5, -0.06, 0.1 } } do
		local s = size * spot[3]
		image(`Glint{index}`, holder, size * spot[1], size * spot[2], s, s, A.glint, { ZIndex = 4 })
	end
	return holder
end

-- Card background: gradient, star pattern, shine bands, optional rays, icon shadow.
local function card(
	name: string,
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	style: { Color3 },
	iconX: number,
	iconY: number,
	iconSize: number,
	raysSize: number?
): any
	local box = frame(name, parent, x, y, w, h, { BackgroundTransparency = 0, BackgroundColor3 = C.white })
	corner(box, 4)
	stroke(box, style[3], 2)
	make("UIGradient", "UIGradient", box, { Rotation = 90, Color = ColorSequence.new(style[1], style[2]) })
	local back = frame("BackH", box, 0, 0, w, h, { ClipsDescendants = true, ZIndex = 1 })
	corner(back, 4)
	if raysSize then
		image(
			"Rays",
			back,
			iconX + iconSize / 2 - raysSize / 2,
			iconY + iconSize / 2 - raysSize / 2,
			raysSize,
			raysSize,
			A.rays,
			{
				ImageTransparency = 0.6,
			}
		)
	end
	image("Pattern", back, 0, 0, w, h, A.pattern, {
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(102, 102),
		ImageTransparency = 0.84,
	})
	local shine = frame("Shine", back, 0, 0, w, h, { BackgroundTransparency = 0, BackgroundColor3 = C.white })
	make("UIGradient", "UIGradient", shine, {
		Rotation = -62,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.36, 1),
			NumberSequenceKeypoint.new(0.37, 0.94),
			NumberSequenceKeypoint.new(0.52, 0.94),
			NumberSequenceKeypoint.new(0.53, 1),
			NumberSequenceKeypoint.new(0.6, 1),
			NumberSequenceKeypoint.new(0.61, 0.94),
			NumberSequenceKeypoint.new(0.65, 0.94),
			NumberSequenceKeypoint.new(0.66, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})
	local shadowWidth = iconSize * 0.7
	local shadow = frame(
		"Shadow",
		back,
		iconX + (iconSize - shadowWidth) / 2,
		iconY + iconSize - shadowWidth * 0.1,
		shadowWidth,
		shadowWidth * 0.16,
		{
			BackgroundTransparency = 0.72,
			BackgroundColor3 = Color3.new(0, 0, 0),
		}
	)
	corner(shadow, 100)
	return box
end

local function contentLine(parent: Instance, index: number, bullet: string, value: string, small: boolean)
	local height = if small then 28 else 20
	local line = frame("LineH", parent, 0, 0, 160, height, { LayoutOrder = index })
	if small then
		image("Bullet", line, 0, 0, 13, 13, bullet)
		text("T", line, 19, 0, 140, 28, value, 11, "SemiBold", C.soft, "L", { TextWrapped = true, LineHeight = 1.15 })
	else
		image("Bullet", line, 0, 1, 18, 18, bullet)
		text("T", line, 24, 0, 136, 20, value, 15, "Black", C.white, "L")
	end
	return line
end

local function build(): ScreenGui
	local old = StarterGui:FindFirstChild("ShopUI")
	if old then
		old:Destroy()
	end
	local gui = make("ScreenGui", "ShopUI", nil, {
		Enabled = false,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 30,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		ClipToDeviceSafeArea = false,
	})
	-- Dims the lobby behind the shop, past the safe-area insets.
	frame("DimF", gui, -400, -400, 0, 0, {
		Size = UDim2.new(1, 800, 1, 800),
		BackgroundTransparency = 0.5,
		BackgroundColor3 = Color3.new(0, 0, 0),
		Active = true,
	})
	local shop = make("Frame", "ShopF", gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(796, 374),
	})
	make("UIScale", "FitScale", shop, { Scale = 1 })

	-- Coins and Lucky counts over the world, top right.
	local currency = frame("CurrencyH", shop, 558, 2, 230, 26)
	local coins = image("CoinsH", currency, 0, 0, 124, 26, A.currency, { ScaleType = Enum.ScaleType.Stretch })
	text("CoinsValueT", coins, 6, 0, 90, 26, "0", 14, "Black", C.white, "R")
	image("Icon", coins, 100, -2, 30, 30, A.coin, { ZIndex = 2 })
	-- A transparent 44 px tap area (mobile) around the 15 px plus icon.
	local plus = make(
		"TextButton",
		"PlusB",
		coins,
		with(rect(102.5, -0.5, 44, 44), { Text = "", AutoButtonColor = false, ZIndex = 3 })
	)
	image("Icon", plus, 14.5, 14.5, 15, 15, A.plus, { ZIndex = 3 })
	local lucky = image("LuckyH", currency, 146, 0, 84, 26, A.currency, { ScaleType = Enum.ScaleType.Stretch })
	text("LuckyValueT", lucky, 6, 0, 50, 26, "0", 14, "Black", C.white, "R")
	image("Icon", lucky, 60, -2, 30, 30, A.lucky, { ZIndex = 2 })

	-- Left panel: tabs.
	local tabsF = frame("TabsF", shop, 0, 36, 176, 338)
	local tabsHolder = image("Holder", tabsF, 0, 0, 176, 338, A.paper, { ScaleType = Enum.ScaleType.Stretch })
	local tabsTop = frame("Top", tabsHolder, 0, 6, 176, 54)
	image("Arrows", tabsTop, 13, 9, 150, 21, A.arrows, { ScaleType = Enum.ScaleType.Stretch })
	text("T", tabsTop, 0, 2, 176, 29, "Shop", 24, "Black", C.dark)
	text("T2", tabsTop, 0, 34, 176, 13, "Pick a Section", 11, "Regular", C.dark)
	local tabsH = frame("TabsH", tabsHolder, 12, 68, 152, 236)
	list(tabsH, Enum.FillDirection.Vertical, 4)
	for index, tab in
		{
			{ "FeaturedB", "Featured", A.star },
			{ "CoinsB", "Coins", A.coin },
			{ "PassesB", "Passes", A.crown },
			{ "LuckyB", "Lucky", A.lucky },
			{ "CodesB", "Codes", A.ticket },
		}
	do
		local button = make(
			"ImageButton",
			tab[1],
			tabsH,
			with(rect(0, 0, 152, 44), {
				Image = if index == 1 then A.rowSelected else A.rowIdle,
				ScaleType = Enum.ScaleType.Stretch,
				AutoButtonColor = false,
				LayoutOrder = index,
			})
		)
		button:SetAttribute("Selected", index == 1)
		make("StringValue", "IdleV", button, { Value = A.rowIdle })
		make("StringValue", "SelectedV", button, { Value = A.rowSelected })
		image("Icon", button, 10, 7, 30, 30, tab[3])
		text("T", button, 48, 13, 96, 18, tab[2], 15, "Black", C.dark, "L")
		alert(button, 136, -7, false)
	end

	-- Right panel: title, close button, pages.
	local pageF = frame("PageF", shop, 186, 36, 610, 338)
	local pageHolder = image("Holder", pageF, 0, 0, 610, 338, A.paper, { ScaleType = Enum.ScaleType.Stretch })
	local pageTop = frame("Top", pageHolder, 0, 6, 610, 44)
	image("Arrows", pageTop, 180, 8, 250, 28, A.arrows, { ScaleType = Enum.ScaleType.Stretch })
	text("T", pageTop, 0, 6, 610, 27, "FEATURED", 22, "Black", C.dark)
	local close =
		make("TextButton", "CloseB", pageHolder, with(rect(562, 4, 44, 44), { Text = "", AutoButtonColor = false }))
	local box =
		frame("Box", close, 6, 6, 32, 32, { BackgroundTransparency = 0, BackgroundColor3 = Color3.fromHex("4A1D24") })
	corner(box, 4)
	stroke(box, Color3.fromHex("E5304A"), 2)
	text("T", box, 0, 7.5, 32, 17, "X", 14, "Black", C.white)
	local pages = frame("PagesH", pageHolder, 16, 62, 578, 262)

	-- Featured: Starter Pack and Daily Deal.
	local featured = frame("FeaturedF", pages, 0, 0, 578, 262)
	local starter = card("StarterH", featured, 0, 10, 283, 252, CARD.green, 18.5, 65.5, 96, 200)
	text("NameT", frame("HeadH", starter, 75.5, 12, 132, 21), 0, 0, 132, 21, "STARTER PACK", 17, "Black", C.white)
	local starterMid = frame("MidH", starter, 18.5, 65.5, 246, 96)
	image("Icon", starterMid, 0, 0, 96, 96, A.starterPack, { ZIndex = 3 })
	local starterContents = frame("ContentsH", frame("TextH", starterMid, 108, 24.5, 160, 47), 0, 0, 160, 47)
	list(starterContents, Enum.FillDirection.Vertical, 7)
	contentLine(starterContents, 1, A.coin, "750 Coins", false)
	contentLine(starterContents, 2, A.lucky, "3 Lucky Rerolls", false)
	buyButton("BuyB", starter, 41.5, 194, 150, 44, "99")
	giftButton("GiftB", starter, 197.5, 194, 44)
	glints(starter, 18.5, 65.5, 96)
	ribbon(starter, "ONE TIME ONLY", false, true)
	alert(starter, 268, -8, true)

	local deal = card("DealH", featured, 295, 10, 283, 252, CARD.gold, 29.5, 77, 96, 200)
	local dealHead = frame("HeadH", deal, 83.5, 12, 116, 44)
	text("NameT", dealHead, 0, 0, 116, 21, "DAILY DEAL", 17, "Black", C.white)
	local timer = frame("TimerH", dealHead, 0, 23, 116, 21, {
		BackgroundTransparency = 0.65,
		BackgroundColor3 = Color3.new(0, 0, 0),
	})
	corner(timer, 10)
	image("Icon", timer, 6, 3, 15, 15, A.clock)
	text("TimerT", timer, 25, 4, 86, 13, "Ends in 5h 12m", 11, "ExtraBold", C.gold, "L")
	local dealMid = frame("MidH", deal, 29.5, 77, 224, 96)
	image("Icon", dealMid, 0, 0, 96, 96, A.dailyDeal, { ZIndex = 3 })
	local dealContents = frame("ContentsH", frame("TextH", dealMid, 108, 20.5, 140, 55), 0, 0, 140, 55)
	list(dealContents, Enum.FillDirection.Vertical, 7)
	contentLine(dealContents, 1, A.coin, "300 Coins", false)
	contentLine(dealContents, 2, A.star, "Usually 125 Coins\nfor the same price", true)
	buyButton("BuyB", deal, 56.5, 194, 170, 44, "49")
	text(
		"BoughtT",
		deal,
		20,
		205,
		243,
		22,
		"BOUGHT · NEW DEAL IN 5H 12M",
		12,
		"ExtraBold",
		C.gold,
		nil,
		{ Visible = false }
	)
	glints(deal, 29.5, 77, 96)
	ribbon(deal, "NEW TODAY!", true, true)
	alert(deal, 268, -8, true)

	-- Coin packs: one hidden template, cloned per pack.
	local coinsF = frame("CoinsF", pages, 0, 0, 578, 262, { Visible = false })
	list(coinsF, Enum.FillDirection.Horizontal, 9.5)
	make("UIPadding", "UIPadding", coinsF, { PaddingTop = UDim.new(0, 12) })
	local coinItem = card("ItemTemplateH", coinsF, 0, 0, 108, 250, CARD.normal, 16, 34, 76, 140)
	coinItem.Visible = false
	coinItem:FindFirstChild("BackH"):FindFirstChild("Rays").Visible = false
	local coinBody = frame("Body", coinItem, 16, 12, 76, 127)
	text("NameT", coinBody, -6, 0, 88, 16, "Cargo Pod", 13, "Black", C.white)
	image("Icon", coinBody, 0, 22, 76, 76, A.coinsPod, { ZIndex = 3 })
	local amount = frame("AmountH", coinBody, 0, 104, 76, 23)
	image("Coin", amount, 4, 1.5, 20, 20, A.coin)
	text("AmountT", amount, 28, 0, 48, 23, "750", 19, "Black", C.white, "L")
	buyButton("BuyB", coinItem, 8, 146, 92, 44, "249")
	giftButton("GiftB", coinItem, 8, 196, 92, "GIFT")
	glints(coinItem, 16, 34, 76)
	burst(coinItem, 52, 24, 54, "+20%", false, 9.5)
	ribbon(coinItem, "POPULAR", false, false)

	-- Game passes.
	local passesF = frame("PassesF", pages, 0, 0, 578, 262, { Visible = false })
	list(passesF, Enum.FillDirection.Horizontal, 10)
	make("UIPadding", "UIPadding", passesF, { PaddingTop = UDim.new(0, 6) })
	local passItem = card("PassTemplateH", passesF, 0, 0, 186, 250, CARD.normal, 51, 12, 84)
	passItem.Visible = false
	local passBody = frame("Body", passItem, 11, 12, 164, 154)
	image("Icon", passBody, 40, 0, 84, 84, A.twoTimesCoins, { ZIndex = 3 })
	text("NameT", passBody, 0, 90, 164, 19, "2x Coins", 16, "Black", C.white)
	text(
		"DescT",
		passBody,
		0,
		115,
		164,
		39,
		"Doubles the coins you earn in runs from rescues and supply caches.",
		11,
		"SemiBold",
		C.soft,
		nil,
		{
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
		}
	)
	buyButton("BuyB", passItem, 18, 194, 100, 44, "349")
	local owned = image("OwnedT", passItem, 18, 194, 100, 44, "rbxassetid://85291385908161", {
		ScaleType = Enum.ScaleType.Stretch,
		Visible = false,
	})
	text("T", owned, 0, 11.5, 100, 21, "OWNED", 15, "Black", C.white)
	giftButton("GiftB", passItem, 124, 194, 44)
	glints(passItem, 51, 12, 84)
	ribbon(passItem, "POPULAR", false, false)

	-- Lucky Rerolls and the odds table.
	local luckyF = frame("LuckyF", pages, 0, 0, 578, 262, { Visible = false })
	text(
		"InfoT",
		luckyF,
		0,
		0,
		400,
		15,
		"A Lucky Reroll re-rolls today's class stock with better odds.",
		12,
		"SemiBold",
		C.dark,
		"L"
	)
	local row = frame("RowH", luckyF, 0, 21, 572, 240)
	local luckyItems = frame("ItemsHolder", row, 0, 0, 364, 240)
	list(luckyItems, Enum.FillDirection.Horizontal, 8)
	local luckyItem = card("LuckyTemplateH", luckyItems, 0, 0, 116, 240, CARD.normal, 18, 12, 80)
	luckyItem.Visible = false
	local luckyBody = frame("Body", luckyItem, 18, 12, 80, 110)
	image("Icon", luckyBody, 0, 0, 80, 80, A.lucky5, { ZIndex = 3 })
	text("AmountT", luckyBody, 0, 86, 80, 24, "x5", 20, "Black", C.white)
	buyButton("BuyB", luckyItem, 8, 136, 100, 44, "119")
	giftButton("GiftB", luckyItem, 8, 186, 100, "GIFT")
	glints(luckyItem, 18, 12, 80)
	burst(luckyItem, 62, 2, 54, "18%\nOFF", false, 9.5)
	local odds = frame("OddsH", row, 374, 0, 198, 240)
	list(odds, Enum.FillDirection.Vertical, 4)
	local head = frame("HeadH", odds, 0, 0, 198, 20, { LayoutOrder = 0 })
	text("T", head, 8, 2, 86, 16, "ODDS", 13, "Black", C.dark, "L")
	text("NormalT", head, 98, 3, 44, 14, "Normal", 10, "ExtraBold", C.dark, "R")
	text("LuckyT", head, 146, 3, 44, 14, "Lucky", 10, "ExtraBold", C.dark, "R")
	local chance = image("ChanceTemplateH", odds, 0, 0, 198, 26, A.rowGrey, {
		ScaleType = Enum.ScaleType.Stretch,
		Visible = false,
		LayoutOrder = 1,
	})
	text("ClassNameT", chance, 8, 6.5, 86, 13, "Salvager", 11, "SemiBold", C.dark, "L")
	text("NormalT", chance, 98, 5, 44, 16, "50%", 11, "SemiBold", C.dark, "R")
	text("LuckyT", chance, 146, 5, 44, 16, "90%", 11, "ExtraBold", C.okGreen, "R")
	text(
		"NoteT",
		odds,
		0,
		0,
		198,
		12,
		"Chance each class is in stock today",
		10,
		"SemiBold",
		C.dark,
		"L",
		{ LayoutOrder = 99 }
	)

	-- Codes.
	local codesF = frame("CodesF", pages, 0, 0, 578, 262, { Visible = false })
	image("Icon", codesF, 257, 31.5, 64, 64, A.ticket)
	text("TitleT", codesF, 0, 105.5, 578, 22, "Redeem a Code", 18, "Black", C.dark)
	local input = frame("InputH", codesF, 84, 137.5, 410, 42)
	local codeFrame = frame("CodeFrame", input, 0, 0, 280, 42, {
		BackgroundTransparency = 0,
		BackgroundColor3 = Color3.fromHex("2E3036"),
	})
	corner(codeFrame, 4)
	stroke(codeFrame, Color3.fromHex("C9CDD4"), 2)
	make(
		"TextBox",
		"CodeBox",
		codeFrame,
		with(rect(14, 0, 256, 42), {
			Text = "",
			PlaceholderText = "Enter code",
			PlaceholderColor3 = Color3.fromHex("8A8F99"),
			TextSize = 16,
			FontFace = Font.new(INTER, Enum.FontWeight.Heavy),
			TextColor3 = C.white,
			TextXAlignment = Enum.TextXAlignment.Left,
			ClearTextOnFocus = false,
		})
	)
	local redeem = buyButton("RedeemB", input, 290, 0, 120, 42, "REDEEM")
	local redeemRobux = redeem:FindFirstChild("Robux") :: GuiObject
	redeemRobux.Visible = false
	local redeemText = redeem:FindFirstChild("T") :: TextLabel
	redeemText.Position = UDim2.fromOffset(0, 10.5)
	redeemText.Size = UDim2.fromOffset(120, 21)
	redeemText.TextXAlignment = Enum.TextXAlignment.Center
	text("ResultT", codesF, 0, 189.5, 578, 18, "", 15, "ExtraBold", C.okGreen)
	text("HintT", codesF, 0, 217.5, 578, 13, "Find codes on our socials and in update notes.", 11, "Regular", C.dark)

	-- Grant and code results, top centre over the world.
	local toast = image("ToastH", shop, 293, -6, 210, 40, A.toastBar, {
		ScaleType = Enum.ScaleType.Stretch,
		Visible = false,
		ZIndex = 10,
	})
	image("Icon", toast, 35.5, 4, 32, 32, A.coin, { ZIndex = 11 })
	text("T", toast, 75.5, 9.5, 130, 21, "+750 Coins", 17, "Black", C.white, "L", { ZIndex = 11 })

	-- The gift picker (Figma "Phone 844×390 · Gift picker"): GiftH holds the dim
	-- and the GiftF panel, so one Visible shows both. Above the pages, under ToastH.
	local giftH = frame("GiftH", shop, 0, 0, 796, 374, { Visible = false, ZIndex = 8 })
	frame("GiftDimF", giftH, -400, -400, 0, 0, {
		Size = UDim2.new(1, 800, 1, 800),
		BackgroundTransparency = 0.45,
		BackgroundColor3 = Color3.new(0, 0, 0),
		Active = true,
		ZIndex = 8,
	})
	local giftF = image("GiftF", giftH, 188, 11, 420, 352, A.paper, { ScaleType = Enum.ScaleType.Stretch, ZIndex = 9 })
	local giftTop = frame("Top", giftF, 0, 6, 420, 40, { ZIndex = 9 })
	image("Arrows", giftTop, 95, 7, 230, 26, A.arrows, { ScaleType = Enum.ScaleType.Stretch, ZIndex = 9 })
	text("T", giftTop, 0, 6, 420, 27, "SEND A GIFT", 20, "Black", C.dark, nil, { ZIndex = 10 })
	local giftClose = make(
		"TextButton",
		"CloseB",
		giftF,
		with(rect(372, 4, 44, 44), { Text = "", AutoButtonColor = false, ZIndex = 10 })
	)
	local giftCloseBox = frame("Box", giftClose, 6, 6, 32, 32, {
		BackgroundTransparency = 0,
		BackgroundColor3 = Color3.fromHex("4A1D24"),
		ZIndex = 10,
	})
	corner(giftCloseBox, 4)
	stroke(giftCloseBox, Color3.fromHex("E5304A"), 2)
	text("T", giftCloseBox, 0, 7.5, 32, 17, "X", 14, "Black", C.white, nil, { ZIndex = 10 })
	local item = frame("ItemH", giftF, 24, 74, 372, 40, { ZIndex = 9 })
	image("Icon", item, 0, 0, 40, 40, A.coinsPod, { ZIndex = 10 })
	text("NameT", item, 48, 3, 320, 19, "Cargo Pod", 15, "Black", C.dark, "L", { ZIndex = 10 })
	text(
		"ContentsT",
		item,
		48,
		22,
		320,
		15,
		"750 Coins",
		12,
		"SemiBold",
		Color3.fromHex("55585F"),
		"L",
		{ ZIndex = 10 }
	)
	local playerList = make(
		"ScrollingFrame",
		"ListH",
		giftF,
		with(rect(24, 122, 372, 150), {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = C.dark,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ZIndex = 9,
		})
	)
	list(playerList, Enum.FillDirection.Vertical, 6)
	local playerRow = make(
		"ImageButton",
		"PlayerTemplateH",
		playerList,
		with(rect(0, 0, 366, 44), {
			Image = A.rowIdle,
			ScaleType = Enum.ScaleType.Stretch,
			AutoButtonColor = false,
			Visible = false,
			ZIndex = 10,
		})
	)
	make("StringValue", "IdleV", playerRow, { Value = A.rowIdle })
	make("StringValue", "SelectedV", playerRow, { Value = A.rowSelected })
	make("StringValue", "UnavailableV", playerRow, { Value = A.rowGrey })
	local headshot = image("Headshot", playerRow, 8, 6, 32, 32, "", {
		BackgroundTransparency = 0,
		BackgroundColor3 = Color3.fromHex("C9CDD4"),
		ZIndex = 11,
	})
	make("UICorner", "UICorner", headshot, { CornerRadius = UDim.new(1, 0) })
	stroke(headshot, C.navy, 2)
	text("NameT", playerRow, 50, 13, 300, 18, "Player", 14, "Black", C.dark, "L", { ZIndex = 11 })
	text("ReasonT", playerRow, 50, 27, 300, 13, "", 10, "SemiBold", Color3.fromHex("6B6F78"), "L", {
		Visible = false,
		ZIndex = 11,
	})
	text("EmptyT", giftF, 24, 160, 372, 40, "Invite friends to send them gifts", 14, "ExtraBold", C.dark, nil, {
		Visible = false,
		ZIndex = 10,
	})
	text("StatusT", giftF, 24, 270, 372, 16, "", 12, "ExtraBold", Color3.fromHex("C0392B"), nil, { ZIndex = 10 })
	local confirm = frame("ConfirmH", giftF, 24, 288, 372, 44, { ZIndex = 9 })
	local line = frame("LineH", confirm, 0, 0, 216, 44, { ZIndex = 9 })
	make("UIListLayout", "UIListLayout", line, {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	})
	local confirmText = text("T", line, 0, 0, 0, 18, "Pick who gets it", 14, "ExtraBold", C.dark, "L", {
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.AtEnd,
		LayoutOrder = 1,
		ZIndex = 10,
	})
	-- A long display name is cut, so the line never runs under SEND GIFT.
	make("UISizeConstraint", "UISizeConstraint", confirmText, { MaxSize = Vector2.new(150, 18) })
	image("Robux", line, 0, 0, 20, 20, A.robux, { LayoutOrder = 2, ZIndex = 10 })
	text("PriceT", line, 0, 0, 0, 20, "249", 16, "Black", C.dark, "L", {
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 3,
		ZIndex = 10,
	})
	local send = giftButton("SendB", confirm, 222, 0, 150, "SEND GIFT")
	send.ZIndex = 10

	gui.Parent = StarterGui
	return gui
end

-- "X gifted you" notices (Figma "Gift received (shop closed)"): their own
-- ScreenGui, so they show with the shop closed.
local function buildNotice(): ScreenGui
	local old = StarterGui:FindFirstChild("ShopNoticeUI")
	if old then
		old:Destroy()
	end
	local gui = make("ScreenGui", "ShopNoticeUI", nil, {
		Enabled = true,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 31,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
	})
	local notice = make("ImageLabel", "NoticeH", gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(340, 46),
		Image = A.toastBar,
		ScaleType = Enum.ScaleType.Stretch,
		Visible = false,
	})
	make("UIScale", "PopScale", notice, { Scale = 1 })
	image("Icon", notice, 18, 8, 30, 30, A.gift)
	text("T", notice, 56, 12.5, 270, 21, "Alex gifted you 750 Coins!", 15, "Black", C.white, "L", {
		TextScaled = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	gui.Parent = StarterGui
	return gui
end

local gui = build()
local notice = buildNotice()
return `ShopUI built: {#gui:GetDescendants()} descendants; ShopNoticeUI {#notice:GetDescendants()}`
