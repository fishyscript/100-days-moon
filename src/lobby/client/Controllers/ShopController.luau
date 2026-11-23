--!strict

-- The lobby shop screen (docs/specs/lobby-shop.md "Lobby client"): opening
-- and closing, tabs, Robux prices, purchase prompts, delivery feedback, and
-- code redeems. Purchases are granted only by the server's ProcessReceipt;
-- this controller just opens Roblox's prompt and shows what the server says.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ShopConfig = require(ReplicatedStorage.Shared.Config.ShopConfig)
local ShopUIConfig = require(ReplicatedStorage.Shared.Config.ShopUIConfig)
local ShopNetwork = require(ReplicatedStorage.Shared.Modules.ShopNetwork)
local ShopPresentation = require(ReplicatedStorage.Shared.Modules.ShopPresentation)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local ShopLink = require(script.Parent.Parent.Modules.ShopLink)
local LobbyPanels = require(script.Parent.Parent.Modules.LobbyPanels)
local ShopView = require(script.Parent.Parent.UI.ShopView)

local UI = ShopUIConfig.UI
local COPY = ShopUIConfig.COPY
local ART = ShopConfig.ART
local Packets = ShopNetwork.Packets
local CLOSE_ACTION = "HundredDaysShopClose"
-- The class menu and the party picker take the whole screen; the shop steps aside.
local BLOCKING_ATTRIBUTES = {
	GameConfig.LOBBY_CLASSES.ACTIVE_ATTRIBUTE,
	GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME,
}

local Controller = { Priority = 86 }

