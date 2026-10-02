--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local CombatDirectionRules = require(ReplicatedStorage.Shared.Modules.CombatDirectionRules)
local CombatDamageStore = require(ReplicatedStorage.Shared.UI.Foundation.CombatDamageStore)

local CONFIG = GameConfig.HUD.DIRECTIONAL_DAMAGE
local Packets = Network.Packets

local CombatDamageController = {
	Priority = 36,
}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function validateConfig()
	for _, value in
		{
			CONFIG.MIN_SOURCE_DISTANCE_STUDS,
			CONFIG.FADE_IN_SECONDS,
			CONFIG.HOLD_SECONDS,
			CONFIG.FADE_OUT_SECONDS,
			CONFIG.EDGE_X_SCALE,
			CONFIG.EDGE_Y_SCALE,
			CONFIG.WIDTH_PIXELS,
			CONFIG.HEIGHT_PIXELS,
			CONFIG.INNER_HEIGHT_PIXELS,
			CONFIG.CORNER_RADIUS_PIXELS,
			CONFIG.BACKGROUND_TRANSPARENCY,
			CONFIG.INNER_TRANSPARENCY,
			CONFIG.STROKE_TRANSPARENCY,
			CONFIG.STROKE_THICKNESS_PIXELS,
			CONFIG.Z_INDEX,
		}
	do
		if not isFiniteNumber(value) or value < 0 then
			error("[CombatDamageController] GameConfig.HUD.DIRECTIONAL_DAMAGE is invalid", 2)
		end
	end
	if
		CONFIG.EDGE_X_SCALE > 0.5
		or CONFIG.EDGE_Y_SCALE > 0.5
		or CONFIG.BACKGROUND_TRANSPARENCY > 1
		or CONFIG.INNER_TRANSPARENCY > 1
		or CONFIG.STROKE_TRANSPARENCY > 1
		or typeof(CONFIG.MELEE_COLOR) ~= "Color3"
		or typeof(CONFIG.PROJECTILE_COLOR) ~= "Color3"
		or typeof(CONFIG.INNER_COLOR) ~= "Color3"
	then
		error("[CombatDamageController] GameConfig.HUD.DIRECTIONAL_DAMAGE is invalid", 2)
	end
end

local function isKnownKind(kind: number): boolean
	return kind == Network.CombatDamageKind.Melee or kind == Network.CombatDamageKind.Projectile
end

local function handleDamageFeedback(data: any)
	if typeof(data.sourcePosition) ~= "Vector3" or type(data.kind) ~= "number" or not isKnownKind(data.kind) then
		return
	end
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local angle =
		CombatDirectionRules.ResolveAngleRadians(camera.CFrame, data.sourcePosition, CONFIG.MIN_SOURCE_DISTANCE_STUDS)
	if angle ~= nil then
		CombatDamageStore.Pulse(angle, data.kind)
	end
end

function CombatDamageController.Init()
	validateConfig()
	Packets.CombatDamageFeedback.listen(handleDamageFeedback)
end

return CombatDamageController
