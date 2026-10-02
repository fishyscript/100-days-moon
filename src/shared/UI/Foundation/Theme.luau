--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local FoundationConfig = GameConfig.FOUNDATION
local palette = FoundationConfig.HUD

local Theme = {
	Colors = table.freeze({
		Background = palette.BACKGROUND_COLOR,
		BackgroundSecondary = palette.BACKGROUND_SECONDARY_COLOR,
		Accent = palette.ACCENT_COLOR,
		Success = palette.SUCCESS_COLOR,
		Warning = palette.WARNING_COLOR,
		PrimaryText = palette.PRIMARY_TEXT_COLOR,
		MutedText = palette.MUTED_TEXT_COLOR,
		DimText = palette.DIM_TEXT_COLOR,
		Black = Color3.new(0, 0, 0),
	}),
	Assets = palette.ASSETS,
	PanelTransparency = palette.PANEL_TRANSPARENCY,
	BorderTransparency = palette.BORDER_TRANSPARENCY,
	CornerRadius = UDim.new(0, 5),
	Font = Enum.Font.GothamMedium,
	FontBold = Enum.Font.GothamBold,
	FontSemibold = Enum.Font.GothamSemibold,
}

return table.freeze(Theme)
