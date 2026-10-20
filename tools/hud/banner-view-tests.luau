--!strict
-- Production view with deterministic engine/tween doubles from the other HUD suites.
local player = Instance.new("Player")
local workspace = Instance.new("Workspace")
local playerGui = child(player, "PlayerGui", "PlayerGui")
local hud = child(playerGui, "ScreenGui", "HUD")
hud.DisplayOrder = 5
local root = child(hud, "Frame", "Main")
function methods:FindFirstAncestorWhichIsA(class: string): any
	local parent = self.Parent
	while parent do
		if parent:IsA(class) then
			return parent
		end
		parent = parent.Parent
	end
	return nil
end
function task.spawn(callback: () -> ()): any
	return task.defer(callback)
end
GameConfig.RUN_OPENING.ATTRIBUTES.DAY_ONE_REVISION = "DayOneRevision"
GameConfig.RUN_OPENING.ATTRIBUTES.DAY_ONE_STARTED_AT = "DayOneStartedAt"
GameConfig.RAIDS.ATTRIBUTES = { ID = "RaidId", NUMBER = "RaidNumber", STATE = "RaidState" }
GameConfig.RAIDS.STATES = { ACTIVE = "Active" }
local environment: any = setmetatable({
	Instance = Instance,
	Enum = Enum,
	TweenInfo = TweenInfo,
	UDim2 = UDim2,
	Vector2 = Vector2,
	task = task,
	Font = {
		new = function(...: any): any
			return { args = { ... } }
		end,
	},
	Color3 = {
		new = function(...: any): any
			return { ... }
		end,
		fromRGB = function(...: any): any
			return { ... }
		end,
	},
	script = { Parent = { GameConfig = "GameConfig" } },
	game = {
		GetService = function(_self: any, name: string): any
			if name == "Players" then
				return { LocalPlayer = player }
			elseif name == "Workspace" then
				return workspace
			elseif name == "TweenService" then
				return TweenService
			elseif name == "TextService" then
				return {
					GetTextSize = function(_self: any, text: string, size: number, _font: any, bounds: any): any
						local width = #text * size * 0.5
						return vector2(math.min(bounds.X, width), size * math.max(1, math.ceil(width / bounds.X)))
					end,
					GetTextBoundsAsync = function(_self: any, params: any): any
						local rawWidth = #params.Text * params.Size * 0.5
						return vector2(
							math.min(params.Width, rawWidth),
							params.Size * math.max(1, math.ceil(rawWidth / params.Width))
						)
					end,
				}
			elseif name == "ReplicatedStorage" then
				return {
					Shared = {
						Config = { GameConfig = "GameConfig", HUDConfig = "HUDConfig" },
						Modules = { HUDBannerRules = "HUDBannerRules" },
					},
				}
			end
			error("Unexpected banner service " .. name)
		end,
	},
}, { __index = getfenv() })
local modules: any = { GameConfig = GameConfig }
environment.require = function(name: string): any
	if modules[name] then
		return modules[name]
	end
	local fn = assert(loadstring(assert(sources[name]), "@" .. name))
	setfenv(fn, environment)
	modules[name] = fn()
	return modules[name]
end
local config = environment.require("HUDConfig")
workspace:SetAttribute("RunState", "Active")
workspace:SetAttribute("RunOpeningPhase", "NormalRun")
workspace:SetAttribute("CurrentDay", 5)
workspace:SetAttribute("DayOneRevision", 1)
workspace:SetAttribute("DayOneStartedAt", 20)
local changed = makeSignal()
local stop = environment.require("HUDBanner").Start(playerGui, function(): any
	return root
end, changed)
local gui = assert(playerGui:FindFirstChild("HUDBanner"))
gui.AbsoluteSize = vector2(800, 400)
advance(0)
local group = assert(gui:FindFirstChild("Banner"))
local title = group:FindFirstChild("Title"):FindFirstChild("Text")
local subtitle = group:FindFirstChild("Subtitle"):FindFirstChild("Text")
expect(not group.Visible, "view does not replay join day")
expect(gui.DisplayOrder == 6 and gui:GetAttribute("RaidCutsceneOverlay") == true, "cinematic overlay and order")
expect(gui.ResetOnSpawn == false and gui.ScreenInsets == Enum.ScreenInsets.None, "fullscreen persistent layer")
workspace:SetAttribute("CurrentDay", 6)
advance(0)
expect(group.Visible and title.Text == "Day 6", "day view trigger")
expect(title.TextSize == 30 and subtitle.TextSize == 16, "phone pixel floors")
expect(group.Size.X.Offset <= 720, "width bounded to 90 percent")
expect(#TweenService.created == 2, "title and center draw begin together")
advance(0.1)
expect(#TweenService.created == 4, "subtitle and bouncing dot stagger")
player:SetAttribute("ReducedHudMotion", true)
expect(group:FindFirstChild("Title").GroupTransparency == 0, "reduced motion settles entrance")
workspace:SetAttribute("RaidId", "r1")
workspace:SetAttribute("RaidNumber", 1)
player:SetAttribute(config.ATTRIBUTES.RAID_CUTSCENE_ACTIVE, true)
player:SetAttribute(config.BANNER.SHOT_ATTRIBUTE, "r1")
advance(0)
expect(
	title.Text == config.BANNER.COPY.RAID_TITLE and subtitle.Text == config.BANNER.COPY.FIRST_CONTACT_SUBTITLE,
	"first shot replaces day instantly when reduced"
)
workspace:SetAttribute("CurrentDay", 7)
advance(0)
expect(title.Text == config.BANNER.COPY.RAID_TITLE, "showing raid wins newer day")
player:SetAttribute(config.BANNER.SHOT_ATTRIBUTE, nil)
player:SetAttribute(config.ATTRIBUTES.RAID_CUTSCENE_ACTIVE, false)
advance(0)
expect(not group.Visible, "coalesced shot and cinematic teardown hides instantly when reduced")
player:SetAttribute(config.ATTRIBUTES.RAID_CUTSCENE_ACTIVE, false)
workspace:SetAttribute("RaidState", "Active")
advance(0)
expect(not group.Visible, "active state does not replay shown raid")
workspace:SetAttribute("RaidId", "r2")
workspace:SetAttribute("RaidNumber", 2)
advance(0)
expect(group.Visible and subtitle.Text == config.BANNER.COPY.RAID_SUBTITLE, "active fallback later raid")
player:SetAttribute(config.ATTRIBUTES.RECAP_VISIBLE, true)
advance(0)
expect(not group.Visible, "recap immediately hides banner")
player:SetAttribute(config.ATTRIBUTES.RECAP_VISIBLE, false)
player:SetAttribute("ReducedHudMotion", false)
workspace:SetAttribute("CurrentDay", 8)
advance(0)
workspace:SetAttribute("CurrentDay", 9)
advance(0.11)
expect(title.Text == "Day 9", "fast replacement uses latest request")
advance(4)
expect(not group.Visible, "hold then fade completes")
gui.AbsoluteSize = vector2(3840, 2160)
changed:Fire()
advance(0)
expect(title.TextSize == 144 and subtitle.TextSize == 64, "4K caps")
for _, node in gui:GetDescendants() do
	if node.ClassName == "CanvasGroup" or node:IsA("GuiObject") then
		expect(node.Active == false and node.Interactable == false and node.Selectable == false, "all artwork is inert")
	end
end
stop()
advance(10)
expect(gui.Parent == nil and changed:Count() == 0, "cleanup destroys layer and disconnects")
print(`PASS {assertions} banner view checks`)
