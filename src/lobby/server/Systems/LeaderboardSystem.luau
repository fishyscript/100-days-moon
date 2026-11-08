--!strict
-- The three lobby leaderboards (docs/specs/lobby-leaderboards.md). Reads each global
-- top 10 every REFRESH_SECONDS and draws it into the boards' SurfaceGuis in Workspace,
-- which replicate to every client, so there is no client code or remote. Uses the
-- artist's board template when the SurfaceGui has one, otherwise a plain stand-in.
-- Also starts LeaderboardScores, which submits this server's players' scores.

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local UserService = game:GetService("UserService")
local Workspace = game:GetService("Workspace")

local LeaderboardConfig = require(ReplicatedStorage.Shared.Config.LeaderboardConfig)
local LeaderboardRules = require(ServerScriptService.ServerShared.Data.LeaderboardRules)
local LeaderboardScores = require(ServerScriptService.ServerShared.Data.LeaderboardScores)

type BoardSpec = LeaderboardConfig.BoardSpec
type Row = LeaderboardRules.Row

type RowView = {
	frame: GuiObject,
	rank: TextLabel?,
	avatar: ImageLabel?,
	name: TextLabel?,
	value: TextLabel?,
}

type BoardView = {
	spec: BoardSpec,
	standIn: boolean,
	status: TextLabel?,
	rows: { RowView },
	warned: boolean,
}

local LeaderboardSystem = {
	Priority = 90,
}

local BOARD = LeaderboardConfig.BOARD
local TEXT = LeaderboardConfig.TEXT
local STAND_IN = LeaderboardConfig.STAND_IN
local FIXTURE = LeaderboardConfig.STUDIO_FIXTURE

local views: { BoardView } = {}
local displayNames: { [number]: { name: string, at: number } } = {}
local refreshing = false
local refreshAgain = false
local started = false

