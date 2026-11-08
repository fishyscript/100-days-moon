--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local ClassMenuReveal = require(script.Parent.ClassMenuReveal)

type Config = typeof(require(ReplicatedStorage.Shared.Config.ClassMenuConfig))
type ShopSnapshot = typeof(require(script.Parent.Parent.Controllers.ClassShopController).GetSnapshot())
export type View = {
	GetReveal: (self: View) -> ClassMenuReveal.Reveal,
	SetInteractive: (self: View, enabled: boolean) -> (),
	SetClass: (self: View, id: string) -> boolean,
	SetShopSnapshot: (self: View, snapshot: ShopSnapshot) -> (),
	IsOddsOpen: (self: View) -> boolean,
	CloseOdds: (self: View) -> boolean,
	IsPreviewPoint: (self: View, point: Vector2) -> boolean,
	Destroy: (self: View) -> (),
}
local ClassMenuView = {}
local function node(parent: Instance, name: string): any
	local child = parent:FindFirstChild(name)
	assert(child, `[ClassMenuView] Missing authored node {parent:GetFullName()}.{name}`)
	return child
end
local function firstTemplate(parent: Instance, name: string): GuiObject
	local first: GuiObject? = nil
	for _, child in parent:GetChildren() do
		if child.Name == name and child:IsA("GuiObject") then
			first = first or child
			child.Visible = false
		end
	end
	assert(first, `[ClassMenuView] Missing authored template {name}`)
	return first
end
local function textClone(source: TextLabel, name: string, parent: Instance): TextLabel
	local copy = source:Clone()
	copy.Name = name
	-- A cloned label must not bring another owner's constraints or decorative children.
	for _, child in copy:GetChildren() do
		child:Destroy()
	end
	copy.BackgroundTransparency = 1
	copy.Parent = parent
	return copy
end
local function contains(values: { string }, id: string): boolean
	return table.find(values, id) ~= nil
end
local function visible(instance: GuiObject): boolean
	local ancestor: Instance? = instance
	while ancestor do
		if ancestor:IsA("GuiObject") and not ancestor.Visible then
			return false
		end
		if ancestor:IsA("ScreenGui") then
			return ancestor.Enabled
		end
		ancestor = ancestor.Parent
	end
	return false
end
local function over(instance: GuiObject, point: Vector2): boolean
	local origin, size = instance.AbsolutePosition, instance.AbsoluteSize
	return visible(instance)
		and point.X >= origin.X
		and point.Y >= origin.Y
		and point.X <= origin.X + size.X
		and point.Y <= origin.Y + size.Y
