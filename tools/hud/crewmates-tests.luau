--!strict
-- Appended to the existing hotbar engine doubles; the runner loads whole production modules.
local Color3 = {
	fromRGB = function(r: number, g: number, b: number): any
		return { R = r / 255, G = g / 255, B = b / 255 }
	end,
}
local thumbnailJobs: { thread } = {}
function task.spawn(callback: () -> ()): thread
	local job = coroutine.create(callback)
	table.insert(thumbnailJobs, job)
	return job
end
local function finishThumbnails(): ()
	local jobs = thumbnailJobs
	thumbnailJobs = {}
	for _, job in jobs do
		local ok, message = coroutine.resume(job)
		assert(ok, message)
		if coroutine.status(job) == "suspended" then
			table.insert(thumbnailJobs, job)
		end
	end
end
function methods:WaitForChild(name: string): any
	return assert(self:FindFirstChild(name), "Missing fixture child " .. name)
end
function methods:Fire(...: any): ()
	self.Event:Fire(...)
end
local localPlayer = Instance.new("Player")
localPlayer:SetAttribute("ReducedHudMotion", true)
localPlayer.UserId, localPlayer.DisplayName = 1, "Local astronaut"
local playerList: { any } = { localPlayer }
local players: any = { LocalPlayer = localPlayer, PlayerAdded = makeSignal(), PlayerRemoving = makeSignal() }
function players:GetPlayers(): { any }
	return table.clone(playerList)
end
local thumbnailCalls: { [number]: number } = {}
local thumbnailBehavior: { [number]: string } = {}
function players:GetUserThumbnailAsync(userId: number, kind: any, size: any): (string, boolean)
	expect(
		kind == Enum.ThumbnailType.HeadShot and size == Enum.ThumbnailSize.Size48x48,
		"Request exact headshot type and size"
	)
	thumbnailCalls[userId] = (thumbnailCalls[userId] or 0) + 1
	if thumbnailBehavior[userId] == "fail" then
		error("Thumbnail unavailable")
	elseif thumbnailBehavior[userId] == "yield" then
		coroutine.yield()
	end
	return "headshot:" .. tostring(userId), thumbnailBehavior[userId] ~= "not-ready"
end
local workspace = Instance.new("Workspace")
local function moduleToken(name: string): any
	return setmetatable({ _path = name }, {
		__index = function(_self: any, key: string): any
			return moduleToken(key)
		end,
	})
end
local modules: any = { GameConfig = GameConfig }
for _, name in
	{ "HUDBanner", "HUDHotbar", "HUDVitals", "HUDDay", "HUDClock", "HUDNotificationView", "HUDHints", "HUDPanels", "HUDResults", "HUDResponsive" }
do
	modules[name] = { Start = function(_controller: any): () end }
end
local environment: any = setmetatable({
	Instance = Instance,
	Color3 = Color3,
	Enum = Enum,
	UDim2 = UDim2,
	TweenInfo = TweenInfo,
	task = task,
	script = moduleToken("script"),
	game = {
		GetService = function(_self: any, name: string): any
			if name == "Players" then
				return players
			elseif name == "Workspace" then
				return workspace
			elseif name == "TweenService" then
				return TweenService
			elseif name == "ReplicatedStorage" then
				return {
					Shared = {
						Config = { HUDConfig = "HUDConfig", GameConfig = "GameConfig" },
						Modules = { RunOpeningPresentationRules = "RunOpeningPresentationRules" },
					},
				}
			end
			error("Unexpected service in event-driven crew view: " .. name)
		end,
	},
}, { __index = getfenv() })
environment.require = function(token: any): any
	local name = if type(token) == "string" then token else token._path
	if modules[name] then
		return modules[name]
	end
	local loaded, message = loadstring(assert(sources[name], "Missing production module " .. name), "@" .. name)
	assert(loaded, message)
	setfenv(loaded, environment)
	modules[name] = loaded()
	return modules[name]
end
local HUDConfig = environment.require("HUDConfig")
local View = environment.require("HUDCrewmates")
local CONFIG = HUDConfig.CREWMATES
local function isDeadTint(color: any): boolean
	return color.R == CONFIG.DEAD_TINT.R / 255
		and color.G == CONFIG.DEAD_TINT.G / 255
		and color.B == CONFIG.DEAD_TINT.B / 255