local player = Players.LocalPlayer
local snapshot: ShopPresentation.Snapshot? = nil
local productPrices: ShopPresentation.Prices = {}
local passPrices: ShopPresentation.Prices = {}
local buying: ShopPresentation.Buying = {}
local deliveryWakes: { [string]: thread } = {}
local featuredSeen = false
local pricesRequested = false
local view: ShopView.View? = nil
local boundGui: ScreenGui? = nil
local guiConnections: { RBXScriptConnection } = {}
local pendingOpen: { tab: string, deadline: number }? = nil
local timerThread: thread? = nil
local syncedForReset = 0
local sequence = 0
local redeemRequest: number? = nil
-- Gifting (docs/specs/lobby-shop-gifting.md): the item being gifted, the
-- picked player, players the server refused for it, the Intent awaiting its
-- answer, and whether Roblox's prompt for the gift is open.
type GiftState = {
	key: string,
	selected: number?,
	refusals: { [number]: string },
	requestId: number?,
	-- An Intent that timed out on screen; a late Ready still opens the prompt.
	lateRequestId: number?,
	prompting: boolean,
	-- The server's Sent came before Roblox reported the prompt closed.
	delivered: boolean,
}
local gift: GiftState? = nil
-- A purchased gift on its way to the server's "Sent".
local sendingGift = false
local sendingWake: thread? = nil
local giftPrices: ShopPresentation.Prices = {}
local headshots: { [number]: string } = {}
local headshotsRequested: { [number]: boolean } = {}
local noticeQueue: { string } = {}
local noticeRunning = false
local giftPromptWake: thread? = nil
-- Products whose grant arrived while their prompt was still open (the buyer
-- was still on Roblox's success screen); their prompt-closed event then
-- starts no "Delivering...".
local grantedDuringPrompt: { [string]: boolean } = {}
local refreshPicker: () -> ()
-- A redeem that timed out on screen; its late answer is still shown.
local lateRedeem: number? = nil
-- The header balance held while a purchase is delivered (see onSnapshot).
local heldStarDust: number? = nil
local disconnectLink: (() -> ())? = nil
local redeemWake: thread? = nil
local warnedIncomplete = false
local initialized = false

local resultNames: { [number]: string } = {}
for name, code in ShopNetwork.ResultCode :: { [string]: number } do
	resultNames[code] = name
end
local productKeys: { [number]: string } = {}
for key, definition in ShopConfig.PRODUCTS do
	if definition.productId ~= 0 then
		productKeys[definition.productId] = key
	end
end
local giftKeys: { [number]: string } = {}
for key, id in ShopConfig.GIFT_PRODUCTS :: { [string]: number } do
	if id ~= 0 then
		giftKeys[id] = key
	end
end
local giftResultNames: { [number]: string } = {}
for name, code in ShopNetwork.GiftResultCode :: { [string]: number } do
	giftResultNames[code] = name
end
local passKeys: { [number]: string } = {}
for key, definition in ShopConfig.PASSES do
	if definition.passId ~= 0 then
		passKeys[definition.passId] = key
	end
end

local function reducedMotion(): boolean
	return player:GetAttribute(UI.REDUCED_MOTION_ATTRIBUTE) == true
end

local function isBlocked(): boolean
	for _, attribute in BLOCKING_ATTRIBUTES do
		if player:GetAttribute(attribute) == true then
			return true
		end
	end
	return false
end

local function nextRequestId(): number
	sequence = (sequence % 4294967295) + 1
	return sequence
end

local function sync()
	Packets.ShopRequest.send({
		action = ShopNetwork.Action.Sync,
		requestId = nextRequestId(),
		code = "",
		recipientUserId = 0,
	})
end

local function buildModel(): ShopPresentation.Model
	return ShopPresentation.Build({
		snapshot = snapshot,
		productPrices = productPrices,
		passPrices = passPrices,
		buying = buying,
		gifting = sendingGift or (gift ~= nil and (gift.prompting or gift.requestId ~= nil)),
		now = Workspace:GetServerTimeNow(),
		previewUnset = RunService:IsStudio() and UI.STUDIO_PREVIEW_UNSET,
		featuredSeen = featuredSeen,
	})
end

local function render()
	local model = buildModel()
	ShopLink.SetAlert(UI.HUD_ALERT_ALWAYS or model.alerts.featured)
	local current = view
	if current then
		current:Render(model)
	end
end

local function isOpen(): boolean
	local current = view
	return current ~= nil and current:IsOpen()
end

local function applyFit()
	local current, gui = view, boundGui
	if current == nil or gui == nil then
		return
	end
	local size = gui.AbsoluteSize
	-- A disabled ScreenGui can read 0x0, so the shop opened at a stale fit and then snapped
	-- to the real one once enabled ("starts small, then huge", QA hotfix 8). The camera's
	-- viewport stands in until the gui has a size.
	if size.X <= 0 or size.Y <= 0 then
		local camera = workspace.CurrentCamera
		if camera ~= nil then
			size = camera.ViewportSize
			-- Match what the enabled gui will report, so the fit doesn't shift once it is enabled.
			if gui:IsA("ScreenGui") and not gui.IgnoreGuiInset then
				local topLeft, bottomRight = GuiService:GetGuiInset()
				size -= topLeft + bottomRight
			end
		end
	end
	if size.X <= 0 or size.Y <= 0 then
		return
	end
	local scale = math.min(
		size.X * UI.FIT_FRACTION / UI.DESIGN_WIDTH,
		size.Y * UI.FIT_FRACTION / UI.DESIGN_HEIGHT,
		UI.MAX_WIDTH / UI.DESIGN_WIDTH
	)
	current:SetFit(math.max(scale, UI.MIN_FIT_SCALE))
end

-- Each product and pass price is read once per session. A failed read hides
-- that item until the player rejoins.
local function loadPrices()
	if pricesRequested then
		return
	end
	pricesRequested = true
	local function load(prices: ShopPresentation.Prices, key: string, id: number, infoType: Enum.InfoType)
		task.spawn(function()
			local ok, info = pcall(MarketplaceService.GetProductInfoAsync, MarketplaceService, id, infoType)
			local robux = if ok and type(info) == "table" then (info :: any).PriceInRobux else nil
			prices[key] = if type(robux) == "number" then robux else false
			render()
		end)
	end
	for key, definition in ShopConfig.PRODUCTS do
		if definition.productId ~= 0 then
			load(productPrices, key, definition.productId, Enum.InfoType.Product)
		end
	end
	for key, definition in ShopConfig.PASSES do
		if definition.passId ~= 0 then
			load(passPrices, key, definition.passId, Enum.InfoType.GamePass)
		end
	end
	for key, id in ShopConfig.GIFT_PRODUCTS :: { [string]: number } do
		if id ~= 0 then
			load(giftPrices, key, id, Enum.InfoType.Product)
		end
	end
end

local function stopTimer()
	local thread = timerThread
	timerThread = nil
	if thread and coroutine.status(thread) ~= "dead" then
		task.cancel(thread)
	end
end

-- While open, the deal timer ticks once a second; at the reset the server is
-- asked for the new day's deal.
local function startTimer()
	stopTimer()
	timerThread = task.spawn(function()
		while true do
			task.wait(UI.TIMER_TICK_SECONDS)
			local current = snapshot
			if
				current
				and Workspace:GetServerTimeNow() >= current.nextResetAt
				and syncedForReset ~= current.nextResetAt
			then
				syncedForReset = current.nextResetAt
				sync()
			end
			render()
		end
	end)
end

local function bindClose()
	ContextActionService:BindActionAtPriority(
		CLOSE_ACTION,
		function(_name: string, state: Enum.UserInputState): Enum.ContextActionResult
			if state == Enum.UserInputState.Begin and isOpen() then
				-- B backs out of the gift picker first, then the shop.
				local current = view
				if current and current:IsPickerOpen() then
					gift = nil
					current:ClosePicker()
					render()
				else
					Controller.Close()
				end
				return Enum.ContextActionResult.Sink
			end
			return Enum.ContextActionResult.Pass
		end,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.ButtonB
	)
end

local function openNow(tab: string)
	pendingOpen = nil
	local current = view
	if current == nil then
		return
	end
	if tab == "Featured" then
		featuredSeen = true
	end
	if current:IsOpen() then
		current:SetTab(tab)
		render()
		return
	end
	applyFit()
	render()
	LobbyPanels.Opening("Shop")
	current:Open(tab)
	-- The view falls back to Featured when `tab` is hidden (Lucky while restricted).
	if current:GetTab() == "Featured" and not featuredSeen then
		featuredSeen = true
		render()
	end
	SoundCues.play("ui_open")
	bindClose()
	startTimer()
	loadPrices()
	sync()
end

-- Opens the shop on a page. While the class menu or party picker is still on
-- screen (or closing), the shop waits up to PENDING_OPEN_SECONDS for it.
function Controller.Open(tab: string): boolean
	if view == nil or ShopConfig.ENABLED ~= true then
		return false
	end
	if isBlocked() then
		pendingOpen = { tab = tab, deadline = os.clock() + UI.PENDING_OPEN_SECONDS }
		return true
	end
	openNow(tab)
	return true
end

function Controller.Close()
	pendingOpen = nil
	local current = view
	if current == nil or not current:IsOpen() then
		return
	end
	ContextActionService:UnbindAction(CLOSE_ACTION)
	stopTimer()
	SoundCues.play("ui_close")
	heldStarDust = nil
	gift = nil
	current:ReleaseCoins()
	current:Close(nil)
end

function Controller.IsOpen(): boolean
	return isOpen()
end

LobbyPanels.Register("Shop", function(): ()
	Controller.Close()
end)

local function setTab(tab: string)
	local current = view
	if current == nil then
		return
	end
	SoundCues.play("ui_click")
	current:SetTab(tab)
	if current:GetTab() == "Featured" then
		featuredSeen = true
	end
	render()
end

local function toast(icon: string, text: string)
	local current = view
	if current and current:IsOpen() then
		current:ShowToast(icon, text)
	end
end

-- "X gifted you" and gift results show in ShopNoticeUI, shop open or closed,
-- one after another. A notice that arrives before the screen waits for it.
local function showNotice(message: string)
	table.insert(noticeQueue, message)
	if noticeRunning then
		return
	end
	noticeRunning = true
	task.spawn(function()
		while #noticeQueue > 0 do
			local nextMessage = table.remove(noticeQueue, 1) :: string
			local playerGui = player:WaitForChild("PlayerGui")
			local noticeGui = playerGui:FindFirstChild(UI.NOTICE_GUI_NAME)
				or playerGui:WaitForChild(UI.NOTICE_GUI_NAME, UI.NOTICE_GUI_WAIT_SECONDS)
			local notice = if noticeGui then noticeGui:FindFirstChild("NoticeH") else nil
			if notice == nil or not notice:IsA("GuiObject") then
				-- No notice screen in this place: the shop's toast, if it's open.
				toast(ART.GIFT, nextMessage)
				continue
			end
			local label = notice:FindFirstChild("T")
			local icon = notice:FindFirstChild("Icon")
			if label and label:IsA("TextLabel") then
				label.Text = nextMessage
			end
			if icon and icon:IsA("ImageLabel") and ART.GIFT ~= "" then
				icon.Image = ART.GIFT
			end
			notice.Visible = true
			local pop = notice:FindFirstChild("PopScale")
			if pop and pop:IsA("UIScale") and not reducedMotion() then
				pop.Scale = UI.TOAST_POP_FROM_SCALE
				TweenService:Create(
					pop,
					TweenInfo.new(UI.TOAST_FADE_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
					{ Scale = 1 }
				):Play()
			end
			task.wait(UI.NOTICE_SECONDS)
			notice.Visible = false
		end
		noticeRunning = false
	end)
end

-- Gift results reach the buyer whether the shop is open or not.
local function announce(icon: string, text: string)
	local current = view
	if current and current:IsOpen() then
		current:ShowToast(icon, text)
	else
		showNotice(text)
	end
end

local function releaseHeldCoins()
	if heldStarDust ~= nil then
		heldStarDust = nil
		local current = view
		if current then
			current:ReleaseCoins()
		end
	end
end

-- Roblox shows one purchase prompt at a time, so only one buy is started at once.
local function isPrompting(): boolean
	for _, state in buying do
		if state == "Prompt" then
			return true
		end
	end
	return false
end

local function clearBuying(key: string)
	buying[key] = nil
	local wake = deliveryWakes[key]
	deliveryWakes[key] = nil
	if wake and coroutine.status(wake) ~= "dead" then
		task.cancel(wake)
	end
end

-- After the prompt closes with a purchase, wait for the grant; Roblox keeps
-- retrying the receipt if it doesn't arrive in time.
local function awaitDelivery(key: string)
	clearBuying(key)
	buying[key] = "Delivering"
	deliveryWakes[key] = task.delay(ShopConfig.DELIVERY_TIMEOUT_SECONDS, function()
		deliveryWakes[key] = nil
		if buying[key] == "Delivering" then
			buying[key] = nil
			releaseHeldCoins()
			toast(ART.COIN, COPY.ARRIVING_SOON)
			render()
		end
	end)
	render()
end

-- The prompt is open; free the button if Roblox never reports back.
local function awaitPrompt(key: string)
	clearBuying(key)
	buying[key] = "Prompt"
	deliveryWakes[key] = task.delay(UI.PROMPT_TIMEOUT_SECONDS, function()
		deliveryWakes[key] = nil
		if buying[key] == "Prompt" then
			buying[key] = nil
			render()
		end
	end)
	render()
end

local function buyProduct(key: string)
	local definition = ShopConfig.PRODUCTS[key]
	if definition == nil or buying[key] ~= nil or isPrompting() then
		return
	end
	SoundCues.play("ui_click")
	if definition.productId == 0 then
		-- Studio preview of an item that has no Creator Dashboard id yet.
		toast(ART.COIN, COPY.UNSET_PRODUCT)
		return
	end
	awaitPrompt(key)
	local ok = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, definition.productId)
	if not ok then
		clearBuying(key)
		render()
	end
end

local function buyPass(key: string)
	local definition = ShopConfig.PASSES[key]
	if definition == nil or buying[key] ~= nil or isPrompting() then
		return
	end
	SoundCues.play("ui_click")
	if definition.passId == 0 then
		toast(ART.COIN, COPY.UNSET_PRODUCT)
		return
	end
	awaitPrompt(key)
	local ok = pcall(MarketplaceService.PromptGamePassPurchase, MarketplaceService, player, definition.passId)
	if not ok then
		clearBuying(key)
		render()
	end
end

local function redeem(rawCode: string)
	local current = view
	if current == nil or redeemRequest ~= nil then
		return
	end
	local code = string.gsub(rawCode, "%s", "")
	if code == "" then
		current:SetCodeResult(COPY.CODE_EMPTY, false)
		return
	end
	SoundCues.play("ui_click")
	local requestId = nextRequestId()
	redeemRequest = requestId
	lateRedeem = nil
	current:SetCodeResult(COPY.CODE_SENDING, true)
	-- The server cuts and checks the code; send only a bounded string.
	Packets.ShopRequest.send({
		action = ShopNetwork.Action.Redeem,
		requestId = requestId,
		code = string.sub(code, 1, ShopConfig.CODE.MAX_INPUT_BYTES),
		recipientUserId = 0,
	})
	redeemWake = task.delay(ShopConfig.DELIVERY_TIMEOUT_SECONDS, function()
		redeemWake = nil
		if redeemRequest == requestId then
			-- Free the button, but still show the answer if it comes late.
			redeemRequest = nil
			lateRedeem = requestId
			local latest = view
			if latest then
				latest:SetCodeResult(COPY.CODE_RESULTS.NotReady, false)
			end
		end
	end)
end

local function findCard(key: string): ShopPresentation.Card?
	local model = buildModel()
	if model.starter and model.starter.key == key then
		return model.starter
	end
	for _, list in { model.coinPacks, model.passes, model.luckyPacks } do
		for _, card in list do
			if card.key == key then
				return card
			end
		end
	end
	return nil
end

local function giftPriceText(key: string): string?
	local loaded = giftPrices[key]
	if type(loaded) == "number" then
		return tostring(loaded)
	end
	local product = ShopConfig.PRODUCTS[key]
	local pass = ShopConfig.PASSES[key]
	local base = if product then product.basePrice elseif pass then pass.basePrice else nil
	return if base then tostring(base) else nil
end

local function requestHeadshot(userId: number)
	if headshotsRequested[userId] then
		return
	end
	headshotsRequested[userId] = true
	task.spawn(function()
		local ok, image = pcall(
			Players.GetUserThumbnailAsync,
			Players,
			userId,
			Enum.ThumbnailType.HeadShot,
			Enum.ThumbnailSize.Size48x48
		)
		if ok and type(image) == "string" then
			headshots[userId] = image
			local current = gift
			local currentView = view
			if current and currentView and currentView:IsPickerOpen() then
				refreshPicker()
			end
		end
	end)
end

-- Rebuilds the picker's rows and confirm line from the gift state.
refreshPicker = function()
	local current, currentView = gift, view
	if current == nil or currentView == nil or not currentView:IsPickerOpen() then
		return
	end
	local pass = ShopConfig.PASSES[current.key]
	local rows: { ShopView.PickerRow } = {}
	local others = Players:GetPlayers()
	table.sort(others, function(a, b)
		return a.DisplayName < b.DisplayName
	end)
	local selectedName: string? = nil
	for _, other in others do
		if other ~= player then
			local reason = current.refusals[other.UserId]
			-- Pass ownership is on every player's attributes; other refusals come
			-- from the server (a player's region isn't shared).
			if reason == nil and pass ~= nil and other:GetAttribute(pass.attribute) == true then
				reason = COPY.GIFT.OWNS_PASS
			end
			if reason ~= nil and current.selected == other.UserId then
				current.selected = nil
			end
			local selected = current.selected == other.UserId
			if selected then
				selectedName = other.DisplayName
			end
			requestHeadshot(other.UserId)
			table.insert(rows, {
				userId = other.UserId,
				name = other.DisplayName,
				headshot = headshots[other.UserId] or "",
				state = if reason then "Unavailable" elseif selected then "Selected" else "Idle",
				reason = reason,
			})
		end
	end
	if current.selected ~= nil and selectedName == nil then
		current.selected = nil
	end
	currentView:SetPickerRows(rows)
	local busy = current.requestId ~= nil or current.prompting
	currentView:SetPickerConfirm({
		lineText = if selectedName then string.format(COPY.GIFT.CONFIRM, selectedName) else COPY.GIFT.PICK,
		priceText = if selectedName then giftPriceText(current.key) else nil,
		canSend = selectedName ~= nil and not busy,
	})
end

local function closeGift()
	gift = nil
	local current = view
	if current then
		current:ClosePicker()
	end
	render()
end

local function openGift(key: string)
	local current = view
	local card = findCard(key)
	if current == nil or card == nil or not card.giftable or sendingGift or not current:HasPicker() then
		return
	end
	SoundCues.play("ui_click")
	gift = {
		key = key,
		selected = nil,
		refusals = {},
		requestId = nil,
		lateRequestId = nil,
		prompting = false,
		delivered = false,
	}
	current:OpenPicker({
		icon = card.icon,
		nameText = card.nameText,
		contentsText = ShopPresentation.GiftContentsText(card),
	})
	refreshPicker()
	render()
end

local function pickPlayer(userId: number)
	local current = gift
	if current == nil or current.requestId ~= nil or current.prompting then
		return
	end
	SoundCues.play("ui_click")
	current.selected = userId
	local currentView = view
	if currentView then
		currentView:SetPickerStatus("")
	end
	refreshPicker()
end

-- Asks the server to save who the gift is for; its Ready opens the prompt.
local function sendGift()
	local current, currentView = gift, view
	if
		current == nil
		or currentView == nil
		or current.selected == nil
		or current.requestId ~= nil
		or current.prompting
	then
		return
	end
	local id = ShopConfig.GIFT_PRODUCTS[current.key]
	if id == nil or id == 0 then
		-- Studio preview of a gift whose "Gift:" product doesn't exist yet.
		currentView:SetPickerStatus(COPY.GIFT.UNSET)
		return
	end
	SoundCues.play("ui_click")
	local requestId = nextRequestId()
	current.requestId = requestId
	currentView:SetPickerStatus(COPY.GIFT.CHECKING)
	refreshPicker()
	render()
	Packets.ShopRequest.send({
		action = ShopNetwork.Action.Intent,
		requestId = requestId,
		code = current.key,
		recipientUserId = current.selected :: number,
	})
	task.delay(ShopConfig.DELIVERY_TIMEOUT_SECONDS, function()
		local latest = gift
		if latest and latest.requestId == requestId then
			latest.requestId = nil
			latest.lateRequestId = requestId
			local latestView = view
			if latestView then
				latestView:SetPickerStatus(COPY.GIFT.RESULTS.NotReady)
			end
			refreshPicker()
			render()
		end
	end)
end

local function stopSending()
	sendingGift = false
	local wake = sendingWake
	sendingWake = nil
	if wake and coroutine.status(wake) ~= "dead" then
		task.cancel(wake)
	end
end

local function onGiftResult(result: ShopNetwork.GiftResult)
	local name = giftResultNames[result.result] or "Refused"
	if result.requestId == 0 then
		local current = gift
		if
			(name == "Sent" or name == "ReturnedToBuyer")
			and current ~= nil
			and current.prompting
			and current.key == result.productKey
		then
			-- Delivered while the buyer is still on Roblox's success screen.
			current.delivered = true
		end
		if name == "Sent" then
			stopSending()
			announce(
				ART.GIFT,
				if result.otherName ~= ""
					then string.format(COPY.GIFT.SENT, result.otherName)
					else COPY.GIFT.SENT_SOMEONE
			)
		elseif name == "ReturnedToBuyer" then
			stopSending()
			announce(ART.GIFT, COPY.GIFT.RETURNED)
		elseif name == "Received" then
			showNotice(
				string.format(
					COPY.GIFT.RECEIVED,
					result.otherName,
					ShopPresentation.GiftItemText(result.productKey, result.coins, result.lucky)
				)
			)
			local currentView = view
			if currentView and result.lucky > 0 then
				currentView:PopLucky()
			end
		end
		render()
		return
	end
	local current, currentView = gift, view
	if
		current == nil
		or currentView == nil
		or (result.requestId ~= current.requestId and result.requestId ~= current.lateRequestId)
	then
		return
	end
	local late = result.requestId == current.lateRequestId
	current.requestId = nil
	current.lateRequestId = nil
	if name == "Ready" then
		-- A late Ready still opens the prompt if the same gift is on screen.
		if late and (current.selected == nil or current.prompting) then
			return
		end
		local id = ShopConfig.GIFT_PRODUCTS[current.key]
		current.prompting = true
		current.delivered = false
		currentView:SetPickerStatus("")
		refreshPicker()
		render()
		-- Free SEND GIFT if Roblox never reports the prompt closing.
		local prompted = current
		if giftPromptWake and coroutine.status(giftPromptWake) ~= "dead" then
			task.cancel(giftPromptWake)
		end
		giftPromptWake = task.delay(UI.PROMPT_TIMEOUT_SECONDS, function()
			giftPromptWake = nil
			if gift == prompted and prompted.prompting then
				prompted.prompting = false
				refreshPicker()
				render()
			end
		end)
		local ok = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, id)
		if not ok then
			current.prompting = false
			currentView:SetPickerStatus(COPY.GIFT.PROMPT_FAILED)
			refreshPicker()
			render()
		end
		return
	end
	local message = COPY.GIFT.RESULTS[name] or COPY.GIFT.RESULTS.Refused
	if (name == "Owned" or name == "HasStarter" or name == "Restricted") and current.selected then
		current.refusals[current.selected :: number] = message
	end
	currentView:SetPickerStatus(message)
	refreshPicker()
	render()
