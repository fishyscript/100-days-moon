--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local ResponsiveUIRules = {}

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

function ResponsiveUIRules.IsCompactViewport(viewportSize: Vector2): boolean
	local tutorial = GameConfig.FOUNDATION.TUTORIAL
	return viewportSize.X <= tutorial.COMPACT_VIEWPORT_WIDTH_PIXELS
		or (
			viewportSize.X <= tutorial.COMPACT_LANDSCAPE_MAX_WIDTH_PIXELS
			and viewportSize.Y <= tutorial.COMPACT_VIEWPORT_HEIGHT_PIXELS
		)
end

function ResponsiveUIRules.GetDesktopContentScale(viewportSize: Vector2): number
	local referenceSize = GameConfig.HUD.DESKTOP_UI_REFERENCE_SIZE
	local minimumScale = GameConfig.HUD.DESKTOP_UI_MIN_SCALE
	local maximumScale = GameConfig.HUD.DESKTOP_UI_MAX_SCALE
	if
		not isFiniteNumber(viewportSize.X)
		or not isFiniteNumber(viewportSize.Y)
		or viewportSize.X <= 0
		or viewportSize.Y <= 0
		or not isFiniteNumber(referenceSize.X)
		or not isFiniteNumber(referenceSize.Y)
		or referenceSize.X <= 0
		or referenceSize.Y <= 0
		or not isFiniteNumber(minimumScale)
		or minimumScale < 1
		or not isFiniteNumber(maximumScale)
		or maximumScale < minimumScale
		or ResponsiveUIRules.IsCompactViewport(viewportSize)
	then
		return 1
	end
	local fitScale = math.min(viewportSize.X / referenceSize.X, viewportSize.Y / referenceSize.Y)
	return math.clamp(fitScale, minimumScale, maximumScale)
end

function ResponsiveUIRules.GetNotificationScale(viewportSize: Vector2, touch: boolean): number
	if ResponsiveUIRules.IsCompactViewport(viewportSize) then
		return GameConfig.HUD.MOBILE_NOTIFICATION_SCALE
	elseif touch then
		return GameConfig.HUD.TABLET_NOTIFICATION_SCALE
	end
	return ResponsiveUIRules.GetDesktopContentScale(viewportSize)
end

function ResponsiveUIRules.GetDesktopPrimaryHudScale(viewportSize: Vector2): number
	if
		not isFiniteNumber(viewportSize.X)
		or not isFiniteNumber(viewportSize.Y)
		or viewportSize.X <= 0
		or viewportSize.Y <= 0
		or ResponsiveUIRules.IsCompactViewport(viewportSize)
	then
		return 1
	end
	local contentScale = ResponsiveUIRules.GetDesktopContentScale(viewportSize)
	local minimumScale = GameConfig.HUD.DESKTOP_PRIMARY_HUD_MIN_SCALE
	local maximumScale = GameConfig.HUD.DESKTOP_UI_MAX_SCALE
	if
		not isFiniteNumber(minimumScale)
		or minimumScale < 1
		or not isFiniteNumber(maximumScale)
		or minimumScale > maximumScale
	then
		return contentScale
	end
	return math.max(contentScale, minimumScale)
end

function ResponsiveUIRules.GetPhoneHudScale(viewportSize: Vector2): number
	local phoneScale = GameConfig.HUD.PHONE_HUD_SCALE
	if
		not isFiniteNumber(viewportSize.X)
		or not isFiniteNumber(viewportSize.Y)
		or viewportSize.X <= 0
		or viewportSize.Y <= 0
		or not isFiniteNumber(phoneScale)
		or phoneScale <= 0
		or math.min(viewportSize.X, viewportSize.Y) > GameConfig.HUD.PHONE_MAX_SHORT_SIDE_PIXELS
	then
		return 1
	end
	return phoneScale
end

return table.freeze(ResponsiveUIRules)
