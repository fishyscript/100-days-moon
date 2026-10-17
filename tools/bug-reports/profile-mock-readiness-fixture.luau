--!strict

-- Engine services and persistence are doubles. Constructor, wrapper, readiness,
-- session, read, message, remove, and version-query methods come from the vendor.
local ProfileStore: any = { IsClosing = false }
ProfileStore.__index = ProfileStore
local ProfileVersionQuery: any = {}
ProfileVersionQuery.__index = ProfileVersionQuery
local MockFlag = false
local DataStoreState = "NotReady"
local IsStudio = true
local script = { Name = "ProfileStore" }
local PlaceId, JobId = 1, "test-job"
local ActiveSessionCheck: any = {}
local ActiveProfileLoadJobs, LoadIndex = 0, 0
local UserMockStore: any = {}
local MockStore: any = {}
local VersionQueryNextAsyncStackingFlag, WarnAboutVersionQueryOnce = false, false
local MAX_MESSAGE_QUEUE = 100
local task = {
	wait = function()
		return coroutine.yield("wait")
	end,
	spawn = function(callback: any, ...: any)
		-- Leave constructor API-probe work pending, as in the observed Studio hang.
		return coroutine.create(callback)
	end,
}
local Instance = {
	new = function(_class: string)
		return { SetExperimentalFeatures = function() end }
	end,
}
local liveCalls = 0
local DataStoreService = {
	GetDataStore = function()
		liveCalls += 1
		error("Unexpected live DataStore request")
	end,
}
local HttpService = {
	GenerateGUID = function()
		return "test-session"
	end,
}
local updateCalls = 0
local lastUpdateMock: boolean? = nil
local function SessionToken(name: string, key: string, isMock: boolean?): string
	return (if isMock then "Mock:" else "Live:") .. name .. ":" .. key
end
local function DeepCopyTable(value: any): any
	return table.clone(value)
end
local function IsThisSession(session: any): boolean
	return session[1] == PlaceId and session[2] == JobId
end
local function UpdateAsync(store: any, _key: string, handlers: any, isMock: boolean?): (any, any)
	updateCalls += 1
	lastUpdateMock = isMock
	local data: any = { Data = table.clone(store.template), MetaData = {}, GlobalUpdates = { 0, {} } }
	if handlers.MissingProfileHandle then
		handlers.MissingProfileHandle(data)
	end
	if handlers.EditProfile then
		handlers.EditProfile(data)
	end
	return data, {}
end
local Profile = {
	New = function(data: any, _info: any, _store: any, _key: string, isMock: boolean?, token: string?)
		return { Data = data.Data, is_mock = isMock, session_token = token }
	end,
}
local function AddProfileToAutoSave(_profile: any) end
local function SaveProfileAsync(_profile: any, _release: boolean?) end
local function WaitInUpdateQueue(_token: string)
	return function() end
end
local function warn(_message: string) end

-- PRODUCTION_METHODS

local assertions, failures = 0, 0
local function check(condition: boolean, message: string)
	assertions += 1
	if not condition then
		failures += 1
		print("FAIL: " .. message)
	end
end
local function run(callback: () -> any, allowedYields: number): (boolean, any, number)
	local thread = coroutine.create(callback)
	local yields = 0
	while true do
		local ok, result = coroutine.resume(thread)
		if not ok then
			error(result)
		end
		if coroutine.status(thread) == "dead" then
			return true, result, yields
		end
		yields += 1
		if yields > allowedYields then
			coroutine.close(thread)
			return false, result, yields
		end
	end
end
local store = ProfileStore.New("ReadinessRegression", { Coins = 17 })
check(store.is_ready == false, "fixture did not retain the stalled API probe")

local loaded, profile = run(function()
	return store.Mock:StartSessionAsync("mock-player")
end, 0)
check(loaded, "explicit mock session waits for unrelated live API readiness")
check(loaded and profile ~= nil and profile.is_mock == true, "mock session did not acquire its in-memory profile")
check(loaded and profile.Data.Coins == 17, "mock session lost template data")
check(store.is_ready == false, "mock session changed real-store readiness")

local cancelledCalls = 0
local beforeCancelledUpdate = updateCalls
local cancelDone, cancelledProfile = run(function()
	return store.Mock:StartSessionAsync("cancelled-player", {
		Cancel = function()
			cancelledCalls += 1
			return true
		end,
	})
end, 0)
check(cancelDone and cancelledProfile == nil, "mock cancellation did not finish immediately")
check(cancelledCalls == 1, "Mock.StartSessionAsync dropped the Cancel parameter")
check(updateCalls == beforeCancelledUpdate, "cancelled mock session touched persistence")

for _, operation in
	{
		{
			name = "GetAsync",
			call = function()
				return store.Mock:GetAsync("read-player")
			end,
			yields = 0,
		},
		{
			name = "MessageAsync",
			call = function()
				return store.Mock:MessageAsync("message-player", { Hi = true })
			end,
			yields = 0,
		},
		{
			name = "RemoveAsync",
			call = function()
				return store.Mock:RemoveAsync("remove-player")
			end,
			yields = 1,
		},
		{
			name = "VersionQuery",
			call = function()
				return store.Mock:VersionQuery("version-player"):NextAsync()
			end,
			yields = 0,
		},
	}
do
	local done = run(operation.call, operation.yields)
	check(done, "explicit mock " .. operation.name .. " waits for unrelated live API readiness")
end

local beforeRealUpdate = updateCalls
local liveThread = coroutine.create(function()
	return store:StartSessionAsync("real-player")
end)
local firstOk = coroutine.resume(liveThread)
check(firstOk and coroutine.status(liveThread) == "suspended", "real store bypassed its readiness wait")
check(updateCalls == beforeRealUpdate, "real store performed persistence before readiness")
store.is_ready = true
local resumedOk, realProfile = coroutine.resume(liveThread)
check(
	resumedOk and coroutine.status(liveThread) == "dead" and realProfile ~= nil,
	"real store failed to resume after readiness"
)
check(lastUpdateMock == false, "mock flag leaked into the later real-store request")
check(liveCalls == 0, "explicit mock requested a live DataStore")

store.is_ready = false
for _, operation in
	{
		{
			name = "GetAsync",
			call = function()
				return store:GetAsync("real-read")
			end,
		},
		{
			name = "MessageAsync",
			call = function()
				return store:MessageAsync("real-message", {})
			end,
		},
		{
			name = "RemoveAsync",
			call = function()
				return store:RemoveAsync("real-remove")
			end,
		},
		{
			name = "VersionQuery",
			call = function()
				return store:VersionQuery("real-version"):NextAsync()
			end,
		},
	}
do
	local before = updateCalls
	local thread = coroutine.create(operation.call)
	local ok = coroutine.resume(thread)
	check(ok and coroutine.status(thread) == "suspended", "real " .. operation.name .. " bypassed API readiness")
	check(updateCalls == before, "real " .. operation.name .. " reached persistence before readiness")
	coroutine.close(thread)
end

if failures > 0 then
	error(`Profile mock readiness regression: {failures}/{assertions} assertions failed`)
end
print(`PASS profile mock readiness ({assertions} assertions)`)
