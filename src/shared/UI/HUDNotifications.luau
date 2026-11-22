--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)

export type Kind = "Tip" | "Good" | "Problem"
export type Notice = {
	key: string,
	text: string,
	kind: Kind,
	order: number,
	textRevision: number,
	instant: boolean,
	-- A tutorial step card: the view pops it at the screen centre once per text revision.
	spotlight: boolean,
	expiresAt: number?,
	-- The row answers a tap (SetActivated): the goal line reveals its marks.
	tappable: boolean,
}
type Listener = ({ Notice }) -> ()
-- `seconds` nil means persistent (an objective or a live count) that stays until cleared.
-- A timed notice's clock only runs while it is on screen: `deadline` is set while shown,
-- `remaining` holds the unread time while it waits or the HUD is hidden.
type Record = {
	key: string,
	text: string,
	kind: Kind,
	order: number,
	arrival: number,
	textRevision: number,
	instant: boolean,
	spotlight: boolean,
	seconds: number?,
	started: boolean,
	startOrder: number,
	deadline: number?,
	remaining: number,
}

local CONFIG = HUDConfig.NOTIFICATIONS
local HUDNotifications = {}
local records: { Record } = {}
local listener: Listener? = nil
local visible = false
-- While a tutorial step card is centred the view admits no new pills, so their clocks wait.
local held = false
local lobby = game.PlaceId == GameConfig.PLACE_IDS.LOBBY
local running = false
local sequence = 0
local textSequence = 0
local startSequence = 0
local bindingRevision = 0
local timerRevision = 0
local expiryThread: thread? = nil
local shown: { Record } = {}
-- Key -> what a tap on that row does. Kept apart from the records so a refresh of the
-- notice doesn't drop it.
local activators: { [string]: () -> () } = {}
local publish: () -> ()
-- A new player's first stretch (the Day 1 lessons): no good-news finds.
local quiet = false

