--!strict
-- Pooled playback for frequent effects (hits, landings, pickups) authored as
-- templates in ReplicatedStorage.Shared.EffectTemplates. Client only. Each template
-- keeps a few copies in one Workspace folder; play() moves the next copy into place
-- and replays it with VFXEmit.emit, stopping that copy's previous run first, so
-- frequent effects never clone after warm-up. Occasional effects can use
-- VFXEmit.play directly.
--
--   EffectPool.play("OreBreak", CFrame.new(position), { tint = oreColour })
--
-- Emitters with the boolean attribute Tint take options.tint as their colour and
-- go back to their authored colour when a play passes none. Template lights are
-- turned off in Performance Mode.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local EffectPoolConfig = require(ReplicatedStorage.Shared.Config.EffectPoolConfig)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)
local VFXEmit = require(ReplicatedStorage.Shared.Modules.VFXEmit)

type Copy = {
	root: BasePart,
	handle: VFXEmit.Handle?,
	tinted: { [ParticleEmitter]: ColorSequence },
	lights: { Light },
	settleLights: () -> (),
}
type Pool = { copies: { Copy }, nextIndex: number }

export type PlayOptions = {
	tint: Color3?,
}

local CONFIG = EffectPoolConfig

local EffectPool = {}
local pools: { [string]: Pool } = {}
local folder: Folder? = nil

local function getFolder(): Folder
	local existing = folder
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = CONFIG.FOLDER_NAME
	created.Parent = Workspace
	folder = created
	return created
end

local function findTemplate(name: string): BasePart?
	local templates = ReplicatedStorage.Shared:FindFirstChild(CONFIG.TEMPLATES_FOLDER_NAME)
	local template = if templates ~= nil then templates:FindFirstChild(name) else nil
	if template == nil or not template:IsA("BasePart") then
		return nil
	end
	return template
end

local function newCopy(template: BasePart): Copy
	local root = template:Clone()
	local lights: { Light } = {}
	local copy: Copy = {
		root = root,
		handle = nil,
		tinted = {},
		lights = lights,
		-- VFXEmit switches lights directly. In Performance Mode GraphicsQuality records
		-- that "on" as wanted and forces it off, and the later "off" writes change
		-- nothing, so without this the light comes on when Performance Mode turns off.
		settleLights = function()
			for _, light in lights do
				GraphicsQuality.SetEnabled(light, false)
			end
		end,
	}
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("ParticleEmitter") and descendant:GetAttribute(CONFIG.TINT_ATTRIBUTE) == true then
			copy.tinted[descendant] = descendant.Color
		elseif descendant:IsA("Light") then
			table.insert(lights, descendant)
			GraphicsQuality.SuppressInPerformanceMode(descendant)
		end
	end
	-- Parked out of sight until its first play.
	root.CFrame = CFrame.new(0, CONFIG.PARK_HEIGHT, 0)
	root.Parent = getFolder()
	return copy
end

local function getPool(name: string): Pool?
	local pool = pools[name]
	if pool ~= nil then
		return pool
	end
	local template = findTemplate(name)
	if template == nil then
		warn(`[EffectPool] Missing template {CONFIG.TEMPLATES_FOLDER_NAME}.{name}`)
		return nil
	end
	local size = template:GetAttribute(CONFIG.POOL_SIZE_ATTRIBUTE)
	local count = if type(size) == "number" and size >= 1 then math.floor(size) else CONFIG.DEFAULT_POOL_SIZE
	local created: Pool = { copies = {}, nextIndex = 1 }
	for _ = 1, math.min(count, CONFIG.MAX_POOL_SIZE) do
		table.insert(created.copies, newCopy(template))
	end
	pools[name] = created
	return created
end

local function withinView(position: Vector3): boolean
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return false
	end
	return (camera.CFrame.Position - position).Magnitude <= CONFIG.MAX_VIEW_DISTANCE
end

-- Plays the named template at `cframe`. Returns nil when the template is missing,
-- the spot is too far from the camera, or the copy was destroyed.
function EffectPool.play(name: string, cframe: CFrame, options: PlayOptions?): VFXEmit.Handle?
	if not withinView(cframe.Position) then
		return nil
	end
	local pool = getPool(name)
	if pool == nil or #pool.copies == 0 then
		return nil
	end
	local index = pool.nextIndex
	pool.nextIndex = index % #pool.copies + 1
	local copy = pool.copies[index]
	if copy.root.Parent == nil then
		local template = findTemplate(name)
		if template == nil then
			return nil
		end
		copy = newCopy(template)
		pool.copies[index] = copy
	end
	local previous = copy.handle
	if previous ~= nil and not previous.finished then
		previous:stop()
	end
	local tint = if options ~= nil then options.tint else nil
	for emitter, authored in copy.tinted do
		emitter.Color = if tint ~= nil then ColorSequence.new(tint) else authored
	end
	copy.root.CFrame = cframe
	local handle = VFXEmit.emit(copy.root, if #copy.lights > 0 then { onDone = copy.settleLights } else nil)
	copy.handle = handle
	return handle
end

-- Builds the named pools ahead of their first play, so the first hit does not clone.
function EffectPool.warm(names: { string }): ()
	for _, name in names do
		getPool(name)
	end
end

return EffectPool