end
local ATTRIBUTES = HUDConfig.ATTRIBUTES
local function makePlayer(id: number, participant: boolean, alive: boolean): any
	local player = Instance.new("Player")
	player.UserId, player.DisplayName = id, "Astronaut " .. tostring(id)
	player:SetAttribute("RunParticipant", participant)
	player:SetAttribute("IsAlive", alive)
	player:SetAttribute("CrewHealth", 81.99)
	player:SetAttribute("Hunger", 65.75)
	player:SetAttribute("Oxygen", 42.01)
	return player
end
local function join(player: any): ()
	table.insert(playerList, player)
	players.PlayerAdded:Fire(player)
	advance(0)
end
local function leave(player: any): ()
	players.PlayerRemoving:Fire(player)
	table.remove(playerList, assert(table.find(playerList, player)))
	advance(0)
end
local function attribute(player: any, name: string, value: any): ()
	player:SetAttribute(name, value)
	advance(0)
end
local authoredColor = Color3.fromRGB(40, 160, 240)
local function makeTemplate(list: any): any
	local template = Instance.new("Frame")
	template.Name = "Template1"
	local rowImage = child(template, "ImageLabel", "Template")
	rowImage.ImageColor3, rowImage.ImageTransparency = authoredColor, 0.15
	local icon = child(rowImage, "ImageLabel", "PlayerIcon")
	icon.Image, icon.ImageColor3, icon.ImageTransparency = "artist:placeholder", authoredColor, 0.2
	child(icon, "UICorner", "UICorner")
	child(icon, "UIStroke", "UIStroke")
	child(icon, "UIAspectRatioConstraint", "UIAspectRatioConstraint")
	local name = child(rowImage, "TextLabel", "PlrNameT")
	name.Text, name.TextColor3, name.TextTransparency = "ZetkoDev", authoredColor, 0.1
	local info = child(rowImage, "Frame", "InfoH")
	child(info, "UIListLayout", "UIListLayout")
	for order, text in { "Heal", "HealthT", "Hun", "HungerT", "Ox", "OxygenT" } do
		local label = child(info, if order % 2 == 0 then "TextLabel" else "ImageLabel", text)
		label.LayoutOrder = order
		label.Text, label.TextColor3, label.TextTransparency = "100", authoredColor, 0.1
		label.ImageColor3, label.ImageTransparency = authoredColor, 0.2
	end
	child(template, "UIAspectRatioConstraint", "UIAspectRatioConstraint")
	template.Parent = list
	return template
end
local function makeRoot(withTemplate: boolean?): any
	local main = Instance.new("Frame")
	main.Name = "Main"
	local holder = child(main, "Frame", "CrewmatesH")
	child(holder, "UIListLayout", "UIListLayout")
	local drop = child(child(holder, "Frame", "Top"), "ImageLabel", "Drop")
	child(drop, "TextLabel", "T").Text = "Crewmates:"
	local list = child(holder, "Frame", "Crewmates")
	child(list, "UIListLayout", "UIListLayout")
	if withTemplate ~= false then
		makeTemplate(list)
	end
	return main
end
local function holderOf(main: any): any
	return main:FindFirstChild("CrewmatesH")
end
local function listOf(main: any): any
	return holderOf(main):FindFirstChild("Crewmates")
end
local function rows(main: any): { any }
	local result = {}
	for _, instance in listOf(main):GetChildren() do
		if instance:IsA("Frame") and instance.Name ~= "Template1" then
			table.insert(result, instance)
		end
	end
	table.sort(result, function(a: any, b: any): boolean
		return a.LayoutOrder < b.LayoutOrder
	end)
	return result
end
local function rowName(row: any): string
	return row:FindFirstChild("PlrNameT", true).Text
end
local function stats(row: any, health: string, hunger: string, oxygen: string): ()
	expect(row:FindFirstChild("HealthT", true).Text == health, "Health text must mirror floored server attribute")
	expect(row:FindFirstChild("HungerT", true).Text == hunger, "Hunger text must mirror floored server attribute")
	expect(row:FindFirstChild("OxygenT", true).Text == oxygen, "Oxygen text must mirror floored server attribute")
end
local root: any = nil
local registered: { [any]: string } = {}
local Controller: any = { Changed = makeSignal() }
function Controller.GetRoot(): any
	return root