end

local function onResult(result: ShopNetwork.Result)
	local name = resultNames[result.result] or "Invalid"
	local granted = name == "Granted"
	local grantIcon = if result.coins > 0 or result.lucky == 0 then ART.COIN else ART.LUCKY
	if result.requestId == 0 then
		-- A purchase delivered by ProcessReceipt.
		if not granted then
			return
		end
		if buying[result.productKey] == "Prompt" then
			grantedDuringPrompt[result.productKey] = true
		end
		clearBuying(result.productKey)
		toast(grantIcon, ShopPresentation.GrantText(result.coins, result.lucky))
		local current = view
		local from = heldStarDust
		heldStarDust = nil
		if current and snapshot and result.coins > 0 then
			local to = snapshot.starDust
			current:CountUp(from or math.max(0, to - result.coins), to)
		elseif current and from ~= nil then
			current:ReleaseCoins()
		end
		if current and result.lucky > 0 then
			current:PopLucky()
		end
		render()
		return
	end
	-- A gift Intent sent before the profile was ready gets a shop NotReady.
	local pendingGift = gift
	if pendingGift ~= nil and pendingGift.requestId ~= nil and result.requestId == pendingGift.requestId then
		pendingGift.requestId = nil
		local currentView = view
		if currentView then
			currentView:SetPickerStatus(COPY.GIFT.RESULTS.NotReady)
		end
		refreshPicker()
		render()
		return
	end
	if result.requestId ~= redeemRequest and result.requestId ~= lateRedeem then
		return
	end
	redeemRequest = nil
	lateRedeem = nil
	local wake = redeemWake
	redeemWake = nil
	if wake and coroutine.status(wake) ~= "dead" then
		task.cancel(wake)
	end
	local current = view
	if current == nil then
		return
	end
	current:SetCodeResult(ShopPresentation.CodeResultText(name, result.coins, result.lucky), granted)
	if granted then
		current:ClearCode()
		toast(grantIcon, ShopPresentation.GrantText(result.coins, result.lucky))
	end
