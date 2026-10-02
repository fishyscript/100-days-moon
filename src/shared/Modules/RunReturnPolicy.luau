--!strict

export type Config = {
	TELEPORT_ATTEMPT_LIMIT: number,
	TELEPORT_RETRY_DELAY_SECONDS: number,
	TELEPORT_FLOODED_RETRY_DELAY_SECONDS: number,
	TELEPORT_LONG_RETRY_DELAY_SECONDS: number,
}

export type RetryDecision = {
	delaySeconds: number,
	rematch: boolean,
}

local RunReturnPolicy = {}

function RunReturnPolicy.AfterAttemptFailure(attempts: number, config: Config): RetryDecision
	return {
		delaySeconds = if attempts >= config.TELEPORT_ATTEMPT_LIMIT
			then config.TELEPORT_LONG_RETRY_DELAY_SECONDS
			else config.TELEPORT_RETRY_DELAY_SECONDS,
		rematch = false,
	}
end

function RunReturnPolicy.AfterInitFailure(teleportResultName: string, attempts: number, config: Config): RetryDecision
	if attempts >= config.TELEPORT_ATTEMPT_LIMIT then
		return {
			delaySeconds = config.TELEPORT_LONG_RETRY_DELAY_SECONDS,
			rematch = teleportResultName == "GameFull",
		}
	end

	if teleportResultName == "Flooded" then
		return {
			delaySeconds = config.TELEPORT_FLOODED_RETRY_DELAY_SECONDS,
			rematch = false,
		}
	end

	if teleportResultName == "Failure" then
		return {
			delaySeconds = config.TELEPORT_RETRY_DELAY_SECONDS,
			rematch = false,
		}
	end

	if teleportResultName == "GameFull" then
		return {
			delaySeconds = config.TELEPORT_RETRY_DELAY_SECONDS,
			rematch = true,
		}
	end

	return {
		delaySeconds = config.TELEPORT_LONG_RETRY_DELAY_SECONDS,
		rematch = false,
	}
end

return table.freeze(RunReturnPolicy)
