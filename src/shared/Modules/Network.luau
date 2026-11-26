--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ByteNet = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("ByteNet"))
local RunIntroRequestRules = require(script.Parent.RunIntroRequestRules)

local NAMESPACE_NAME = "HundredDaysMoon"

if RunService:IsClient() then
	local storage = ReplicatedStorage:WaitForChild("BytenetStorage")
	local namespaceValue = storage:WaitForChild(NAMESPACE_NAME) :: StringValue
	while namespaceValue.Value == "" do
		namespaceValue:GetPropertyChangedSignal("Value"):Wait()
	end
end

local WorldItemAction = table.freeze({
	BeginDrag = 1,
	EndDrag = 2,
	Pickup = 3,
	Use = 4,
})

local SackAction = table.freeze({
	StoreDragged = 1,
	DropLast = 2,
	StoreWorldItem = 3,
})

local SackReason = table.freeze({
	None = 0,
	Invalid = 1,
	Full = 2,
	Cooldown = 3,
	NotAlive = 4,
	NotEquipped = 5,
	Busy = 6,
})

local RescueFeedbackCode = table.freeze({
	Rescued = 1,
	Stored = 2,
	Delivered = 3,
	ShieldOffline = 4,
})

local ConsumableAction = table.freeze({
	Eat = 1,
})

local CraftingAction = table.freeze({
	Exit = 1,
})

local PartyQueueAction = table.freeze({
	Confirm = 1,
	Cancel = 2,
})

local PartyRosterAction = table.freeze({
	Sync = 1,
	Remove = 2,
})

local IndexRequestAction = table.freeze({
	Sync = 1,
	MarkSeen = 2,
})

local CraftingResultReason = table.freeze({
	None = 0,
	InvalidSession = 1,
	Busy = 2,
	LockedRecipe = 3,
	InsufficientMaterials = 4,
	OutputOccupied = 5,
	InventoryBlocked = 6,
	OutputUnavailable = 7,
	OutputCollected = 8,
	TutorialRestricted = 9,
	UpgradePrerequisite = 10,
	OutputGrabbed = 11,
	OutOfStock = 12,
	BlueprintRequired = 13,
})

local DragReason = table.freeze({
	None = 0,
	Invalid = 1,
	TooFar = 2,
	Busy = 3,
	NotAlive = 4,
	Stale = 5,
})

local GeneratorFuelRejectionReason = table.freeze({
	NearbyAliens = 1,
})

local MiningImpactKind = table.freeze({
	None = 0,
	NodeHit = 1,
	StageBreak = 2,
	NodeBreak = 3,
})

local MiningRejectReason = table.freeze({
	None = 0,
	InvalidState = 1,
	NotEquipped = 2,
	Cooldown = 3,
	InvalidTarget = 4,
	TooFar = 5,
	OutsideCone = 6,
	Obstructed = 7,
	Busy = 8,
	Capacity = 9,
})

local MeleeRejectReason = table.freeze({
	None = 0,
	InvalidState = 1,
	NotEquipped = 2,
	Cooldown = 3,
	InvalidTarget = 4,
	TooFar = 5,
	OutsideCone = 6,
	Obstructed = 7,
	Busy = 8,
})

local RangedRejectReason = table.freeze({
	None = 0,
	InvalidState = 1,
	NotEquipped = 2,
	Cooldown = 3,
	InvalidAim = 4,
	Busy = 5,
	Empty = 6,
	InvalidMuzzle = 7,
	Capacity = 8,
	InvalidBattery = 9,
	FullCharge = 10,
})

local CombatDamageKind = table.freeze({
	Melee = 1,
	Projectile = 2,
})

