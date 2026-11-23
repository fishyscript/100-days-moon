--!strict

-- Draws Daily Rewards into the artist's DailyRewardsSC (docs/specs/lobby-daily-rewards.md
-- "What players see"). It fills each day card's icon and name and animates states; it
-- never moves or restyles the artist's frames. Looping motion is TweenService only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local DailyRewardConfig = require(ReplicatedStorage.Shared.Config.DailyRewardConfig)
local DailyRewardRules = require(ReplicatedStorage.Shared.Modules.DailyRewardRules)

export type ClaimState = "Loading" | "Ready" | "Busy" | "Claimed"

export type Callbacks = {
	onClaim: () -> (),
	onClose: () -> (),
}

type Slot = {
	holder: GuiObject,
	icon: ImageLabel,
	placeholderIcon: string,
	iconTransparency: number,
	spiral: ImageLabel?,
	spiralTransparency: number,
	name: TextLabel,
	nameTransparency: number,
	scale: UIScale?,
}

type Card = {
	day: number,
	frame: GuiObject,
	slots: { Slot },
	badge: GuiObject?,
	state: DailyRewardRules.CardState?,
}

export type View = {
	Open: (self: View) -> (),
	Close: (self: View) -> (),
	IsOpen: (self: View) -> boolean,
	Render: (self: View, cards: { DailyRewardRules.CardView }, claim: ClaimState) -> (),
	SetTimer: (self: View, text: string) -> (),
	-- The claimed button's wait ("55m"), or nil before the timer has run.
	SetClaimedWait: (self: View, wait: string?) -> (),
	PopClaimed: (self: View, day: number) -> (),
	Destroy: (self: View) -> (),
}

local UI = DailyRewardConfig.UI
local MOTION = DailyRewardConfig.MOTION
local COPY = DailyRewardConfig.COPY
local ICONS = DailyRewardConfig.ICONS
local OUT = Enum.EasingDirection.Out

local DailyRewardsView = {}

local function find(root: Instance, path: { string }): Instance?
	local current: Instance? = root
	for _, name in path do
		if current == nil then
			return nil
		end
		current = current:FindFirstChild(name)
	end
	return current
end

local function child<T>(parent: Instance, name: string, className: string): T?
	local found = parent:FindFirstChild(name)
	return if found ~= nil and found:IsA(className) then found :: any else nil
end

-- A UIScale this view owns; an artist's own UIScale turns scale motion off for that object.
local function ownScale(object: GuiObject): UIScale?
	local own = object:FindFirstChild(MOTION.SCALE_NAME)
	if own ~= nil and own:IsA("UIScale") then
		return own
	end
	if object:FindFirstChildOfClass("UIScale") ~= nil then
		return nil
	end
	local created = Instance.new("UIScale")
	created.Name = MOTION.SCALE_NAME
	created.Parent = object
	return created
end

local function readSlot(holder: GuiObject): Slot?
	local icon = child(holder, "ItemIcon", "ImageLabel") :: ImageLabel?
	local name = child(holder, "RewardNameT", "TextLabel") :: TextLabel?
	if icon == nil or name == nil then
		return nil
	end
	local spiral = child(holder, "Spiral", "ImageLabel") :: ImageLabel?
	return {
		holder = holder,
		icon = icon,
		placeholderIcon = icon.Image,
		iconTransparency = icon.ImageTransparency,
		spiral = spiral,
		spiralTransparency = if spiral then spiral.ImageTransparency else 0,
		name = name,
		nameTransparency = name.TextTransparency,
		scale = ownScale(holder),
	}
end

-- A card's reward slots, top to bottom (Day 7 has two).
local function readCard(day: number, frame: GuiObject): Card?
	local holders: { GuiObject } = {}
	for _, item in frame:GetChildren() do
		if item.Name == "RewardH" and item:IsA("GuiObject") then
			table.insert(holders, item)
		end
	end
	table.sort(holders, function(a, b)
		return a.Position.Y.Scale < b.Position.Y.Scale
	end)
	local slots: { Slot } = {}
	for _, holder in holders do
		local slot = readSlot(holder)
		if slot == nil then
			return nil
		end
		table.insert(slots, slot)
	end
	if #slots == 0 then
		return nil
	end
	return { day = day, frame = frame, slots = slots, badge = nil, state = nil }
