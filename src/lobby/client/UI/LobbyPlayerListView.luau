--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(script.Parent.Parent.Modules.LobbyRosterRules)
local CONFIG = GameConfig.LOBBY_QUEUE.PLAYER_LIST_UI

export type Member = { userId: number, username: string }
export type Roster = { active: boolean, locked: boolean, capacity: number, leaderUserId: number, members: { Member } }
export type Dependencies = {
	localUserId: number?,
	fetchThumbnail: ((number) -> (string, boolean))?,
	displayName: ((Member) -> string)?,
}
export type View = {
	Render: (self: View, roster: Roster, pending: boolean, suppressed: boolean) -> (),
	Destroy: (self: View) -> (),
}
type Row = {
	frame: Frame,
	button: TextButton,
	name: TextLabel,
	username: TextLabel,
	icon: ImageLabel,
	role: TextLabel,
	exitFace: TextLabel,
	nameSize: UDim2,
	namePosition: UDim2,
	member: Member,
}

local View = {}

local function child(parent: Instance, name: string, className: string): any
	local value = parent:FindFirstChild(name)
	assert(value and value:IsA(className), `{parent:GetFullName()}.{name} must be a {className}`)
	return value
end

function View.new(gui: ScreenGui, onAction: (number) -> (), dependencies: Dependencies?): View
	local localUserId = if dependencies and dependencies.localUserId
		then dependencies.localUserId
		else Players.LocalPlayer.UserId
	local fetchThumbnail = if dependencies and dependencies.fetchThumbnail
		then dependencies.fetchThumbnail
		else function(userId: number): (string, boolean)
			return Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.HeadShot, CONFIG.THUMBNAIL_SIZE)
		end
	local displayName: (Member) -> string = if dependencies and dependencies.displayName
		then dependencies.displayName
		else function(member: Member): string
			local player = Players:GetPlayerByUserId(member.userId)
			return if player then player.DisplayName else member.username
		end
	local container: Frame = child(gui, "Container", "Frame")
	local top: Frame = child(container, "TopH", "Frame")
	local title: TextLabel = child(top, "PartyT", "TextLabel")
	local main: Frame = child(container, "MainH", "Frame")
	local template: Frame = child(main, "PlayerTemplate", "Frame")
	local list: UIListLayout = child(main, "UIListLayout", "UIListLayout")
	local aspect: UIAspectRatioConstraint = child(container, "UIAspectRatioConstraint", "UIAspectRatioConstraint")
	local rowAspect: UIAspectRatioConstraint = child(template, "UIAspectRatioConstraint", "UIAspectRatioConstraint")
	local authoredWidth, authoredY = container.Size.X, container.Position.Y.Scale
	local panelAspect, cardAspect = aspect.AspectRatio, rowAspect.AspectRatio
	local headerRatio, rowWidth, gapRatio = top.Size.Y.Scale, template.Size.X.Scale, list.Padding.Scale
	local sampleHolder: ImageLabel = child(template, "Holder", "ImageLabel")
	local sampleName: TextLabel = child(sampleHolder, "PlayerNameT", "TextLabel")
	template.Visible = false
	aspect:Destroy()
	gui.ResetOnSpawn = false
	gui.Enabled = false

	local safe = Instance.new("Frame")
	safe.Name = "RosterSafeArea"
	safe.BackgroundTransparency = 1
	safe.Size = UDim2.fromScale(1, 1)
	safe.Parent = gui
	container.Parent = safe
	container.AnchorPoint = Vector2.new(1, 0.5)
	top.LayoutOrder = 0
	local viewport = Instance.new("ScrollingFrame")
	viewport.Name = "RosterViewport"
	viewport.BackgroundTransparency = 1
	viewport.BorderSizePixel = 0
	viewport.CanvasSize = UDim2.new()
	viewport.AutomaticCanvasSize = Enum.AutomaticSize.Y
	viewport.ScrollingDirection = Enum.ScrollingDirection.Y
	viewport.ScrollBarThickness = CONFIG.SCROLLBAR_PIXELS
	viewport.ScrollBarImageColor3 = sampleName.TextColor3
	viewport.LayoutOrder = 1
	viewport.Parent = container
	main.Parent = viewport
	main.AnchorPoint = Vector2.zero
	main.Position = UDim2.new()
	main.Size = UDim2.fromScale(1, 0)
	main.AutomaticSize = Enum.AutomaticSize.Y
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, CONFIG.ROW_PADDING_PIXELS)
	padding.PaddingBottom = padding.PaddingTop
	padding.Parent = main

	local rows: { [number]: Row } = {}
	local thumbnails: { [number]: string } = {}
	local connections: { RBXScriptConnection } = {}
	local state: Roster? = nil
	local pending, suppressed, destroyed = false, false, false
	local function rowAction(userId: number): string?
		local current = state
		if not current or not current.active or pending or suppressed then
			return nil
		end
		return Rules.GetAction(localUserId, current.leaderUserId, userId, current.locked)
	end
	local function refreshExit(row: Row)
		local current = state
		local visible = current ~= nil
			and current.active
			and (localUserId == current.leaderUserId or row.member.userId == localUserId)
		local action = rowAction(row.member.userId)
		row.button.Visible = visible
		row.button.Interactable = action ~= nil
		row.button.Selectable = action ~= nil
		row.button:SetAttribute("Action", action)
		row.button:SetAttribute("TargetUserId", row.member.userId)
		row.exitFace.BackgroundColor3 = if action
			then CONFIG.EXIT_BUTTON_COLOR
			else CONFIG.DISABLED_BUTTON_BACKGROUND_COLOR
		local reserve = if visible then CONFIG.EXIT_BUTTON_DIAMETER_PIXELS + CONFIG.EXIT_BUTTON_GAP_PIXELS else 0
		row.name.Size = UDim2.new(
			row.nameSize.X.Scale,
			row.nameSize.X.Offset - reserve,
			row.nameSize.Y.Scale,
			row.nameSize.Y.Offset
		)
		row.name.Position = UDim2.new(
			row.namePosition.X.Scale,
			row.namePosition.X.Offset - reserve * row.name.AnchorPoint.X,
			row.namePosition.Y.Scale,
			row.namePosition.Y.Offset
		)
	end
	local function layoutExit(row: Row)
		local face = row.exitFace
		local holder = row.button.Parent
		if destroyed or rows[row.member.userId] ~= row or not holder or not holder:IsA("GuiObject") then
			return
		end
		local namePosition = row.name.AbsolutePosition - holder.AbsolutePosition
		local nameSize = row.name.AbsoluteSize
		local textWidth = math.min(row.name.TextBounds.X, nameSize.X)
		local textRight = namePosition.X
			+ if row.name.TextXAlignment == Enum.TextXAlignment.Left
				then textWidth
				elseif row.name.TextXAlignment == Enum.TextXAlignment.Center then (nameSize.X + textWidth) / 2
				else nameSize.X
		row.button.Position = UDim2.fromOffset(
			textRight + CONFIG.EXIT_BUTTON_GAP_PIXELS + CONFIG.EXIT_BUTTON_DIAMETER_PIXELS / 2,
			holder.AbsoluteSize.Y / 2
		)
		face.Position = UDim2.new(0.5, 0, 0.5, namePosition.Y + nameSize.Y / 2 - holder.AbsoluteSize.Y / 2)
	end
	local function layout()
		if destroyed then
			return
		end
		local available = safe.AbsoluteSize
		if available.X <= 0 or available.Y <= 0 then
			return
		end
		local margin = CONFIG.SAFE_MARGIN_PIXELS
		local maxWidth = math.max(1, available.X - margin * 2)
		local width = math.min(
			maxWidth,
			math.max(
				authoredWidth.Scale * available.X + authoredWidth.Offset,
				CONFIG.MIN_ROW_HEIGHT_PIXELS * cardAspect / rowWidth
			)
		)
		local rowHeight = width * rowWidth / cardAspect
		local headerHeight = width / panelAspect * headerRatio
		local gap = width / panelAspect * gapRatio
		local count = if state then #state.members else 0
		local naturalHeight = headerHeight
			+ rowHeight * count
			+ gap * math.max(0, count - 1)
			+ CONFIG.ROW_PADDING_PIXELS * 2
		local height = math.min(naturalHeight, math.max(1, available.Y - margin * 2))
		container.Size = UDim2.fromOffset(width, height)
		container.Position = UDim2.fromOffset(
			available.X - margin,
			math.clamp(
				available.Y * authoredY,
				height / 2 + margin,
				math.max(height / 2 + margin, available.Y - height / 2 - margin)
			)
		)
		top.Size = UDim2.new(1, 0, 0, headerHeight)
		viewport.Size = UDim2.new(1, 0, 0, math.max(1, height - headerHeight))
		list.Padding = UDim.new(0, gap)
		for _, row in rows do
			row.frame.Size = UDim2.new(rowWidth, 0, 0, rowHeight)
		end
	end
	local function createRow(member: Member): Row
		local frame = template:Clone()
		-- Pixel sizing below preserves the artwork ratio without a circular automatic-height constraint.
		child(frame, "UIAspectRatioConstraint", "UIAspectRatioConstraint"):Destroy()
		frame.Name = `Member_{member.userId}`
		frame.Visible = true
		frame:SetAttribute("MemberUserId", member.userId)
		local holder: ImageLabel = child(frame, "Holder", "ImageLabel")
		local icon: ImageLabel = child(holder, "PlayerIcon", "ImageLabel")
		local name: TextLabel = child(holder, "PlayerNameT", "TextLabel")
		local button = Instance.new("TextButton")
		button.Name = "ExitParty"
		button.AnchorPoint = Vector2.new(0.5, 0.5)
		button.Size = UDim2.fromOffset(CONFIG.MIN_ROW_HEIGHT_PIXELS, CONFIG.MIN_ROW_HEIGHT_PIXELS)
		button.BackgroundTransparency = 1
		button.Text = ""
		button.AutoButtonColor = false
		button.ZIndex = CONFIG.ACTION_ZINDEX
		button.Visible = false
		button.Parent = holder
		name.TextWrapped = false
		name.TextTruncate = Enum.TextTruncate.AtEnd
		local face = Instance.new("TextLabel")
		face.Name = "Circle"
		face.AnchorPoint = Vector2.new(0.5, 0.5)
		face.Size = UDim2.fromOffset(CONFIG.EXIT_BUTTON_DIAMETER_PIXELS, CONFIG.EXIT_BUTTON_DIAMETER_PIXELS)
		face.BackgroundColor3 = CONFIG.EXIT_BUTTON_COLOR
		face.BorderSizePixel = 0
		face.FontFace = sampleName.FontFace
		face.TextColor3 = sampleName.TextColor3
		face.TextSize = CONFIG.EXIT_BUTTON_TEXT_SIZE
		face.Text = CONFIG.DEFAULT_ACTION_TEXT
		face.ZIndex = button.ZIndex
		face.Parent = button
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = face
		local row: Row = {
			frame = frame,
			button = button,
			name = name,
			username = child(holder, "PlayerUsernameT", "TextLabel"),
			icon = icon,
			role = child(icon, "RoleNameT", "TextLabel"),
			exitFace = face,
			nameSize = name.Size,
			namePosition = name.Position,
			member = member,
		}
		rows[member.userId] = row
		frame.Parent = main
		local function updateExitLayout()
			layoutExit(row)
		end
		name:GetPropertyChangedSignal("AbsolutePosition"):Connect(updateExitLayout)
		name:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateExitLayout)
		name:GetPropertyChangedSignal("TextBounds"):Connect(updateExitLayout)
		holder:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateExitLayout)
		layoutExit(row)
		button.Activated:Connect(function()
			if rowAction(member.userId) then
				onAction(member.userId)
			end
		end)
		if thumbnails[member.userId] then
			icon.Image = thumbnails[member.userId]
		else
			task.spawn(function()
				for attempt = 1, CONFIG.THUMBNAIL_ATTEMPTS do
					if destroyed or rows[member.userId] ~= row then
						return
					end
					local ok, image, ready = pcall(fetchThumbnail, member.userId)
					if ok and ready and image ~= "" then
						thumbnails[member.userId] = image
						if not destroyed and rows[member.userId] == row then
							icon.Image = image
						end
						return
					end
					if attempt < CONFIG.THUMBNAIL_ATTEMPTS then
						task.wait(CONFIG.THUMBNAIL_RETRY_SECONDS)
					end
				end
			end)
		end
		return row
	end

	table.insert(connections, safe:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))

	return {
		Render = function(_self, roster, isPending, isSuppressed)
			if destroyed then
				return
			end
			state, pending, suppressed = roster, isPending, isSuppressed
			gui.Enabled = roster.active and not suppressed
			title.Text = `YOUR PARTY {#roster.members}/{roster.capacity}`
			local included: { [number]: boolean } = {}
			for index, member in roster.members do
				included[member.userId] = true
				local row = rows[member.userId] or createRow(member)
				row.member = member
				row.frame.LayoutOrder = index
				row.name.Text = displayName(member)
				row.username.Text = Rules.FormatUsername(member.username)
				row.role.Visible = member.userId == roster.leaderUserId
				row.role.Text = "LEADER"
				refreshExit(row)
			end
			for userId, row in rows do
				if not included[userId] then
					row.frame:Destroy()
					rows[userId] = nil
				end
			end
			layout()
		end,
		Destroy = function()
			destroyed = true
			for _, connection in connections do
				connection:Disconnect()
			end
			for _, row in rows do
				row.frame:Destroy()
			end
			table.clear(rows)
			gui.Enabled = false
		end,
	}
end

return View
