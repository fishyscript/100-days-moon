--!strict

-- The intro's scene: the real shuttle and effects, the party's own characters, and the
-- timing-pass cabin. Every pose comes from RunIntroShotRules, so the finished scene moves
-- exactly the same way.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ShotRules = require(ReplicatedStorage.Shared.Modules.RunIntroShotRules)
local Cabin = require(script.Parent.RunIntroCabin)
local Crew = require(script.Parent.RunIntroCrew)
local Effects = require(script.Parent.RunIntroEffects)
local Shuttle = require(script.Parent.RunIntroShuttle)

local CONFIG = GameConfig.RUN_INTRO
local CREW = CONFIG.CREW
local LIGHT = CREW.LIGHT
local CHASE_ENDS_AT: number = CONFIG.SHUTTLE.CHASE.ENDS_AT

export type Scene = {
	folder: Folder,
	landing: CFrame,
	cabinFrame: CFrame,
	shuttle: Shuttle.Shuttle?,
	cabin: Cabin.Cabin,
	crew: Crew.Crew,
	effects: Effects.Effects,
	light: PointLight,
	lightAnchor: BasePart,
}

local StandIn = {}

function StandIn.Build(landing: CFrame): Scene
	local folder = Instance.new("Folder")
	folder.Name = CONFIG.SCENE_FOLDER_NAME
	local cabinFrame = landing * CFrame.new(CONFIG.CABIN.OFFSET)

	local shuttle = Shuttle.Build(folder)

	local anchor = Instance.new("Part")
	anchor.Name = "LightAnchor"
	anchor.Size = Vector3.one
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = false, false, false
	anchor.CFrame = landing * CFrame.new(LIGHT.OFFSET)
	anchor.Parent = folder
	local light = Instance.new("PointLight")
	light.Range = LIGHT.RANGE_STUDS
	light.Brightness = LIGHT.BRIGHTNESS
	light.Color = LIGHT.COLOR
	light.Enabled = false
	light.Parent = anchor

	folder.Parent = Workspace
	-- The crew's animations need their models in the DataModel, so it comes after the folder.
	local crew = Crew.New(folder, landing, cabinFrame)
	Crew.Refresh(crew)
	return {
		folder = folder,
		landing = landing,
		cabinFrame = cabinFrame,
		shuttle = shuttle,
		cabin = Cabin.Build(cabinFrame, folder),
		crew = crew,
		effects = Effects.New(landing, folder),
		light = light,
		lightAnchor = anchor,
	}
end

-- Picks up crew models that replicated after the scene was built.
function StandIn.RefreshCrew(scene: Scene)
	Crew.Refresh(scene.crew)
end

local function updateLight(scene: Scene, elapsed: number)
	local crewOut = elapsed >= CREW.FIRST_STEP_AT
	if scene.light.Enabled ~= crewOut then
		scene.light.Enabled = crewOut
	end
	if elapsed >= CREW.WALK_OUT_AT then
		scene.lightAnchor.CFrame = scene.landing * CFrame.new(LIGHT.OFFSET + ShotRules.GetWalkOutOffset(elapsed))
	end
end

function StandIn.Update(scene: Scene, elapsed: number, crewCount: number, fallDirection: Vector3)
	local ship = ShotRules.GetShuttleFrame(elapsed, fallDirection)
	local shuttle = scene.shuttle
	if shuttle then
		Shuttle.Update(shuttle, scene.landing * ship, elapsed)
	end
	-- Only for the cabin shots: the chase flies toward the cabin's Moon backdrop.
	Cabin.SetShown(scene.cabin, elapsed >= CHASE_ENDS_AT and elapsed < CREW.SEATED_UNTIL)
	Crew.Update(scene.crew, elapsed, crewCount)
	Effects.Update(scene.effects, elapsed, ship)
	updateLight(scene, elapsed)
end

function StandIn.GetPreloadAssets(scene: Scene): { Instance }
	local assets = Effects.GetTemplates(scene.effects)
	table.insert(assets, scene.folder)
	-- The cabin waits unparented until its shots, so the scene folder doesn't reach its meshes.
	table.insert(assets, scene.cabin.folder)
	return assets
end

function StandIn.Destroy(scene: Scene)
	Effects.Stop(scene.effects)
	local shuttle = scene.shuttle
	if shuttle then
		Shuttle.Destroy(shuttle)
	end
	Crew.Destroy(scene.crew)
	Cabin.Destroy(scene.cabin)
	scene.folder:Destroy()
end

return table.freeze(StandIn)
