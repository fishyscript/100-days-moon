--!strict

-- The crashed-lander POIs are the ship players are about to watch crash, so this client hides
-- them for the intro and shows them again under black. It changes nothing on the server, and
-- the POIs keep their collision.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local LANDING = GameConfig.RUN_INTRO.LANDING

export type Wrecks = {
	hidden: { [BasePart]: boolean },
	connections: { RBXScriptConnection },
}

local Wrecks = {}

local function findFolder(): Instance?
	local current: Instance? = Workspace
	for _, name in LANDING.POI_FOLDER_PATH do
		current = if current then current:FindFirstChild(name) else nil
	end
	return current
end

function Wrecks.Hide(): Wrecks
	local wrecks: Wrecks = { hidden = {}, connections = {} }
	local function hide(item: Instance)
		if item:IsA("BasePart") then
			item.LocalTransparencyModifier = 1
			wrecks.hidden[item] = true
		end
	end
	local function watch(poi: Instance)
		if poi:GetAttribute(LANDING.POI_ID_ATTRIBUTE) ~= LANDING.WRECK_POI_ID then
			return
		end
		for _, item in poi:GetDescendants() do
			hide(item)
		end
		-- The map streams in, so a wreck's parts can arrive during the intro.
		table.insert(wrecks.connections, poi.DescendantAdded:Connect(hide))
	end
	local folder = findFolder()
	if folder then
		for _, poi in folder:GetChildren() do
			watch(poi)
		end
		table.insert(wrecks.connections, folder.ChildAdded:Connect(watch))
	end
	return wrecks
end

function Wrecks.Show(wrecks: Wrecks)
	for _, connection in wrecks.connections do
		connection:Disconnect()
	end
	table.clear(wrecks.connections)
	for part in wrecks.hidden do
		part.LocalTransparencyModifier = 0
	end
	table.clear(wrecks.hidden)
end

return table.freeze(Wrecks)
