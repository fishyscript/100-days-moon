--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local OreRevealPresentation = require(script.Parent.Parent.Modules.OreRevealPresentation)

local Controller = {}
local started = false

function Controller.Start()
	if started then
		return
	end
	local config = GameConfig.ORE_REVEAL
	if config == nil or config.ENABLED ~= true or game.PlaceId ~= config.PLACE_ID then
		return
	end
	if config.STUDIO_ONLY == true and not RunService:IsStudio() then
		return
	end
	started = true
	local presentation = OreRevealPresentation.new(config)
	presentation.Start()
end

return Controller