end
function ClassMenuView.new(
	gui: ScreenGui,
	config: Config,
	onClose: () -> (),
	onAction: (string) -> (),
	onReroll: (boolean) -> (),
	-- Opens the lobby shop on a page ("Coins", "Lucky"); false when there's no
	-- shop to open. Nil in tests that don't care.
	onOpenShop: ((string) -> boolean)?
): View
	assert(gui:IsA("ScreenGui"), "[ClassMenuView] ClassUI must be a ScreenGui")
	assert(
		gui.Parent == Players.LocalPlayer:FindFirstChild("PlayerGui"),
		"[ClassMenuView] Bind only the PlayerGui copy"
	)
	local classes = node(gui, "ClassesF")
	local perks = node(gui, "PerksF")
	local odds = node(gui, "OddsF")
	local currency = node(gui, "CurrencyH")
	local bottom = node(gui, "BottomButtons")
	local info = node(gui, "TopInfoH")
	local motion = ClassMenuReveal.new(gui, config)
	motion:SetReducedMotion(Players.LocalPlayer:GetAttribute("ReducedHudMotion") == true)
	local classHolder = node(classes, "Holder")
	local list = node(node(classHolder, "ItemsHolder"), "ScrollingFrame")
	local perkList = node(node(node(perks, "Holder"), "ItemsHolder"), "ScrollingFrame")
	local oddsHolder = node(odds, "Holder")
	local oddsList = node(oddsHolder, "ScrollingFrame")
	local classTemplate = firstTemplate(list, "ClassTemp")
	local oddsTemplate = firstTemplate(oddsList, "ChanceH")
	local plusTemplate = firstTemplate(perkList, "PlusH")
	local minusTemplate = firstTemplate(perkList, "MinH")
	local buy: ImageButton = node(bottom, "BuyB")
	local back: ImageButton = node(bottom, "BackB")
	local rollButtons = node(classHolder, "RollButtons")
	local normal: ImageButton = node(rollButtons, "RerollB")
	local lucky: ImageButton = node(rollButtons, "LuckyRerollB")
	local oddsButton: ImageButton = node(classHolder, "OddsB")
	local icon: ImageButton = node(node(currency, "Holder"), "IconB")
	local balance: TextLabel = node(node(currency, "Holder"), "CoinsValueT")
	local description: TextLabel = node(node(node(perks, "Holder"), "Top"), "T2")
	local countdown = textClone(node(oddsButton, "T"), "StockCountdown", gui)
	countdown.AnchorPoint = Vector2.new(0.5, 0)
	countdown.Size = config.UI.COUNTDOWN_SIZE
	local status = textClone(node(buy, "T"), "ActionStatus", gui)
	status.AnchorPoint = Vector2.new(0.5, 0)
	status.Size = config.UI.STATUS_SIZE
	status.Text = ""
	local created: { Instance } = { countdown, status }
	local connections: { RBXScriptConnection } = {}
	local classRows: { [string]: any } = {}
	local perkRows: { GuiObject } = {}
	local selected = config.DEFAULT_CLASS_ID
	local interactive, destroyed, explicit, receivedReady = false, false, false, false
	local shop: ShopSnapshot? = nil
	local lastResult = 0
	local hasSnapshot = false
	local oddsOpen = false
	local detailsPending = false
	local pendingStock: { [string]: boolean } = {}
	local lastActionButton: GuiButton? = nil
	local lastActionClass: string? = nil
	type Gesture = { origin: Vector2, moved: boolean, ownedOdds: boolean, consumed: boolean, ended: boolean }
	local gestures: { [any]: Gesture } = {}
	setmetatable(gestures, { __mode = "k" })
	local active: { [any]: boolean } = {}
	local pointerCount = 0
	local view: any = {}
	local function available(): boolean
		return interactive
			and shop ~= nil
			and shop.ready
			and shop.stockReady
			and not shop.busy
			and shop.resetAt > Workspace:GetServerTimeNow()
	end
	local function ownership(id: string): string
		if shop and shop.ready then
			if shop.equippedClassId == id then
				return "Equipped"
			end
			if contains(shop.ownedClassIds, id) then
				return "Owned"
			end
		end
		return "Not Owned"
	end
	-- Every refusal lands here: local coin checks and server-reported failures.
	local function feedback(button: GuiButton, message: string): ()
		SoundCues.play("ui_error")
		local count = gui:GetAttribute("BalanceFeedbackCount")
		gui:SetAttribute("BalanceFeedbackCount", (if type(count) == "number" then count else 0) + 1)
		status.Text = message
		motion:Feedback(status, button)
	end
	local function updateClock()
		local text = "Stock loading..."
		if shop and shop.stockReady then
			local remaining = math.max(0, math.ceil(shop.resetAt - Workspace:GetServerTimeNow()))
			text = if remaining == 0
				then "Refreshing stock..."
				else string.format(
					"Resets in %02d:%02d:%02d",
					math.floor(remaining / 3600),
					math.floor(remaining / 60) % 60,
					remaining % 60
				)
		end
		if countdown.Text ~= text then
			countdown.Text = text
		end
		-- Follow the artist's actual constrained panel and its protruding Odds tab.
		local panelBottom = classes.AbsolutePosition.Y + classes.AbsoluteSize.Y
		local tabBottom = oddsButton.AbsolutePosition.Y + oddsButton.AbsoluteSize.Y
		local position = Vector2.new(
			classes.AbsolutePosition.X + classes.AbsoluteSize.X * 0.5,
			math.max(panelBottom, tabBottom) + config.UI.COUNTDOWN_GAP_PIXELS
		)
		countdown.Position = UDim2.fromOffset(position.X - gui.AbsolutePosition.X, position.Y - gui.AbsolutePosition.Y)
		status.Position = UDim2.fromOffset(
			bottom.AbsolutePosition.X + bottom.AbsoluteSize.X * 0.5 - gui.AbsolutePosition.X,
			bottom.AbsolutePosition.Y + bottom.AbsoluteSize.Y - gui.AbsolutePosition.Y + config.UI.STATUS_GAP_PIXELS
		)
	end
	-- The menu's classes that roll in stock; earned-only ones (the Pioneer) never flip.
	local function stockedIds(): { string }
		local ids: { string } = {}
		for _, id in config.ORDER do
			if config.SHOP.STOCK_ODDS[id] ~= nil then
				table.insert(ids, id)
			end
		end
		return ids
	end
	local function renderStock(id: string): ()
		local stock = node(classRows[id].Holder, "StockButton")
		local exclusive = config.DEFINITIONS[id].exclusive
		if exclusive ~= nil then
			-- Never in stock: the badge says where it's earned, green once owned.
			local owned = shop ~= nil and shop.ready and contains(shop.ownedClassIds, id)
			stock.Image = node(stock, if owned then "GreenID" else "RedID").Value
			node(stock, "StockT").Text = exclusive.stockText
			return
		end
		local stocked = shop ~= nil and shop.stockReady and contains(shop.inStockClassIds, id)
		stock.Image = node(stock, if stocked then "GreenID" else "RedID").Value
		node(stock, "StockT").Text = if shop == nil or not shop.stockReady
			then "Loading"
			elseif stocked then "In Stock"
			else "No Stock"
	end
	local function render()
		if destroyed then
			return
		end
		local definition = config.DEFINITIONS[selected]
		if not detailsPending then
			node(node(info, "ClassH"), "ClassT").Text = definition.displayName
			node(info, "OwnedT").Text = ownership(selected)
		end
		if not shop or not shop.ready then
			balance.Text = "..."
		end
		gui:SetAttribute("EquippedClassId", if shop then shop.equippedClassId else "")
		gui:SetAttribute("SelectedClassId", selected)
		for id, row in classRows do
			local holder = row.Holder
			holder.Image = node(holder, if id == selected then "Active" else "Default").Value
			motion:Select(holder, id == selected)
			node(holder, "OwnedT").Text = ownership(id)
			local stock = node(holder, "StockButton")
			if not pendingStock[id] then
				renderStock(id)
			end
			node(row, "SelectHit").Interactable = interactive
			stock.Interactable = interactive
		end
		local action = "LOADING"
		if shop and shop.busy then
			action = "SAVING"
		elseif shop and shop.ready and shop.stockReady and shop.resetAt > Workspace:GetServerTimeNow() then
			if shop.equippedClassId == selected then
				action = "EQUIPPED"
			elseif contains(shop.ownedClassIds, selected) then
				action = "EQUIP"
			elseif config.DEFINITIONS[selected].exclusive ~= nil then
				action = config.UI.LOCKED_ACTION_TEXT
			elseif contains(shop.inStockClassIds, selected) then
				action = "BUY"
			else
				action = "NO STOCK"
			end
		end
		node(buy, "T").Text = action
		buy:SetAttribute("ActionState", action)
		buy.Interactable = available() and (action == "BUY" or action == "EQUIP")
		local restricted = shop ~= nil and shop.randomRestricted == true
		normal.Visible = not restricted
		lucky.Visible = not restricted
		normal.Interactable = available() and not restricted
		-- With no Lucky Rerolls the button still works: it opens the shop's Lucky page.
		lucky.Interactable = available() and shop ~= nil and not restricted
		back.Interactable = interactive
		oddsButton.Interactable = interactive
		icon.Interactable = interactive
		node(node(normal, "PriceH"), "PriceT").Text = `{config.SHOP.REROLL_COST}`
		local luckyCount = if shop then shop.luckyRerolls or 0 else 0
		node(node(lucky, "PriceH"), "PriceT").Text = if luckyCount > 0
			then `x{luckyCount}`
			elseif shop and shop.luckyAvailable then "TEST"
			else "GET"
		updateClock()
	end
	local function details()
		for _, row in perkRows do
			motion:Forget(row)
			row:Destroy()
		end
		table.clear(perkRows)
		local definition = config.DEFINITIONS[selected]
		description.Text = definition.description
		local function add(template: GuiObject, values: { string }?, kind: string)
			if values == nil then
				return
			end
			for _, text in values do
				local row = template:Clone()
				row.Name = kind .. tostring(#perkRows + 1)
				row:SetAttribute("PerkKind", kind)
				row.LayoutOrder = #perkRows + 1
				node(row, "T").Text = text
				row.Visible = true
				row.Parent = perkList
				table.insert(perkRows, row)
			end
		end
		if selected == config.DEFAULT_CLASS_ID then
			-- A perk row's own text label without its art, so it sits and reads like the others.
			local row = plusTemplate:Clone()
			row.Name = "NoPerks"
			row:SetAttribute("PerkKind", "None")
			row.LayoutOrder = 1
			if row:IsA("ImageLabel") then
				row.ImageTransparency = 1
			end
			local rowIcon = row:FindFirstChild("Icon")
			if rowIcon and rowIcon:IsA("GuiObject") then
				rowIcon.Visible = false
			end
			local text: TextLabel = node(row, "T")
			text.Text = config.NO_PERKS_TEXT
			text.AnchorPoint = Vector2.new(0.5, 0.5)
			text.Position = UDim2.fromScale(0.5, 0.5)
			text.TextXAlignment = Enum.TextXAlignment.Center
			row.Visible = true
			row.Parent = perkList
			table.insert(perkRows, row)
			return
		end
		add(plusTemplate, definition.benefits, "Positive")
		add(minusTemplate, definition.drawbacks, "Negative")
	end
	function view:SetClass(id: string): boolean
		if destroyed or classRows[id] == nil then
			return false
		end
		if selected == id then
			explicit = true
			return true
		end
		selected, explicit = id, true
		detailsPending = true
		render()
		motion:Details({ info, description, perkList }, function()
			detailsPending = false
			details()
			render()
		end)
		return true
	end
	function view:IsOddsOpen(): boolean
		return not destroyed and oddsOpen
	end
	function view:CloseOdds(): boolean
		if destroyed or not oddsOpen then
			return false
		end
		oddsOpen = false
		gui:SetAttribute("OddsOpen", false)
		motion:Odds(odds, false, function()
			odds.Visible = false
		end)
		return true
	end
	function view:_BeginPointer(pointer: any, point: Vector2)
		if destroyed or not interactive then
			return
		end
		if not active[pointer] then
			pointerCount += 1
		end
		active[pointer] = true
		gestures[pointer] = { origin = point, moved = false, ownedOdds = oddsOpen, consumed = false, ended = false }
		if pointerCount > 1 then
			for _, gesture in pairs(gestures) do
				if not gesture.ended then
					gesture.moved = true
				end
			end
		end
	end
	function view:_MovePointer(pointer: any, point: Vector2)
		local gesture = gestures[pointer]
		if gesture and (point - gesture.origin).Magnitude > config.UI.TAP_MOVEMENT_PIXELS then
			gesture.moved = true
		end
	end
	function view:_EndPointer(pointer: any, point: Vector2)
		view:_MovePointer(pointer, point)
		local gesture = gestures[pointer]
		if active[pointer] then
			active[pointer] = nil
			pointerCount -= 1
		end
		if not gesture then
			return
		end
		gesture.ended = true
		if gesture.ownedOdds then
			gesture.consumed = true
			if not gesture.moved then
				view:CloseOdds()
			end
		elseif gesture.moved then
			gesture.consumed = true
		end
	end
	function view:_Activate(intent: string, pointer: any, id: string?)
		if destroyed or not interactive then
			return
		end
		local gesture = if pointer ~= nil then gestures[pointer] else nil
		if gesture and (gesture.consumed or gesture.moved or gesture.ownedOdds) then
			return
		end
		if oddsOpen then
			-- A pointer which opened Odds is already complete, and cannot activate a second control.
			if gesture then
				gesture.consumed = true
			end
			view:CloseOdds()
			return
		end
		if intent == "Odds" then
			oddsOpen = true
			odds.Visible = true
			gui:SetAttribute("OddsOpen", true)
			motion:Odds(odds, true, function() end, oddsButton)
			if gesture then
				gesture.consumed = true
			end
		elseif intent == "Back" then
			onClose()
		elseif intent == "Select" and id then
			if id ~= selected then
				SoundCues.play("ui_click")
			end
			view:SetClass(id)
		elseif intent == "Buy" and available() and buy.Interactable and shop then
			if buy:GetAttribute("ActionState") == "BUY" and shop.starDust < config.DEFINITIONS[selected].cost then
				feedback(buy, "Not enough Coins")
				return
			end
			lastActionButton, lastActionClass = buy, selected
			onAction(selected)
		elseif intent == "Reroll" and available() and normal.Interactable and shop then
			if shop.starDust < config.SHOP.REROLL_COST then
				feedback(normal, "Not enough Coins")
				return
			end
			lastActionButton, lastActionClass = normal, nil
			onReroll(false)
		elseif intent == "Lucky" and available() and lucky.Interactable and shop then
			if not shop.luckyAvailable then
				if not (onOpenShop and onOpenShop("Lucky")) then
					status.Text = config.UI.COIN_SHOP_UNAVAILABLE_TEXT
					motion:Feedback(status, lucky)
				end
				return
			end
			lastActionButton, lastActionClass = lucky, nil
			onReroll(true)
		elseif intent == "Icon" then
			-- The coin + opens the shop's coin packs; it never sends a class action
			-- or counts as balance feedback.
			if not (onOpenShop and onOpenShop("Coins")) then
				status.Text = config.UI.COIN_SHOP_UNAVAILABLE_TEXT
				motion:Feedback(status, icon)
			end
		end
	end
	local function bind(button: GuiButton, intent: string, id: string?, visual: GuiObject?)
		motion:BindButton(button, visual)
		table.insert(
			connections,
			button.Activated:Connect(function(input: InputObject)
				view:_Activate(intent, input, id)
			end)
		)
	end
	for index, id in config.ORDER do
		local definition = config.DEFINITIONS[id]
		local row: any = classTemplate:Clone()
		row.Name = id
		row.LayoutOrder = index
		row:SetAttribute("ClassId", id)
		row.Visible = true
		row.Parent = list
		table.insert(created, row)
		classRows[id] = row
		local holder = node(row, "Holder")
		node(holder, "ClassNameT").Text = definition.displayName
		node(holder, "PlayerIcon").Image = definition.icon
		local price = node(holder, "PriceH")
		local exclusive = definition.exclusive
		-- An earned class has no price: the coin hides and the text says where it's earned.
		local coin = price:FindFirstChild("Coin")
		if coin ~= nil and coin:IsA("GuiObject") then
			coin.Visible = exclusive == nil
		end
		node(price, "CoinValueT").Text = if exclusive ~= nil
			then exclusive.priceText
			elseif definition.cost == 0 then "FREE"
			else `{definition.cost}`
		local hit = Instance.new("TextButton")
		hit.Name = "SelectHit"
		hit.Text = ""
		hit.BackgroundTransparency = 1
		hit.Size = UDim2.fromScale(1, 1)
		hit.ZIndex = holder.ZIndex + 1
		hit.Parent = row
		bind(hit, "Select", id, holder)
		bind(node(holder, "StockButton"), "Select", id, holder)
		-- Earned-only classes never roll, so they have no odds row.
		if config.SHOP.STOCK_ODDS[id] == nil then
			continue
		end
		local chance: any = oddsTemplate:Clone()
		chance.Name = id
		chance.LayoutOrder = index
		chance:SetAttribute("ClassId", id)
		chance.Visible = true
		chance.Parent = oddsList
		table.insert(created, chance)
		local title = node(chance, "ClassNameT")
		title.Text = definition.displayName
		title.Size = config.UI.ODDS_NAME_SIZE
		title.Position = config.UI.ODDS_NAME_POSITION
		local normalText: TextLabel = node(chance, "ChanceT")
		normalText.Text = `{math.round(config.SHOP.STOCK_ODDS[id].normal * 100)}%`
		normalText.TextColor3 = config.UI.ODDS_NORMAL_COLOR
		normalText.Size = config.UI.ODDS_VALUE_SIZE
		normalText.Position = config.UI.ODDS_NORMAL_POSITION
		normalText.TextXAlignment = Enum.TextXAlignment.Center
		local luckyText = textClone(normalText, "LuckyChanceT", chance)
		luckyText.Text = `{math.round(config.SHOP.STOCK_ODDS[id].lucky * 100)}%`
		luckyText.Position = config.UI.ODDS_LUCKY_POSITION
		luckyText.TextColor3 = config.UI.ODDS_LUCKY_COLOR
		local divider = Instance.new("Frame")
		divider.Name = "ColumnDivider"
		divider.BorderSizePixel = 0
		divider.BackgroundColor3 = config.UI.ODDS_NORMAL_COLOR
		divider.AnchorPoint = Vector2.new(0.5, 0.5)
		divider.Size = config.UI.ODDS_DIVIDER_SIZE
		divider.Position = config.UI.ODDS_DIVIDER_POSITION
		divider.Parent = chance
	end
	-- The artist's automatic canvas stops short once the list outgrows six rows (the
	-- Pioneer is the seventh), so the canvas follows the list layout's content instead.
	-- Rows scale with the visible window, so this never changes their size.
	local listLayout = list:FindFirstChildOfClass("UIListLayout")
	if list:IsA("ScrollingFrame") and listLayout ~= nil then
		local function fitCanvas()
			list.CanvasSize = UDim2.fromOffset(0, listLayout.AbsoluteContentSize.Y)
		end
		list.AutomaticCanvasSize = Enum.AutomaticSize.None
		fitCanvas()
		table.insert(connections, listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fitCanvas))
	end
	local headers: { { name: string, position: UDim2, color: Color3 } } = {
		{ name = "Normal", position = config.UI.ODDS_NORMAL_POSITION, color = config.UI.ODDS_NORMAL_COLOR },
		{ name = "Lucky", position = config.UI.ODDS_LUCKY_POSITION, color = config.UI.ODDS_LUCKY_COLOR },
	}
	for _, item in headers do
		local label = textClone(node(oddsTemplate, "ChanceT"), item.name .. "Header", oddsHolder)
		label.Text = item.name
		label.TextColor3 = item.color
		label.Size = config.UI.ODDS_HEADER_SIZE
		label.Position = UDim2.fromScale(item.position.X.Scale, config.UI.ODDS_HEADER_Y)
		table.insert(created, label)
	end
	bind(buy, "Buy", nil)
	bind(back, "Back", nil)
	bind(normal, "Reroll", nil)
	bind(lucky, "Lucky", nil)
	bind(oddsButton, "Odds", nil)
	bind(icon, "Icon", nil)
	local function pointerInput(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
	end
	local mousePointer: InputObject? = nil
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input)
			if pointerInput(input) then
				if input.UserInputType == Enum.UserInputType.MouseButton1 then
					mousePointer = input
				end
				view:_BeginPointer(input, Vector2.new(input.Position.X, input.Position.Y))
			elseif input.UserInputType == Enum.UserInputType.MouseWheel then
				for _, gesture in pairs(gestures) do
					if not gesture.ended then
						gesture.moved = true
					end
				end
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.InputChanged:Connect(function(input)
			local pointer = if input.UserInputType == Enum.UserInputType.MouseMovement then mousePointer else input
			if pointer then
				view:_MovePointer(pointer, Vector2.new(input.Position.X, input.Position.Y))
			end
			if input.UserInputType == Enum.UserInputType.MouseWheel then
				for _, gesture in pairs(gestures) do
					if not gesture.ended then
						gesture.moved = true
					end
				end
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input)
			if pointerInput(input) then
				view:_EndPointer(input, Vector2.new(input.Position.X, input.Position.Y))
			end
			if input == mousePointer then
				mousePointer = nil
			end
		end)
	)
	local function cancelPointers()
		for _, gesture in pairs(gestures) do
			gesture.moved = true
			gesture.consumed = true
		end
		table.clear(active)
		pointerCount = 0
		mousePointer = nil
	end
	table.insert(connections, UserInputService.WindowFocusReleased:Connect(cancelPointers))
	function view:SetInteractive(enabled: boolean)
		if destroyed then
			return
		end
		interactive = enabled
		if not enabled then
			view:CloseOdds()
			cancelPointers()
			motion:Cancel()
			table.clear(pendingStock)
			if detailsPending then
				detailsPending = false
				details()
			end
			odds.Visible = false
		end
		for _, scrolling in { list, perkList, oddsList } do
			scrolling.ScrollingEnabled = enabled
			scrolling.Active = enabled
		end
		render()
	end
	function view:SetShopSnapshot(snapshot: ShopSnapshot)
		if destroyed then
			return
		end
		local firstReady = snapshot.ready and not receivedReady
		local previousDay = if shop then shop.stockDay else -1
		local copy = table.clone(snapshot)
		copy.ownedClassIds = table.clone(snapshot.ownedClassIds)
		copy.inStockClassIds = table.clone(snapshot.inStockClassIds)
		shop = copy
		if snapshot.ready then
			motion:Balance(balance, snapshot.starDust, firstReady)
		end
		if snapshot.ready and not receivedReady then
			receivedReady = true
			if not explicit and classRows[snapshot.equippedClassId] then
				selected = snapshot.equippedClassId
				details()
			end
		end
		status.Text = snapshot.message
		local flipIds: { string } = {}
		local luckyFlip = false
		if snapshot.resultRequestId ~= 0 and snapshot.resultRequestId ~= lastResult and snapshot.resultCode ~= "" then
			lastResult = snapshot.resultRequestId
			gui:SetAttribute("ConfirmedResultRequestId", lastResult)
			gui:SetAttribute("ConfirmedResultCode", snapshot.resultCode)
			if hasSnapshot and interactive then
				if snapshot.resultCode == "InsufficientFunds" then
					feedback(lastActionButton or buy, "Not enough Coins")
				elseif snapshot.resultCode == "Unlocked" or snapshot.resultCode == "Equipped" then
					-- Equipping an owned class spends nothing, so it gets the lighter confirm.
					SoundCues.play(if snapshot.resultCode == "Unlocked" then "purchase_success" else "ui_confirm")
					motion:Success(buy)
					table.insert(flipIds, lastActionClass or selected)
				elseif snapshot.resultCode == "Rerolled" or snapshot.resultCode == "LuckyRerolled" then
					SoundCues.play("purchase_success")
					flipIds = stockedIds()
					luckyFlip = snapshot.resultCode == "LuckyRerolled"
				elseif lastActionButton then
					feedback(lastActionButton, snapshot.message)
				end
			end
		end
		if hasSnapshot and interactive and snapshot.stockReady and snapshot.stockDay ~= previousDay then
			flipIds = stockedIds()
		end
		if #flipIds > 0 then
			local badges: { GuiObject } = {}
			for _, id in flipIds do
				pendingStock[id] = true
				table.insert(badges, node(classRows[id].Holder, "StockButton"))
			end
			motion:Stock(badges, luckyFlip, function(_badge: GuiObject, index: number)
				local id = flipIds[index]
				pendingStock[id] = nil
				renderStock(id)
			end)
		end
		hasSnapshot = hasSnapshot or snapshot.ready
		render()
	end
	function view:IsPreviewPoint(point: Vector2): boolean
		if destroyed or not interactive or not gui.Enabled or odds.Visible then
			return false
		end
		for _, panel in { classes, perks, currency, bottom, info, countdown, status } do
			if over(panel, point) then
				return false
			end
			for _, child in panel:GetDescendants() do
				if child:IsA("GuiObject") and over(child, point) then
					return false
				end
			end
		end
		local origin, size = gui.AbsolutePosition, gui.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return false
		end
		local relative = Vector2.new((point.X - origin.X) / size.X, (point.Y - origin.Y) / size.Y)
		return relative.X >= config.UI.PREVIEW_MIN.X
			and relative.Y >= config.UI.PREVIEW_MIN.Y
			and relative.X <= config.UI.PREVIEW_MAX.X
			and relative.Y <= config.UI.PREVIEW_MAX.Y
	end
	local expiredBoundary: number? = nil
	local clockThread = task.spawn(function()
		while not destroyed do
			task.wait(config.UI.COUNTDOWN_UPDATE_SECONDS)
			if not destroyed then
				if
					shop
					and shop.resetAt > 0
					and shop.resetAt <= Workspace:GetServerTimeNow()
					and expiredBoundary ~= shop.resetAt
				then
					expiredBoundary = shop.resetAt
					render()
				else
					updateClock()
				end
			end
		end
	end)
	function view:Destroy()
		if destroyed then
			return
		end
		destroyed = true
		interactive = false
		oddsOpen = false
		cancelPointers()
		motion:Destroy()
		task.cancel(clockThread)
		for _, connection in connections do
			connection:Disconnect()
		end
		for _, row in perkRows do
			motion:Forget(row)
			row:Destroy()
		end
		for _, instance in created do
			instance:Destroy()
		end
		for key in pairs(gestures) do
			gestures[key] = nil
		end
	end
	table.insert(
		connections,
		gui.Destroying:Connect(function()
			view:Destroy()
		end)
	)
	function view:GetReveal(): ClassMenuReveal.Reveal
		return motion
	end
	table.insert(
		connections,
		Players.LocalPlayer:GetAttributeChangedSignal("ReducedHudMotion"):Connect(function()
			local reduced = Players.LocalPlayer:GetAttribute("ReducedHudMotion") == true
			motion:SetReducedMotion(reduced)
			if reduced then
				table.clear(pendingStock)
				if detailsPending then
					detailsPending = false
					details()
				end
				render()
			end
			odds.Visible = oddsOpen
		end)
	)
	odds.Visible = false
	gui:SetAttribute("OddsOpen", false)
	details()
	render()
	return view :: View
end
return ClassMenuView
