--!strict
-- The artist's lobby HUD (StarterGui.LobbyHUD, authored in Studio) and its motion.
-- LobbyHUDController finds each button by path from the ScreenGui; a missing one is
-- skipped with a single warning. See docs/systems/LobbyHUDController.md.

export type ButtonSpec = {
	key: string,
	-- Path from the ScreenGui to the GuiButton.
	path: { string },
	-- Optional child of the button (or "" for the button itself) that turns on hover.
	spin: string?,
	spinDegrees: number?,
}

local function button(key: string, path: { string }, spin: string?, spinDegrees: number?): ButtonSpec
	return table.freeze({
		key = key,
		path = table.freeze(path),
		spin = spin,
		spinDegrees = spinDegrees,
	})
end

return table.freeze({
	GUI_NAME = "LobbyHUD",
	-- Entrance order: the side column top to bottom, then coins, then settings.
	BUTTONS = table.freeze({
		button("Shop", { "SideButtons", "ShopBH", "Button" }, "Icon", -8),
		button("Quest", { "SideButtons", "QuestBH", "Button" }, "Icon", -8),
		button("Daily", { "SideButtons", "DailyBH", "Button" }, "Icon", -8),
		button("Invite", { "SideButtons", "InviteBH", "Button" }, "Icon", -8),
		-- Added by LobbyIndexButton (the artist's HUD has none); IndexController opens the Index.
		button("Index", { "SideButtons", "IndexBH", "Button" }, "Icon", -8),
		button("Coins", { "CurrencyH", "Holder", "IconB" }, "Plus", 90),
		button("Settings", { "SettingsBH", "Button" }, "", 45),
	} :: { ButtonSpec }),
	-- The controller's own UIScale on each button; an artist's UIScale turns scale motion off.
	SCALE_NAME = "LobbyHUDMotionScale",
	MOTION = table.freeze({
		-- Direction for every tween below that doesn't name its own.
		EASE_DIRECTION = Enum.EasingDirection.Out,
		HOVER_SCALE = 1.06,
		HOVER_SECONDS = 0.12,
		HOVER_STYLE = Enum.EasingStyle.Quad,
		PRESS_SCALE = 0.9,
		PRESS_SECONDS = 0.07,
		PRESS_STYLE = Enum.EasingStyle.Quad,
		-- Release springs back past its rest size.
		RELEASE_SECONDS = 0.22,
		RELEASE_STYLE = Enum.EasingStyle.Back,
		SPIN_SECONDS = 0.18,
		SPIN_STYLE = Enum.EasingStyle.Back,
		ENTRANCE_SECONDS = 0.3,
		ENTRANCE_STYLE = Enum.EasingStyle.Back,
		ENTRANCE_STAGGER_SECONDS = 0.04,
		HIDE_SECONDS = 0.12,
		HIDE_STYLE = Enum.EasingStyle.Quad,
		HIDE_DIRECTION = Enum.EasingDirection.In,
		-- A refused press (say, invites unavailable) wiggles the button.
		REFUSE_STYLE = Enum.EasingStyle.Sine,
		REFUSE_DIRECTION = Enum.EasingDirection.InOut,
		REFUSE_DEGREES = 7,
		REFUSE_STEP_SECONDS = 0.045,
		REFUSE_STEPS = 4,
	}),
	COINS = table.freeze({
		LABEL_PATH = table.freeze({ "CurrencyH", "Holder", "CoinsValueT" }),
		-- PlayerDataService publishes the saved balance and profile load on the player.
		ATTRIBUTE = "StarDust",
		PROFILE_READY_ATTRIBUTE = "ProfileReady",
		LOADING_TEXT = "...",
		COUNT_SECONDS = 0.45,
		COUNT_STYLE = Enum.EasingStyle.Quad,
		-- The label pops when the balance changes.
		SCALE_NAME = "LobbyHUDCoinsScale",
		POP_SCALE = 1.15,
		POP_SECONDS = 0.25,
		POP_STYLE = Enum.EasingStyle.Back,
	}),
	-- The shop page each HUD button opens through ShopLink (docs/specs/lobby-shop.md).
	SHOP_PAGES = table.freeze({
		Shop = "Featured",
		Coins = "Coins",
	} :: { [string]: string }),
	-- Each side button's optional red "!" frame, keyed like BUTTONS. The Shop one follows
	-- ShopLink's alert (docs/specs/lobby-shop.md, motion #1) and the Quest one QuestLink's
	-- (docs/specs/lobby-quests.md).
	ALERT_PATHS = table.freeze({
		Shop = table.freeze({ "SideButtons", "ShopBH", "AlertF" }),
		Quest = table.freeze({ "SideButtons", "QuestBH", "AlertF" }),
		-- A Daily Rewards claim waiting today (docs/specs/lobby-daily-rewards.md).
		Daily = table.freeze({ "SideButtons", "DailyBH", "AlertF" }),
	} :: { [string]: { string } }),
	-- While shown, a "!" pulses 1 -> PULSE_SCALE -> 1 every PERIOD_SECONDS with a wiggle
	-- that swaps sides each pulse; reduced motion keeps it still.
	ALERT = table.freeze({
		SCALE_NAME = "LobbyHUDAlertScale",
		PULSE_SCALE = 1.2,
		PULSE_SECONDS = 0.3,
		PULSE_STYLE = Enum.EasingStyle.Back,
		PERIOD_SECONDS = 1.6,
		WIGGLE_DEGREES = 10,
	}),
	INVITE = table.freeze({
		-- Shown in Roblox's invite prompt. Empty leaves Roblox's default text.
		PROMPT_MESSAGE = "Help me survive 100 days on the Moon!",
		-- Presses stay locked while the prompt is up; this frees them if Roblox never
		-- reports the prompt closing.
		BUSY_TIMEOUT_SECONDS = 15,
	}),
})