local Packets = ByteNet.defineNamespace(NAMESPACE_NAME, function()
	return {
		LoadoutRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				slot = ByteNet.uint8,
			}),
		}),
		LoadoutDropRequest = ByteNet.definePacket({
			value = ByteNet.bool,
		}),
		RunIntroRequest = ByteNet.definePacket({
			value = ByteNet.uint8,
		}),
		MiningRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				sequence = ByteNet.uint16,
				target = ByteNet.inst,
				hitPosition = ByteNet.vec3,
			}),
		}),
		MiningFeedback = ByteNet.definePacket({
			value = ByteNet.struct({
				sequence = ByteNet.uint16,
				accepted = ByteNet.bool,
				reason = ByteNet.uint8,
				kind = ByteNet.uint8,
				nodeId = ByteNet.string,
				target = ByteNet.optional(ByteNet.inst),
				position = ByteNet.vec3,
				normal = ByteNet.vec3,
				healthRatio = ByteNet.float32,
				oreType = ByteNet.string,
			}),
		}),
		MiningImpact = ByteNet.definePacket({
			value = ByteNet.struct({
				kind = ByteNet.uint8,
				nodeId = ByteNet.string,
				target = ByteNet.optional(ByteNet.inst),
				position = ByteNet.vec3,
				normal = ByteNet.vec3,
				healthRatio = ByteNet.float32,
				oreType = ByteNet.string,
			}),
		}),
		MeleeRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				sequence = ByteNet.uint16,
				target = ByteNet.inst,
				hitPosition = ByteNet.vec3,
			}),
		}),
		-- Use the held hotbar tool (Repair Hammer, Scanner). Only a sequence: the server reads
		-- the equipped item itself (HeldToolSystem).
		HeldToolRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				sequence = ByteNet.uint16,
			}),
		}),
		MeleeFeedback = ByteNet.definePacket({
			value = ByteNet.struct({
				sequence = ByteNet.uint16,
				accepted = ByteNet.bool,
				reason = ByteNet.uint8,
				target = ByteNet.optional(ByteNet.inst),
				healthRatio = ByteNet.float32,
				killed = ByteNet.bool,
			}),
		}),
		CombatDamageFeedback = ByteNet.definePacket({
			reliabilityType = "reliable",
			value = ByteNet.struct({
				sourcePosition = ByteNet.vec3,
				kind = ByteNet.uint8,
			}),
		}),
		RangedFireRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				sequence = ByteNet.uint16,
				aimPosition = ByteNet.vec3,
			}),
		}),
		RangedFireResult = ByteNet.definePacket({
			value = ByteNet.struct({
				sequence = ByteNet.uint16,
				accepted = ByteNet.bool,
				reason = ByteNet.uint8,
				charge = ByteNet.uint16,
				maxCharge = ByteNet.uint16,
			}),
		}),
		RangedRechargeRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				sequence = ByteNet.uint16,
				item = ByteNet.inst,
				revision = ByteNet.uint16,
			}),
		}),
		RangedRechargeResult = ByteNet.definePacket({
			value = ByteNet.struct({
				sequence = ByteNet.uint16,
				accepted = ByteNet.bool,
				reason = ByteNet.uint8,
				charge = ByteNet.uint16,
				maxCharge = ByteNet.uint16,
				restored = ByteNet.uint16,
			}),
		}),
		RangedImpact = ByteNet.definePacket({
			value = ByteNet.struct({
				sequence = ByteNet.uint16,
				position = ByteNet.vec3,
				normal = ByteNet.vec3,
				target = ByteNet.optional(ByteNet.inst),
				killed = ByteNet.bool,
				healthRatio = ByteNet.float32,
			}),
		}),
		RangedExplosion = ByteNet.definePacket({
			value = ByteNet.struct({
				weaponId = ByteNet.string,
				position = ByteNet.vec3,
				normal = ByteNet.vec3,
			}),
			reliabilityType = "unreliable",
		}),
		RaidWaveFocus = ByteNet.definePacket({
			value = ByteNet.struct({
				sourceId = ByteNet.string,
				focus = ByteNet.bool,
				target = ByteNet.vec3,
			}),
		}),
		GeneratorFuelBurst = ByteNet.definePacket({
			value = ByteNet.struct({
				position = ByteNet.vec3,
			}),
		}),
		GeneratorFuelRejected = ByteNet.definePacket({
			value = ByteNet.struct({
				reason = ByteNet.uint8,
			}),
		}),
		WorldItemRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				item = ByteNet.optional(ByteNet.inst),
				revision = ByteNet.uint16,
				position = ByteNet.optional(ByteNet.vec3),
			}),
		}),
		WorldItemUpdate = ByteNet.definePacket({
			value = ByteNet.struct({
				revision = ByteNet.uint16,
				position = ByteNet.vec3,
			}),
			reliabilityType = "unreliable",
		}),
		DragState = ByteNet.definePacket({
			value = ByteNet.struct({
				accepted = ByteNet.bool,
				item = ByteNet.optional(ByteNet.inst),
				revision = ByteNet.uint16,
				reason = ByteNet.uint8,
				position = ByteNet.optional(ByteNet.vec3),
			}),
		}),
		SackRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				item = ByteNet.optional(ByteNet.inst),
			}),
		}),
		SackResult = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				reason = ByteNet.uint8,
			}),
		}),
		RescueFeedback = ByteNet.definePacket({
			value = ByteNet.struct({
				code = ByteNet.uint8,
				message = ByteNet.string,
			}),
		}),
		SprintRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				enabled = ByteNet.bool,
			}),
		}),
		ConsumableRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				item = ByteNet.optional(ByteNet.inst),
			}),
		}),
		CraftingSessionRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
			}),
		}),
		CraftingRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				recipeId = ByteNet.string,
			}),
		}),
		PartyQueueRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				partySize = ByteNet.uint8,
			}),
		}),
		PartyRosterRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				targetUserId = ByteNet.float64,
			}),
		}),
		PartyRosterState = ByteNet.definePacket({
			value = ByteNet.struct({
				active = ByteNet.bool,
				locked = ByteNet.bool,
				capacity = ByteNet.uint8,
				leaderUserId = ByteNet.float64,
				members = ByteNet.array(ByteNet.struct({
					userId = ByteNet.float64,
					username = ByteNet.string,
				})),
			}),
		}),
		CraftingResult = ByteNet.definePacket({
			value = ByteNet.struct({
				accepted = ByteNet.bool,
				reason = ByteNet.uint8,
				recipeId = ByteNet.string,
				message = ByteNet.string,
				outputId = ByteNet.string,
			}),
		}),
		-- Server to owner only: a new or upgraded Items & Aliens Index entry.
		-- upgraded is false when an entry goes straight from nothing to Defeated.
		IndexDiscovered = ByteNet.definePacket({
			value = ByteNet.struct({
				entryId = ByteNet.string,
				stage = ByteNet.uint8,
				upgraded = ByteNet.bool,
			}),
		}),
		-- Lobby server to owner only: every catalog entry the player has.
		IndexSnapshot = ByteNet.definePacket({
			value = ByteNet.struct({
				entries = ByteNet.array(ByteNet.struct({
					id = ByteNet.string,
					stage = ByteNet.uint8,
					isNew = ByteNet.bool,
				})),
			}),
		}),
		-- Lobby client to server: Sync asks for a snapshot; MarkSeen clears one NEW tag.
		IndexRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				entryId = ByteNet.string,
			}),
		}),
		-- Game server to one player: the run's whole fog-of-war revealed bitset
		-- (docs/specs/day-night-fog-chunks.md), on spawn and on a slow resync.
		FogSnapshot = ByteNet.definePacket({
			value = ByteNet.struct({
				bits = ByteNet.buff,
			}),
		}),
		-- Game server to all: chunks newly revealed this tick (0-based indices).
		FogReveal = ByteNet.definePacket({
			value = ByteNet.struct({
				chunks = ByteNet.array(ByteNet.uint16),
			}),
		}),
		-- Lobby server to owner only: opening this NEW card paid these Coins
		-- (docs/specs/economy-rebalance.md). Sent only after the grant, never predicted.
		IndexReward = ByteNet.definePacket({
			value = ByteNet.struct({
				entryId = ByteNet.string,
				coins = ByteNet.uint16,
			}),
		}),
	}
end)

return table.freeze({
	Packets = Packets,
	WorldItemAction = WorldItemAction,
	SackAction = SackAction,
	SackReason = SackReason,
	ConsumableAction = ConsumableAction,
	CraftingAction = CraftingAction,
	PartyQueueAction = PartyQueueAction,
	PartyRosterAction = PartyRosterAction,
	IndexRequestAction = IndexRequestAction,
	CraftingResultReason = CraftingResultReason,
	DragReason = DragReason,
	GeneratorFuelRejectionReason = GeneratorFuelRejectionReason,
	MiningImpactKind = MiningImpactKind,
	MiningRejectReason = MiningRejectReason,
	MeleeRejectReason = MeleeRejectReason,
	RangedRejectReason = RangedRejectReason,
	CombatDamageKind = CombatDamageKind,
	RescueFeedbackCode = RescueFeedbackCode,
	RunIntroAction = RunIntroRequestRules.Action,
})