local function isQuietGoodNews(key: string, kind: Kind): boolean
	if not quiet or kind ~= "Good" then
		return false
	end
	for _, prefix in CONFIG.QUIET_GOOD_KEY_PREFIXES do
		if string.sub(key, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

local function graphemeCount(text: string): number
	local count = 0
	for _first, _last in utf8.graphemes(text) do
		count += 1
	end
	return count
end

-- Long messages get time to type in and be read, even when the caller asked for less.
local function lifetime(text: string, seconds: number): number
	local characters = graphemeCount(text)
	local readSeconds = characters / CONFIG.TYPE_CHARS_PER_SECOND
		+ characters / CONFIG.READ.CHARS_PER_SECOND
		+ CONFIG.READ.BASE_SECONDS
	return math.max(seconds, readSeconds)
end

local function find(key: string): (Record?, number?)
	for index, record in records do
		if record.key == key then
			return record, index
		end
	end
	return nil, nil
end

local function pause(record: Record, now: number): ()
	local deadline = record.deadline
	if deadline ~= nil then
		record.remaining = math.max(0, deadline - now)
		record.deadline = nil
	end
end

local function isTimed(record: Record): boolean
	return record.seconds ~= nil
end

-- Shown notices keep their place (two pills fit since 2026-11-21, so a problem jumping a shown pill
-- would push it off mid-read); a waiting problem goes ahead of waiting tips and good news.
local function timedRank(record: Record): number
	if record.started then
		return if record.kind == "Problem" then 0 else 1
	end
	return if record.kind == "Problem" then 2 else 3
end

-- Persistent notices fill the screen newest first, but leave one slot for timed notices.
-- Timed notices keep their place once shown; problems (feedback to an action) go ahead
-- of waiting tips and good news, which then appear in arrival order.
local function choose(): { Record }
	local persistent: { Record } = {}
	local timed: { Record } = {}
	for _, record in records do
		table.insert(if isTimed(record) then timed else persistent, record)
	end
	table.sort(persistent, function(left: Record, right: Record): boolean
		return left.order > right.order
	end)
	table.sort(timed, function(left: Record, right: Record): boolean
		local leftRank, rightRank = timedRank(left), timedRank(right)
		if leftRank ~= rightRank then
			return leftRank < rightRank
		end
		if leftRank == 2 then
			return left.order > right.order
		end
		if left.started then
			return left.startOrder < right.startOrder
		end
		return left.arrival < right.arrival
	end)
	local cap = CONFIG.MAX_VISIBLE
	local persistentSlots = if #timed > 0 then cap - 1 else cap
	local chosen: { Record } = {}
	local usedPersistent = math.min(#persistent, persistentSlots)
	for index = 1, usedPersistent do
		table.insert(chosen, persistent[index])
	end
	for index = 1, math.min(#timed, cap - #chosen) do
		table.insert(chosen, timed[index])
	end
	while #chosen < cap and usedPersistent < #persistent do
		usedPersistent += 1
		table.insert(chosen, persistent[usedPersistent])
	end
	return chosen
end

-- Drops expired notices, then starts or pauses clocks to match what is on screen.
local function settle(): ()
	local now = os.clock()
	if running then
		for index = #records, 1, -1 do
			local deadline = records[index].deadline
			if deadline ~= nil and deadline <= now then
				table.remove(records, index)
			end
		end
	end
	local chosen = choose()
	local onScreen: { [Record]: boolean } = {}
	for _, record in chosen do
		onScreen[record] = true
	end
	for _, record in records do
		if not isTimed(record) then
			continue
		end
		if running and onScreen[record] and not (held and not record.started) then
			if record.deadline == nil then
				if not record.started then
					record.started = true
					startSequence += 1
					record.startOrder = startSequence
				end
				record.deadline = now + record.remaining
			end
		else
			pause(record, now)
		end
	end
	shown = chosen
end

-- Waiting tips beyond the cap are dropped oldest first so a long session can't pile up.
local function trimWaiting(): ()
	local waiting = 0
	for _, record in records do
		if isTimed(record) and not record.started then
			waiting += 1
		end
	end
	while waiting > CONFIG.MAX_WAITING do
		local oldest: number? = nil
		for index, record in records do
			if
				isTimed(record)
				and not record.started
				and record.kind ~= "Problem"
				and (oldest == nil or record.arrival < records[oldest].arrival)
			then
				oldest = index
			end
		end
		if oldest == nil then
			return
		end
		table.remove(records, oldest)
		waiting -= 1
	end
end

local function scheduleExpiry(): ()
	timerRevision += 1
	if expiryThread then
		task.cancel(expiryThread)
		expiryThread = nil
	end
	if not running then
		return
	end
	local nextDeadline: number? = nil
	for _, record in records do
		local deadline = record.deadline
		if deadline ~= nil and (nextDeadline == nil or deadline < nextDeadline) then
			nextDeadline = deadline
		end
	end
	if nextDeadline ~= nil then
		local expected = timerRevision
		expiryThread = task.delay(math.max(0, nextDeadline - os.clock()), function(): ()
			if expected ~= timerRevision then
				return
			end
			expiryThread = nil
			publish()
		end)
	end
end

publish = function(): ()
	running = listener ~= nil and visible and not lobby
	settle()
	scheduleExpiry()
	local callback = listener
	if callback ~= nil and running then
		local snapshot: { Notice } = {}
		for _, record in shown do
			table.insert(snapshot, {
				key = record.key,
				text = record.text,
				kind = record.kind,
				order = record.order,
				textRevision = record.textRevision,
				instant = record.instant,
				spotlight = record.spotlight,
				expiresAt = record.deadline,
				tappable = activators[record.key] ~= nil,
			})
		end
		table.sort(snapshot, function(left: Notice, right: Notice): boolean
			return left.order > right.order
		end)
		callback(snapshot)
	end
end

-- Quiet while a new player's Day 1 lessons run (DayOneLessons): the good-news finds in
-- QUIET_GOOD_KEY_PREFIXES aren't shown.
function HUDNotifications.SetQuietMode(active: boolean): ()
	quiet = active
end

-- Foundation knows the place kind even in an unpublished Studio lobby.
function HUDNotifications.SetPlaceKind(placeKind: "Game" | "Lobby"): ()
	lobby = placeKind == "Lobby"
	if lobby then
		table.clear(records)
	end
	publish()
end

function HUDNotifications.Show(key: string, text: string, kind: Kind, seconds: number?, spotlight: boolean?): ()
	if lobby then
		return
	end
	if isQuietGoodNews(key, kind) then
		return
	end
	local now = os.clock()
	local existing = find(key)
	sequence += 1
	local duration = if seconds ~= nil then lifetime(text, math.max(0, seconds)) else nil
	if existing then
		if existing.text ~= text then
			textSequence += 1
			existing.text = text
			existing.textRevision = textSequence
			existing.instant = false
		end
		existing.spotlight = spotlight == true
		existing.kind = kind
		existing.order = sequence
		existing.seconds = duration
		-- A refresh restarts the reading time without losing the notice's place on screen.
		if duration ~= nil then
			existing.remaining = duration
			if existing.deadline ~= nil then
				existing.deadline = now + duration
			end
		else
			existing.deadline = nil
			existing.remaining = 0
		end
	else
		textSequence += 1
		table.insert(records, {
			key = key,
			text = text,
			kind = kind,
			order = sequence,
			arrival = sequence,
			textRevision = textSequence,
			instant = false,
			spotlight = spotlight == true,
			seconds = duration,
			started = false,
			startOrder = 0,
			deadline = nil,
			remaining = duration or 0,
		})
		trimWaiting()
	end
	publish()
end

function HUDNotifications.Update(key: string, text: string): ()
	if lobby then
		return
	end
	local existing = find(key)
	if existing and existing.seconds == nil and existing.text ~= text then
		textSequence += 1
		existing.text = text
		existing.textRevision = textSequence
		existing.instant = true
		existing.spotlight = false
		publish()
	end
end

function HUDNotifications.Clear(key: string): ()
	local _, index = find(key)
	if index then
		table.remove(records, index)
		publish()
	end
end

-- A single game view owns delivery. Timed notices only count down while it shows them.
function HUDNotifications.Bind(callback: Listener, isVisible: boolean): () -> ()
	bindingRevision += 1
	local expected = bindingRevision
	listener = callback
	visible = isVisible
	publish()
	return function(): ()
		if bindingRevision == expected then
			bindingRevision += 1
			listener = nil
			visible = false
			publish()
		end
	end
end

-- The view holds new pills while a step card is centred. Release republishes from the
-- scheduler, so a release from inside the view's render can't re-enter it (and task.defer's
-- re-entrancy cap can't drop it).
function HUDNotifications.SetHold(isHeld: boolean): ()
	if held == isHeld then
		return
	end
	held = isHeld
	if not isHeld then
		task.delay(0, publish)
	end
end

-- Makes the row for `key` tappable (nil makes it plain again). The view calls Activate.
function HUDNotifications.SetActivated(key: string, callback: (() -> ())?): ()
	if activators[key] == callback then
		return
	end
	if callback ~= nil then
		activators[key] = callback
	else
		activators[key] = nil
	end
	publish()
end

function HUDNotifications.Activate(key: string): ()
	local callback = activators[key]
	if callback ~= nil then
		callback()
	end
end

function HUDNotifications.SetVisible(isVisible: boolean): ()
	if visible ~= isVisible then
		visible = isVisible
		publish()
	end
end

return HUDNotifications
