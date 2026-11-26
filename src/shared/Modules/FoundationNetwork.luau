--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ByteNet = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("ByteNet"))

local NAMESPACE_NAME = "HundredDaysMoonFoundation"

if RunService:IsClient() then
	local storage = ReplicatedStorage:WaitForChild("BytenetStorage")
	local namespaceValue = storage:WaitForChild(NAMESPACE_NAME) :: StringValue
	while namespaceValue.Value == "" do
		namespaceValue:GetPropertyChangedSignal("Value"):Wait()
	end
end

local SettingsAction = table.freeze({
	Sync = 1,
	SetReducedHudMotion = 2,
	SetMusicVolume = 3,
	SetSoundEffectsVolume = 4,
	SetPerformanceMode = 5,
	SetCameraShake = 6,
	SetCameraSensitivity = 7,
	SetReturnWaypoint = 8,
})

local TutorialStatus = table.freeze({
	Unavailable = 0,
	Active = 1,
	Completed = 2,
	Skipped = 3,
})

local TutorialCommandAction = table.freeze({
	Sync = 1,
	-- Retired and permanently reserved so published clients cannot reinterpret it.
	Skip = 2,
	Replay = 3,
	EndReplay = 4,
	-- Kept reserved so published clients cannot reinterpret the old command.
	OpenFieldManual = 5,
	-- Retired with the returning-player choice sheet; never reuse this value.
	Continue = 6,
	-- The client finished the Day 1 lessons; the server checks its own state before saving.
	CompleteDayOneLessons = 7,
	-- The player chose to skip the tutorial from Settings (docs/specs/skip-tutorial.md).
	SkipTutorial = 8,
})

local TutorialEntryMode = table.freeze({
	None = 0,
	Automatic = 1,
	ResumeChoice = 2,
	ExperiencedChoice = 3,
})

local TutorialRewardState = table.freeze({
	Eligible = 0,
	Granted = 1,
	Forfeited = 2,
})

local RunRecapState = table.freeze({
	Hidden = 0,
	Saving = 1,
	Ready = 2,
	Failed = 3,
})

local RunResult = table.freeze({
	None = 0,
	Won = 1,
	Lost = 2,
	Departed = 3,
})

local PendingRunRecapState = table.freeze({
	Hidden = 0,
	Ready = 1,
	Saving = 2,
	Failed = 3,
})

local PendingRunRecapCommandAction = table.freeze({
	Sync = 1,
	Acknowledge = 2,
})

local RejoinState = table.freeze({
	None = 0,
	Available = 1,
	Joining = 2,
	Failed = 3,
})

local RejoinCommandAction = table.freeze({
	Sync = 1,
	Rejoin = 2,
	Abandon = 3,
})

