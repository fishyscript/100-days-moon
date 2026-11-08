--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local ClassMenuView = require(script.Parent.Parent.UI.ClassMenuView)
local CONFIG = require(ReplicatedStorage.Shared.Config.GameConfig).LOBBY_CLASSES
local CLASSES = require(ReplicatedStorage.Shared.Config.ClassConfig)
local Tests = {}
local function at(root: Instance, path: string): any
	local current = root
	for _, name in string.split(path, ".") do
		local child = current:FindFirstChild(name)
		assert(child, `Missing authored node {path}`)
		current = child
	end
	return current
end
local function rows(parent: Instance, attribute: string): { any }
	local result = {}
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") and child.Visible and child:GetAttribute(attribute) ~= nil then
			table.insert(result, child)
		end
	end
	return result
end
function Tests.Run(): { casesTested: number }
	local source = Players.LocalPlayer.PlayerGui:FindFirstChild("ClassUI")
	assert(source and source:IsA("ScreenGui"), "Authored ClassUI ScreenGui required")
	local clones: { ScreenGui } = {}
	local views: { any } = {}
	local cases = 0
	local function check(value: boolean, message: string)
		assert(value, message)
		cases += 1
	end
	local function snapshot(): any
		return {
			ready = true,
			stockReady = true,
			starDust = 99,
			equippedClassId = "Astronaut",
			ownedClassIds = { "Astronaut" },
			busy = false,
			awaiting = false,
			message = "",
			requestId = 0,
			revision = 1,
			snapshotSequence = 1,
			stockDay = 1,
			stockRollSerial = 0,
			inStockClassIds = { "Astronaut", "Prospector" },
			resetAt = Workspace:GetServerTimeNow() + 120,
			luckyAvailable = true,
			resultRequestId = 0,
			resultCode = "",
		}
	end
	-- Pages the class menu asked the shop to open (the coin + and an empty Lucky
	-- button), and whether a shop is listening to open them.
	local shopOpens: { string } = {}
	local shopListening = true
	local function fixture(): (any, ScreenGui, () -> number, () -> number, () -> number)
		local gui = source:Clone() :: ScreenGui
		-- PlayerGui may already be bound by the controller; keep its art and discard runtime additions.
		for _, item in gui:GetDescendants() do
			if
				item:GetAttribute("ClassId") ~= nil
				or item:GetAttribute("PerkKind") ~= nil
				or item.Name == "ClassMenuMotionScale"
				or item.Name == "StockCountdown"
				or item.Name == "ActionStatus"
				or item.Name == "NormalHeader"
				or item.Name == "LuckyHeader"
			then
				item:Destroy()
			end
		end
		gui.Name = "ClassUIQAClone"
		gui.Enabled = true
		gui.Parent = Players.LocalPlayer.PlayerGui
		table.insert(clones, gui)
		local actions, rerolls, closes = 0, 0, 0
		local view: any = ClassMenuView.new(gui, CONFIG, function()
			closes += 1
		end, function()
			actions += 1
		end, function()
			rerolls += 1
		end, function(page: string): boolean
			if not shopListening then
				return false
			end
			table.insert(shopOpens, page)
			return true
		end)
		table.insert(views, view)
		return view,
			gui,
			function()
				return actions
			end,
			function()
				return rerolls
			end,
			function()
				return closes
			end
	end
	local ok, err = pcall(function()
		local regression, regressionGui = fixture()
		local previousReduced = Players.LocalPlayer:GetAttribute("ReducedHudMotion")
		local failures: { string } = {}
		Players.LocalPlayer:SetAttribute("ReducedHudMotion", false)
		regression:SetInteractive(true)
		regression:_Activate("Odds", nil)
		regression:CloseOdds()
		Players.LocalPlayer:SetAttribute("ReducedHudMotion", true)
		task.wait(CONFIG.UI.ODDS_CLOSE_SECONDS + 0.05)
		if regression:IsOddsOpen() or at(regressionGui, "OddsF").Visible then
			table.insert(failures, "Reduced motion during Odds close stranded visible panel")
		end
		Players.LocalPlayer:SetAttribute("ReducedHudMotion", false)
		local regressionLabel = at(regressionGui, "CurrencyH.Holder.CoinsValueT")
		local regressionMotion = regression:GetReveal()
		regressionMotion:SetReducedMotion(false)
		regressionMotion:Balance(regressionLabel, 100, true)
		regressionMotion:Balance(regressionLabel, 200, false)
		regressionMotion:Balance(regressionLabel, 100, false)
		task.wait(CONFIG.UI.BALANCE_SECONDS + 0.1)
		if regressionLabel.Text ~= "100" then
			table.insert(failures, "Same-frame balance retarget retained obsolete endpoint")
		end
		Players.LocalPlayer:SetAttribute("ReducedHudMotion", previousReduced)
		check(#failures == 0, table.concat(failures, "; "))
		-- Disabled source ScreenGui Absolute values can remain cached/zero. Compare
		-- against a rendered pristine clone in the same viewport instead.
		local layoutReference = source:Clone() :: ScreenGui
		layoutReference.Name = "ClassUILayoutReference"
		for _, item in layoutReference:GetDescendants() do
			if item.Name == "ClassMenuMotionScale" then
				item:Destroy()
			end
		end
		layoutReference.Enabled = true
		layoutReference.Parent = Players.LocalPlayer.PlayerGui
		table.insert(clones, layoutReference)
		local view, gui, actions, rerolls, closes = fixture()
		RunService.RenderStepped:Wait()
		RunService.RenderStepped:Wait()
		local bottomBaseline = at(layoutReference, "BottomButtons.BuyB")
		check(
			at(gui, "BottomButtons.BuyB").AbsolutePosition == bottomBaseline.AbsolutePosition
				and at(gui, "BottomButtons.BuyB").AbsoluteSize == bottomBaseline.AbsoluteSize,
			"Action status changed authored bottom button layout"
		)
		local list = at(gui, "ClassesF.Holder.ItemsHolder.ScrollingFrame")
		local perks = at(gui, "PerksF.Holder.ItemsHolder.ScrollingFrame")
		local odds = at(gui, "OddsF.Holder.ScrollingFrame")
		local buy = at(gui, "BottomButtons.BuyB")
		local balance = at(gui, "CurrencyH.Holder.CoinsValueT")
		local baselinePosition, baselineColor = balance.Position, balance.TextColor3
		view:SetInteractive(true)
		check(
			not view:IsPreviewPoint(gui.AbsolutePosition + Vector2.new(1, 1)),
			"Preview accepted unsafe screen corner"
		)
		check(view:IsPreviewPoint(gui.AbsolutePosition + gui.AbsoluteSize * 0.5), "Safe central NPC preview rejected")
		for _, scrolling in { list, perks } do
			check(
				not view:IsPreviewPoint(scrolling.AbsolutePosition + scrolling.AbsoluteSize * 0.5),
				"Visible list accepted preview zoom"
			)
		end
		check(buy.T.Text == "LOADING" and not buy.Interactable, "Loading enabled transactions")
		local state = snapshot()
		view:SetShopSnapshot(state)
		check(at(gui, "CurrencyH.Holder.CoinsValueT").Text == "99", "First ready balance did not snap")
		state.ready = false
		view:SetShopSnapshot(state)
		state.ready = true
		view:SetShopSnapshot(state)
		check(
			at(gui, "CurrencyH.Holder.CoinsValueT").Text == "99",
			"Unchanged balance stayed loading after reconnection"
		)
		check(
			#rows(list, "ClassId") == #CONFIG.ORDER and #rows(odds, "ClassId") == #CLASSES.SHOP_ORDER,
			"Catalog must list every menu class and odds only the shop classes"
		)
		-- The Pioneer is earned on Daily Rewards' Day 7: listed, never priced or rolled.
		local pioneer = at(list, "Pioneer")
		local pioneerExclusive = CLASSES.DEFINITIONS.Pioneer.exclusive :: any
		check(
			pioneer.Holder.PriceH.CoinValueT.Text == pioneerExclusive.priceText
				and pioneer.Holder.StockButton.StockT.Text == pioneerExclusive.stockText,
			"Pioneer row must show where it's earned in place of price and stock"
		)
		check(odds:FindFirstChild("Pioneer") == nil, "Pioneer must have no odds row")
		for _, id in CLASSES.SHOP_ORDER do
			check(
				at(odds, id .. ".ChanceT").Text == `{math.round(CLASSES.SHOP.STOCK_ODDS[id].normal * 100)}%`,
				`{id} odds row missing or wrong`
			)
		end
		local recruitPerks = rows(perks, "PerkKind")
		check(
			#recruitPerks == 1
				and recruitPerks[1]:GetAttribute("PerkKind") == "None"
				and recruitPerks[1].T.Text == CONFIG.NO_PERKS_TEXT,
			"Recruit must show one plain No perks row and no bonuses or drawbacks"
		)
		check(
			recruitPerks[1].ImageTransparency == 1,
			`Recruit's No perks row must hide the row art ({recruitPerks[1].ImageTransparency})`
		)
		check(not recruitPerks[1].Icon.Visible, "Recruit's No perks row must hide the icon")
		local recruit, salvager = at(list, "Astronaut"), at(list, "Prospector")
		check(recruit.Holder.PriceH.CoinValueT.Text == "FREE", "Recruit price not FREE")
		check(
			recruit.Holder.Image == at(recruit, "Holder.Active").Value
				and salvager.Holder.Image == at(salvager, "Holder.Default").Value,
			"Artist selection assets not bound"
		)
		local template = at(source, "ClassesF.Holder.ItemsHolder.ScrollingFrame.ClassTemp")
		check(
			salvager.Size == template.Size
				and salvager.Holder.ClassNameT.FontFace == template.Holder.ClassNameT.FontFace
				and salvager.Holder.Line.Image == template.Holder.Line.Image,
			"Authored geometry/fonts/art changed"
		)
		view:SetClass("Prospector")
		check(gui:GetAttribute("EquippedClassId") == "Astronaut", "Preview mutated equipped identity")
		check(buy.T.Text == "BUY" and buy.Interactable, "Unaffordable eligible BUY not tappable")
		check(
			at(gui, "TopInfoH.ClassH.ClassT").Text == CONFIG.DEFINITIONS.Astronaut.displayName,
			"Details swapped before fade midpoint"
		)
		task.wait(CONFIG.MOTION.DETAILS_OUT_SECONDS + 0.01)
		check(
			at(gui, "TopInfoH.ClassH.ClassT").Text == CONFIG.DEFINITIONS.Prospector.displayName,
			"Details did not swap at fade midpoint"
		)
		local sourcePerks = at(source, "PerksF.Holder.ItemsHolder.ScrollingFrame")
		check(
			at(perks, "PlusH.T").TextTransparency == at(sourcePerks, "PlusH.T").TextTransparency
				and at(perks, "MinH.T").TextTransparency == at(sourcePerks, "MinH.T").TextTransparency,
			"Details animation changed hidden perk templates"
		)
		task.wait(CONFIG.MOTION.DETAILS_IN_SECONDS + 0.02)
		for _, perk in rows(perks, "PerkKind") do
			local templateName = if perk:GetAttribute("PerkKind") == "Negative" then "MinH.T" else "PlusH.T"
			check(
				perk.T.TextTransparency == at(sourcePerks, templateName).TextTransparency,
				"Visible perk text stayed transparent after details settled"
			)
		end
		-- Every class on sale except Recruit lists a benefit and a drawback.
		for _, id in CLASSES.SHOP_ORDER do
			if id ~= CLASSES.DEFAULT_CLASS_ID and id ~= "Prospector" then
				view:SetClass(id)
				task.wait(CONFIG.MOTION.DETAILS_OUT_SECONDS + CONFIG.MOTION.DETAILS_IN_SECONDS + 0.03)
				local kinds: { [string]: boolean } = {}
				for _, perk in rows(perks, "PerkKind") do
					kinds[perk:GetAttribute("PerkKind")] = true
				end
				check(kinds.Positive == true and kinds.Negative == true, `{id} shows a benefit and a drawback`)
			end
		end
		view:SetClass("Pioneer")
		task.wait(CONFIG.MOTION.DETAILS_OUT_SECONDS + CONFIG.MOTION.DETAILS_IN_SECONDS + 0.03)
		check(
			buy.T.Text == CONFIG.UI.LOCKED_ACTION_TEXT and not buy.Interactable,
			"An unowned Pioneer must read LOCKED and not be tappable"
		)
		local pioneerKinds: { [string]: number } = {}
		for _, perk in rows(perks, "PerkKind") do
			local kind = perk:GetAttribute("PerkKind")
			pioneerKinds[kind] = (pioneerKinds[kind] or 0) + 1
		end
		check(
			pioneerKinds.Positive == 2 and pioneerKinds.Negative == nil,
			"Pioneer must show its two benefits and no drawback"
		)
		view:SetClass("Prospector")
		task.wait(CONFIG.MOTION.DETAILS_OUT_SECONDS + CONFIG.MOTION.DETAILS_IN_SECONDS + 0.03)
		view:_Activate("Buy", nil)
		check(
			actions() == 0 and gui:GetAttribute("BalanceFeedbackCount") == 1,
			"Unaffordable buy sent intent or omitted feedback"
		)
		view:_Activate("Reroll", nil)
		check(rerolls() == 1, "Affordable reroll did not forward")
		state.starDust = 24
		view:SetShopSnapshot(state)
		view:_Activate("Reroll", nil)
		check(rerolls() == 1 and gui:GetAttribute("BalanceFeedbackCount") == 2, "Unaffordable reroll forwarded")
		local plus, minus, none = 0, 0, 0
		for _, row in rows(perks, "PerkKind") do
			local kind = row:GetAttribute("PerkKind")
			if kind == "Positive" then
				plus += 1
			elseif kind == "Negative" then
				minus += 1
			else
				none += 1
			end
		end
		check(plus == 1 and minus == 1 and none == 0, "Salvager perk count incorrect")
		-- Back to Recruit after the details fade: the row is rebuilt and the fade keeps its art hidden.
		view:SetClass("Astronaut")
		task.wait(CONFIG.MOTION.DETAILS_OUT_SECONDS + CONFIG.MOTION.DETAILS_IN_SECONDS + 0.03)
		local returned = rows(perks, "PerkKind")
		check(
			#returned == 1 and returned[1]:GetAttribute("PerkKind") == "None",
			"Returning to Recruit must show only the No perks row"
		)
		check(
			returned[1].ImageTransparency == 1
				and not returned[1].Icon.Visible
				and returned[1].T.TextTransparency == at(sourcePerks, "PlusH.T").TextTransparency,
			"The faded-in No perks row must keep its art hidden and its text visible"
		)
		view:SetClass("Prospector")
		task.wait(CONFIG.MOTION.DETAILS_OUT_SECONDS + CONFIG.MOTION.DETAILS_IN_SECONDS + 0.03)
		check(
			at(odds, "Prospector.ChanceT").Text == "50%" and at(odds, "Prospector.LuckyChanceT").Text == "90%",
			"Odds columns incorrect"
		)
		check(
			at(gui, "StockCountdown").BackgroundTransparency == 1
				and at(gui, "StockCountdown").Position.Y.Offset
					>= at(gui, "ClassesF").AbsolutePosition.Y + at(gui, "ClassesF").AbsoluteSize.Y,
			"Countdown is not plain text below Classes"
		)
		state.inStockClassIds = { "Astronaut" }
		view:SetShopSnapshot(state)
		check(buy.T.Text == "NO STOCK" and not buy.Interactable, "Unavailable BUY enabled")
		state.ownedClassIds = { "Astronaut", "Prospector" }
		view:SetShopSnapshot(state)
		check(
			buy.T.Text == "EQUIP" and buy.Interactable and salvager.Holder.OwnedT.Text == "Owned",
			"Owned No Stock class cannot equip"
		)
		state.busy = true
		view:SetShopSnapshot(state)
		check(
			buy.T.Text == "SAVING" and not buy.Interactable and at(gui, "BottomButtons.BackB").Interactable,
			"Saving blocks Back or allows mutation"
		)
		state.busy = false
		state.equippedClassId = "Prospector"
		view:SetShopSnapshot(state)
		check(buy.T.Text == "EQUIPPED" and not buy.Interactable, "Equipped class allows mutation")
		local expiring = snapshot()
		expiring.starDust = 100
		expiring.resetAt = Workspace:GetServerTimeNow() + 0.02
		view:SetShopSnapshot(expiring)
		task.wait(0.05)
		view:_Activate("Buy", nil)
		view:_Activate("Reroll", nil)
		check(actions() == 0 and rerolls() == 1, "Expired stock forwarded a stale rendered intent")
		local affordable = snapshot()
		affordable.starDust = 200
		view:SetShopSnapshot(affordable)
		view:_Activate("Buy", nil)
		check(actions() == 1, "Affordable in-stock unowned BUY did not forward")
		view:_Activate("Odds", nil)
		check(view:IsOddsOpen() and not view:IsPreviewPoint(Vector2.new(600, 300)), "Odds permits preview zoom")
		local pointer = {}
		view:_BeginPointer(pointer, Vector2.new(10, 10))
		view:_EndPointer(pointer, Vector2.new(10, 10))
		view:_Activate("Buy", pointer)
		check(not view:IsOddsOpen() and actions() == 1, "Odds tap clicked through BUY")
		view:_Activate("Odds", nil)
		view:_BeginPointer(pointer, Vector2.new(10, 10))
		view:_MovePointer(pointer, Vector2.new(10, 100))
		view:_EndPointer(pointer, Vector2.new(10, 100))
		check(view:IsOddsOpen(), "Scroll drag dismissed Odds")
		local second = {}
		view:_BeginPointer(pointer, Vector2.new(10, 10))
		view:_BeginPointer(second, Vector2.new(100, 10))
		view:_EndPointer(pointer, Vector2.new(10, 10))
		view:_EndPointer(second, Vector2.new(100, 10))
		check(view:IsOddsOpen(), "Multi-touch dismissed Odds")
		view:CloseOdds()
		local feedbackCount = gui:GetAttribute("BalanceFeedbackCount")
		view:_Activate("Icon", nil)
		check(actions() == 1 and rerolls() == 1, "Coin icon emitted shop action")
		check(
			shopOpens[#shopOpens] == "Coins" and gui:GetAttribute("BalanceFeedbackCount") == feedbackCount,
			"Coin icon didn't open the shop's coin packs, or counted as balance feedback"
		)
		-- Lucky button: a count while the player has Lucky Rerolls, GET (opens the
		-- shop) with none, hidden where rerolls are banned.
		local luckyButton = at(gui, "ClassesF.Holder.RollButtons.LuckyRerollB")
		local normalButton = at(gui, "ClassesF.Holder.RollButtons.RerollB")
		local luckyState: any = snapshot()
		luckyState.luckyAvailable = false
		luckyState.luckyRerolls = 0
		view:SetShopSnapshot(luckyState)
		check(luckyButton.PriceH.PriceT.Text == "GET", "Empty Lucky button didn't say GET")
		view:_Activate("Lucky", nil)
		check(
			shopOpens[#shopOpens] == "Lucky" and rerolls() == 1,
			"Empty Lucky button rerolled or didn't open the shop"
		)
		luckyState.luckyAvailable = true
		luckyState.luckyRerolls = 3
		view:SetShopSnapshot(luckyState)
		check(luckyButton.PriceH.PriceT.Text == "x3", "Lucky count not shown")
		view:_Activate("Lucky", nil)
		check(rerolls() == 2 and #shopOpens == 2, "Lucky with saved rerolls didn't roll")
		-- Studio's free roll: the server sends no count, so the button reads TEST.
		luckyState.luckyRerolls = 0
		view:SetShopSnapshot(luckyState)
		check(luckyButton.PriceH.PriceT.Text == "TEST", "Studio Lucky button didn't say TEST")
		luckyState.randomRestricted = true
		view:SetShopSnapshot(luckyState)
		check(not luckyButton.Visible and not normalButton.Visible, "Rerolls shown in a restricted region")
		check(not luckyButton.Interactable and not normalButton.Interactable, "Rerolls usable in a restricted region")
		view:_Activate("Reroll", nil)
		view:_Activate("Lucky", nil)
		check(rerolls() == 2 and #shopOpens == 2, "A hidden reroll button still acted")
		-- With no shop listening, the coin + and GET keep the old coming-soon text.
		shopListening = false
		local empty: any = snapshot()
		empty.luckyAvailable = false
		empty.luckyRerolls = 0
		view:SetShopSnapshot(empty)
		view:_Activate("Lucky", nil)
		check(
			at(gui, "ActionStatus").Text == CONFIG.UI.COIN_SHOP_UNAVAILABLE_TEXT and #shopOpens == 2,
			"GET without a shop gave no feedback"
		)
		at(gui, "ActionStatus").Text = ""
		view:_Activate("Icon", nil)
		check(
			at(gui, "ActionStatus").Text == CONFIG.UI.COIN_SHOP_UNAVAILABLE_TEXT,
			"Coin + without a shop gave no feedback"
		)
		shopListening = true
		view:SetShopSnapshot(snapshot())
		check(luckyButton.Visible and normalButton.Visible, "Rerolls stayed hidden after the region check")
		local reduced = Players.LocalPlayer:GetAttribute("ReducedHudMotion")
		Players.LocalPlayer:SetAttribute("ReducedHudMotion", false)
		affordable.starDust = 450
		view:SetShopSnapshot(affordable)
		task.wait(0.05)
		check(balance.Text ~= "450", "Confirmed balance snapped instead of counting")
		affordable.starDust = 700
		view:SetShopSnapshot(affordable)
		Players.LocalPlayer:SetAttribute("ReducedHudMotion", true)
		task.wait()
		check(balance.Text == "700", "Reduced motion did not settle retargeted balance")
		view:SetShopSnapshot(snapshot())
		view:_Activate("Buy", nil)
		task.wait(CONFIG.UI.FEEDBACK_SECONDS + 0.1)
		check(
			balance.Position == baselinePosition and balance.TextColor3 == baselineColor,
			`Feedback baseline mismatch: position {balance.Position} expected {baselinePosition}; color {balance.TextColor3} expected {baselineColor}`
		)
		Players.LocalPlayer:SetAttribute("ReducedHudMotion", false)
		local motion = view:GetReveal()
		motion:SetReducedMotion(false)
		motion:Select(salvager.Holder, true)
		task.wait(CONFIG.UI.HOVER_SECONDS + 0.05)
		local selectedScale = salvager.Holder:FindFirstChildOfClass("UIScale")
		check(
			math.abs(selectedScale.Scale - CONFIG.UI.SELECTION_SCALE) < 0.0001,
			`Selected visual did not settle to shared scale: {selectedScale.Scale}, expected {CONFIG.UI.SELECTION_SCALE}`
		)
		motion:Select(salvager.Holder, false)
		task.wait(CONFIG.UI.HOVER_SECONDS + 0.05)
		check(selectedScale.Scale == 1, "Deselected visual retained scale")
		local confirmed = snapshot()
		confirmed.resultRequestId, confirmed.resultCode = 42, "Unlocked"
		view:SetShopSnapshot(confirmed)
		local successScale = buy:FindFirstChildOfClass("UIScale")
		local successColor = buy.ImageColor3
		check(
			successScale ~= nil and successScale.Scale == CONFIG.MOTION.SUCCESS_SCALE,
			"Confirmed buy omitted scale pop"
		)
		task.wait(CONFIG.MOTION.SUCCESS_SECONDS + 0.1)
		check(
			successScale.Scale == 1 and buy.ImageColor3 == successColor,
			"Success failed to settle or changed authored color"
		)
		view:SetShopSnapshot(confirmed)
		check(successScale.Scale == 1 and buy.ImageColor3 == successColor, "Sync replayed confirmed success")
		local initialResult, initialGui = fixture()
		initialResult:SetShopSnapshot(confirmed)
		check(
			at(initialGui, "BottomButtons.BuyB"):FindFirstChildOfClass("UIScale").Scale == 1,
			"View creation replayed retained success"
		)
		view:_Activate("Odds", nil)
		view:CloseOdds()
		view:_Activate("Odds", nil)
		task.wait(CONFIG.UI.ODDS_OPEN_SECONDS + 0.1)
		check(view:IsOddsOpen() and at(gui, "OddsF").Visible, "Old Odds close callback hid reopened panel")
		view:CloseOdds()
		local beforeRoll = rerolls()
		view:_Activate("Reroll", nil)
		check(rerolls() == beforeRoll + 1, "Ordinary reroll control did not forward")
		view:_Activate("Odds", nil)
		local rollPointer = {}
		view:_BeginPointer(rollPointer, Vector2.new(20, 20))
		view:_EndPointer(rollPointer, Vector2.new(20, 20))
		view:_Activate("Reroll", rollPointer)
		check(rerolls() == beforeRoll + 1, "Odds tap clicked through reroll")
		view:_Activate("Back", nil)
		check(closes() == 1, "Ordinary Back did not forward")
		view:_Activate("Odds", nil)
		local backPointer = {}
		view:_BeginPointer(backPointer, Vector2.new(20, 20))
		view:_EndPointer(backPointer, Vector2.new(20, 20))
		view:_Activate("Back", backPointer)
		check(closes() == 1, "Odds tap clicked through Back")
		view:SetClass("Prospector")
		view:_Activate("Select", nil, "Astronaut")
		check(gui:GetAttribute("SelectedClassId") == "Astronaut", "Ordinary card did not select")
		view:_Activate("Odds", nil)
		local cardPointer = {}
		view:_BeginPointer(cardPointer, Vector2.new(20, 20))
		view:_EndPointer(cardPointer, Vector2.new(20, 20))
		view:_Activate("Select", cardPointer, "Prospector")
		check(gui:GetAttribute("SelectedClassId") == "Astronaut", "Odds tap clicked through card")
		local raceView, raceGui = fixture()
		raceView:SetInteractive(true)
		local raceState = snapshot()
		raceState.starDust = 1000
		raceView:SetShopSnapshot(raceState)
		local raceMotion = raceView:GetReveal()
		raceMotion:SetReducedMotion(false)
		local raceName = at(raceGui, "TopInfoH.ClassH.ClassT")
		local raceBuy = at(raceGui, "BottomButtons.BuyB")
		local raceBadge = at(raceGui, "ClassesF.Holder.ItemsHolder.ScrollingFrame.Prospector.Holder.StockButton")
		local originalName = raceName.Text
		raceView:SetClass("Prospector")
		check(raceBuy.T.Text == "BUY" and raceBuy.Interactable, "Details animation delayed action state")
		check(raceName.Text == originalName, "Details content changed before fading out")
		task.wait(CONFIG.MOTION.DETAILS_OUT_SECONDS * 0.4)
		raceView:SetClass("Astronaut")
		task.wait(CONFIG.MOTION.DETAILS_OUT_SECONDS + CONFIG.MOTION.DETAILS_IN_SECONDS + 0.02)
		check(
			raceName.Text == originalName and raceBuy.T.Text == "EQUIPPED",
			"Superseded details callback rendered obsolete class"
		)
		local badgeText = raceBadge.StockT.Text
		raceState.inStockClassIds = { "Astronaut" }
		raceState.stockDay += 1
		raceView:SetShopSnapshot(raceState)
		check(raceBadge.StockT.Text == badgeText, "Stock changed before flip midpoint")
		task.wait(CONFIG.MOTION.STOCK_STAGGER_SECONDS + CONFIG.MOTION.STOCK_SECONDS * 0.5 - 0.02)
		check(raceBadge.StockT.Text == badgeText, "Stock changed during flip first half")
		task.wait(0.03)
		check(raceBadge.StockT.Text == "No Stock", "Stock did not change at flip midpoint")
		raceState.inStockClassIds = { "Astronaut", "Prospector" }
		raceState.stockDay += 1
		raceView:SetShopSnapshot(raceState)
		raceView:SetClass("Prospector")
		Players.LocalPlayer:SetAttribute("ReducedHudMotion", true)
		check(
			raceBadge.StockT.Text == "In Stock" and raceName.Text == CONFIG.DEFINITIONS.Prospector.displayName,
			"Reduced preference stranded pending details or stock"
		)
		local reducedPosition = at(raceGui, "TopInfoH").Position
		raceView:SetClass("Astronaut")
		task.wait(CONFIG.REDUCED_REVEAL_SECONDS + 0.02)
		check(at(raceGui, "TopInfoH").Position == reducedPosition, "Reduced details moved the panel")
		Players.LocalPlayer:SetAttribute("ReducedHudMotion", false)
		local colors: { [Instance]: { Color3 } } = {}
		for _, object in raceGui:GetDescendants() do
			if object:IsA("GuiObject") then
				local target: any = object
				colors[object] = {
					target.BackgroundColor3,
					if object:IsA("ImageLabel") or object:IsA("ImageButton")
						then target.ImageColor3
						else target.BackgroundColor3,
					if object:IsA("TextLabel") or object:IsA("TextButton")
						then target.TextColor3
						else target.BackgroundColor3,
				}
			end
		end
		raceMotion:Success(raceBuy)
		raceMotion:Feedback(at(raceGui, "ActionStatus"), raceBuy)
		raceMotion:Pulse(raceBadge, CONFIG.UI.ODDS_LUCKY_COLOR)
		task.wait(CONFIG.MOTION.SUCCESS_SECONDS + CONFIG.MOTION.SHAKE_SECONDS + 0.02)
		for object, before in colors do
			local target: any = object
			check(
				target.BackgroundColor3 == before[1]
					and (not (object:IsA("ImageLabel") or object:IsA("ImageButton")) or target.ImageColor3 == before[2])
					and (not (object:IsA("TextLabel") or object:IsA("TextButton")) or target.TextColor3 == before[3]),
				`Feedback changed authored color at {object:GetFullName()}`
			)
		end
		local swaps = 0
		raceMotion:Details({ at(raceGui, "TopInfoH") }, function()
			swaps += 1
		end)
		raceMotion:Stock({ raceBadge }, false, function()
			swaps += 1
		end)
		raceMotion:Restore()
		task.wait(CONFIG.MOTION.STOCK_SECONDS + CONFIG.MOTION.DETAILS_IN_SECONDS + 0.02)
		check(
			swaps == 0 and raceBuy.Position == at(source, "BottomButtons.BuyB").Position,
			"Restore retained delayed callbacks or displacement"
		)
		local sequenceView, sequenceGui = fixture()
		local sequenceMotion = sequenceView:GetReveal()
		sequenceMotion:SetReducedMotion(false)
		local expectedPanels: { [string]: { any } } = {
			TopInfoH = { 0.20, 0.28, Vector2.new(0, -12) },
			ClassesF = { 0.26, 0.34, Vector2.new(-40, 0) },
			PerksF = { 0.32, 0.34, Vector2.new(40, 0) },
			BottomButtons = { 0.40, 0.30, Vector2.new(0, 24) },
			CurrencyH = { 0.44, 0.25, Vector2.new(24, 0) },
		}
		local panelPositions: { [GuiObject]: UDim2 } = {}
		for _, panel in CONFIG.MOTION.PANELS do
			local object = at(sequenceGui, panel.NAME)
			panelPositions[object] = object.Position
			local expected = expectedPanels[panel.NAME]
			check(
				expected ~= nil
					and panel.DELAY == expected[1]
					and panel.SECONDS == expected[2]
					and panel.OFFSET == expected[3],
				`Panel timing/offset changed from approved choreography: {panel.NAME}`
			)
		end
		check(
			CONFIG.MOTION.CARDS_DELAY == 0.34
				and CONFIG.MOTION.CARDS_STAGGER_SECONDS == 0.05
				and CONFIG.MOTION.CARDS_SECONDS == 0.22,
			"Card choreography changed from approved .34/.05/.22 seconds"
		)
		check(
			CONFIG.MOTION.CLOSE_SECONDS == 0.18 and CONFIG.MOTION.CLOSE_DISTANCE_FACTOR == 0.5,
			"Close changed from approved simultaneous .18 seconds / half distance"
		)
		local topPanel, classesPanel = at(sequenceGui, "TopInfoH"), at(sequenceGui, "ClassesF")
		local topText = at(sequenceGui, "TopInfoH.ClassH.ClassT")
		local firstCard = at(sequenceGui, "ClassesF.Holder.ItemsHolder.ScrollingFrame.Astronaut.Holder")
		local secondCard = at(sequenceGui, "ClassesF.Holder.ItemsHolder.ScrollingFrame.Prospector.Holder")
		local firstBadge, secondBadge = firstCard.StockButton, secondCard.StockButton
		local obsoleteSwaps, unrelatedSwaps, replacementSwaps = 0, 0, 0
		sequenceMotion:Stock({ firstBadge, secondBadge }, false, function(_badge: GuiObject, index: number)
			if index == 1 then
				obsoleteSwaps += 1
			else
				unrelatedSwaps += 1
			end
		end)
		task.wait(0.03)
		sequenceMotion:Stock({ firstBadge }, false, function()
			replacementSwaps += 1
		end)
		task.wait(0.4)
		check(
			obsoleteSwaps == 0 and replacementSwaps == 1 and unrelatedSwaps == 1,
			"Stock replacement cancelled unrelated badge or retained obsolete callback"
		)
		sequenceMotion:Restore()
		local cardsVisible = 0
		local sequenceCurrent = true
		task.spawn(function()
			sequenceMotion:Open(
				function()
					return sequenceCurrent
				end,
				false,
				function()
					cardsVisible += 1
				end
			)
		end)
		local displacedTop, displacedClasses = topPanel.Position, classesPanel.Position
		task.wait(0.15)
		check(topPanel.Position == displacedTop and topText.TextTransparency == 1, "TopInfo started before .20 seconds")
		task.wait(0.07)
		check(
			topPanel.Position ~= displacedTop and topText.TextTransparency < 1,
			"TopInfo did not start at .20 seconds"
		)
		check(
			classesPanel.Position == displacedClasses and firstCard.ImageTransparency == 1,
			"Classes/cards started before .26/.34 seconds"
		)
		task.wait(0.08)
		check(
			classesPanel.Position ~= displacedClasses and firstCard.ImageTransparency == 1 and cardsVisible == 0,
			"Classes .26 reveal did not keep cards hidden until .34"
		)
		task.wait(0.06)
		check(cardsVisible == 1, "Cards waited for the final panel before enabling input")
		check(
			firstCard.ImageTransparency < 1 and secondCard.ImageTransparency == 1,
			"First card .34 start or second card .39 stagger failed"
		)
		sequenceView:SetClass("Prospector")
		task.wait(0.05)
		check(secondCard.ImageTransparency < 1, "Second card did not start at .39 seconds")
		task.wait(0.30)
		for object, position in panelPositions do
			check(object.Position == position, "Opening panel did not settle by .71 seconds")
		end
		check(
			firstCard.ImageTransparency == 0 and secondCard.ImageTransparency == 0,
			"Cards did not settle before .75 seconds"
		)
		local sequencePerks = at(sequenceGui, "PerksF.Holder.ItemsHolder.ScrollingFrame")
		local function checkPerkOpacity(message: string)
			check(
				at(sequencePerks, "PlusH.T").TextTransparency == at(sourcePerks, "PlusH.T").TextTransparency
					and at(sequencePerks, "MinH.T").TextTransparency == at(sourcePerks, "MinH.T").TextTransparency,
				message .. ": hidden template changed"
			)
			check(#rows(sequencePerks, "PerkKind") == 2, message .. ": visible perk rows missing")
			for _, perk in rows(sequencePerks, "PerkKind") do
				local templateName = if perk:GetAttribute("PerkKind") == "Negative" then "MinH.T" else "PlusH.T"
				check(
					perk.T.TextTransparency == at(sourcePerks, templateName).TextTransparency,
					message .. ": visible text stayed transparent"
				)
			end
		end
		checkPerkOpacity("Selection during opening")
		sequenceView:SetClass("Astronaut")
		task.wait(0.26)
		sequenceView:SetClass("Prospector")
		task.wait(0.26)
		checkPerkOpacity("Repeated selection after opening settled")
		local closeFinished = false
		task.spawn(function()
			closeFinished = sequenceMotion:Close(function()
				return true
			end, false)
		end)
		task.wait(0.09)
		check(
			topText.TextTransparency > 0
				and topText.TextTransparency < 1
				and firstCard.ImageTransparency > 0
				and firstCard.ImageTransparency < 1,
			"Close did not fade groups simultaneously"
		)
		for object, position in panelPositions do
			check(object.Position ~= position, "Close did not move every panel together")
		end
		task.wait(0.11)
		check(
			closeFinished and topText.TextTransparency == 1 and firstCard.ImageTransparency == 1,
			"Close did not finish after .18 seconds"
		)
		sequenceCurrent = false
		sequenceMotion:Restore()
		task.wait(0.8)
		for object, position in panelPositions do
			check(object.Position == position, "Cancelled panel tween displaced restored baseline")
		end
		sequenceCurrent = true
		task.spawn(function()
			sequenceMotion:Open(
				function()
					return sequenceCurrent
				end,
				false,
				function()
					cardsVisible += 1
				end
			)
		end)
		task.wait(0.03)
		task.spawn(function()
			sequenceMotion:Close(function()
				return true
			end, false)
		end)
		task.wait(0.8)
		check(cardsVisible == 1, "Cancelled opening delivered stale input callback")
		check(
			topText.TextTransparency == 1 and firstCard.ImageTransparency == 1,
			"Old opening callbacks resurrected closed panels"
		)
		sequenceMotion:Restore()
		sequenceMotion:SetReducedMotion(true)
		task.spawn(function()
			sequenceMotion:Open(function()
				return true
			end, true)
		end)
		task.wait(CONFIG.REDUCED_REVEAL_SECONDS + 0.02)
		for object, position in panelPositions do
			check(object.Position == position, "Reduced opening moved an authored panel")
		end
		-- This new target has not been bound by this motion owner yet.
		local authoredTarget = at(sequenceGui, "TopInfoH.ClassH")
		local authoredChildren = #authoredTarget:GetChildren()
		local authoredScale = Instance.new("UIScale")
		authoredScale.Scale = 0.8
		authoredScale.Parent = authoredTarget
		sequenceMotion:SetReducedMotion(false)
		sequenceMotion:Success(authoredTarget)
		task.wait(CONFIG.MOTION.SUCCESS_SECONDS + 0.02)
		check(
			authoredScale.Scale == 0.8 and #authoredTarget:GetChildren() == authoredChildren + 1,
			"Motion modified or duplicated an authored UIScale"
		)
		Players.LocalPlayer:SetAttribute("ReducedHudMotion", reduced)
		local explicit, explicitGui = fixture()
		check(explicit:SetClass("Prospector"), "Explicit pre-ready preview rejected")
		explicit:SetShopSnapshot(snapshot())
		check(explicitGui:GetAttribute("SelectedClassId") == "Prospector", "Saved snapshot replaced explicit preview")
		local delayed, delayedGui = fixture()
		local saved = snapshot()
		saved.equippedClassId = "Prospector"
		saved.ownedClassIds = { "Astronaut", "Prospector" }
		delayed:SetShopSnapshot(saved)
		check(delayedGui:GetAttribute("SelectedClassId") == "Prospector", "Saved visible selection ignored")
		local destroyedView, destroyedGui = fixture()
		destroyedGui:Destroy()
		check(
			pcall(function()
				destroyedView:Destroy()
			end),
			"Destroy rendered into destroyed authored GUI"
		)
		check(
			pcall(function()
				destroyedView:Destroy()
			end),
			"Destroy was not idempotent"
		)
		check(
			pcall(function()
				destroyedView:SetShopSnapshot(snapshot())
			end),
			"Late snapshot rendered into destroyed GUI"
		)
		task.wait(CONFIG.UI.COUNTDOWN_UPDATE_SECONDS + 0.1)
		local damagedView, damagedGui = fixture()
		at(damagedGui, "TopInfoH.ClassH"):Destroy()
		check(
			pcall(function()
				damagedView:Destroy()
			end),
			"Destroy rendered into missing authored descendants"
		)
	end)
	for _, view in views do
		view:Destroy()
	end
	for _, gui in clones do
		gui:Destroy()
	end
	if not ok then
		error(err)
	end
	return { casesTested = cases }
end
return Tests