local function fixtureOn(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute(FIXTURE.ATTRIBUTE) == true
end

local function textLabel(name: string, parent: Instance, font: Font): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.FontFace = font
	label.TextScaled = true
	label.TextColor3 = STAND_IN.TEXT_COLOR
	label.Text = ""
	local stroke = Instance.new("UIStroke")
	stroke.Color = STAND_IN.STROKE_COLOR
	stroke.Thickness = STAND_IN.STROKE_THICKNESS
	stroke.Parent = label
	label.Parent = parent
	return label
end

-- A plain layout in the artist's names (see LeaderboardConfig.STAND_IN), used until the
-- board template ships. The placeholder sign under it is hidden, not removed.
local function buildStandIn(gui: SurfaceGui): Instance
	for _, child in gui:GetChildren() do
		if child:IsA("GuiObject") then
			child.Visible = false
		end
	end
	local font = Font.new(STAND_IN.FONT_FAMILY, STAND_IN.FONT_WEIGHT)
	local rowCount = math.min(LeaderboardConfig.ROWS, STAND_IN.MAX_ROWS)
	local root = Instance.new("Frame")
	root.Name = STAND_IN.NAME
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	local padding = Instance.new("UIPadding")
	local edge = UDim.new(STAND_IN.PADDING_SCALE, 0)
	padding.PaddingTop, padding.PaddingBottom, padding.PaddingLeft, padding.PaddingRight = edge, edge, edge, edge
	padding.Parent = root

	local title = textLabel("TitleT", root, font)
	title.Size = UDim2.fromScale(1, STAND_IN.TITLE_HEIGHT_SCALE)

	local rowsFrame = Instance.new("Frame")
	rowsFrame.Name = "RowsF"
	rowsFrame.BackgroundTransparency = 1
	rowsFrame.Position = UDim2.fromScale(0, STAND_IN.TITLE_HEIGHT_SCALE)
	rowsFrame.Size = UDim2.fromScale(1, 1 - STAND_IN.TITLE_HEIGHT_SCALE)
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(STAND_IN.ROW_GAP_SCALE, 0)
	layout.Parent = rowsFrame
	rowsFrame.Parent = root

	local template = Instance.new("Frame")
	template.Name = "RowTemplateF"
	template.Visible = false
	template.BackgroundColor3 = STAND_IN.ROW_COLOR
	template.BackgroundTransparency = STAND_IN.ROW_TRANSPARENCY
	template.BorderSizePixel = 0
	template.Size = UDim2.fromScale(1, (1 - STAND_IN.ROW_GAP_SCALE * (rowCount - 1)) / rowCount)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(STAND_IN.CORNER_SCALE, 0)
	corner.Parent = template
	local rank = textLabel("RankT", template, font)
	rank.Size = UDim2.fromScale(STAND_IN.RANK_WIDTH_SCALE, 1)
	local avatar = Instance.new("ImageLabel")
	avatar.Name = "AvatarI"
	avatar.BackgroundTransparency = 1
	avatar.Position = UDim2.fromScale(STAND_IN.RANK_WIDTH_SCALE, 0)
	avatar.Size = UDim2.fromScale(STAND_IN.AVATAR_WIDTH_SCALE, 1)
	local square = Instance.new("UIAspectRatioConstraint")
	square.Parent = avatar
	avatar.Parent = template
	local nameStart = STAND_IN.RANK_WIDTH_SCALE + STAND_IN.AVATAR_WIDTH_SCALE + STAND_IN.NAME_GAP_SCALE
	local name = textLabel("NameT", template, font)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.Position = UDim2.fromScale(nameStart, 0)
	name.Size = UDim2.fromScale(1 - nameStart - STAND_IN.VALUE_WIDTH_SCALE, 1)
	local value = textLabel("ValueT", template, font)
	value.TextXAlignment = Enum.TextXAlignment.Right
	value.Position = UDim2.fromScale(1 - STAND_IN.VALUE_WIDTH_SCALE, 0)
	value.Size = UDim2.fromScale(STAND_IN.VALUE_WIDTH_SCALE, 1)
	template.Parent = rowsFrame

	local status = textLabel("StatusT", root, font)
	status.AnchorPoint = Vector2.new(0.5, 0.5)
	status.Position = UDim2.fromScale(0.5, (1 + STAND_IN.TITLE_HEIGHT_SCALE) / 2)
	status.Size = UDim2.fromScale(STAND_IN.STATUS_SIZE.WIDTH_SCALE, STAND_IN.STATUS_SIZE.HEIGHT_SCALE)

	root.Parent = gui
	return root
end

local function child(parent: Instance, name: string): Instance?
	return parent:FindFirstChild(name, true)
end

local function bind(spec: BoardSpec, gui: SurfaceGui): BoardView?
	local root: Instance = gui:FindFirstChild(STAND_IN.NAME) or gui
	local standIn = root ~= gui
	if child(root, "RowTemplateF") == nil then
		if not standIn and (child(gui, "RowsF") ~= nil or child(gui, "TitleT") ~= nil) then
			warn(
				`[LeaderboardSystem] The {spec.key} board looks like an artist template without RowsF.RowTemplateF; drawing the stand-in over it`
			)
		end
		root = buildStandIn(gui)
		standIn = true
	end
	local rowsFrame = child(root, "RowsF")
	local template = if rowsFrame ~= nil then rowsFrame:FindFirstChild("RowTemplateF") else nil
	if rowsFrame == nil or template == nil or not template:IsA("GuiObject") then
		warn(`[LeaderboardSystem] The {spec.key} board's template needs RowsF.RowTemplateF`)
		return nil
	end
	template.Visible = false
	-- Rows are drawn in rank order, so a position's own template styles that rank.
	local templates: { [number]: GuiObject } = {}
	for index = 1, LeaderboardConfig.ROWS do
		local own = rowsFrame:FindFirstChild(string.format(LeaderboardConfig.RANK_TEMPLATE_FORMAT, index))
		if own ~= nil and own:IsA("GuiObject") then
			own.Visible = false
			templates[index] = own
		end
	end
	local title = child(root, "TitleT")
	if title ~= nil and title:IsA("TextLabel") then
		title.Text = spec.title
	end
	local status = child(root, "StatusT")
	local view: BoardView = {
		spec = spec,
		standIn = standIn,
		status = if status ~= nil and status:IsA("TextLabel") then status else nil,
		rows = {},
		warned = false,
	}
	local rowCount = if standIn then math.min(LeaderboardConfig.ROWS, STAND_IN.MAX_ROWS) else LeaderboardConfig.ROWS
	for index = 1, rowCount do
		local frame = (templates[index] or template):Clone()
		frame.Name = `Row{index}`
		frame.LayoutOrder = index
		local function part<T>(name: string, className: string): T?
			local found = frame:FindFirstChild(name, true)
			return if found ~= nil and found:IsA(className) then found :: any else nil
		end
		table.insert(view.rows, {
			frame = frame,
			rank = part("RankT", "TextLabel"),
			avatar = part("AvatarI", "ImageLabel"),
			name = part("NameT", "TextLabel"),
			value = part("ValueT", "TextLabel"),
		})
		frame.Parent = rowsFrame
	end
	if view.status ~= nil then
		(view.status :: TextLabel).Text = TEXT.LOADING
	end
	return view
end

-- The boards are the GameMap models whose surface part holds a SurfaceGui.
local function bindBoards()
	local container = Workspace:FindFirstChild(BOARD.CONTAINER_NAME)
	if container == nil then
		warn(`[LeaderboardSystem] Workspace has no {BOARD.CONTAINER_NAME}; the boards stay as they are`)
		return
	end
	local candidates: { LeaderboardRules.Candidate<SurfaceGui> } = {}
	for _, model in container:GetChildren() do
		if not model:IsA("Model") then
			continue
		end
		-- Roblox names new parts "Part", so check every one for the SurfaceGui.
		for _, part in model:GetChildren() do
			local gui = if part.Name == BOARD.SURFACE_PART_NAME and part:IsA("BasePart")
				then part:FindFirstChildOfClass("SurfaceGui")
				else nil
			if part:IsA("BasePart") and gui ~= nil then
				local pinned = model:GetAttribute(BOARD.ATTRIBUTE)
				table.insert(candidates, {
					x = part.Position.X,
					pinned = if type(pinned) == "string" then pinned else nil,
					ref = gui,
				})
				break
			end
		end
	end
	local keys: { string } = {}
	for _, spec in LeaderboardConfig.BOARDS do
		table.insert(keys, spec.key)
	end
	if #candidates ~= #keys then
		warn(
			`[LeaderboardSystem] Found {#candidates} board models for {#keys} boards, so only models with a "{BOARD.ATTRIBUTE}" attribute are used`
		)
	end
	local assigned = LeaderboardRules.AssignBoards(candidates, keys)
	for _, spec in LeaderboardConfig.BOARDS do
		local gui: SurfaceGui? = assigned[spec.key]
		local view = if gui ~= nil then bind(spec, gui) else nil
		if view ~= nil then
			table.insert(views, view)
		end
	end
end

local function render(view: BoardView, rows: { Row }, nameFor: (Row) -> string)
	for index, rowView in view.rows do
		local row = rows[index]
		rowView.frame.Visible = row ~= nil
		if row ~= nil then
			rowView.frame:SetAttribute(LeaderboardConfig.RANK_ATTRIBUTE, row.rank)
			local rank = rowView.rank
			if rank ~= nil then
				rank.Text = string.format(TEXT.RANK_FORMAT, row.rank)
				if view.standIn then
					rank.TextColor3 = STAND_IN.PODIUM_COLORS[row.rank] or STAND_IN.TEXT_COLOR
				end
			end
			if rowView.avatar ~= nil then
				(rowView.avatar :: ImageLabel).Image = string.format(LeaderboardConfig.THUMBNAIL_FORMAT, row.userId)
			end
			if rowView.name ~= nil then
				(rowView.name :: TextLabel).Text = nameFor(row)
			end
			if rowView.value ~= nil then
				(rowView.value :: TextLabel).Text = LeaderboardRules.FormatValue(view.spec, row.value)
			end
		end
	end
	local status = view.status
	if status ~= nil then
		status.Text = TEXT.EMPTY
		status.Visible = #rows == 0
	end
end

local function liveName(row: Row): string
	local known = displayNames[row.userId]
	return if known ~= nil then known.name else LeaderboardRules.FallbackName(row.userId)
end

local function fixtureName(row: Row): string
	return string.format(FIXTURE.NAME_FORMAT, row.rank)
end

local function fixtureRows(spec: BoardSpec): { Row }
	local top = FIXTURE.TOP_VALUES[spec.key] or LeaderboardConfig.ROWS
	local rows: { Row } = {}
	for rank = 1, LeaderboardConfig.ROWS do
		local value = math.max(1, math.floor(top * (LeaderboardConfig.ROWS - rank + 1) / LeaderboardConfig.ROWS))
		table.insert(rows, { rank = rank, userId = FIXTURE.USER_ID, value = value })
	end
	return rows
end

-- Unknown or stale display names, in one batch. A failed lookup keeps any older name (or
-- shows @userId) and tries again next refresh; names expire so renames show up.
local function resolveNames(rows: { Row })
	local now = os.clock()
	local missing: { number } = {}
	for _, row in rows do
		local known = displayNames[row.userId]
		if known == nil or now - known.at >= LeaderboardConfig.NAME_CACHE_SECONDS then
			table.insert(missing, row.userId)
		end
	end
	if #missing == 0 then
		return
	end
	local ok, infos = pcall(function()
		return UserService:GetUserInfosByUserIdsAsync(missing)
	end)
	if not ok or type(infos) ~= "table" then
		return
	end
	for _, info in infos :: { any } do
		if type(info) == "table" and type(info.Id) == "number" and type(info.DisplayName) == "string" then
			if info.DisplayName ~= "" then
				displayNames[info.Id] = { name = info.DisplayName, at = now }
			end
		end
	end
end

local function read(view: BoardView): { Row }?
	local ok, result = pcall(function()
		local store = DataStoreService:GetOrderedDataStore(view.spec.storeName)
		-- Ascending false: highest first. Zero scores are never written, but skip them anyway.
		return store:GetSortedAsync(false, LeaderboardConfig.ROWS, 1):GetCurrentPage()
	end)
	if not ok then
		if not view.warned then
			view.warned = true
			warn(`[LeaderboardSystem] Could not read the {view.spec.key} board: {result}`)
		end
		return nil
	end
	view.warned = false
	return LeaderboardRules.ParsePage(result, LeaderboardConfig.ROWS, view.spec.maxValue)
end

local function showFixture()
	for _, view in views do
		render(view, fixtureRows(view.spec), fixtureName)
	end
end

local function refreshBoard(index: number, view: BoardView)
	if fixtureOn() then
		render(view, fixtureRows(view.spec), fixtureName)
		return
	end
	if index > 1 then
		task.wait(LeaderboardConfig.READ_SPACING_SECONDS)
	end
	local rows = read(view)
	if rows ~= nil then
		resolveNames(rows)
		-- The sample rows may have been switched on while the read yielded.
		if not fixtureOn() then
			render(view, rows, liveName)
		end
	end
end

-- One pass over the boards, spaced out. A failed read keeps the rows already shown.
local function refreshAll()
	if refreshing then
		refreshAgain = true
		return
	end
	refreshing = true
	repeat
		refreshAgain = false
		for index, view in views do
			-- One board's error must not freeze the others or leave `refreshing` stuck.
			xpcall(refreshBoard, function(failure: unknown)
				warn(`[LeaderboardSystem] Refreshing the {view.spec.key} board failed: {failure}`)
			end, index, view)
		end
	until not refreshAgain
	refreshing = false
end

function LeaderboardSystem.Start()
	if started or not LeaderboardConfig.ENABLED then
		return
	end
	started = true
	LeaderboardScores.Start()
	bindBoards()
	if #views == 0 then
		return
	end
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal(FIXTURE.ATTRIBUTE):Connect(function()
			-- Draw the sample rows at once, even while a live read is still yielding.
			if fixtureOn() then
				showFixture()
			else
				task.spawn(refreshAll)
			end
		end)
	end
	task.spawn(function()
		while true do
			refreshAll()
			task.wait(LeaderboardConfig.REFRESH_SECONDS)
		end
	end)
end

return LeaderboardSystem
