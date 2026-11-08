--!strict
-- Builds the board template in each lobby leaderboard's SurfaceGui
-- (Workspace.GameMap.<Model>.Part.SurfaceGui), replacing the code stand-in
-- (docs/systems/LeaderboardSystem.md "Board models and layout"). Run it through the
-- Studio MCP's execute_luau in Edit mode in the lobby place, then save the place. It
-- creates only GUI instances, never scripts, and rebuilds BoardF if it's run again.
--
-- What LeaderboardSystem needs: TitleT, StatusT and RowsF.RowTemplateF (RankT,
-- AvatarI, NameT, ValueT). RowsF is a ScrollingFrame for the top 100. Row1TemplateF
-- to Row3TemplateF are the podium rows (LeaderboardConfig.RANK_TEMPLATE_FORMAT). The
-- human's "Coming Soon" placeholder is hidden, not removed.
--
-- Canvas: 1242 x 719 px (PixelsPerStud 50 on a 24.8 x 14.4 stud face), so sizes are
-- fixed pixels.

local Workspace = game:GetService("Workspace")

local INTER = "rbxassetid://12187365364"
local CROWN = "rbxassetid://72080051492745"
local H = 719
local PAD = 32
local ROWS_TOP = 138
-- Ten rows show at a time; RowsF scrolls through the rest (LeaderboardConfig.ROWS).
local ROW_H, ROW_GAP = 50, 5
local LIST_PAD = 4

-- Low-saturation slates: the lobby's ColorCorrection adds +0.4 saturation, which turns
-- a navy into royal blue on the board.
local C = {
	white = Color3.fromRGB(255, 255, 255),
	top = Color3.fromHex("1A1F30"),
	bottom = Color3.fromHex("0B0D15"),
	row = Color3.fromHex("171B28"),
	rowStroke = Color3.fromHex("2B3145"),
	pill = Color3.fromHex("0D1018"),
	muted = Color3.fromHex("B4BCCF"),
	status = Color3.fromHex("8E97AD"),
	avatarBack = Color3.fromHex("262C3E"),
	avatarStroke = Color3.fromHex("3C4560"),
	rankDark = Color3.fromHex("1A1405"),
}
-- Board accents, by LeaderboardConfig board key (the Leaderboard model attribute).
local ACCENTS: { [string]: Color3 } = {
	Wins = Color3.fromHex("FFB238"),
	BestDay = Color3.fromHex("4FD8FF"),
	Kills = Color3.fromHex("7CF06B"),
}
-- Left to right (+X), as LeaderboardConfig.BOARDS orders them.
local ORDER = { "Wins", "BestDay", "Kills" }
local PODIUM = {
	{ medal = Color3.fromHex("FFC83D"), tint = Color3.fromHex("3E3317") },
	{ medal = Color3.fromHex("D7E0EE"), tint = Color3.fromHex("30353F") },
	{ medal = Color3.fromHex("E39257"), tint = Color3.fromHex("3D2B1F") },
}

local function make(className: string, name: string, parent: Instance?, props: { [string]: any }): any
	local object = Instance.new(className)
	object.Name = name
	for key, value in props do
		(object :: any)[key] = value
	end
	object.Parent = parent
	return object
end

local function corner(parent: Instance, radius: UDim)
	make("UICorner", "UICorner", parent, { CornerRadius = radius })
end

