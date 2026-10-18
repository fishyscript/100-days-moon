--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local HUDMotion = require(script.Parent.HUDMotion)

type Controller = {
	GetRoot: () -> Frame?,
	IsGroupVisible: ((HUDConfig.Group) -> boolean)?,
	RegisterPiece: (HUDConfig.Group, GuiObject, boolean?) -> () -> (),
	Changed: RBXScriptSignal,
}
type RowParts = {
	icon: ImageLabel,
	name: TextLabel,
	health: TextLabel,
	hunger: TextLabel,
	oxygen: TextLabel,
}
type ImageStyle = { instance: ImageLabel, color: Color3, transparency: number }
type TextStyle = { instance: TextLabel, color: Color3, transparency: number }
type Row = {
	frame: Frame,
	parts: RowParts,
	images: { ImageStyle },
	texts: { TextStyle },
	visual: ImageLabel,
	position: UDim2,
	isAlive: boolean?,
}
type Member = { player: Player, order: number, connections: { RBXScriptConnection }, row: Row? }
type Thumbnail = { image: string? }

local CONFIG = HUDConfig.CREWMATES
local DEAD_TINT = Color3.fromRGB(CONFIG.DEAD_TINT.R, CONFIG.DEAD_TINT.G, CONFIG.DEAD_TINT.B)
local NAMES = HUDConfig.NAMES
local ATTRIBUTES = HUDConfig.ATTRIBUTES
local MOTION = HUDConfig.MOTION
local localPlayer = Players.LocalPlayer
local HUDCrewmates = {}

