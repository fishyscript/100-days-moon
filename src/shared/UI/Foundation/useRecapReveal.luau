--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local React = require(ReplicatedStorage.Packages.React) :: any
local C = require(ReplicatedStorage.Shared.Config.MoonUIConfig)

-- Mounted only while a recap is visible. Snapshot refreshes must not restart the reveal.
return function(
	values: { string },
	ready: boolean,
	reducedMotion: boolean,
	identity: string
): ({ string }, boolean, () -> ())
	local elapsed, setElapsed = React.useState(0)
	local skipped = React.useRef(false)
	local timing = React.useRef({ total = 0 })
	local total = 0
	for _, value in values do
		total += #value * C.RECAP_DIGIT_SECONDS + C.RECAP_SECTION_PAUSE_SECONDS
	end
	timing.current.total = total
	React.useEffect(function(): (() -> ())?
		skipped.current = false
		setElapsed(0)
		if not ready or reducedMotion then
			return nil
		end
		local cancelled = false
		local started = os.clock()
		task.spawn(function()
			while not cancelled and not skipped.current do
				local age = os.clock() - started
				setElapsed(age)
				if age >= timing.current.total then
					break
				end
				task.wait(C.RECAP_REVEAL_TICK_SECONDS)
			end
		end)
		return function()
			cancelled = true
		end
	end, { ready, reducedMotion, identity } :: { any })
	local complete = ready and (reducedMotion or skipped.current or elapsed >= total)
	local displayed: { string } = {}
	local startsAt = 0
	for index, value in values do
		local age = elapsed - startsAt
		local length = math.clamp(math.floor(age / C.RECAP_DIGIT_SECONDS), 0, #value)
		displayed[index] = if not ready or age < 0
			then "—"
			elseif complete or length >= #value then value
			else string.sub(value, 1, length) .. tostring(math.floor(elapsed / C.RECAP_REVEAL_TICK_SECONDS) % 10)
		startsAt += #value * C.RECAP_DIGIT_SECONDS + C.RECAP_SECTION_PAUSE_SECONDS
	end
	-- A completed/skip state shows every section, including ones whose start time is still ahead.
	if complete then
		displayed = values
	end
	return displayed, complete, function()
		skipped.current = true
		setElapsed(math.huge)
	end
end
