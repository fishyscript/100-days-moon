--!strict
-- Production controller tests; engine services, geometry and events are offline doubles.
local before = assertions
local jumpPlayer = Instance.new("Player")
jumpPlayer.CharacterAdded = makeSignal()
jumpPlayer.CharacterRemoving = makeSignal()
local jumpGui = child(jumpPlayer, "PlayerGui", "PlayerGui")
local jumpHUD = child(jumpGui, "ScreenGui", "GameHUD")
jumpHUD.Enabled = true
jumpHUD.DisplayOrder = 0
local artistHUD = child(jumpGui, "ScreenGui", "HUD")
artistHUD.Enabled = true
local template = child(artistHUD, "Frame", "JumpButtonTemplate")
template.Visible = false
local fill = child(template, "Frame", "Fill")
fill.BackgroundTransparency = 1
local ring = child(template, "ImageLabel", "Ring")
ring.Image = "authored-jump-ring"
ring.ZIndex = 2
local label = child(template, "TextLabel", "T")
label.FontFace = "authored-jump-font"
label.Text = "Jump"
label.ZIndex = 3
local touchGui = child(jumpGui, "ScreenGui", "TouchGui")
touchGui.Enabled = true
touchGui.DisplayOrder = 5
local touchFrame = child(touchGui, "Frame", "TouchControlFrame")
local defaultJump = child(touchFrame, "ImageButton", "JumpButton")
defaultJump.AbsolutePosition = Vector2.new(749, 300)
defaultJump.AbsoluteSize = Vector2.new(70, 70)
local visibleWrites = 0
defaultJump:GetPropertyChangedSignal("Visible"):Connect(function(): ()
	visibleWrites += 1
end)
local character = Instance.new("Model")
character.Parent = Workspace
jumpPlayer.Character = character
local humanoid = child(character, "Humanoid", "Humanoid")
humanoid.Health = 100
humanoid.Jump = false
local inputService = Instance.new("UserInputService")
inputService.TouchEnabled = true
inputService.InputEnded = makeSignal()
inputService.WindowFocusReleased = makeSignal()
local menuService = Instance.new("GuiService")
menuService.MenuIsOpen = false
menuService.MenuOpened = makeSignal()
menuService.MenuClosed = makeSignal()
-- RunService:BindToRenderStep double: the held jump is reapplied in one named render step.
local renderSteps: { [string]: { priority: number, callback: () -> () } } = {}
local function boundSteps(): number
	local count = 0
	for _ in renderSteps do
		count += 1
	end
	return count
end
local function fireRender(): ()
	for _, step in renderSteps do
		step.callback()
	end
end
local fakeRunService = {
	BindToRenderStep = function(_self: any, name: string, priority: number, callback: () -> ()): ()
		renderSteps[name] = { priority = priority, callback = callback }
	end,
	UnbindFromRenderStep = function(_self: any, name: string): ()
		renderSteps[name] = nil
	end,
}
local hudMenuOpen = false
local cameraMode = {
	CursorStateChanged = makeSignal(),
	IsCursorUnlocked = function(): boolean
		return hudMenuOpen
	end,
}
-- Absolute geometry normally follows Position/Size inside Roblox. Model it for
-- the cloned root so a repeated placement cannot silently accumulate offsets.
local function newGui(class: string): any
	local value = Instance.new(class)
	local original = getmetatable(value)
	setmetatable(value, {
		__index = original.__index,
		__newindex = function(self: any, property: string, nextValue: any): ()
			local previous = self[property]
			original.__newindex(self, property, nextValue)
			if property == "Position" then
				self.AbsolutePosition = self.AbsolutePosition
					+ Vector2.new(nextValue.X.Offset - previous.X.Offset, nextValue.Y.Offset - previous.Y.Offset)
			elseif property == "Size" and nextValue.X.Scale == 0 and nextValue.Y.Scale == 0 then
				self.AbsoluteSize = Vector2.new(nextValue.X.Offset, nextValue.Y.Offset)
			end
		end,
	})
	value._cloneFactory = newGui
	return value
