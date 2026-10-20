--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Camera = require(ReplicatedStorage.Shared.Modules.FabricatorMenuCamera)

local Tests = {}

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function near(actual: number, expected: number, message: string): ()
		assert(math.abs(actual - expected) < 0.00001, `{message}: {actual} ~= {expected}`)
		cases += 1
	end
	local function fit(
		size: Vector3,
		viewport: Vector2,
		regionMin: Vector2,
		regionMax: Vector2,
		minimum: number?,
		maximum: number?,
		direction: Vector3?
	): number
		return Camera.GetFitDistance(
			size,
			direction or Vector3.new(0, 0, 1),
			90,
			viewport,
			regionMin,
			regionMax,
			minimum or 0,
			maximum or 100
		)
	end
	local viewport = Vector2.new(800, 400)
	local regionMin = Vector2.new(0.3, 0.2)
	local regionMax = Vector2.new(0.7, 0.8)
	near(fit(Vector3.new(4, 2, 2), viewport, regionMin, regionMax), 3.5, "width and front-face depth")
	near(fit(Vector3.new(2, 6, 2), viewport, regionMin, regionMax), 6, "height limits distance")
	near(fit(Vector3.new(4, 2, 6), viewport, regionMin, regionMax), 5.5, "deep bounds cannot clip")
	near(fit(Vector3.new(4, 2, 2), Vector2.new(400, 800), regionMin, regionMax), 11, "portrait width")
	near(fit(Vector3.new(4, 2, 2), Vector2.new(0, 0), regionMin, regionMax), 6, "unset viewport fallback")
	near(fit(Vector3.new(0.1, 0.1, 0.1), viewport, regionMin, regionMax, 5.5, 12), 5.5, "minimum clamp")
	near(fit(Vector3.new(100, 100, 100), viewport, regionMin, regionMax, 5.5, 12), 12, "maximum clamp")
	near(fit(Vector3.new(4, 2, 2), viewport, Vector2.new(0, 0), Vector2.new(1, 1)), 2, "full viewport")
	near(fit(Vector3.new(4, 2, 2), viewport, Vector2.new(0.4, 0.2), regionMax), 6, "off-center nearer edge")
	near(fit(Vector3.new(4, 2, 2), viewport, regionMin, Vector2.new(0.6, 0.8)), 6, "opposite nearer edge")
	near(
		Camera.GetFitDistance(Vector3.new(4, 2, 2), Vector3.new(0, 0, 1), 60, viewport, regionMin, regionMax, 0, 100),
		5.330127018922193,
		"narrower FOV"
	)
	near(
		fit(Vector3.new(4, 2, 2), viewport, regionMin, regionMax, 0, 100, Vector3.new(1, 0, 0)),
		3.666666666666667,
		"yaw projects depth into width"
	)
	local direction = Camera.GetDirection(Vector3.new(0, 9, -2), 30, 90)
	near(direction.X, -0.8660254037844386, "yaw uses flattened marker front")
	near(direction.Y, 0.5, "elevation")
	near(direction.Z, 0, "quarter turn")
	near(direction.Magnitude, 1, "unit direction")
	local fallback = Camera.GetDirection(Vector3.new(0, 1, 0), 0, 0)
	near(fallback.Z, -1, "vertical marker fallback")
	local reversed = Camera.GetDirection(Vector3.new(1, -30, 0), 0, 180)
	near(reversed.X, -1, "opposite yaw")
	near(reversed.Y, 0, "authored marker tilt ignored")

	-- The installed marker and HoverPart, measured in the dev place (2026-10-20).
	-- The marker looks at the item; the camera must stay on the marker's side,
	-- not behind the machine.
	local hover = Vector3.new(0.059, 6.516, 17.225)
	local markerPosition = Vector3.new(-8.601, 8.28, 12.225)
	local markerSide = Camera.GetMarkerDirection((hover - markerPosition).Unit, 10, 0)
	local toMarker = Vector3.new(markerPosition.X - hover.X, 0, markerPosition.Z - hover.Z).Unit
	assert(markerSide:Dot(toMarker) > 0.98, "Camera must sit on the marker's side of the item")
	cases += 1
	near(markerSide.Y, math.sin(math.rad(10)), "marker side keeps elevation")
	near(markerSide.Magnitude, 1, "marker side unit direction")

	-- Project every corner independently; catches rotated/elevated fit mistakes
	-- that axis-aligned width/height fixtures alone cannot expose.
	local orbit = Camera.GetDirection(Vector3.new(0, 0, 1), 25, 35)
	local size = Vector3.new(4, 5, 3)
	local distance = fit(size, viewport, regionMin, regionMax, 0, 100, orbit)
	local right = Vector3.new(orbit.Z, 0, -orbit.X).Unit
	local up = orbit:Cross(right)
	for x = -1, 1, 2 do
		for y = -1, 1, 2 do
			for z = -1, 1, 2 do
				local corner = Vector3.new(x * 2, y * 2.5, z * 1.5)
				local depth = distance - corner:Dot(orbit)
				local screenX = 0.5 + corner:Dot(right) / (depth * 4)
				local screenY = 0.5 - corner:Dot(up) / (depth * 2)
				assert(screenX >= 0.3 - 0.00001 and screenX <= 0.7 + 0.00001, "corner outside horizontal region")
				assert(screenY >= 0.2 - 0.00001 and screenY <= 0.8 + 0.00001, "corner outside vertical region")
				cases += 1
			end
		end
	end
	return { casesTested = cases }