local function stroke(parent: Instance, color: Color3, thickness: number, transparency: number?)
	make("UIStroke", "UIStroke", parent, {
		Color = color,
		Thickness = thickness,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

local function text(
	name: string,
	parent: Instance,
	position: UDim2,
	size: UDim2,
	value: string,
	textSize: number,
	weight: Enum.FontWeight,
	color: Color3,
	align: Enum.TextXAlignment?
): any
	return make("TextLabel", name, parent, {
		BackgroundTransparency = 1,
		Position = position,
		Size = size,
		Text = value,
		TextSize = textSize,
		FontFace = Font.new(INTER, weight),
		TextColor3 = color,
		TextXAlignment = align or Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
end

local function row(name: string, accent: Color3, podium: { medal: Color3, tint: Color3 }?, crown: boolean): any
	local frame = make("Frame", name, nil, {
		Size = UDim2.new(1, 0, 0, ROW_H),
		BackgroundColor3 = C.row,
		BorderSizePixel = 0,
		Visible = false,
	})
	corner(frame, UDim.new(0, 12))
	if podium then
		-- White under the gradient, so the gradient's colours show as they are.
		frame.BackgroundColor3 = C.white
		stroke(frame, podium.medal, 2, 0.15)
		make("UIGradient", "UIGradient", frame, {
			Color = ColorSequence.new(podium.tint, C.row),
		})
	else
		stroke(frame, C.rowStroke, 2, 0.3)
	end

	local badge = make("Frame", "RankBadgeF", frame, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.fromOffset(74, 38),
		BackgroundColor3 = if podium then podium.medal else C.pill,
		BorderSizePixel = 0,
	})
	corner(badge, UDim.new(0.5, 0))
	text(
		"RankT",
		badge,
		UDim2.fromScale(0, 0),
		UDim2.fromScale(1, 1),
		"#1",
		26,
		Enum.FontWeight.Heavy,
		if podium then C.rankDark else C.muted
	)

	local avatar = make("ImageLabel", "AvatarI", frame, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 94, 0.5, 0),
		Size = UDim2.fromOffset(42, 42),
		BackgroundColor3 = C.avatarBack,
		BorderSizePixel = 0,
		Image = "",
	})
	corner(avatar, UDim.new(0.5, 0))
	stroke(avatar, if podium then podium.medal else C.avatarStroke, if podium then 3 else 2)
	if crown then
		make("ImageLabel", "CrownI", frame, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			-- Inside the row's top edge, since RowsF clips (it scrolls).
			Position = UDim2.new(0, 100, 0, 13),
			Size = UDim2.fromOffset(32, 32),
			Rotation = -25,
			BackgroundTransparency = 1,
			Image = CROWN,
			ZIndex = 2,
		})
	end

	text(
		"NameT",
		frame,
		UDim2.new(0, 152, 0, 0),
		UDim2.new(1, -152 - 250, 1, 0),
		"Player",
		32,
		Enum.FontWeight.Bold,
		C.white,
		Enum.TextXAlignment.Left
	)

	local pill = make("Frame", "ValuePillF", frame, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(232, 40),
		BackgroundColor3 = C.pill,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
	})
	corner(pill, UDim.new(0.5, 0))
	local value =
		text("ValueT", pill, UDim2.new(0, 12, 0, 0), UDim2.new(1, -24, 1, 0), "0", 32, Enum.FontWeight.Heavy, accent)
	value.TextScaled = true
	make("UITextSizeConstraint", "UITextSizeConstraint", value, { MaxTextSize = 32 })
	return frame
end