local function disconnectAll(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function findParts(frame: Frame): RowParts?
	local image = frame:FindFirstChild(CONFIG.ROW_IMAGE_NAME)
	if image == nil or not image:IsA("ImageLabel") then
		return nil
	end
	local icon = image:FindFirstChild(CONFIG.ICON_NAME)
	local name = image:FindFirstChild(CONFIG.NAME_LABEL_NAME)
	local info = image:FindFirstChild(CONFIG.INFO_NAME)
	if icon == nil or not icon:IsA("ImageLabel") or name == nil or not name:IsA("TextLabel") or info == nil then
		return nil
	end
	local health = info:FindFirstChild(CONFIG.HEALTH_LABEL_NAME)
	local hunger = info:FindFirstChild(CONFIG.HUNGER_LABEL_NAME)
	local oxygen = info:FindFirstChild(CONFIG.OXYGEN_LABEL_NAME)
	if
		health == nil
		or not health:IsA("TextLabel")
		or hunger == nil
		or not hunger:IsA("TextLabel")
		or oxygen == nil
		or not oxygen:IsA("TextLabel")
	then
		return nil
	end
	return { icon = icon, name = name, health = health, hunger = hunger, oxygen = oxygen }
end

local function statText(player: Player, attribute: string, alive: boolean): string
	local value = player:GetAttribute(attribute)
	return if alive
			and type(value) == "number"
			and value == value
			and math.abs(value) < math.huge
		then tostring(math.floor(value))
		else tostring(0)
end

function HUDCrewmates.Start(controller: Controller): () -> ()
	local active = true
	local main: Frame? = nil
	local holder: Frame? = nil
	local list: Frame? = nil
	local template: Frame? = nil
	local unregister: (() -> ())? = nil
	local motion: HUDMotion.Motion? = nil
	local exiting: { [Row]: boolean } = {}
	local generation, nextOrder, rowCount = 0, 0, 0
	local bindQueued, changingTree = false, false
	local populating = false
	local members: { [Player]: Member } = {}
	local owned: { [Instance]: boolean } = {}
	-- An entry also records an in-flight or failed lookup, so neither can start another request.
	local thumbnails: { [number]: Thumbnail } = {}
	local connections: { RBXScriptConnection } = {}
	local rootConnections: { RBXScriptConnection } = {}
	local reconcile: () -> ()

	local function updateRegistration(): ()
		if holder and rowCount > 0 then
			if unregister == nil then
				unregister = controller.RegisterPiece(CONFIG.GROUP_NAME, holder, true)
			end
		else
			if unregister then
				unregister()
				unregister = nil
			end
			if holder then
				holder.Visible = false
			end
		end
	end

	local function render(member: Member): ()
		local row = member.row
		if row == nil then
			return
		end
		local player = member.player
		local alive = player:GetAttribute(ATTRIBUTES.IS_ALIVE) == true
		row.parts.name.Text = player.DisplayName
		row.parts.health.Text = statText(player, CONFIG.HEALTH_ATTRIBUTE, alive)
		row.parts.hunger.Text = statText(player, HUDConfig.VITALS.HUNGER_ATTRIBUTE, alive)
		row.parts.oxygen.Text = statText(player, HUDConfig.VITALS.OXYGEN_ATTRIBUTE, alive)
		if row.isAlive == alive then
			return
		end
		local animate = row.isAlive ~= nil
		row.isAlive = alive
		for _, style in row.images do
			local color = if alive then style.color else DEAD_TINT
			local transparency = if alive
				then style.transparency
				else math.max(style.transparency, CONFIG.DEAD_IMAGE_TRANSPARENCY)
			if motion and animate then
				-- Visibility fades may replace alpha without interrupting the death color transition.
				motion:play(style.instance, { ImageColor3 = color }, "CREW_DEATH")
				motion:play(style.instance, { ImageTransparency = transparency }, "CREW_DEATH")
			else
				style.instance.ImageColor3, style.instance.ImageTransparency = color, transparency
			end
		end
		for _, style in row.texts do
			local color = if alive then style.color else DEAD_TINT
			local transparency = if alive
				then style.transparency
				else math.max(style.transparency, CONFIG.DEAD_TEXT_TRANSPARENCY)
			if motion and animate then
				motion:play(style.instance, { TextColor3 = color }, "CREW_DEATH")
				motion:play(style.instance, { TextTransparency = transparency }, "CREW_DEATH")
			else
				style.instance.TextColor3, style.instance.TextTransparency = color, transparency
			end
		end
	end

	local function requestHeadshot(member: Member): ()
		local userId = member.player.UserId
		local cached = thumbnails[userId]
		if cached then
			if cached.image and member.row then
				member.row.parts.icon.Image = cached.image
			end
			return
		end
		local entry: Thumbnail = { image = nil }
		thumbnails[userId] = entry
		task.spawn(function(): ()
			if not active then
				return
			end
			local success, image, ready = pcall(function(): (string, boolean)
				return Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
			end)
			if not active or not success or not ready or type(image) ~= "string" or image == "" then
				return
			end
			entry.image = image
			-- The lookup can outlive a row/root or Player instance; only update current rows.
			for player, current in members do
				if player.UserId == userId and current.row then
					current.row.parts.icon.Image = image
				end
			end
		end)
	end

	local function destroyRow(row: Row): ()
		if owned[row.frame] == nil then
			return
		end
		exiting[row] = nil
		rowCount -= 1
		if motion then
			motion:forget(row.frame)
		end
		row.frame:Destroy()
		owned[row.frame] = nil
	end

	local function removeRow(member: Member, immediate: boolean?): ()
		local row = member.row
		if row then
			member.row = nil
			local current = motion
			if not immediate and current and holder and holder.Visible then
				exiting[row] = true
				current:play(
					row.visual,
					{ Position = current:offset(row.position, MOTION.CREW_LEAVE.OFFSET, 0) },
					"CREW_LEAVE"
				)
				current:fade(row.frame, 1, "CREW_LEAVE")
				-- A simultaneous whole-HUD fade may supersede row transparency; removal still owns its deadline.
				current:after(MOTION.CREW_LEAVE.DURATION, function(): ()
					if exiting[row] then
						destroyRow(row)
						updateRegistration()
					end
				end)
			else
				destroyRow(row)
			end
		end
	end

	local function refreshMember(member: Member): ()
		local source, parent = template, list
		if member.player:GetAttribute(ATTRIBUTES.RUN_PARTICIPANT) ~= true or source == nil or parent == nil then
			removeRow(member)
		else
			if member.row == nil then
				local frame = source:Clone()
				local parts = findParts(frame)
				if parts == nil then
					frame:Destroy()
					return
				end
				frame.Name = CONFIG.ROW_NAME_PREFIX .. tostring(member.player.UserId)
				frame.LayoutOrder = member.order
				local images: { ImageStyle } = {}
				local texts: { TextStyle } = {}
				for _, descendant in frame:GetDescendants() do
					if descendant:IsA("ImageLabel") then
						table.insert(images, {
							instance = descendant,
							color = descendant.ImageColor3,
							transparency = descendant.ImageTransparency,
						})
					elseif descendant:IsA("TextLabel") then
						table.insert(texts, {
							instance = descendant,
							color = descendant.TextColor3,
							transparency = descendant.TextTransparency,
						})
					end
				end
				local visual = frame:FindFirstChild(CONFIG.ROW_IMAGE_NAME) :: ImageLabel
				local position = visual.Position
				member.row = {
					frame = frame,
					parts = parts,
					images = images,
					texts = texts,
					visual = visual,
					position = position,
					isAlive = nil,
				}
				rowCount += 1
				owned[frame] = true
				render(member)
				frame.Visible = true
				frame.Parent = parent
				local canJoin = if controller.IsGroupVisible
					then controller.IsGroupVisible(CONFIG.GROUP_NAME)
					else holder ~= nil and holder.Visible
				if motion and canJoin and not populating then
					motion:capture(visual, { "Position" })
					visual.Position = motion:offset(position, MOTION.CREW_JOIN.OFFSET, 0)
					motion:play(visual, { Position = position }, "CREW_JOIN")
				end
				requestHeadshot(member)
			else
				render(member)
			end
		end
		updateRegistration()
	end

	local function observePlayer(player: Player): ()
		if player == localPlayer or members[player] then
			return
		end
		nextOrder += 1
		local member: Member = { player = player, order = nextOrder, connections = {}, row = nil }
		members[player] = member
		table.insert(
			member.connections,
			player:GetAttributeChangedSignal(ATTRIBUTES.RUN_PARTICIPANT):Connect(function(): ()
				refreshMember(member)
			end)
		)
		for _, attribute in
			{
				ATTRIBUTES.IS_ALIVE,
				CONFIG.HEALTH_ATTRIBUTE,
				HUDConfig.VITALS.HUNGER_ATTRIBUTE,
				HUDConfig.VITALS.OXYGEN_ATTRIBUTE,
			}
		do
			table.insert(
				member.connections,
				player:GetAttributeChangedSignal(attribute):Connect(function(): ()
					render(member)
				end)
			)
		end
		table.insert(
			member.connections,
			player:GetPropertyChangedSignal("DisplayName"):Connect(function(): ()
				render(member)
			end)
		)
		refreshMember(member)
	end

	local function removePlayer(player: Player): ()
		local member = members[player]
		if member then
			disconnectAll(member.connections)
			removeRow(member)
			members[player] = nil
			updateRegistration()
		end
	end

	local function unbind(): ()
		generation += 1
		bindQueued, changingTree = false, true
		if unregister then
			unregister()
			unregister = nil
		end
		for _, member in members do
			removeRow(member, true)
		end
		for row in exiting do
			destroyRow(row)
		end
		if motion then
			motion:destroy()
			motion = nil
		end
		if holder then
			holder.Visible = false
		end
		holder, list, template = nil, nil, nil
		changingTree = false
	end

	local function bind(root: Frame): ()
		if motion == nil then
			motion = HUDMotion.new(root, localPlayer)
		end
		local candidate = root:FindFirstChild(NAMES.CREWMATES_HOLDER)
		if candidate == nil or not candidate:IsA("Frame") then
			return
		end
		holder = candidate
		candidate.Visible = false
		local rows = candidate:FindFirstChild(NAMES.CREWMATES)
		local source = if rows then rows:FindFirstChild(NAMES.CREWMATE_TEMPLATE) else nil
		if source and source:IsA("GuiObject") then
			source.Visible = false
		end
		if
			rows == nil
			or not rows:IsA("Frame")
			or source == nil
			or not source:IsA("Frame")
			or findParts(source) == nil
		then
			return
		end
		list, template = rows, source
		populating = true
		for _, member in members do
			refreshMember(member)
		end
		populating = false
		updateRegistration()
	end

	local function structureChanged(instance: Instance): ()
		if not active or bindQueued or changingTree then
			return
		end
		local cursor: Instance? = instance
		while cursor do
			if owned[cursor] then
				return
			end
			cursor = cursor.Parent
		end
		if
			not (
				instance == holder
				or (holder and instance:IsDescendantOf(holder))
				or (instance.Parent == main and instance.Name == NAMES.CREWMATES_HOLDER)
			)
		then
			return
		end
		bindQueued = true
		local revision = generation
		task.defer(function(): ()
			if not active or revision ~= generation then
				return
			end
			unbind()
			reconcile()
		end)
	end

	reconcile = function(): ()
		if not active then
			return
		end
		local root = controller.GetRoot()
		if main ~= root then
			disconnectAll(rootConnections)
			unbind()
			main = root
			if root then
				table.insert(rootConnections, root.DescendantAdded:Connect(structureChanged))
				table.insert(rootConnections, root.DescendantRemoving:Connect(structureChanged))
			end
		end
		if template == nil and root then
			bind(root)
		else
			updateRegistration()
		end
	end

	table.insert(connections, Players.PlayerAdded:Connect(observePlayer))
	table.insert(connections, Players.PlayerRemoving:Connect(removePlayer))
	table.insert(connections, controller.Changed:Connect(reconcile))
	for _, player in Players:GetPlayers() do
		observePlayer(player)
	end
	reconcile()
	return function(): ()
		active = false
		disconnectAll(connections)
		disconnectAll(rootConnections)
		unbind()
		for player in members do
			removePlayer(player)
		end
		main = nil
	end
end

return HUDCrewmates
