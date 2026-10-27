--!strict
-- The local player's hurt cue and camera knock when an enemy blade or bolt lands.
-- Damage is already applied on the server; CombatDamageFeedback is display-only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatFeedbackConfig = require(ReplicatedStorage.Shared.Config.CombatFeedbackConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local CameraModeController = require(script.Parent.CameraModeController)

type DamageFeedbackData = {
	sourcePosition: Vector3,
	kind: number,
}

local CONFIG = CombatFeedbackConfig.PLAYER_HURT
local DamageKind = Network.CombatDamageKind
local PROJECTILE_HURT_OPTIONS: SoundCues.PlayOptions = table.freeze({ pitch = CONFIG.PROJECTILE_PITCH })

local CombatFeedbackController = {
	Priority = 35,
}

local function onDamageFeedback(data: DamageFeedbackData): ()
	local projectile = data.kind == DamageKind.Projectile
	SoundCues.play("player_hurt", if projectile then PROJECTILE_HURT_OPTIONS else nil)
	-- The shared impact gate skips this under ReducedHudMotion or with CameraShake off.
	CameraModeController.AddCombatImpact(
		if projectile then CONFIG.PROJECTILE_CAMERA_IMPACT_STRENGTH else CONFIG.MELEE_CAMERA_IMPACT_STRENGTH
	)
end

function CombatFeedbackController.Init(): ()
	Network.Packets.CombatDamageFeedback.listen(onDamageFeedback)
end

return CombatFeedbackController