end

local function onSnapshot(data: ShopNetwork.Snapshot)
	-- The receipt publishes the new balance before its grant result arrives.
	-- Hold the header on the old one so the result can count up from it.
	local previous = snapshot
	local current = view
	local delivering = false
	for _, state in buying do
		if state == "Delivering" then
			delivering = true
		end
	end
	if
		heldStarDust == nil
		and delivering
		and previous ~= nil
		and data.starDust > previous.starDust
		and current ~= nil
		and current:IsOpen()
	then
		heldStarDust = previous.starDust
		current:HoldCoins(previous.starDust)
	end
	local owned = table.clone(data.ownedPasses)
	snapshot = {
		starDust = data.starDust,
		luckyRerolls = data.luckyRerolls,
		starterBought = data.starterBought,
		dealKey = data.dealKey,
		dealBought = data.dealBought,
		nextResetAt = data.nextResetAt,
		randomRestricted = data.randomRestricted,
		ownedPasses = owned,
	}
	-- A pass purchase is done once the server sees the pass.
	for key, definition in ShopConfig.PASSES do
		if buying[key] ~= nil and table.find(owned, key) ~= nil then
			clearBuying(key)
			toast(definition.icon, string.format(COPY.TOAST_PASS, definition.nameText))
		end
	end
	render()