end
template._cloneFactory = newGui
local testServices = {
	Players = { LocalPlayer = jumpPlayer },
	ReplicatedStorage = moduleToken("ReplicatedStorage"),
	UserInputService = inputService,
	GuiService = menuService,
	RunService = fakeRunService,
	TweenService = TweenService,
}
local INPUT_RENDER_PRIORITY = 100
local jumpEnvironment = setmetatable({
	Enum = setmetatable({ RenderPriority = { Input = { Value = INPUT_RENDER_PRIORITY } } }, { __index = Enum }),
	Instance = { new = newGui },
	game = {
		GetService = function(_self: any, name: string): any
			return assert(testServices[name], "Unexpected jump service " .. name)
		end,
	},
	require = function(token: any): any
		local name = if type(token) == "string" then token else token._path
		if name == "CameraModeController" then
			return cameraMode
		end
		return environment.require(token)
	end,
}, { __index = environment })
local jumpChunk =
	assert(loadstring(sources.TouchJumpController or "return {Init = function() end}", "@TouchJumpController"))
setfenv(jumpChunk, jumpEnvironment)
jumpChunk().Init()
advance(0)
local custom = jumpHUD:FindFirstChild("TouchJumpButton")
expect(custom ~= nil, "Jump controller clones the authored template into GameHUD")
expect(custom:FindFirstChild("T").FontFace == "authored-jump-font", "Jump preserves the artist typography")
expect(
	defaultJump.ImageTransparency == 1 and defaultJump.Interactable == false,
	"Default jump is invisible and cannot take input"
)
expect(defaultJump.Visible == true and visibleWrites == 0, "Default Visible remains owned by Roblox")
defaultJump.ImageTransparency = 0.2
defaultJump.Interactable = true
expect(
	defaultJump.ImageTransparency == 1 and defaultJump.Interactable == false,
	"Roblox property resets are immediately suppressed"
)
expect(
	custom.AbsolutePosition.X == 749 and custom.AbsolutePosition.Y == 300,
	"Jump copies the default absolute position"
)
expect(custom.Size.X.Offset == 70 and custom.Size.Y.Offset == 70, "Phone Jump copies the default absolute size")
expect(
	custom.ZIndex > defaultJump.ZIndex and jumpHUD.DisplayOrder > touchGui.DisplayOrder,
	"Custom Jump draws above default TouchGui"
)
local inputButton = custom:FindFirstChildWhichIsA("GuiButton")
expect(
	inputButton ~= nil and inputButton.ZIndex > custom:FindFirstChild("T").ZIndex,
	"Input surface sits above the authored art"
)
local function press(): any
	local input = Instance.new("InputObject")
	input.UserInputType = Enum.UserInputType.Touch
	input.UserInputState = Enum.UserInputState.Begin
	inputButton.InputBegan:Fire(input)
	return input
end
local function stopped(reason: string): ()
	expect(boundSteps() == 0, reason .. " unbinds the held-jump render step")
	humanoid.Jump = false
	fireRender()
	expect(humanoid.Jump == false, reason .. " cannot issue another jump")
