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
	expiresAt: number?,
}
type Listener = ({ Notice }) -> ()

local HUDNotifications = {}
local notices: { Notice } = {}
local listener: Listener? = nil
local visible = false
local lobby = game.PlaceId == GameConfig.PLACE_IDS.LOBBY
local sequence = 0
local textSequence = 0
local bindingRevision = 0
local timerRevision = 0
local expiryThread: thread? = nil
local publish: () -> ()

local function find(key: string): (Notice?, number?)
	for index, notice in notices do
		if notice.key == key then
			return notice, index
		end
	end
	return nil, nil
end

local function prune(): ()
	local now = os.clock()
	for index = #notices, 1, -1 do
		local deadline = notices[index].expiresAt
		if deadline ~= nil and deadline <= now then
			table.remove(notices, index)
		end
	end
end

local function scheduleExpiry(): ()
	timerRevision += 1
	if expiryThread then
		task.cancel(expiryThread)
		expiryThread = nil
	end
	local nextDeadline: number? = nil
	for _, notice in notices do
		local deadline = notice.expiresAt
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
	prune()
	scheduleExpiry()
	local callback = listener
	if callback ~= nil and visible and not lobby then
		local snapshot: { Notice } = {}
		for _, notice in notices do
			table.insert(snapshot, table.clone(notice))
		end
		table.sort(snapshot, function(left: Notice, right: Notice): boolean
			return left.order > right.order
		end)
		while #snapshot > HUDConfig.NOTIFICATIONS.MAX_VISIBLE do
			table.remove(snapshot)
		end
		callback(snapshot)
	end
end

-- Foundation knows the place kind even in an unpublished Studio lobby.
function HUDNotifications.SetPlaceKind(placeKind: "Game" | "Lobby"): ()
	lobby = placeKind == "Lobby"
	if lobby then
		table.clear(notices)
	end
	publish()
end

function HUDNotifications.Show(key: string, text: string, kind: Kind, seconds: number?): ()
	if lobby then
		return
	end
	prune()
	local existing = find(key)
	sequence += 1
	if existing then
		if existing.text ~= text then
			textSequence += 1
			existing.text = text
			existing.textRevision = textSequence
			existing.instant = false
		end
		existing.kind = kind
		existing.order = sequence
		existing.expiresAt = if seconds ~= nil then os.clock() + math.max(0, seconds) else nil
	else
		textSequence += 1
		if #notices >= HUDConfig.NOTIFICATIONS.MAX_VISIBLE then
			-- Capacity may remove a transient, but persistent records wait behind
			-- newer rows until space returns or their owner explicitly clears them.
			local oldestTransient: number? = nil
			for index, notice in notices do
				if
					notice.expiresAt ~= nil
					and (oldestTransient == nil or notice.order < notices[oldestTransient].order)
				then
					oldestTransient = index
				end
			end
			if oldestTransient ~= nil then
				table.remove(notices, oldestTransient)
			end
		end
		table.insert(notices, {
			key = key,
			text = text,
			kind = kind,
			order = sequence,
			textRevision = textSequence,
			instant = false,
			expiresAt = if seconds ~= nil then os.clock() + math.max(0, seconds) else nil,
		})
	end
	publish()
end

function HUDNotifications.Update(key: string, text: string): ()
	if lobby then
		return
	end
	prune()
	local existing = find(key)
	if existing and existing.expiresAt == nil and existing.text ~= text then
		textSequence += 1
		existing.text = text
		existing.textRevision = textSequence
		existing.instant = true
		publish()
	end
end

function HUDNotifications.Clear(key: string): ()
	local _, index = find(key)
	if index then
		table.remove(notices, index)
		publish()
	end
end

-- A single game view owns delivery. Hidden time still counts toward transient expiry.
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
		end
	end
end

function HUDNotifications.SetVisible(isVisible: boolean): ()
	if visible ~= isVisible then
		visible = isVisible
		publish()
	end
end

return HUDNotifications