end

local function unbind()
	local current = view
	gift = nil
	view = nil
	boundGui = nil
	for _, connection in guiConnections do
		connection:Disconnect()
	end
	table.clear(guiConnections)
	ContextActionService:UnbindAction(CLOSE_ACTION)
	stopTimer()
	heldStarDust = nil
	local disconnect = disconnectLink
	disconnectLink = nil
	if disconnect then
		disconnect()
	end
	if current then
		current:Destroy()
	end
end

local function tryBind()
	if view ~= nil then
		return
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local gui = if playerGui then playerGui:FindFirstChild(UI.GUI_NAME) else nil
	if gui == nil or not gui:IsA("ScreenGui") then
		return
	end
	local bound = ShopView.new(gui, {
		onTab = setTab,
		onClose = Controller.Close,
		onBuyProduct = buyProduct,
		onBuyPass = buyPass,
		onRedeem = redeem,
		onGift = openGift,
		onPickPlayer = pickPlayer,
		onSendGift = sendGift,
		onClosePicker = closeGift,
	}, reducedMotion)
	if bound == nil then
		if not warnedIncomplete then
			warnedIncomplete = true
			warn("[ShopController] ShopUI is missing a required child; see docs/specs/lobby-shop.md UI handoff")
		end
		return
	end
	view = bound
	boundGui = gui
	-- Other screens' shop buttons only count as handled while there's a shop
	-- to show (ShopLink.Open returns false otherwise).
	if ShopConfig.ENABLED and disconnectLink == nil then
		disconnectLink = ShopLink.OnOpen(function(tab: string)
			Controller.Open(tab)
		end)
	end
	table.insert(guiConnections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyFit))
	table.insert(
		guiConnections,
		gui.AncestryChanged:Connect(function()
			if gui.Parent == nil then
				unbind()
				task.defer(tryBind)
			end
		end)
	)
	applyFit()
	render()