end
local held = press()
expect(humanoid.Jump == true and boundSteps() == 1, "Press binds a single held-jump render step")
local holdStep = renderSteps[HUDConfig.TOUCH_BUTTONS.JUMP.HOLD_RENDER_STEP_NAME]
expect(
	holdStep ~= nil and holdStep.priority > INPUT_RENDER_PRIORITY,
	"The held jump is reapplied after ControlModule's Input-priority write"
)
humanoid.Jump = false -- ControlModule writes its native touch intent at Input priority.
fireRender()
expect(humanoid.Jump == true, "Custom Jump survives ControlModule's reset each frame")
local second = press()
inputService.InputEnded:Fire(second)
expect(boundSteps() == 1, "Unrelated touch release cannot stop the original hold")
advance(0.2)
expect(custom:FindFirstChild("Fill").BackgroundTransparency == 0.3, "Held Jump uses the pressed fill")
held.UserInputState = Enum.UserInputState.End
stopped("Release state")
advance(0.2)
expect(custom:FindFirstChild("Fill").BackgroundTransparency == 1, "Release restores the idle fill")
held = press()
held.UserInputState = Enum.UserInputState.Cancel
stopped("Cancel")
held = press()
inputService.InputEnded:Fire(held)
stopped("Global input release")
press()
menuService.MenuIsOpen = true
menuService.MenuOpened:Fire()
stopped("Menu open")
press()
stopped("Press while menu open")
menuService.MenuIsOpen = false
menuService.MenuClosed:Fire()
held = press()
hudMenuOpen = true
cameraMode.CursorStateChanged:Fire(true)
humanoid.Jump = false
fireRender()
expect(humanoid.Jump == true and boundSteps() == 1, "Open Guide or Settings panel keeps the held jump (players move with panels open)")
held.UserInputState = Enum.UserInputState.End
stopped("Release with a panel open")
held = press()
expect(boundSteps() == 1, "Press while a Guide or Settings panel is open still jumps")
hudMenuOpen = false
cameraMode.CursorStateChanged:Fire(false)
inputService.WindowFocusReleased:Fire()
stopped("Window focus lost")
press()
defaultJump.Visible = false
advance(0)
expect(custom.Visible == false, "Custom Jump follows default visibility")
stopped("Default hidden")
defaultJump.Visible = true
advance(0)
press()
touchGui.Enabled = false
advance(0)
expect(custom.Visible == false, "Crafting TouchGui suppression hides custom Jump")
expect(
	defaultJump.ImageTransparency == 0 and defaultJump.Interactable == true,
	"Hidden custom Jump restores Roblox's default jump properties"
)
stopped("TouchGui disabled")
-- PlayerGui churn from deep deferred chains hits Roblox's re-entrancy cap, where task.defer
-- logs an error and silently drops its callback without throwing (verified in Studio).
local deferDouble = task.defer
task.defer = function(_callback: () -> ()): any
	return nil