end

function DailyRewardsView.new(gui: ScreenGui, callbacks: Callbacks, reducedMotion: () -> boolean): View?
	local root = find(gui, UI.ROOT_PATH)
	local panel = gui:FindFirstChild(UI.ROOT_PATH[1])
	local timer = if root then find(root, UI.TIMER_PATH) else nil
	local close = if root then find(root, UI.CLOSE_PATH) else nil
	local claim = if root then find(root, UI.CLAIM_PATH) else nil
	local days = if root then find(root, UI.DAYS_PATH) else nil
	local lastDay = if root then find(root, UI.LAST_DAY_PATH) else nil
	if
		panel == nil
		or not panel:IsA("GuiObject")
		or timer == nil
		or not timer:IsA("TextLabel")
		or close == nil
		or not close:IsA("GuiButton")
		or claim == nil
		or not claim:IsA("ImageButton")
		or days == nil
		or lastDay == nil
	then
		return nil
	end
	local claimText = child(claim, "T", "TextLabel") :: TextLabel?
	local readyImage = child(claim, "ReadyID", "StringValue") :: StringValue?
	local notReadyImage = child(claim, "NotReadyID", "StringValue") :: StringValue?
	local cards: { Card } = {}
	for day = 1, DailyRewardConfig.DAY_COUNT do
		local cardName = string.format(UI.DAY_NAME_FORMAT, day)
		local frame = days:FindFirstChild(cardName) or lastDay:FindFirstChild(cardName)
		local card = if frame ~= nil and frame:IsA("GuiObject") then readCard(day, frame) else nil
		if card == nil or claimText == nil then
			return nil
		end
		table.insert(cards, card)
	end
	local panelObject = panel :: GuiObject
	local timerLabel = timer :: TextLabel
	local claimButton = claim :: ImageButton
	local panelScale = ownScale(panelObject)
	local claimScale = ownScale(claimButton)
	local connections: { RBXScriptConnection } = {}
	-- Looping tweens per object, cancelled when the state changes.
	local loops: { [Instance]: Tween } = {}
	local open = false
	local closeToken = 0
	local claimInteractable = false

	local function play(instance: Instance, seconds: number, style: Enum.EasingStyle, goal: { [string]: any })
		if reducedMotion() or seconds <= 0 then
			for property, value in goal do
				(instance :: any)[property] = value
			end
			return
		end
		TweenService:Create(instance, TweenInfo.new(seconds, style, OUT), goal):Play()
	end

	local function looping(instance: Instance): boolean
		local tween: Tween? = loops[instance]
		return tween ~= nil
	end

	local function stopLoop(instance: Instance)
		local tween: Tween? = loops[instance]
		if tween ~= nil then
			loops[instance] = nil
			tween:Cancel()
		end
	end

	local function startSpin(spiral: ImageLabel)
		if looping(spiral) or reducedMotion() then
			return
		end
		spiral.Rotation = 0
		local tween = TweenService:Create(
			spiral,
			TweenInfo.new(360 / MOTION.SPIRAL_DEGREES_PER_SECOND, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1),
			{ Rotation = 360 }
		)
		loops[spiral] = tween
		tween:Play()
	end

	local function stopSpin(spiral: ImageLabel)
		stopLoop(spiral)
		spiral.Rotation = 0
	end

	local function startBreathe(scale: UIScale)
		if looping(scale) or reducedMotion() then
			return
		end
		scale.Scale = 1
		local tween = TweenService:Create(
			scale,
			TweenInfo.new(MOTION.BREATHE_SECONDS / 2, MOTION.BREATHE_STYLE, Enum.EasingDirection.InOut, -1, true),
			{ Scale = MOTION.BREATHE_SCALE }
		)
		loops[scale] = tween
		tween:Play()
	end

	local function stopBreathe(scale: UIScale)
		stopLoop(scale)
		scale.Scale = 1
	end

	local function setBadge(card: Card, shown: boolean): GuiObject?
		local badge = card.badge
		if not shown then
			if badge ~= nil then
				badge.Visible = false
			end
			return badge
		end
		if badge == nil then
			local icon = ICONS.ClaimedCheck
			local created: GuiObject
			if icon ~= "" then
				local image = Instance.new("ImageLabel")
				image.Image = icon
				image.BackgroundTransparency = 1
				created = image
			else
				local text = Instance.new("TextLabel")
				text.Text = UI.CLAIMED_FALLBACK_TEXT
				text.TextScaled = true
				text.Font = UI.CLAIMED_FALLBACK_FONT
				text.TextColor3 = UI.CLAIMED_FALLBACK_COLOR
				text.TextStrokeTransparency = 0
				text.BackgroundTransparency = 1
				created = text
			end
			created.Name = UI.CLAIMED_BADGE_NAME
			created.AnchorPoint = Vector2.new(0.5, 0.5)
			created.Size = UI.CLAIMED_BADGE_SIZE
			created.Position = UI.CLAIMED_BADGE_POSITION
			created.ZIndex = card.frame.ZIndex + 10
			local square = Instance.new("UIAspectRatioConstraint")
			square.Parent = created
			created.Parent = card.frame
			card.badge = created
			badge = created
		end
		(badge :: GuiObject).Visible = true
		return badge
	end

	local function renderSlot(
		slot: Slot,
		view: DailyRewardRules.SlotView,
		state: DailyRewardRules.CardState,
		spins: boolean
	)
		local image = ICONS[view.icon]
		slot.icon.Image = if image ~= nil and image ~= "" then image else slot.placeholderIcon
		slot.name.Text = view.name
		local claimed = state == "Claimed"
		local dim = UI.CLAIMED_DIM_TRANSPARENCY
		slot.icon.ImageTransparency = if claimed then math.max(slot.iconTransparency, dim) else slot.iconTransparency
		slot.name.TextTransparency = if claimed then math.max(slot.nameTransparency, dim) else slot.nameTransparency
		local spiral = slot.spiral
		if spiral ~= nil then
			spiral.ImageTransparency = if claimed
				then math.max(slot.spiralTransparency, dim)
				else slot.spiralTransparency
			if spins and open and not claimed then
				startSpin(spiral)
			else
				stopSpin(spiral)
			end
		end
		local scale = slot.scale
		if scale ~= nil then
			if state == "Ready" and open then
				startBreathe(scale)
			else
				stopBreathe(scale)
			end
		end
	end

	local lastCards: { DailyRewardRules.CardView } = {}
	local lastClaim: ClaimState = "Loading"
	local claimedWait: string? = nil

	local function claimLabel(claimState: ClaimState): string
		if claimState == "Ready" then
			return COPY.CLAIM
		elseif claimState == "Claimed" then
			return if claimedWait ~= nil then string.format(COPY.CLAIMED_NEXT_FORMAT, claimedWait) else COPY.CLAIMED
		elseif claimState == "Busy" then
			return COPY.SAVING
		end
		return COPY.LOADING
	end

	local view = {} :: View

	function view.Render(_self: View, cardViews: { DailyRewardRules.CardView }, claimState: ClaimState)
		lastCards, lastClaim = cardViews, claimState
		-- A wait from an earlier claim doesn't carry into the next one; the timer sets it again.
		if claimState ~= "Claimed" then
			claimedWait = nil
		end
		for index, card in cards do
			local cardView = cardViews[index]
			if cardView ~= nil then
				card.state = cardView.state
				-- Today's ready card and the big Day 7 card keep their spirals turning.
				local spins = cardView.state == "Ready" or card.day == DailyRewardConfig.DAY_COUNT
				for slotIndex, slot in card.slots do
					local slotView = cardView.slots[slotIndex]
					if slotView ~= nil then
						renderSlot(slot, slotView, cardView.state, spins)
					end
				end
				-- While a claim saves, the new snapshot can mark today claimed before the result;
				-- its badge waits for PopClaimed, so it doesn't show and then pop again (QA hotfix 9).
				local badgeShown = card.badge ~= nil and (card.badge :: GuiObject).Visible
				setBadge(card, cardView.state == "Claimed" and (claimState ~= "Busy" or badgeShown))
			end
		end
		claimInteractable = claimState == "Ready"
		claimButton.Interactable = claimInteractable
		if readyImage ~= nil and notReadyImage ~= nil then
			claimButton.Image = if claimState == "Ready" then readyImage.Value else notReadyImage.Value
		end
		(claimText :: TextLabel).Text = claimLabel(claimState)
	end

	function view.SetClaimedWait(_self: View, wait: string?)
		claimedWait = wait
		local label = claimText :: TextLabel
		local text = claimLabel(lastClaim)
		if label.Text ~= text then
			label.Text = text
		end
	end

	function view.SetTimer(_self: View, text: string)
		if timerLabel.Text ~= text then
			timerLabel.Text = text
		end
	end

	function view.PopClaimed(_self: View, day: number)
		local card = cards[day]
		if card == nil then
			return
		end
		local badge = setBadge(card, true)
		if badge == nil or reducedMotion() then
			return
		end
		local scale = ownScale(badge)
		if scale ~= nil then
			scale.Scale = MOTION.POP_FROM_SCALE
			play(scale, MOTION.POP_SECONDS, MOTION.POP_STYLE, { Scale = 1 })
		end
	end

	function view.IsOpen(_self: View): boolean
		return open
	end

	function view.Open(self: View)
		if open then
			return
		end
		open = true
		closeToken += 1
		gui.Enabled = true
		if panelScale ~= nil then
			panelScale.Scale = MOTION.OPEN_FROM_SCALE
			play(panelScale, MOTION.OPEN_SECONDS, MOTION.OPEN_STYLE, { Scale = 1 })
		end
		self:Render(lastCards, lastClaim)
	end

	function view.Close(self: View)
		if not open then
			return
		end
		open = false
		-- Stop every loop while closed; Render starts them again on open.
		self:Render(lastCards, lastClaim)
		closeToken += 1
		local token = closeToken
		if panelScale == nil or reducedMotion() then
			gui.Enabled = false
			return
		end
		play(panelScale, MOTION.CLOSE_SECONDS, MOTION.CLOSE_STYLE, { Scale = MOTION.OPEN_FROM_SCALE })
		task.delay(MOTION.CLOSE_SECONDS, function()
			if token == closeToken then
				gui.Enabled = false
			end
		end)
	end

	function view.Destroy(_self: View)
		open = false
		closeToken += 1
		for instance in loops do
			stopLoop(instance)
		end
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
	end

	table.insert(connections, close.Activated:Connect(callbacks.onClose))
	table.insert(
		connections,
		claimButton.Activated:Connect(function()
			if claimInteractable then
				callbacks.onClaim()
			end
		end)
	)
	-- Press feedback on the claim button: a short dip that never blocks Activated.
	if claimScale ~= nil then
		table.insert(
			connections,
			claimButton.InputBegan:Connect(function(input: InputObject)
				if
					claimInteractable
					and (
						input.UserInputType == Enum.UserInputType.Touch
						or input.UserInputType == Enum.UserInputType.MouseButton1
					)
				then
					play(claimScale, MOTION.PRESS_SECONDS, Enum.EasingStyle.Quad, { Scale = MOTION.PRESS_SCALE })
				end
			end)
		)
		table.insert(
			connections,
			claimButton.InputEnded:Connect(function()
				play(claimScale, MOTION.RELEASE_SECONDS, MOTION.RELEASE_STYLE, { Scale = 1 })
			end)
		)
	end
	gui.Enabled = false
	return view
end

return DailyRewardsView
