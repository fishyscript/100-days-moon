--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local ClassMenuView = require(script.Parent.Parent.UI.ClassMenuView)
local CONFIG = require(ReplicatedStorage.Shared.Config.GameConfig).LOBBY_CLASSES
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
		check(#rows(list, "ClassId") == 2 and #rows(odds, "ClassId") == 2, "Visible catalog/odds not exactly two")
		check(#rows(perks, "PerkKind") == 0, "Recruit manufactured perk rows")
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
		local plus, minus = 0, 0
		for _, row in rows(perks, "PerkKind") do
			if row:GetAttribute("PerkKind") == "Positive" then
				plus += 1
			else
				minus += 1
			end
		end
		check(plus == 1 and minus == 1, "Salvager perk count incorrect")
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
		view:_Activate("Icon", nil)
		check(actions() == 1 and rerolls() == 1, "Coin icon emitted shop action")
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
			"Selected visual did not settle to shared scale"
		)
		motion:Select(salvager.Holder, false)
		task.wait(CONFIG.UI.HOVER_SECONDS + 0.05)
		check(selectedScale.Scale == 1, "Deselected visual retained scale")
		local confirmed = snapshot()
		confirmed.resultRequestId, confirmed.resultCode = 42, "Unlocked"
		view:SetShopSnapshot(confirmed)
		check(buy.ImageColor3 == CONFIG.UI.SUCCESS_COLOR, "Confirmed buy omitted green pulse")
		task.wait(CONFIG.UI.FEEDBACK_SECONDS + 0.1)
		local settledColor = buy.ImageColor3
		view:SetShopSnapshot(confirmed)
		check(buy.ImageColor3 == settledColor, "Sync replayed confirmed success")
		local initialResult, initialGui = fixture()
		initialResult:SetShopSnapshot(confirmed)
		check(
			at(initialGui, "BottomButtons.BuyB").ImageColor3 ~= CONFIG.UI.SUCCESS_COLOR,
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