end

local function onBlockingChanged()
	if isBlocked() then
		if isOpen() then
			Controller.Close()
		end
		return
	end
	local pending = pendingOpen
	if pending then
		pendingOpen = nil
		if os.clock() <= pending.deadline then
			openNow(pending.tab)
		end
	end
end

function Controller.Init()
	if initialized then
		return
	end
	initialized = true
	Packets.ShopSnapshot.listen(onSnapshot)
	Packets.ShopResult.listen(onResult)
	Packets.GiftResult.listen(onGiftResult)
	-- The picker follows who's in the server.
	local function playersChanged()
		if gift ~= nil then
			refreshPicker()
		end
	end
	Players.PlayerAdded:Connect(playersChanged)
	Players.PlayerRemoving:Connect(function()
		task.defer(playersChanged)
	end)
	for _, attribute in BLOCKING_ATTRIBUTES do
		player:GetAttributeChangedSignal(attribute):Connect(onBlockingChanged)
	end
	if RunService:IsStudio() then
		player:GetAttributeChangedSignal(UI.STUDIO_OPEN_ATTRIBUTE):Connect(function()
			local tab = player:GetAttribute(UI.STUDIO_OPEN_ATTRIBUTE)
			if type(tab) == "string" and tab ~= "" then
				Controller.Open(tab)
			end
		end)
	end
	MarketplaceService.PromptProductPurchaseFinished:Connect(
		function(userId: number, productId: number, isPurchased: boolean)
			if userId ~= player.UserId then
				return
			end
			local giftKey = giftKeys[productId]
			local current = gift
			if giftKey ~= nil and current ~= nil and current.prompting and current.key == giftKey then
				current.prompting = false
				if giftPromptWake and coroutine.status(giftPromptWake) ~= "dead" then
					task.cancel(giftPromptWake)
				end
				giftPromptWake = nil
				if isPurchased and current.delivered then
					-- The server already said Sent while the prompt was open.
					closeGift()
				elseif isPurchased then
					-- Paid: the picker's job is done; the server sends it.
					sendingGift = true
					closeGift()
					announce(ART.GIFT, COPY.GIFT.SENDING)
					sendingWake = task.delay(ShopConfig.DELIVERY_TIMEOUT_SECONDS, function()
						sendingWake = nil
						if sendingGift then
							sendingGift = false
							toast(ART.GIFT, COPY.ARRIVING_SOON)
							render()
						end
					end)
				else
					refreshPicker()
				end
				render()
				return
			end
			local key = productKeys[productId]
			if key == nil then
				return
			end
			if grantedDuringPrompt[key] then
				-- Granted while the prompt was still open: nothing left to wait for.
				grantedDuringPrompt[key] = nil
				clearBuying(key)
				render()
				return
			end
			-- A purchase still gets its delivery state after a prompt timeout.
			if isPurchased then
				awaitDelivery(key)
			elseif buying[key] == "Prompt" then
				clearBuying(key)
				render()
			end
		end
	)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(
		function(buyer: Player, passId: number, wasPurchased: boolean)
			local key = passKeys[passId]
			if buyer ~= player or key == nil then
				return
			end
			if wasPurchased then
				local current = snapshot
				if current == nil or table.find(current.ownedPasses, key) == nil then
					awaitDelivery(key)
				end
			elseif buying[key] == "Prompt" then
				clearBuying(key)
				render()
			end
		end
	)
end

function Controller.Start()
	local playerGui = player:WaitForChild("PlayerGui")
	playerGui.ChildAdded:Connect(function(added: Instance)
		if added.Name == UI.GUI_NAME then
			-- The tree arrives whole from StarterGui; children may lag a frame.
			task.defer(tryBind)
		end
	end)
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	tryBind()
	if not ShopConfig.ENABLED then
		-- The server isn't listening; receipts still deliver on their own.
		return
	end
	sync()
	while snapshot == nil do
		task.wait(UI.SYNC_RETRY_SECONDS)
		if snapshot == nil then
			sync()
		end
	end
end

return Controller
