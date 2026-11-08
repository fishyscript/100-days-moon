--!strict
-- Adds the red "!" badges (AlertF) to the lobby's LobbyHUD side buttons:
-- SideButtons.ShopBH, QuestBH and DailyBH (LobbyHUDConfig.ALERT_PATHS).
-- Run it through the Studio MCP's execute_luau in Edit mode in the lobby place,
-- then save the place. It creates only GUI instances, never scripts, and
-- replaces any AlertF it finds, so it can be run again.
--
-- Style: the shop's alert (docs/specs/lobby-shop.md "Attention pieces"), a red
-- circle (#FF3B3B, navy #040435 stroke) with a white "!", sized in scale so it
-- follows the button on every screen. It sits directly in each ?BH frame, beside
-- the full-size Button, so the button's image doesn't clip it. LobbyHUDController
-- shows it and pulses it (its own LobbyHUDAlertScale UIScale, ±10° wiggle), so it
-- starts hidden and has no UIScale of its own.

local StarterGui = game:GetService("StarterGui")

local INTER = "rbxassetid://12187365364"
local RED = Color3.fromHex("FF3B3B")
local NAVY = Color3.fromHex("040435")
local WHITE = Color3.fromRGB(255, 255, 255)
local BUTTONS = { "ShopBH", "QuestBH", "DailyBH" }
-- Badge size and centre as fractions of the square button.
local SIZE = 0.3
local CENTRE = Vector2.new(0.84, 0.16)
local STROKE = 2

local hud = StarterGui:FindFirstChild("LobbyHUD")
assert(hud, "StarterGui.LobbyHUD is missing")
local side = hud:FindFirstChild("SideButtons")
assert(side, "LobbyHUD.SideButtons is missing")

local function make(className: string, name: string, parent: Instance, props: { [string]: any }): any
	local object = Instance.new(className)
	object.Name = name
	for key, value in props do
		(object :: any)[key] = value
	end
	object.Parent = parent
	return object
end

local built = {}
for _, buttonName in BUTTONS do
	local holder = side:FindFirstChild(buttonName)
	if holder == nil then
		warn(`[add-lobbyhud-alerts] SideButtons.{buttonName} is missing; skipped`)
		continue
	end
	local old = holder:FindFirstChild("AlertF")
	if old then
		old:Destroy()
	end
	local badge = Instance.new("Frame")
	badge.Name = "AlertF"
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.fromScale(CENTRE.X, CENTRE.Y)
	badge.Size = UDim2.fromScale(SIZE, SIZE)
	badge.BackgroundColor3 = RED
	badge.BackgroundTransparency = 0
	badge.BorderSizePixel = 0
	badge.ZIndex = 3
	badge.Visible = false
	make("UIAspectRatioConstraint", "UIAspectRatioConstraint", badge, { AspectRatio = 1 })
	make("UICorner", "UICorner", badge, { CornerRadius = UDim.new(0.5, 0) })
	make("UIStroke", "UIStroke", badge, {
		Color = NAVY,
		Thickness = STROKE,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
	local gloss = make("Frame", "Gloss", badge, {
		Position = UDim2.fromScale(0.22, 0.16),
		Size = UDim2.fromScale(0.36, 0.18),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		ZIndex = 4,
	})
	make("UICorner", "UICorner", gloss, { CornerRadius = UDim.new(0.5, 0) })
	make("TextLabel", "T", badge, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromScale(0.8, 0.8),
		BackgroundTransparency = 1,
		Text = "!",
		TextScaled = true,
		FontFace = Font.new(INTER, Enum.FontWeight.Heavy),
		TextColor3 = WHITE,
		ZIndex = 5,
	})
	badge.Parent = holder
	table.insert(built, buttonName)
end

return "AlertF added to " .. table.concat(built, ", ")
