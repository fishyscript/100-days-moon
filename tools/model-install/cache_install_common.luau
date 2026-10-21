--!strict
-- Build-time include for the supply-cache installer; generated commands are the runnable entry points.
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local INSTALLER = "SupplyCache_2026_10_21_v1"
local OWNER_ATTRIBUTE = "SupplyCacheInstaller"
local BACKUP_NAME = "Caches_Pre2026_10_21"
local ROOT_SIZE = 0.1
local FIT_LIMIT = 0.05
-- __MODEL_COMMON__

type CacheSpec = {
	name: string,
	importModelName: string,
	sourceFBX: string,
	fbxExists: boolean,
	objects: { ObjectSpec },
	bounds: Bounds,
	triangles: number,
	root: Triple,
	collisions: { Bounds & { name: string } },
	promptAnchor: Triple,
	statusLight: { position: Triple, part: string },
	statusStrip: string,
	lid: { members: { string }, pivot: Triple, openDegrees: number },
	neon: { string },
	cacheSpecId: string,
}
type Spec = {
	schemaVersion: number,
	placeId: number,
	specId: string,
	cache: CacheSpec,
	contract: {
		templateFolder: string,
		templateName: string,
		groupAttribute: string,
		groupName: string,
		pivotAttachment: string,
		stripName: string,
		lightName: string,
		sealedColorRGB: Triple,
	},
}
type CacheReport = { name: string, parts: number, lidParts: number, mode: string, warnings: { string } }

local function owned(item: Instance): boolean
	return item:GetAttribute(OWNER_ATTRIBUTE) == INSTALLER
end

local function checkSpec(spec: Spec): ()
	assert(game.PlaceId == 114300851838412 and spec.placeId == game.PlaceId, "Dev place 114300851838412 only")
	assert(RunService:IsStudio() and not RunService:IsRunning(), "Studio Edit mode only; stop Play")
	assert(spec.schemaVersion == 1 and spec.cache.name == spec.contract.templateName, "Wrong cache spec")
end

local function assetsFolder(): Folder
	local assets = uniqueChild(ServerStorage, "Assets")
	assert(assets and assets:IsA("Folder"), "Missing ServerStorage.Assets")
	return assets
end

local function backupFor(): Folder?
	local parent = uniqueChild(ServerStorage, "ModelBackups")
	if not parent then
		return nil
	end
	assert(parent:IsA("Folder"), "ModelBackups must be Folder")
	local backup = uniqueChild(parent, BACKUP_NAME)
	if not backup then
		return nil
	end
	assert(backup:IsA("Folder") and owned(backup), "Foreign cache backup; refusing changes")
	return backup
end

local function materialFor(name: string): Enum.Material
	for _, value in Enum.Material:GetEnumItems() do
		if value.Name == name then
			return value :: Enum.Material
		end
	end
	error(`Unknown material {name}`)
end

local function validateCache(model: Model, spec: Spec): CacheReport
	local cache, contract = spec.cache, spec.contract
	assert(owned(model) and model.Archivable and model.Name == cache.name, "Not an owned Archivable installation")
	local mode = model:GetAttribute("InstallMode")
	assert(mode == "import" or mode == "standin", "Invalid mode")
	local root = requiredPart(model, "Root")
	assert(model.PrimaryPart == root and root.Transparency == 1 and not root.CanCollide, "Wrong Root")
	local anchor = uniqueChild(root, "PromptAnchor")
	assert(anchor and anchor:IsA("Attachment"), "Missing PromptAnchor")
	assert((anchor.WorldPosition - vec(cache.promptAnchor)).Magnitude < FIT_LIMIT, "PromptAnchor misplaced")
	local strip = requiredPart(model, contract.stripName)
	local light = uniqueChild(strip, contract.lightName)
	assert(light and light:IsA("PointLight"), "Missing StatusLight")
	local lidParts = 0
	local warnings: { string } = {}
	local count = 0
	for _, item in model:GetDescendants() do
		assert(
			not item:IsA("LuaSourceContainer") and not item:IsA("ProximityPrompt"),
			"Scripts/prompts forbidden in the template"
		)
		if item:IsA("BasePart") then
			count += 1
			assert(item.Anchored, `Unanchored {item.Name}`)
			if item:GetAttribute(contract.groupAttribute) == contract.groupName then
				lidParts += 1
				local pivot = uniqueChild(item, contract.pivotAttachment)
				assert(pivot and pivot:IsA("Attachment"), `Lid part {item.Name} lacks {contract.pivotAttachment}`)
				assert(
					(pivot.WorldPosition - vec(cache.lid.pivot)).Magnitude < FIT_LIMIT,
					`Lid pivot misplaced on {item.Name}`
				)
			end
		end
	end
	assert(lidParts == #cache.lid.members, `Expected {#cache.lid.members} lid parts, found {lidParts}`)
	local collision = uniqueChild(model, "Collision")
	assert(
		collision and collision:IsA("Folder") and #collision:GetChildren() == #cache.collisions,
		"Wrong Collision folder"
	)
	for _, box in cache.collisions do
		local part = requiredPart(collision, box.name)
		assert(part.CanCollide and part.Transparency == 1 and not part.CanTouch, `Wrong collision flags {box.name}`)
	end
	-- Root marker, collision boxes and art
	assert(count == #cache.objects + 1 + #cache.collisions, `Wrong part count {count}`)
	return { name = cache.name, parts = count, lidParts = lidParts, mode = mode, warnings = warnings }
end

type Undo = () -> ()
local function move(journal: { Undo }, item: Instance, parent: Instance?): ()
	local before = item.Parent
	table.insert(journal, function(): ()
		item.Parent = before
	end)
	item.Parent = parent
end

local function rollback(journal: { Undo }): ()
	for index = #journal, 1, -1 do
		journal[index]()
	end
end