local Packets = ByteNet.defineNamespace(NAMESPACE_NAME, function()
	return {
		ProfileSnapshot = ByteNet.definePacket({
			value = ByteNet.struct({
				revision = ByteNet.uint16,
				ready = ByteNet.bool,
				starDust = ByteNet.float64,
				runsPlayed = ByteNet.uint32,
				wins = ByteNet.uint32,
				bestDay = ByteNet.uint16,
				totalRescues = ByteNet.uint32,
				totalEnemyKills = ByteNet.uint32,
				reducedHudMotion = ByteNet.bool,
				musicVolume = ByteNet.float32,
				soundEffectsVolume = ByteNet.float32,
				performanceMode = ByteNet.bool,
				cameraShake = ByteNet.bool,
				-- A struct change: publish the lobby and game places together.
				cameraSensitivity = ByteNet.float32,
				-- QA hotfix 5 (2026-11-23), also a struct change: publish the lobby and game places together.
				returnWaypoint = ByteNet.bool,
			}),
		}),
		SettingsRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				revision = ByteNet.uint16,
				enabled = ByteNet.bool,
				value = ByteNet.float32,
			}),
		}),
		TutorialSnapshot = ByteNet.definePacket({
			value = ByteNet.struct({
				revision = ByteNet.uint16,
				completionEvent = ByteNet.uint16,
				stepEvent = ByteNet.uint16,
				completedStep = ByteNet.uint8,
				stepDetail = ByteNet.string,
				status = ByteNet.uint8,
				version = ByteNet.uint8,
				entryMode = ByteNet.uint8,
				activeStep = ByteNet.uint8,
				completedMask = ByteNet.uint16,
				replaying = ByteNet.bool,
				rewardState = ByteNet.uint8,
				bonusGranted = ByteNet.bool,
				canSkip = ByteNet.bool,
				canReplay = ByteNet.bool,
				saving = ByteNet.bool,
			}),
		}),
		TutorialCommand = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				revision = ByteNet.uint16,
			}),
		}),
		GuidanceCueTelemetry = ByteNet.definePacket({
			value = ByteNet.struct({
				cueId = ByteNet.string,
				cueRevision = ByteNet.uint32,
				reason = ByteNet.string,
				maxHintTier = ByteNet.uint8,
				inputClass = ByteNet.string,
			}),
		}),
		RunRecapSnapshot = ByteNet.definePacket({
			value = ByteNet.struct({
				revision = ByteNet.uint16,
				state = ByteNet.uint8,
				result = ByteNet.uint8,
				dayReached = ByteNet.uint16,
				astronautsRescued = ByteNet.uint8,
				enemiesDefeated = ByteNet.uint32,
				starDustEarned = ByteNet.uint32,
				starDustBalance = ByteNet.float64,
				elapsedSeconds = ByteNet.uint32,
				readyCount = ByteNet.uint8,
				partySize = ByteNet.uint8,
				returnAt = ByteNet.float64,
				message = ByteNet.string,
			}),
		}),
		RunRecapReady = ByteNet.definePacket({
			value = ByteNet.bool,
		}),
		-- Client -> server: Play Again (Same Team) on the end screen; only true counts.
		PlayAgainVote = ByteNet.definePacket({
			value = ByteNet.bool,
		}),
		PendingRunRecapSnapshot = ByteNet.definePacket({
			value = ByteNet.struct({
				revision = ByteNet.uint16,
				state = ByteNet.uint8,
				result = ByteNet.uint8,
				runId = ByteNet.string,
				dayReached = ByteNet.uint16,
				astronautsRescued = ByteNet.uint8,
				enemiesDefeated = ByteNet.uint32,
				starDustEarned = ByteNet.uint32,
				starDustBalance = ByteNet.float64,
				message = ByteNet.string,
				-- Items & Aliens Index entries whose latest stage came from this run.
				newIndexEntries = ByteNet.uint8,
			}),
		}),
		PendingRunRecapCommand = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				revision = ByteNet.uint16,
				runId = ByteNet.string,
			}),
		}),
		RejoinSnapshot = ByteNet.definePacket({
			value = ByteNet.struct({
				revision = ByteNet.uint16,
				state = ByteNet.uint8,
				dayReached = ByteNet.uint16,
				partySize = ByteNet.uint8,
				expiresAt = ByteNet.float64,
				message = ByteNet.string,
			}),
		}),
		RejoinCommand = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				revision = ByteNet.uint16,
			}),
		}),
	}
end)

return table.freeze({
	Packets = Packets,
	SettingsAction = SettingsAction,
	TutorialStatus = TutorialStatus,
	TutorialCommandAction = TutorialCommandAction,
	TutorialEntryMode = TutorialEntryMode,
	TutorialRewardState = TutorialRewardState,
	RunRecapState = RunRecapState,
	RunResult = RunResult,
	PendingRunRecapState = PendingRunRecapState,
	PendingRunRecapCommandAction = PendingRunRecapCommandAction,
	RejoinState = RejoinState,
	RejoinCommandAction = RejoinCommandAction,
})