local function build(gui: SurfaceGui, accent: Color3)
	local old = gui:FindFirstChild("BoardF")
	if old then
		old:Destroy()
	end
	-- The placeholder sign stays in the place, hidden under the board.
	for _, child in gui:GetChildren() do
		if child:IsA("GuiObject") then
			child.Visible = false
		end
	end
	gui.LightInfluence = 0
	gui.Brightness = 1
	-- Takes the mouse wheel and touch drags, so the list can scroll.
	gui.Active = true

	local board = make("Frame", "BoardF", nil, {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.white,
		BorderSizePixel = 0,
	})
	make("UIGradient", "UIGradient", board, {
		Color = ColorSequence.new(C.top, C.bottom),
		Rotation = 90,
	})
	-- A soft glow of the board's colour behind the header.
	local glow = make("Frame", "GlowF", board, {
		Size = UDim2.new(1, 0, 0, 280),
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
	})
	make("UIGradient", "UIGradient", glow, {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.8),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})

	local bar = make("Frame", "AccentF", board, {
		Position = UDim2.fromOffset(PAD, 26),
		Size = UDim2.fromOffset(10, 76),
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
	})
	corner(bar, UDim.new(0.5, 0))
	local title = text(
		"TitleT",
		board,
		UDim2.fromOffset(PAD + 28, 22),
		UDim2.new(1, -(PAD + 28) - 320, 0, 86),
		"LEADERBOARD",
		80,
		Enum.FontWeight.Heavy,
		C.white,
		Enum.TextXAlignment.Left
	)
	make("UIGradient", "UIGradient", title, {
		Rotation = 90,
		Color = ColorSequence.new(C.white, C.white:Lerp(accent, 0.35)),
	})

	local tag = make("Frame", "TagF", board, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -PAD, 0, 40),
		Size = UDim2.fromOffset(270, 50),
		BackgroundColor3 = accent,
		BackgroundTransparency = 0.85,
		BorderSizePixel = 0,
	})
	corner(tag, UDim.new(0.5, 0))
	stroke(tag, accent, 2, 0.35)
	text(
		"TagT",
		tag,
		UDim2.fromScale(0, 0),
		UDim2.fromScale(1, 1),
		"ALL-TIME TOP 100",
		26,
		Enum.FontWeight.Bold,
		accent
	)

	local divider = make("Frame", "DividerF", board, {
		Position = UDim2.fromOffset(PAD, 120),
		Size = UDim2.new(1, -PAD * 2, 0, 3),
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
	})
	make("UIGradient", "UIGradient", divider, {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.6, 0.6),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})

	-- Each player scrolls their own view; the server only fills the rows.
	local rows = make("ScrollingFrame", "RowsF", board, {
		Position = UDim2.fromOffset(PAD, ROWS_TOP),
		Size = UDim2.new(1, -PAD * 2, 0, H - ROWS_TOP - 24),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = accent,
		ScrollBarImageTransparency = 0.25,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		Active = true,
	})
	-- Room for the row strokes, which the scrolling frame would clip.
	make("UIPadding", "UIPadding", rows, {
		PaddingTop = UDim.new(0, LIST_PAD),
		PaddingBottom = UDim.new(0, LIST_PAD),
		PaddingLeft = UDim.new(0, LIST_PAD),
		PaddingRight = UDim.new(0, LIST_PAD),
	})
	make("UIListLayout", "UIListLayout", rows, {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, ROW_GAP),
	})
	row("RowTemplateF", accent, nil, false).Parent = rows
	for rank, colors in PODIUM do
		row(`Row{rank}TemplateF`, accent, colors, rank == 1).Parent = rows
	end

	text(
		"StatusT",
		board,
		UDim2.fromOffset(PAD, ROWS_TOP + 200),
		UDim2.new(1, -PAD * 2, 0, 60),
		"Loading...",
		34,
		Enum.FontWeight.Bold,
		C.status
	)
	board.Parent = gui
end

local boards = {}
for _, model in (Workspace:WaitForChild("GameMap")):GetChildren() do
	local part = model:FindFirstChild("Part")
	local gui = if part and part:IsA("BasePart") then part:FindFirstChildOfClass("SurfaceGui") else nil
	if model:IsA("Model") and gui then
		table.insert(boards, { model = model, gui = gui, x = (part :: BasePart).Position.X })
	end
end
assert(#boards == #ORDER, `expected {#ORDER} board models, found {#boards}`)
table.sort(boards, function(a, b)
	return a.x < b.x
end)
local built = {}
for index, entry in boards do
	-- Pin each model to its board so a map edit can't swap them.
	local key = entry.model:GetAttribute("Leaderboard") or ORDER[index]
	entry.model:SetAttribute("Leaderboard", key)
	build(entry.gui, ACCENTS[key] or C.white)
	table.insert(built, key)
end
return "BoardF built for " .. table.concat(built, ", ")
