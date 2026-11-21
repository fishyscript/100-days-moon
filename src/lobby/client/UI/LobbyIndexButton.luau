--!strict

-- The Index button on the artist's LobbyHUD side column (human, 2026-11-21: "there's no index
-- button at the moment in the lobby. Add one"). The artist's HUD shipped without one, so this adds
-- a copy of their Quest button with the Index icon and label at the bottom of the column, its "!"
-- badge reused as the Index's NEW count, and grows the column so five buttons keep the artist's
-- button size. An Index button the artist adds later (IndexConfig.UI.HUD_BUTTON.HOLDER_NAME) is
-- used as it is. LobbyHUDController (motion) and IndexController (opening) both call Ensure.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IndexConfig = require(ReplicatedStorage.Shared.Config.IndexConfig)

local UI = IndexConfig.UI
local CONFIG = UI.HUD_BUTTON

local LobbyIndexButton = {}

local function scaled(size: UDim2, xFactor: number, yFactor: number): UDim2
	return UDim2.new(size.X.Scale * xFactor, size.X.Offset * xFactor, size.Y.Scale * yFactor, size.Y.Offset * yFactor)
end

-- Grows the column about its centre to hold one more row, every row at ROW_SCALE of its old size
-- (the column's width shrinks with them, through its aspect ratio, so the buttons stay left
-- aligned). Each row's and gap's share of the column shrinks by rowsBefore / rowsAfter. Once per
-- column copy.
local function fitColumn(column: GuiObject, rowsBefore: number, rowsAfter: number)
	if column:GetAttribute(CONFIG.FITTED_ATTRIBUTE) == true or rowsBefore <= 0 then
		return
	end
	column:SetAttribute(CONFIG.FITTED_ATTRIBUTE, true)
	local grow = rowsAfter / rowsBefore
	column.Size = scaled(column.Size, 1, grow * CONFIG.ROW_SCALE)
	local ratio = column:FindFirstChildOfClass("UIAspectRatioConstraint")
	if ratio ~= nil then
		ratio.AspectRatio /= grow
	end
	local list = column:FindFirstChildOfClass("UIListLayout")
	if list ~= nil then
		list.Padding = UDim.new(list.Padding.Scale / grow, list.Padding.Offset)
	end
	for _, row in column:GetChildren() do
		if row:IsA("GuiObject") then
			row.Size = scaled(row.Size, 1, 1 / grow)
		end
	end
end

-- The Index button inside `hud`'s side column, adding it if the column has none; nil when the HUD
-- has no column or no template button to copy.
function LobbyIndexButton.Ensure(hud: Instance): GuiButton?
	local column = hud:FindFirstChild(CONFIG.COLUMN_NAME)
	if column == nil or not column:IsA("GuiObject") then
		return nil
	end
	local existing = column:FindFirstChild(CONFIG.HOLDER_NAME)
	if existing ~= nil then
		local button = existing:FindFirstChild(CONFIG.BUTTON_NAME)
		return if button ~= nil and button:IsA("GuiButton") then button else nil
	end
	local template = column:FindFirstChild(CONFIG.TEMPLATE_HOLDER_NAME)
	if template == nil or not template:IsA("GuiObject") then
		return nil
	end
	local holder = template:Clone()
	holder.Name = CONFIG.HOLDER_NAME
	local button = holder:FindFirstChild(CONFIG.BUTTON_NAME)
	if button == nil or not button:IsA("GuiButton") then
		holder:Destroy()
		return nil
	end
	local tileSource = if CONFIG.TILE_FROM_HOLDER_NAME ~= nil
		then column:FindFirstChild(CONFIG.TILE_FROM_HOLDER_NAME)
		else nil
	local tileButton = if tileSource ~= nil then tileSource:FindFirstChild(CONFIG.BUTTON_NAME) else nil
	if button:IsA("ImageButton") and tileButton ~= nil and tileButton:IsA("ImageButton") then
		button.Image = tileButton.Image
	end
	local icon = button:FindFirstChild(CONFIG.ICON_NAME)
	if icon ~= nil and icon:IsA("ImageLabel") and UI.LAYOUT.ASSETS.INDEX_ICON ~= "" then
		icon.Image = UI.LAYOUT.ASSETS.INDEX_ICON
	end
	local label = button:FindFirstChild(CONFIG.LABEL_NAME)
	if label ~= nil and label:IsA("TextLabel") then
		label.Text = IndexConfig.COPY.BUTTON_LABEL
	end
	-- IndexController shows NEW finds on a NewBadgeF > CountT inside the button.
	local alert = holder:FindFirstChild(CONFIG.ALERT_NAME) or holder:FindFirstChild(CONFIG.ALERT_NAME, true)
	if alert ~= nil and alert:IsA("GuiObject") then
		alert.Name = "NewBadgeF"
		alert.Visible = false
		alert.Parent = button
		local text = alert:FindFirstChild(CONFIG.ALERT_TEXT_NAME)
		if text ~= nil and text:IsA("TextLabel") then
			text.Name = "CountT"
		end
	end
	local rowsBefore = 0
	for _, row in column:GetChildren() do
		if row:IsA("GuiObject") then
			rowsBefore += 1
		end
	end
	fitColumn(column, rowsBefore, rowsBefore + 1)
	-- The rows were just resized; the copy takes the template's new size.
	holder.Size = template.Size
	holder.Parent = column
	return button
end

return table.freeze(LobbyIndexButton)