end
touchGui.Enabled = true
task.defer = deferDouble
advance(0)
expect(custom.Visible == true, "Custom Jump recovers after the re-entrancy fault")
expect(
	defaultJump.ImageTransparency == 1 and defaultJump.Interactable == false,
	"Recovered custom Jump suppresses the default again"
)
held = press()
expect(humanoid.Jump == true, "Tap after the re-entrancy fault sets Humanoid.Jump")
held.UserInputState = Enum.UserInputState.End
stopped("Release after the re-entrancy fault")
touchGui.Enabled = false
advance(0)
expect(custom.Visible == false, "Later refreshes still run after the re-entrancy fault")
touchGui.Enabled = true
advance(0)
press()
jumpPlayer.CharacterRemoving:Fire(character)
stopped("Character removal")
jumpPlayer.Character = nil
press()
stopped("Absent character")
jumpPlayer.Character = character
jumpPlayer.CharacterAdded:Fire(character)
press()
humanoid.Health = 0
fireRender()
stopped("Dead humanoid")
humanoid.Health = 100
press()
custom.Visible = false
stopped("Custom button hidden")
expect(
	defaultJump.ImageTransparency == 0 and defaultJump.Interactable == true,
	"Custom Jump hidden by other UI falls back to Roblox's default jump"
)
defaultJump.AbsoluteSize = Vector2.new(120, 120)
defaultJump.AbsolutePosition = Vector2.new(854, 558)
advance(0)
expect(
	custom.AbsolutePosition.X == 854 and custom.AbsolutePosition.Y == 558,
	"Tablet position tracks a resized default"
)
expect(custom.Size.X.Offset == 120 and custom.Size.Y.Offset == 120, "Tablet size follows default geometry")
expect(
	custom.Visible and defaultJump.ImageTransparency == 1 and defaultJump.Interactable == false,
	"Next refresh shows custom Jump and suppresses the default again"
)
press()
defaultJump:Destroy()
advance(0)
stopped("Default removed")
local replacement = child(touchFrame, "ImageButton", "JumpButton")
advance(0)
expect(replacement.ImageTransparency == 1 and replacement.Interactable == false, "Replacement default is suppressed")
expect(custom.Visible == true, "Replacement default restores custom Jump visibility")
press()
touchGui:Destroy()
advance(0)
stopped("TouchGui removed")
touchGui = child(jumpGui, "ScreenGui", "TouchGui")
touchGui.Enabled = true
touchGui.DisplayOrder = 8
replacement = child(touchGui, "ImageButton", "JumpButton")
advance(0)
expect(
	replacement.ImageTransparency == 1 and replacement.Interactable == false,
	"Recreated TouchGui binds its new Jump button"
)
local newContainer = child(touchGui, "Frame", "RecreatedContainer")
replacement.Parent = newContainer
advance(0)
newContainer.Visible = false
advance(0)
expect(custom.Visible == false, "Reparented default follows its new ancestor visibility")
newContainer.Visible = true
advance(0)
inputService.TouchEnabled = false
advance(0)
expect(custom.Visible == false, "Desktop hides the custom touch Jump")
expect(
	replacement.Interactable == true and replacement.ImageTransparency == 0,
	"Leaving touch restores the default properties"
)
replacement.ImageTransparency = 0.4
replacement.Interactable = false
expect(
	replacement.ImageTransparency == 0.4 and replacement.Interactable == false,
	"Desktop leaves default properties under Roblox ownership"
)
expect(visibleWrites == 2, "Controller never changes Roblox Visible during its entire lifecycle")
template.Parent = nil
custom:Destroy()
inputService.TouchEnabled = true
local warningsBefore = #warnings
advance(0)
expect(jumpHUD:FindFirstChild("TouchJumpButton") == nil, "Missing template cannot create an invisible replacement")
expect(
	replacement.ImageTransparency == 0.4 and replacement.Interactable == false,
	"Missing template preserves Roblox's original properties"
)
child(artistHUD, "Frame", "UnrelatedArrival")
advance(0)
expect(#warnings == warningsBefore + 1, "Missing Jump template warns once across repeated refreshes")
replacement.Interactable = true
template.Parent = artistHUD
advance(0)
custom = jumpHUD:FindFirstChild("TouchJumpButton")
expect(custom ~= nil and custom.Visible, "Late authored template recovers the custom Jump")
expect(
	replacement.ImageTransparency == 1 and replacement.Interactable == false,
	"Recovered custom Jump suppresses default input"
)
inputButton = custom:FindFirstChildWhichIsA("GuiButton")
press()
jumpHUD.Enabled = false
advance(0)
stopped("GameHUD disabled")
expect(
	replacement.ImageTransparency == 0.4 and replacement.Interactable == true,
	"Disabled GameHUD hands input back to Roblox's default jump"
)
jumpHUD.Enabled = true
advance(0)
press()
custom:Destroy()
advance(0)
stopped("Custom view removed")
expect(jumpHUD:FindFirstChild("TouchJumpButton") ~= nil, "Removed custom view is rebuilt from the template")
print("PASS " .. tostring(assertions - before) .. " touch Jump production lifecycle checks")

local sprintBefore = assertions
local sprintPlayer = Instance.new("Player")
sprintPlayer:SetAttribute("IsAlive", true)
sprintPlayer:SetAttribute("Hunger", 100)
local sprintGui = child(sprintPlayer, "PlayerGui", "PlayerGui")
local sprintHUD = child(sprintGui, "ScreenGui", "GameHUD")
local sprintWorld = Instance.new("Workspace")
sprintWorld:SetAttribute("RunState", "Active")
local sprintInput = Instance.new("UserInputService")
sprintInput.TouchEnabled = true
sprintInput.WindowFocusReleased = makeSignal()
local requests: { boolean } = {}
local binding: any = nil
local sprintView: any = {}
function sprintView.CreateMobileImageActionButton(parent: any, name: string, image: string): any
	local button = child(parent, "ImageButton", name)
	button.Image = image
	return button
end
function sprintView.BindMobileActionToJump(button: any, placement: string): ()
	button:SetAttribute("TestPlacement", placement)
end
function sprintView.SetMobileActionVisible(button: any, visible: boolean): ()
	button.Visible = visible
end
function sprintView.SetSprintButtonState(_button: any, _available: boolean, _on: boolean): () end
function sprintView.SetActionButtonLabel(button: any, text: string): ()
	button:SetAttribute("TestLabel", text)
end
function sprintView.SetActionButtonState(button: any, available: boolean, highlighted: boolean, state: string): ()
	button:SetAttribute("TestState", state)
	button:SetAttribute("TestEnabled", available)
	button:SetAttribute("TestHighlighted", highlighted)
end
local sprintEnvironment = setmetatable({
	workspace = sprintWorld,
	game = {
		GetService = function(_self: any, name: string): any
			if name == "Players" then
				return { LocalPlayer = sprintPlayer }
			end
			if name == "UserInputService" then
				return sprintInput
			end
			if name == "ContextActionService" then
				return {
					BindAction = function(
						_context: any,
						name: string,
						callback: any,
						createTouch: boolean,
						key: any
					): ()
						expect(
							name == "Sprint" and not createTouch and key == Enum.KeyCode.LeftShift,
							"Held Shift binding is preserved"
						)
						binding = callback
					end,
				}
			end
			return services[name]
		end,
	},
	require = function(token: any): any
		local name = if type(token) == "string" then token else token._path
		if name == "VisualSystem" then
			return sprintView
		end
		if name == "Network" then
			return {
				Packets = {
					SprintRequest = {
						send = function(data: any): ()
							for key in data do
								expect(key == "enabled", "Sprint request retains its exact payload shape")
							end
							table.insert(requests, data.enabled)
						end,
					},
				},
			}
		end
		return environment.require(token)
	end,
}, { __index = environment })
local sprintChunk = assert(loadstring(sources.SprintController, "@SprintController"))
setfenv(sprintChunk, sprintEnvironment)
sprintChunk().Init()
local sprintButton = sprintHUD:FindFirstChild("SprintButton")
expect(sprintButton:GetAttribute("TestState") == "Ready", "Available Sprint presents Ready")
expect(sprintButton:GetAttribute("TestLabel") == "Sprint", "Sprint gets its configured Title Case label")
expect(sprintButton.Image == "rbxassetid://120863399400479", "Sprint uses the approved icon")
expect(sprintButton:GetAttribute("TestPlacement") == "Thumb", "Sprint sits beside Jump at Jump's size (QA hotfix 7)")
sprintButton.Activated:Fire()
expect(requests[#requests] == true, "Touch toggle requests Sprint enabled")
sprintPlayer:SetAttribute("IsSprinting", true)
expect(sprintButton:GetAttribute("TestState") == "On", "Replicated sprinting presents On")
sprintButton.Activated:Fire()
expect(requests[#requests] == false, "Touch toggle requests Sprint disabled")
sprintPlayer:SetAttribute("Hunger", 0)
expect(
	sprintButton:GetAttribute("TestState") == "NotReady",
	"Zero hunger presents NotReady even with stale sprint state"
)
sprintPlayer:SetAttribute("IsSprinting", false)
local requestCount = #requests
sprintButton.Activated:Fire()
expect(#requests == requestCount, "Zero hunger cannot send an enable request")
sprintPlayer:SetAttribute("Hunger", 100)
sprintPlayer:SetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME, true)
expect(not sprintButton.Visible, "Crafting retains Sprint visibility suppression")
sprintPlayer:SetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME, false)
sprintWorld:SetAttribute("RunState", "Ended")
expect(not sprintButton.Visible, "Inactive run keeps Sprint hidden")
sprintWorld:SetAttribute("RunState", "Active")
sprintPlayer:SetAttribute("IsAlive", false)
expect(not sprintButton.Visible, "Death keeps Sprint hidden")
sprintPlayer:SetAttribute("IsAlive", true)
expect(sprintButton.Visible, "Sprint shows again after respawn")
-- Release list item 9: touch Drop Item takes Sprint's "Above" slot while it shows.
touchDropShown = true
touchDropChanged.Event:Fire(true)
expect(not sprintButton.Visible, "Drop Item hides Sprint so the two never overlap")
touchDropShown = false
touchDropChanged.Event:Fire(false)
expect(sprintButton.Visible, "Sprint returns when Drop Item hides")
sprintInput.TouchEnabled = false
expect(not sprintButton.Visible, "Desktop keeps touch Sprint hidden")
binding("Sprint", Enum.UserInputState.Begin, nil)
expect(requests[#requests] == true, "Desktop Shift still enables Sprint")
binding("Sprint", Enum.UserInputState.End, nil)
expect(requests[#requests] == false, "Desktop Shift release still disables Sprint")
sprintInput.WindowFocusReleased:Fire()
expect(requests[#requests] == false, "Focus loss still sends disable")
print("PASS " .. tostring(assertions - sprintBefore) .. " touch Sprint production state and handler checks")
