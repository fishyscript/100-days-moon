--!strict

-- Binds the artist's LobbyHUD.QuestsF by name (docs/specs/lobby-quests.md "What
-- players see") and draws the player's daily quests into it. The first sample
-- row becomes the template; the artist's samples are removed. QuestsView.new
-- returns nil when a required piece is missing.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local QuestConfig = require(ReplicatedStorage.Shared.Config.QuestConfig)
local ShopMotion = require(script.Parent.ShopMotion)

local UI = QuestConfig.UI
local COPY = QuestConfig.COPY

export type Row = {
	id: string,
	text: string,
	progress: number,
	target: number,
	reward: number,
	claimed: boolean,
	-- A claim for this row is waiting for the server.
	busy: boolean,
}

export type Callbacks = {
	onClaim: (string) -> (),
	onClose: () -> (),
}

export type View = {
	Open: (self: View) -> (),
	Close: (self: View) -> (),
	IsOpen: (self: View) -> boolean,
	Render: (self: View, rows: { Row }) -> (),
	SetTimer: (self: View, text: string) -> (),
	Shake: (self: View, id: string) -> (),
	PopReward: (self: View, id: string) -> (),
	Destroy: (self: View) -> (),
}

type RowNodes = {
	frame: any,
	bar: any,
	barBase: UDim2,
	completeT: any,
	claimB: any,
	claimT: any,
	glow: any,
	amountT: any,
	-- The glow's one UIScale: the ready pulse and the claim pop. nil when the
	-- artist gave it a UIScale of their own (then it doesn't scale).
	glowScale: UIScale?,
	pop: UIScale?,
	ready: boolean,
	busy: boolean,
}

local QuestsView = {}

local BACK = Enum.EasingStyle.Back
local QUAD = Enum.EasingStyle.Quad
local SINE = Enum.EasingStyle.Sine
local OUT = Enum.EasingDirection.Out
local IN = Enum.EasingDirection.In
local IN_OUT = Enum.EasingDirection.InOut

local function find(parent: Instance?, path: string): any
	local current: Instance? = parent
	for name in string.gmatch(path, "[^%.]+") do
		if current == nil then
			return nil
		end
		current = current:FindFirstChild(name)
	end
	return current
end

-- This view's UIScale on a node. An artist's UIScale sets the layout's size, so
-- a node that has one gets no scale motion (one UIScale per node: several
-- don't compose reliably).
local function scaleOf(parent: Instance, name: string): UIScale?
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("UIScale") then
		return existing
	end
	if parent:FindFirstChildOfClass("UIScale") ~= nil then
		return nil
	end
	local scale = Instance.new("UIScale")
	scale.Name = name
	scale.Parent = parent
	return scale
end

local function isRow(child: Instance): boolean
	return child:IsA("GuiObject") and child:FindFirstChild("TaskNameT") ~= nil
end

function QuestsView.new(panel: GuiObject, callbacks: Callbacks, reducedMotion: () -> boolean): View?
	local holder = find(panel, "Holder")
	local list = find(holder, "ScrollingFrame")
	local closeB = find(holder, "CloseB")
	local timerT = find(holder, "NewQuestT")
	if holder == nil or list == nil or closeB == nil or not closeB:IsA("GuiButton") then
		return nil
	end
	local sample: any = nil
	for _, child in list:GetChildren() do
		if isRow(child) and (sample == nil or child.LayoutOrder < sample.LayoutOrder) then
			sample = child
		end
	end
	local function isA(path: string, className: string): boolean
		local node = find(sample, path)
		return node ~= nil and node:IsA(className)
	end
	if
		sample == nil
		or not isA("BarH.BarLine", "GuiObject")
		or not isA("BarH.CompleteT", "TextLabel")
		or not isA("ClaimH.ClaimB", "ImageButton")
		or not isA("ClaimH.ClaimB.T", "TextLabel")
		or not isA("ClaimH.ClaimB.ReadyID", "StringValue")
		or not isA("ClaimH.ClaimB.NotReadyID", "StringValue")
		or not isA("ClaimH.GlowH", "ImageLabel")
		or not isA("ClaimH.GlowH.ReadyID", "StringValue")
		or not isA("ClaimH.GlowH.NotReadyID", "StringValue")
		or not isA("ClaimH.GlowH.RewardH.AmountT", "TextLabel")
	then
		return nil
	end
	local template = sample:Clone()
	-- The artist's sample rows go; rows are built from the template.
	for _, child in list:GetChildren() do
		if isRow(child) then
			child:Destroy()
		end
	end

	local loops = ShopMotion.new(reducedMotion)
	local feedback = ShopMotion.new(reducedMotion)
	local connections: { RBXScriptConnection } = {}
	local rows: { [string]: RowNodes } = {}
	local panelScale = scaleOf(panel, "QuestPanelScale")
	local open = false
	local closeToken = 0

	local function pressable(button: any)
		local scale = scaleOf(button, "QuestPressScale")
		if scale == nil then
			return
		end
		table.insert(
			connections,
			button:GetPropertyChangedSignal("GuiState"):Connect(function()
				local pressed = button.GuiState == Enum.GuiState.Press
				feedback:Tween(scale, UI.PRESS_SECONDS, QUAD, OUT, { Scale = if pressed then UI.PRESS_SCALE else 1 })
			end)
		)
	end

	pressable(closeB)
	table.insert(
		connections,
		closeB.Activated:Connect(function()
			if open then
				callbacks.onClose()
			end
		end)
	)

	local function startPulses()
		loops:Stop()
		for _, nodes in rows do
			local glowScale = nodes.glowScale
			if glowScale then
				glowScale.Scale = 1
			end
			if glowScale and nodes.ready and not nodes.busy then
				loops:Tween(glowScale, UI.READY_PULSE_SECONDS, SINE, IN_OUT, { Scale = UI.READY_PULSE_SCALE }, -1, true)
			end
		end
	end

	local function makeRow(id: string): RowNodes
		local frame = template:Clone()
		frame.Name = "Quest_" .. id
		frame.Visible = true
		local claimB = find(frame, "ClaimH.ClaimB")
		local bar = find(frame, "BarH.BarLine")
		local nodes: RowNodes = {
			frame = frame,
			bar = bar,
			barBase = bar.Size,
			completeT = find(frame, "BarH.CompleteT"),
			claimB = claimB,
			claimT = find(claimB, "T"),
			glow = find(frame, "ClaimH.GlowH"),
			amountT = find(frame, "ClaimH.GlowH.RewardH.AmountT"),
			glowScale = scaleOf(find(frame, "ClaimH.GlowH"), "QuestGlowScale"),
			pop = scaleOf(frame, "QuestRowScale"),
			ready = false,
			busy = false,
		}
		pressable(claimB)
		table.insert(
			connections,
			claimB.Activated:Connect(function()
				if open and nodes.ready and not nodes.busy then
					callbacks.onClaim(id)
				end
			end)
		)
		frame.Parent = list
		return nodes
	end

	local view = {} :: View

	function view.IsOpen(_self: View): boolean
		return open
	end

	function view.Render(_self: View, data: { Row })
		local shown: { [string]: boolean } = {}
		local readyChanged = false
		for index, row in data do
			local nodes = rows[row.id]
			if nodes == nil then
				nodes = makeRow(row.id)
				rows[row.id] = nodes
			end
			shown[row.id] = true
			nodes.frame.LayoutOrder = index
			local name = find(nodes.frame, "TaskNameT")
			if name then
				name.Text = row.text
			end
			local fraction = if row.target > 0 then math.clamp(row.progress / row.target, 0, 1) else 0
			local goal = UDim2.new(fraction, 0, nodes.barBase.Y.Scale, nodes.barBase.Y.Offset)
			feedback:Tween(nodes.bar, UI.BAR_SECONDS, QUAD, OUT, { Size = goal })
			nodes.completeT.Text = string.format(COPY.PROGRESS, row.progress, row.target)
			nodes.amountT.Text = tostring(row.reward)
			local ready = not row.claimed and row.progress >= row.target
			readyChanged = readyChanged or ready ~= nodes.ready or row.busy ~= nodes.busy
			nodes.ready = ready
			nodes.busy = row.busy
			local art = if ready then "ReadyID" else "NotReadyID"
			local claimArt = find(nodes.claimB, art)
			if claimArt then
				nodes.claimB.Image = claimArt.Value
			end
			local glowArt = if nodes.glow then find(nodes.glow, art) else nil
			if glowArt then
				nodes.glow.Image = glowArt.Value
			end
			nodes.claimT.Text = if row.claimed
				then COPY.CLAIMED
				elseif row.busy then COPY.BUSY
				elseif ready then COPY.READY
				else COPY.NOT_READY
		end
		for id, nodes in rows do
			if not shown[id] then
				nodes.frame:Destroy()
				rows[id] = nil
			end
		end
		if open and readyChanged then
			startPulses()
		end
	end

	function view.Open(_self: View)
		closeToken += 1
		open = true
		panel.Visible = true
		if panelScale then
			panelScale.Scale = if loops:IsReduced() then 1 else UI.OPEN_FROM_SCALE
			feedback:Tween(panelScale, UI.OPEN_SECONDS, BACK, OUT, { Scale = 1 })
		end
		local ordered: { RowNodes } = {}
		for _, nodes in rows do
			table.insert(ordered, nodes)
		end
		table.sort(ordered, function(a, b)
			return a.frame.LayoutOrder < b.frame.LayoutOrder
		end)
		for index, nodes in ordered do
			local pop = nodes.pop
			if pop == nil then
				continue
			end
			pop.Scale = if loops:IsReduced() then 1 else UI.ROW_FROM_SCALE
			feedback:Tween(
				pop,
				UI.OPEN_SECONDS,
				BACK,
				OUT,
				{ Scale = 1 },
				nil,
				nil,
				(index - 1) * UI.ROW_STAGGER_SECONDS
			)
		end
		startPulses()
	end

	function view.Close(_self: View)
		if not open then
			return
		end
		open = false
		loops:Stop()
		closeToken += 1
		local token = closeToken
		if panelScale then
			feedback:Tween(panelScale, UI.CLOSE_SECONDS, QUAD, IN, { Scale = UI.OPEN_FROM_SCALE })
		end
		local function finish()
			if closeToken == token then
				panel.Visible = false
				if panelScale then
					panelScale.Scale = 1
				end
			end
		end
		if feedback:IsReduced() or panelScale == nil then
			finish()
		else
			task.delay(UI.CLOSE_SECONDS, finish)
		end
	end

	function view.SetTimer(_self: View, text: string)
		if timerT then
			timerT.Text = text
		end
	end

	function view.Shake(_self: View, id: string)
		local nodes = rows[id]
		if nodes == nil or feedback:IsReduced() then
			return
		end
		local base = nodes.claimB.Rotation
		task.spawn(function()
			for _, offset in { UI.SHAKE_DEGREES, -UI.SHAKE_DEGREES, 0 } do
				feedback:Tween(nodes.claimB, UI.SHAKE_SECONDS, SINE, IN_OUT, { Rotation = base + offset })
				task.wait(UI.SHAKE_SECONDS)
			end
		end)
	end

	function view.PopReward(_self: View, id: string)
		local nodes = rows[id]
		local pop = if nodes then nodes.glowScale else nil
		if pop == nil or feedback:IsReduced() then
			return
		end
		pop.Scale = UI.CLAIM_POP_SCALE
		feedback:Tween(pop, UI.CLAIM_POP_SECONDS, BACK, OUT, { Scale = 1 })
	end

	function view.Destroy(_self: View)
		open = false
		loops:Stop()
		feedback:Stop()
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		template:Destroy()
	end

	panel.Visible = false
	return view
end

return table.freeze(QuestsView)
