--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local React = require(ReplicatedStorage.Packages.React) :: any
local ReactRoblox = require(ReplicatedStorage.Packages.ReactRoblox) :: any
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local STYLE = GameConfig.HUD.LUNAR_STYLE
local CONFIG = GameConfig.HUD.CONTROLS
local e = React.createElement

return function(props: any)
	local dock, setDock = React.useState(nil :: Frame?)
	React.useEffect(function()
		local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
		local function findDock()
			local hud = playerGui:FindFirstChild("GameHUD")
			local hotbar = if hud then hud:FindFirstChild("Hotbar") else nil
			local target = if hotbar then hotbar:FindFirstChild("LunarHintDock") else nil
			setDock(if target and target:IsA("Frame") then target else nil)
		end
		local added = playerGui.DescendantAdded:Connect(function(child)
			if child.Name == "LunarHintDock" then
				findDock()
			end
		end)
		local removing = playerGui.DescendantRemoving:Connect(function(child)
			if child.Name == "LunarHintDock" then
				setDock(nil)
			end
		end)
		findDock()
		return function()
			added:Disconnect()
			removing:Disconnect()
		end
	end, {})
	if not props.visible or props.kind == nil or props.inputKind == "Touch" or dock == nil then
		return nil
	end
	local gamepad = props.inputKind == "Gamepad"
	local mouse = not gamepad and props.kind == "Sack"
	local key = if gamepad then GameConfig.LOADOUT.DROP_GAMEPAD_KEY_CODE else GameConfig.LOADOUT.DROP_KEY_CODE
	local keyText = if mouse then "RMB" else string.gsub(key.Name, "Button", "")
	local gamepadImage = if gamepad then UserInputService:GetImageForKeyCode(key) else ""
	return ReactRoblox.createPortal(
		e("Frame", {
			Name = "DropActionHint",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromOffset(204, CONFIG.HINT_HEIGHT),
			BackgroundColor3 = STYLE.NAVY,
			BackgroundTransparency = 0.12,
			BorderSizePixel = 0,
			ZIndex = 84,
		}, {
			Border = e("UIStroke", { Color = STYLE.TRACK, Thickness = 1 }),
			Key = e("TextLabel", {
				BackgroundColor3 = STYLE.NAVY,
				BorderSizePixel = 0,
				Position = UDim2.fromOffset(8, 7),
				Size = UDim2.fromOffset(38, 26),
				Text = if gamepadImage ~= "" then "" else keyText,
				FontFace = STYLE.BODY_FONT,
				TextSize = 12,
				TextColor3 = STYLE.ICE,
				ZIndex = 85,
			}, {
				Border = e(
					"UIStroke",
					{ Color = STYLE.TRACK, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }
				),
				Gamepad = if gamepadImage ~= ""
					then e("ImageLabel", {
						BackgroundTransparency = 1,
						Image = gamepadImage,
						Position = UDim2.fromOffset(7, 1),
						Size = UDim2.fromOffset(24, 24),
						ZIndex = 86,
					})
					else nil,
			}),
			Icon = e("ImageLabel", {
				BackgroundTransparency = 1,
				Image = CONFIG.ASSETS.DROP,
				Position = UDim2.fromOffset(56, 10),
				Size = UDim2.fromOffset(20, 20),
				ZIndex = 85,
			}),
			Copy = e("TextLabel", {
				BackgroundTransparency = 1,
				FontFace = STYLE.BODY_FONT,
				Position = UDim2.fromOffset(84, 0),
				Size = UDim2.new(1, -90, 1, 0),
				Text = if props.kind == "Sack" then "DROP LAST" else "DROP ITEM",
				TextSize = CONFIG.HINT_TEXT_SIZE,
				TextColor3 = STYLE.ICE,
				TextXAlignment = Enum.TextXAlignment.Left,
				ZIndex = 85,
			}),
		}),
		dock
	)
end