end

-- Exercise the production capture/stage functions in isolation. These doubles
-- model replication and a moving root; rendering still needs a Studio check.
function Tests.RunRuntime(source: string): { casesTested: number }
	local function section(first: string, following: string): string
		local startAt = assert(string.find(source, first, 1, true))
		local endAt = assert(string.find(source, following, startAt + #first, true))
		return string.sub(source, startAt, endAt - 1)
	end
	local fixture = [=[
local presentationActive, authoritativeActive = true, true
local activeOutputId = "output"
local craftedOutputItem, craftedOutputRoot, craftedOutputBasePivot
local craftedOutputFrameTarget, craftedOutputFrameSize
local craftedOutputHoverStartedAt = 0
local frameTarget, frameSize
local cases = 0
local root = {Parent=true, pivot=100, reads=0}
function root:IsA(class) return class == "Model" end
function root:GetPivot() self.reads += 1; return self.pivot end
local anchor = {}
function anchor:ToObjectSpace(pivot) return pivot end
local attributes = {State="World", CraftedOutput=true, CraftedOutputId="output",
    Occupied=true, PickupOwnerUserId=123, CraftedByUserId=123}
local item = {Parent=true, CFrame=anchor}
function item:IsA(class) return class == "BasePart" end
function item:GetAttribute(name) return attributes[name] end
local CollectionService = {GetTagged=function() return {item} end}
local WORLD_ITEM_TAG = "WorldItem"
local CONFIG = {OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME="Occupied"}
local localPlayer = {UserId=123}
local function getWorldItemPresentationRoot() return root end
local cleared, framed = 0, 0
local function clearPreview() cleared += 1 end
local function cacheItemFraming() frameTarget, frameSize = 10, 20 end
local function reframeMenuCamera() framed += 1 end
]=]
	fixture ..= section("local function captureCraftedOutput()", "local function resolveCraftedOutputSoon()")
	fixture ..= [=[
assert(captureCraftedOutput(), "initial output was not captured"); cases += 1
assert(craftedOutputBasePivot == 100, "initial base was not recorded"); cases += 1
root.pivot = 150 -- the local hover callback has moved it
assert(captureCraftedOutput(), "reopened output was not captured"); cases += 1
assert(craftedOutputBasePivot == 100, "reopening accumulated the current hover into the base"); cases += 1
assert(root.reads == 1, "same output was sampled while animated"); cases += 1
assert(frameTarget == 10 and frameSize == 20, "reopen lost cached framing"); cases += 1

local presentationStage = "UI"
local transitionRevision = 0
local gameHudGui = {}
local resourceGui = nil
local outputActive = false
local GuiService = {}
local function findGameHudGui() return {} end
local function setOutputInteractionActive(active) outputActive = active end
local function setOutputHudLayerActive() end
local function clearCraftedOutputPresentation() end
local function resolveCraftedOutputSoon() end
local function setResourceGuiPresentationVisible() end
local function setPromptServiceForStage() end
local function updateExitButton() end
local previewRestored = false
local function refreshPreview(reframe) assert(not reframe, "stage switch moved camera"); previewRestored = true end
local function tweenCameraBase() error("stage switch moved camera") end
]=]
	fixture ..= section("local function setPresentationStage(", "local function closePresentation()")
	fixture ..= [=[
assert(setPresentationStage("Output"), "output stage rejected"); cases += 1
assert(presentationStage == "Output" and outputActive, "output input did not activate"); cases += 1
assert(setPresentationStage("UI"), "return stage rejected"); cases += 1
assert(presentationStage == "UI" and not outputActive and previewRestored, "preview/input not restored"); cases += 1
authoritativeActive = false
assert(not setPresentationStage("Output"), "inactive session reopened output"); cases += 1

local hiddenRigParts, hiddenRigDecals, hiddenRigBillboards = {}, {}, {}
local rigVisibilityConnection, rigDeathConnection
local function instance(class, modifier)
    return {Parent=true, LocalTransparencyModifier=modifier, Enabled=false,
        IsA=function(_, name) return name == class end}
end
]=]
	fixture ..= section("local function hideRigDescendant(", "local function beginRigPresentation(")
	fixture ..= [=[
local part, decal, tag = instance("BasePart", 0.25), instance("Decal", 0.4), instance("BillboardGui", 0)
hideRigDescendant(part); hideRigDescendant(decal); hideRigDescendant(tag)
assert(part.LocalTransparencyModifier == 1 and decal.LocalTransparencyModifier == 1, "rig was not hidden"); cases += 1
part.LocalTransparencyModifier = 0 -- external camera acquisition restores its managed parts
hideRigDescendant(part)
assert(part.LocalTransparencyModifier == 1, "camera acquisition exposed rig"); cases += 1
restoreRigVisibility()
assert(part.LocalTransparencyModifier == 0.25 and decal.LocalTransparencyModifier == 0.4, "original rig transparency lost"); cases += 1
assert(not tag.Enabled, "original billboard visibility lost"); cases += 1
assert(next(hiddenRigParts) == nil and next(hiddenRigDecals) == nil and next(hiddenRigBillboards) == nil, "rig snapshots leaked"); cases += 1

local parallaxX, parallaxY = 0.4, -0.3
presentationStage, authoritativeActive = "Output", true
local UserInputService = {PreferredInput="Mouse"}
local Enum = {PreferredInput={Touch="Touch"}}
local reduced = false
localPlayer.GetAttribute = function() return reduced end
]=]
	fixture ..= section("local function getPointerTarget(", "local function getWorldItemPresentationRoot(")
	fixture ..= [=[
local x, y = getPointerTarget({})
assert(x == 0.4 and y == -0.3, "accepted craft eased camera parallax back to zero"); cases += 1
UserInputService.PreferredInput = "Touch"
x, y = getPointerTarget({})
assert(x == 0 and y == 0, "output stage enabled touch parallax"); cases += 1
UserInputService.PreferredInput, reduced = "Mouse", true
x, y = getPointerTarget({})
assert(x == 0 and y == 0, "output stage enabled reduced-motion parallax"); cases += 1
return {casesTested=cases}
]=]
	local run = assert(loadstring(fixture, "FabricatorMenuCameraLifecycle"))
	return run()
end

return Tests
