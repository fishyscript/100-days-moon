--!strict

-- Run explicitly from a Studio Play client. Uses a private tag and synthetic parts.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Presentation = require(script.Parent.Parent.Modules.OreRevealPresentation)

local Tests = {}

function Tests.Run(): { casesTested: number }
	assert(RunService:IsStudio() and RunService:IsRunning(), "[OreRevealPresentationTests] Studio Play is required")
	local player = Players.LocalPlayer
	assert(player ~= nil, "[OreRevealPresentationTests] Run from the client")
	local character = player.Character or player.CharacterAdded:Wait()
	local root = character:WaitForChild("HumanoidRootPart", 5)
	assert(root ~= nil and root:IsA("BasePart"), "[OreRevealPresentationTests] Missing character root")

	local config = table.clone(GameConfig.ORE_REVEAL)
	config.TAG = "OreRevealPresentationTest"
	config.LUNACITE_GLOW = {
		ENABLED = true,
		RESOURCE_ATTRIBUTE = "LunarResourceId",
		RESOURCE_ID = "Lunacite",
		APPEARANCE_ATTRIBUTE = "OreGlowReady",
		FULL_DISTANCE_STUDS = 24,
		OFF_DISTANCE_STUDS = 40,
		PERIOD_SECONDS = 0.3,
		MIN_STRENGTH = 0.08,
		MAX_STRENGTH = 0.3,
		UPDATE_SECONDS = 0.05,
		STRENGTH_EPSILON = 0.001,
	}
	local model = Instance.new("Model")
	model.Name = "OreRevealPresentationTest"
	local function layer(name: string, transparency: number): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.CanCollide = false
		part.Transparency = transparency
		part:SetAttribute(config.MINERAL_ATTRIBUTE, true)
		part:SetAttribute(config.LAYER_ATTRIBUTE, name)
		part.Parent = model
		return part
	end
	local near = layer("Near", 1)
	local far = layer("Far", 0)
	local function glowLayer(
		parent: Model,
		name: string,
		transparency: number,
		mineral: boolean
	): (MeshPart, SurfaceAppearance)
		local part = Instance.new("MeshPart")
		part.Name = name
		part.Anchored = true
		part.CanCollide = false
		part.Transparency = transparency
		if mineral then
			part:SetAttribute(config.MINERAL_ATTRIBUTE, true)
			part:SetAttribute(config.LAYER_ATTRIBUTE, name)
		end
		part.Parent = parent
		local appearance = Instance.new("SurfaceAppearance")
		appearance:SetAttribute(config.LUNACITE_GLOW.APPEARANCE_ATTRIBUTE, true)
		appearance.EmissiveStrength = 0
		appearance.Parent = part
		return part, appearance
	end
	local glowModel = Instance.new("Model")
	glowModel.Name = "OreRevealGlowTest"
	glowModel:SetAttribute(config.LUNACITE_GLOW.RESOURCE_ATTRIBUTE, config.LUNACITE_GLOW.RESOURCE_ID)
	local glowNear, glowAppearance = glowLayer(glowModel, "Near", 1, true)
	local _, glowFarAppearance = glowLayer(glowModel, "Far", 0, true)
	local glowHost, glowHostAppearance = glowLayer(glowModel, "Host", 0, false)
	glowModel.PrimaryPart = glowHost
	local ironModel = Instance.new("Model")
	ironModel.Name = "OreRevealIronControl"
	ironModel:SetAttribute(config.LUNACITE_GLOW.RESOURCE_ATTRIBUTE, "Iron")
	local ironNear, ironAppearance = glowLayer(ironModel, "Near", 1, true)
	ironModel.PrimaryPart = ironNear
	model.PrimaryPart = far
	model.Parent = Workspace
	model:PivotTo(CFrame.new(root.Position + Vector3.new(120, 0, 0)))
	CollectionService:AddTag(model, config.TAG)
	local presentation = Presentation.new(config)
	local cases = 0
	local function expect(condition: boolean, message: string)
		cases += 1
		assert(condition, "[OreRevealPresentationTests] " .. message)
	end
	local ok, failure = pcall(function()
		presentation.Start()
		task.wait(0.15)
		expect(near.Transparency == 1 and far.Transparency == 0, "far rock starts visible without a mineral flash")
		model:PivotTo(CFrame.new(root.Position + Vector3.new(20, 0, 0)))
		task.wait(1.5)
		expect(near.Transparency < 0.01 and far.Transparency > 0.99, "near mineral replaces far rock")
		near:SetAttribute(config.FAR_COLOR_ATTRIBUTE, Color3.new(1, 1, 1))
		near:SetAttribute(config.NEAR_COLOR_ATTRIBUTE, Color3.new(0, 0, 0))
		near:SetAttribute(config.LAYER_ATTRIBUTE, nil)
		task.wait(0.05)
		expect(near.Transparency == 1, "layer-to-legacy mode change restores original transparency")
		CollectionService:RemoveTag(model, config.TAG)
		task.wait(0.05)
		expect(near.Transparency == 1 and far.Transparency == 0, "tag removal restores both original transparencies")
		expect(presentation.GetStats().trackedModels == 0, "tag removal drops the tracked model")

		glowModel.Parent = Workspace
		glowModel:PivotTo(CFrame.new(root.Position + Vector3.new(120, 0, 0)))
		ironModel.Parent = Workspace
		ironModel:PivotTo(CFrame.new(root.Position + Vector3.new(20, 0, 0)))
		CollectionService:AddTag(glowModel, config.TAG)
		CollectionService:AddTag(ironModel, config.TAG)
		task.wait(0.15)
		expect(glowAppearance.EmissiveStrength == 0, "distant Lunacite starts without emissive glow")

		glowModel:PivotTo(CFrame.new(root.Position + Vector3.new(20, 0, 0)))
		task.wait(0.45)
		local lowestStrength = math.huge
		local highestStrength = -math.huge
		for _ = 1, 8 do
			task.wait(0.05)
			local strength = glowAppearance.EmissiveStrength
			lowestStrength = math.min(lowestStrength, strength)
			highestStrength = math.max(highestStrength, strength)
		end
		expect(
			lowestStrength >= config.LUNACITE_GLOW.MIN_STRENGTH - 0.01
				and highestStrength <= config.LUNACITE_GLOW.MAX_STRENGTH + 0.01
				and highestStrength - lowestStrength > 0.025,
			"close Lunacite near layer pulses within the subtle strength range"
		)
		expect(
			glowFarAppearance.EmissiveStrength == 0 and glowHostAppearance.EmissiveStrength == 0,
			"far layer and host never glow"
		)
		expect(ironAppearance.EmissiveStrength == 0, "other mineral resources never glow")

		glowModel:PivotTo(CFrame.new(root.Position + Vector3.new(120, 0, 0)))
		task.wait(0.2)
		expect(glowAppearance.EmissiveStrength == 0, "moving beyond the glow band restores emissive strength")
		glowModel:PivotTo(CFrame.new(root.Position + Vector3.new(20, 0, 0)))
		task.wait(0.25)
		local replacement = Instance.new("SurfaceAppearance")
		replacement:SetAttribute(config.LUNACITE_GLOW.APPEARANCE_ATTRIBUTE, true)
		replacement.EmissiveStrength = 0
		glowAppearance.Parent = nil
		replacement.Parent = glowNear
		task.wait(0.2)
		expect(glowAppearance.EmissiveStrength == 0, "replaced appearance restores its original strength")
		expect(replacement.EmissiveStrength > 0, "replacement appearance receives the close pulse")
		replacement:SetAttribute(config.LUNACITE_GLOW.APPEARANCE_ATTRIBUTE, false)
		task.wait(0.1)
		expect(replacement.EmissiveStrength == 0, "appearance opt-out immediately removes the pulse")
		replacement:SetAttribute(config.LUNACITE_GLOW.APPEARANCE_ATTRIBUTE, true)
		task.wait(0.15)
		expect(replacement.EmissiveStrength > 0, "appearance opt-in resumes the pulse")

		glowModel.Parent = nil
		task.wait(0.15)
		expect(replacement.EmissiveStrength == 0, "stored tagged model cannot retain glow")
		glowModel.Parent = Workspace
		task.wait(0.2)
		expect(replacement.EmissiveStrength > 0, "streamed-in model resumes close glow")
		CollectionService:RemoveTag(glowModel, config.TAG)
		task.wait(0.05)
		expect(replacement.EmissiveStrength == 0, "tag removal restores replacement appearance strength")
		CollectionService:RemoveTag(ironModel, config.TAG)
		task.wait(0.05)
		expect(presentation.GetStats().trackedModels == 0, "glow and control model removal leave no tracked models")
		CollectionService:AddTag(glowModel, config.TAG)
		task.wait(0.2)
		expect(replacement.EmissiveStrength > 0, "retracked near Lunacite resumes the pulse")
		presentation.Destroy()
		expect(replacement.EmissiveStrength == 0, "destroy restores active emissive strength")
		expect(presentation.GetStats().trackedModels == 0, "destroy leaves no tracked models")
		replacement:Destroy()
	end)
	presentation.Destroy()
	CollectionService:RemoveTag(model, config.TAG)
	CollectionService:RemoveTag(glowModel, config.TAG)
	CollectionService:RemoveTag(ironModel, config.TAG)
	model:Destroy()
	glowModel:Destroy()
	ironModel:Destroy()
	glowAppearance:Destroy()
	if not ok then
		error(failure)
	end
	print("[OreRevealPresentationTests] Passed", cases)
	return { casesTested = cases }
end

return table.freeze(Tests)