end
function Controller.IsGroupVisible(group: string): boolean
	return group == "crewmates"
end
function Controller.RegisterPiece(group: string, piece: any): () -> ()
	expect(group == "crewmates", "Register only crewmates group")
	expect(root ~= nil and piece == holderOf(root), "Register current artist holder")
	registered[piece], piece.Visible = group, true
	return function(): ()
		registered[piece], piece.Visible = nil, false
	end
end
local function changeRoot(value: any): ()
	root = value
	Controller.Changed:Fire()
	advance(0)
end
local function playerConnections(player: any): number
	local count = 0
	for _, signal in player._attributeSignals do
		count += signal:Count()
	end
	for _, signal in player._propertySignals do
		count += signal:Count()
	end
	return count
end

-- The break caught here is counting self/nonparticipants or registering an empty panel.
local stop = View.Start(Controller)
expect(type(stop) == "function", "Start returns cleanup")
local first = makeRoot()
changeRoot(first)
expect(#rows(first) == 0 and registered[holderOf(first)] == nil and not holderOf(first).Visible, "Solo hidden")
expect(not listOf(first):FindFirstChild("Template1").Visible, "Artist template remains hidden")
attribute(localPlayer, "RunParticipant", true)
local pending = makePlayer(2, false, true)
join(pending)
expect(#rows(first) == 0, "Exclude self and nonparticipants")
local a, b = makePlayer(3, true, true), makePlayer(4, true, false)
thumbnailBehavior[4] = "fail"
join(a)
join(b)
expect(#rows(first) == 2 and registered[holderOf(first)] == "crewmates", "Include both live and dead others")
local aRow, bRow = rows(first)[1], rows(first)[2]
expect(rowName(aRow) == a.DisplayName and rowName(bRow) == b.DisplayName, "Rows in player-added order")
expect(aRow.LayoutOrder < bRow.LayoutOrder, "Monotonic row ordering")
expect(
	aRow:FindFirstChild("PlayerIcon", true).Image == "artist:placeholder",
	"Placeholder retained before asynchronous result"
)
stats(aRow, "81", "65", "42")
stats(bRow, "0", "0", "0")
finishThumbnails()
expect(aRow:FindFirstChild("PlayerIcon", true).Image == "headshot:3", "Successful headshot applied")
expect(bRow:FindFirstChild("PlayerIcon", true).Image == "artist:placeholder", "Failed headshot keeps placeholder")
expect(thumbnailCalls[3] == 1 and thumbnailCalls[4] == 1, "One request per userId")

-- Admission after connection retains original join order, independent of row creation.
attribute(pending, "RunParticipant", true)
expect(
	rows(first)[1].LayoutOrder < aRow.LayoutOrder and rowName(rows(first)[1]) == pending.DisplayName,
	"Late admission retains player-added order"
)
attribute(a, "CrewHealth", 12.75)
attribute(a, "Hunger", 5.99)
attribute(a, "Oxygen", 99.99)
stats(aRow, "12", "5", "99")
attribute(a, "CrewHealth", nil)
stats(aRow, "0", "5", "99")
attribute(a, "CrewHealth", 12.75)
attribute(a, "IsAlive", false)
stats(aRow, "0", "0", "0")
for _, object in aRow:GetDescendants() do
	if object:IsA("ImageLabel") then
		expect(
			isDeadTint(object.ImageColor3) and object.ImageTransparency >= CONFIG.DEAD_IMAGE_TRANSPARENCY,
			"All row images gray on death"
		)
	elseif object:IsA("TextLabel") then
		expect(
			isDeadTint(object.TextColor3) and object.TextTransparency >= CONFIG.DEAD_TEXT_TRANSPARENCY,
			"All row texts gray on death"
		)
	end
end
attribute(a, "Hunger", 73.1)
stats(aRow, "0", "0", "0")
attribute(a, "IsAlive", true)
stats(aRow, "12", "73", "99")
for _, object in aRow:GetDescendants() do
	if object:IsA("ImageLabel") then
		expect(object.ImageColor3 == authoredColor, "Alive restores authored image color")
		expect(
			object.ImageTransparency == (if object.Name == "Template" then 0.15 else 0.2),
			"Alive restores authored image transparency"
		)
	elseif object:IsA("TextLabel") then
		expect(
			object.TextColor3 == authoredColor and object.TextTransparency == 0.1,
			"Alive restores authored text style"
		)
	end
end
for order, name in { "Heal", "HealthT", "Hun", "HungerT", "Ox", "OxygenT" } do
	expect(aRow:FindFirstChild(name, true).LayoutOrder == order, "Preserve artist InfoH ordering")
end
a.DisplayName = "Renamed astronaut"
advance(0)
expect(rowName(aRow) == "Renamed astronaut", "DisplayName property updates")
attribute(a, "RunParticipant", false)
expect(aRow._destroyed and #rows(first) == 2, "Removing participation destroys row")
attribute(a, "RunParticipant", true)
finishThumbnails()
expect(thumbnailCalls[3] == 1, "Returning participant uses cached headshot")
leave(b)
expect(bRow._destroyed and playerConnections(b) == 0, "Leaving destroys row and all player listeners")

-- A root swap must not change roster order, duplicate requests, or update removed rows.
local second = makeRoot()
changeRoot(second)
expect(#rows(first) == 0 and registered[holderOf(first)] == nil, "Old root cleaned")
expect(#rows(second) == 2 and rowName(rows(second)[1]) == pending.DisplayName, "New root rebuilds ordered current rows")
expect(
	rows(second)[2]:FindFirstChild("PlayerIcon", true).Image == "headshot:3",
	"Root replacement reuses cached headshot"
)
local failingRejoin = makePlayer(4, true, false)
join(failingRejoin)
finishThumbnails()
expect(
	thumbnailCalls[4] == 1 and rows(second)[3]:FindFirstChild("PlayerIcon", true).Image == "artist:placeholder",
	"Failed cache survives root replacement and rejoin"
)
local slow = makePlayer(5, true, true)
thumbnailBehavior[5] = "yield"
join(slow)
finishThumbnails()
expect(thumbnailCalls[5] == 1 and #thumbnailJobs == 1, "Headshot request is suspended before root replacement")
local staleRow = rows(second)[4]
local third = makeRoot()
changeRoot(third)
finishThumbnails()
expect(
	staleRow._destroyed and staleRow:FindFirstChild("PlayerIcon", true) == nil,
	"In-flight result does not resurrect old row"
)
expect(
	rows(third)[4]:FindFirstChild("PlayerIcon", true).Image == "headshot:5" and thumbnailCalls[5] == 1,
	"In-flight result reaches current row exactly once"
)
local goneBeforeResult = makePlayer(6, true, true)
join(goneBeforeResult)
leave(goneBeforeResult)
finishThumbnails()
expect(#rows(third) == 4 and playerConnections(goneBeforeResult) == 0, "Async result after leave cannot recreate row")
local notReady = makePlayer(7, true, true)
thumbnailBehavior[7] = "not-ready"
join(notReady)
finishThumbnails()
expect(
	rows(third)[5]:FindFirstChild("PlayerIcon", true).Image == "artist:placeholder",
	"Unready headshot keeps artist placeholder"
)

-- Late replicated template and replacement descendants rebind once without reacting to own clones.
local partial = makeRoot(false)
changeRoot(partial)
expect(#rows(partial) == 0 and not holderOf(partial).Visible, "Incomplete hierarchy remains hidden")
local template = makeTemplate(listOf(partial))
advance(0)
expect(#rows(partial) == 5 and not template.Visible, "Late template binds current players")
template:FindFirstChild("HealthT", true):Destroy()
advance(0)
expect(#rows(partial) == 0 and not holderOf(partial).Visible, "Missing required template label hides incomplete rows")
local health = child(template:FindFirstChild("InfoH", true), "TextLabel", "HealthT")
health.LayoutOrder, health.TextColor3, health.TextTransparency = 2, authoredColor, 0.1
advance(0)
expect(#rows(partial) == 5, "Late required label restores rows")
advance(600)
finishThumbnails()
expect(thumbnailCalls[4] == 1 and thumbnailCalls[7] == 1, "Failures and unready results have no retry loop")
leave(pending)
leave(a)
leave(failingRejoin)
leave(slow)
leave(notReady)
expect(
	#rows(partial) == 0 and not holderOf(partial).Visible and registered[holderOf(partial)] == nil,
	"Last teammate leaving unregisters solo panel"
)
local afterStop = makePlayer(8, true, true)
thumbnailBehavior[8] = "yield"
join(afterStop)
finishThumbnails()
local stoppedIcon = rows(partial)[1]:FindFirstChild("PlayerIcon", true)
expect(thumbnailCalls[8] == 1 and #thumbnailJobs == 1, "Headshot request is suspended before cleanup")
stop()
stop()
finishThumbnails()
expect(
	stoppedIcon._destroyed and stoppedIcon.Image == "artist:placeholder" and #thumbnailJobs == 0,
	"Yielding response after cleanup cannot mutate a destroyed icon"
)
expect(#rows(partial) == 0 and not holderOf(partial).Visible, "Cleanup removes pending rows and hides holder")
expect(
	playerConnections(afterStop) == 0 and playerConnections(localPlayer) == 0,
	"Cleanup disconnects every player subscription"
)
expect(
	players.PlayerAdded:Count() == 0 and players.PlayerRemoving:Count() == 0 and Controller.Changed:Count() == 0,
	"Cleanup disconnects service and controller signals"
)
expect(
	partial.DescendantAdded:Count() == 0 and partial.DescendantRemoving:Count() == 0,
	"Cleanup disconnects root signals"
)
join(makePlayer(9, true, true))
attribute(afterStop, "Hunger", 30)
expect(#rows(partial) == 0, "Events after cleanup do not recreate rows")

-- Exercise asynchronous lifecycle motion with production TweenService scheduling.
playerList = { localPlayer }
localPlayer:SetAttribute("ReducedHudMotion", false)
local animatedRoot = makeRoot()
changeRoot(animatedRoot)
local animatedStop = View.Start(Controller)
local newcomer = makePlayer(90, true, true)
join(newcomer)
local entering = rows(animatedRoot)[1]
local enteringImage = entering:FindFirstChild("Template")
local authoredPosition = listOf(animatedRoot):FindFirstChild("Template1"):FindFirstChild("Template").Position
expect(
	entering.Visible and enteringImage.Position.X.Offset > authoredPosition.X.Offset,
	"First crew join starts to the right while holder becomes visible"
)
advance(HUDConfig.MOTION.CREW_JOIN.DURATION)
expect(enteringImage.Position == authoredPosition, "Crew join lands at authored position")
attribute(newcomer, "IsAlive", false)
stats(entering, "0", "0", "0")
expect(enteringImage.ImageColor3 == authoredColor, "Death stats update immediately while color starts transition")
local competingFade = environment.require("HUDMotion").new(animatedRoot, localPlayer)
competingFade:fade(entering, 1, "GROUP_OUT")
advance(HUDConfig.MOTION.CREW_DEATH.DURATION)
expect(isDeadTint(enteringImage.ImageColor3), "Competing whole-group fade cannot cancel death gray transition")
competingFade:restoreGroup(entering)
competingFade:destroy()
attribute(newcomer, "IsAlive", true)
attribute(newcomer, "IsAlive", false)
localPlayer:SetAttribute("ReducedHudMotion", true)
expect(isDeadTint(enteringImage.ImageColor3), "Reduced motion settles interrupted death/recovery to newest state")
localPlayer:SetAttribute("ReducedHudMotion", false)
leave(newcomer)
expect(not entering._destroyed and holderOf(animatedRoot).Visible, "Leaving row and holder remain for exit animation")
expect(playerConnections(newcomer) == 0, "Leaving disconnects player immediately")
advance(HUDConfig.MOTION.CREW_LEAVE.DURATION / 2)
expect(not entering._destroyed, "Leaving row survives until exit duration")
advance(HUDConfig.MOTION.CREW_LEAVE.DURATION / 2)
expect(
	entering._destroyed and #rows(animatedRoot) == 0 and not holderOf(animatedRoot).Visible,
	"Exit completes before last row destruction and unregistration"
)
join(newcomer)
local superseded = rows(animatedRoot)[1]
attribute(newcomer, "RunParticipant", false)
attribute(newcomer, "RunParticipant", true)
expect(#rows(animatedRoot) == 2 and not superseded._destroyed, "Readmission creates current row while old row exits")
advance(HUDConfig.MOTION.CREW_LEAVE.DURATION)
expect(superseded._destroyed and #rows(animatedRoot) == 1, "Old exit cannot remove readmitted current row")
local currentRow = rows(animatedRoot)[1]
leave(newcomer)
local replacementRoot = makeRoot()
changeRoot(replacementRoot)
expect(currentRow._destroyed and #rows(animatedRoot) == 0, "Root replacement clears rows during exit")
advance(1)
expect(#rows(replacementRoot) == 0, "Stale exit completion cannot change replacement root")
local cleanupMember = makePlayer(91, true, true)
join(cleanupMember)
local cleanupRow = rows(replacementRoot)[1]
animatedStop()
advance(1)
expect(cleanupRow._destroyed and playerConnections(cleanupMember) == 0, "Cleanup cancels entering rows and listeners")
localPlayer:SetAttribute("ReducedHudMotion", true)

-- Real HUDController keeps populated crews Full-only, including spectating.
playerList = { localPlayer, makePlayer(10, true, true) }
local gui = child(localPlayer, "PlayerGui", "PlayerGui")
local hud = child(gui, "ScreenGui", "HUD")
local fullRoot = makeRoot()
fullRoot.Parent = hud
workspace:SetAttribute(ATTRIBUTES.PHASE, "NormalRun")
localPlayer:SetAttribute("ReducedHudMotion", false)
local beforeInitialFull = #TweenService.created
local controller = environment.require("HUDController")
controller.Init()
advance(0)
expect(
	holderOf(fullRoot).Visible and #TweenService.created == beforeInitialFull,
	"Joining existing Full run binds existing crew immediately without replaying intro/join motion"
)
localPlayer:SetAttribute("ReducedHudMotion", true)
workspace:SetAttribute(ATTRIBUTES.PHASE, "CollectPickaxes")
advance(0)
expect(#rows(fullRoot) == 1 and not holderOf(fullRoot).Visible, "Opening keeps populated crew hidden")
workspace:SetAttribute(ATTRIBUTES.PHASE, "RestoreGenerator")
advance(0)
expect(not holderOf(fullRoot).Visible, "RestorePower keeps crew hidden")
workspace:SetAttribute(ATTRIBUTES.PHASE, "NormalRun")
advance(0)
expect(holderOf(fullRoot).Visible, "Full stage shows crew")
localPlayer:SetAttribute("ReducedHudMotion", false)
leave(playerList[2])
advance(HUDConfig.MOTION.CREW_LEAVE.DURATION)
local arrivingFull = makePlayer(11, true, true)
join(arrivingFull)
local fullArrivalRow = rows(fullRoot)[1]
local fullArrival = fullArrivalRow:FindFirstChild("Template")
local fullAuthored = listOf(fullRoot):FindFirstChild("Template1"):FindFirstChild("Template").Position
expect(fullArrival.Position.X.Offset > fullAuthored.X.Offset, "First new Full crew member begins its own join slide")
advance(HUDConfig.MOTION.CREW_JOIN.DURATION / 2)
attribute(localPlayer, ATTRIBUTES.CRAFTING_ACTIVE, true)
attribute(localPlayer, ATTRIBUTES.CRAFTING_ACTIVE, false)
advance(HUDConfig.MOTION.CREW_JOIN.DURATION)
expect(
	fullArrival.Position == fullAuthored,
	"Hiding and reopening during first Full join must resolve the shared authored position, not its in-flight offset"
)
localPlayer:SetAttribute("ReducedHudMotion", true)
attribute(localPlayer, "IsAlive", false)
expect(holderOf(fullRoot).Visible, "Spectating retains crew panel")
workspace:SetAttribute(ATTRIBUTES.CINEMATIC_ACTIVE, true)
advance(0)
expect(not holderOf(fullRoot).Visible, "Cinematic hides crew")
workspace:SetAttribute(ATTRIBUTES.CINEMATIC_ACTIVE, false)
advance(0)
attribute(localPlayer, ATTRIBUTES.CRAFTING_ACTIVE, true)
expect(not holderOf(fullRoot).Visible, "Crafting hides crew")
attribute(localPlayer, ATTRIBUTES.CRAFTING_ACTIVE, false)
workspace:SetAttribute(ATTRIBUTES.RUN_STATE, "Won")
advance(0)
expect(not holderOf(fullRoot).Visible, "Run end hides crew")

print(
	string.format("PASS %d crewmates view/controller checks (production modules, offline engine doubles)", assertions)
)
