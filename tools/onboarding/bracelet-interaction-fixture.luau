--!strict

local checks = 0
local function expect(condition, message)
	checks += 1
	assert(condition, message)
end
local function load(source, env)
	local chunk = assert(loadstring(source))
	setfenv(chunk, setmetatable(env, { __index = getfenv() }))
	return chunk()
end
local function node(name)
	return setmetatable({ Name = name }, {
		__index = function(_, key)
			return node(key)
		end,
	})
end
local constructor = setmetatable({}, {
	__index = function()
		return function()
			return {}
		end
	end,
})
local config = load(configSource, { Color3 = constructor, Vector3 = constructor, Enum = node("Enum") })
local catalog = load(catalogSource, {
	game = {
		GetService = function()
			return node("ReplicatedStorage")
		end,
	},
	require = function()
		return config
	end,
})
local hudConfig = load(hudConfigSource, { Color3 = constructor })
local titleCase = load(titleCaseSource, {})
local notices = {}
local imports = {
	GameConfig = config,
	HUDConfig = hudConfig,
	TitleCase = titleCase,
	Network = {},
	-- The goal line isn't exercised here; its copy is covered by the notification source tests.
	GoalLadderRules = {
		GetGoal = function()
			return nil
		end,
		GetRank = function()
			return nil
		end,
	},
	HUDNotifications = {
		Show = function(key, text, kind, seconds)
			table.insert(notices, { key = key, text = text, kind = kind, seconds = seconds })
		end,
	},
}
local function loadUi(source)
	return load(source, {
		game = {
			GetService = function()
				return node("ReplicatedStorage")
			end,
		},
		script = node("script"),
		require = function(module)
			return assert(imports[module.Name], "missing import " .. module.Name)
		end,
	})
end
local touchPresentation = loadUi(touchPresentationSource)
local notificationSources = loadUi(notificationSourcesSource)
local attributes = { HotbarSlot2ItemType = "", HotbarSlot1ItemType = "Pickaxe", OxygenCapacityTier = 0, IsAlive = true }
local player = {
	UserId = 101,
	GetAttribute = function(_, key)
		return attributes[key]
	end,
}
local function item(itemType)
	local state =
		{ PickupToHotbar = true, LoadoutItemType = itemType, State = "World", PickupOwnerUserId = 0, Revision = 7 }
	return {
		attributes = state,
		GetAttribute = function(_, key)
			return state[key]
		end,
	}
end
local t1, t2, t3 = item("LunarBraceletT1"), item("LunarBraceletT2"), item("LunarBraceletT3")
local packets = {}
local shown = false
local target = t1
local env = {
	-- Drop Item's shared-slot signal for Sprint (release list item 9).
	touchDropShown = false,
	touchDropShownChanged = { Fire = function() end },
	HUDConfig = hudConfig,
	TouchActionPresentation = touchPresentation,
	HUDNotificationSources = notificationSources,
	InteractionController = {
		_canUseWorldActions = function()
			return true
		end,
		-- No Flare, Med Gel or Scanner in these cases (run-crafting-action-tests covers their Use).
		_isFieldItem = function()
			return false
		end,
		_isGroundFieldItem = function()
			return false
		end,
	},
	UpgradeCatalog = catalog,
	localPlayer = player,
	Packets = { WorldItemRequest = {
		send = function(packet)
			table.insert(packets, packet)
		end,
	} },
	WorldItemAction = { Use = 6 },
	workspace = {
		GetAttribute = function()
			return "Active"
		end,
	},
	UserInputService = {
		TouchEnabled = true,
		GetFocusedTextBox = function()
			return nil
		end,
	},
	isCraftingActive = function()
		return false
	end,
	isCinematicActive = function()
		return false
	end,
	isCraftingOutputInteractionActive = function()
		return false
	end,
	isReservedCraftedOutput = function()
		return false
	end,
	isDesktopPointerAvailable = function()
		return true
	end,
	isRechargeItem = function()
		return false
	end,
	isConsumable = function()
		return false
	end,
	getRechargeAmount = function()
		return nil
	end,
	getAimViewportPosition = function()
		return nil
	end,
	getDirectWorldItem = function()
		return target
	end,
	setHoveredWorldItem = function() end,
	CONTEXT_KEY_CODE = { Name = "E" },
}
local actions = load(clientSource, env)
local controller = actions.controller
expect(controller._canUseUpgradeItem(t1), "empty replicated slot rejects the first storage bracelet")
expect(not controller._canUseUpgradeItem(t2), "empty slot accepts tier 2")
expect(not controller._canUseUpgradeItem(t3), "empty slot accepts tier 3")
attributes.HotbarSlot2ItemType = "LunarBraceletT1"
expect(not controller._canUseUpgradeItem(t1), "existing bracelet accepts a duplicate")
expect(controller._canUseUpgradeItem(t2), "direct bracelet upgrade rejected")
expect(not controller._canUseUpgradeItem(t3), "bracelet upgrade skips a tier")
attributes.HotbarSlot2ItemType = 5
expect(not controller._canUseUpgradeItem(t1), "malformed equipment snapshot treated as empty")
attributes.HotbarSlot2ItemType = nil
expect(not controller._canUseUpgradeItem(t1), "unreplicated equipment snapshot treated as empty")
attributes.HotbarSlot2ItemType = ""
t1.attributes.PickupOwnerUserId = 202
expect(not controller._canUseUpgradeItem(t1), "another player's reserved output is offered")
t1.attributes.PickupOwnerUserId = 0
t1.attributes.State = "Consumed"
expect(not controller._canUseUpgradeItem(t1), "consumed output is usable")
t1.attributes.State = "World"
expect(controller._canUseUpgradeItem(item("OxygenCapacityUpgradeT1")), "oxygen upgrade regressed")
expect(not controller._canUseUpgradeItem(item("OxygenCapacityUpgradeT2")), "oxygen tier skipping permitted")
expect(controller._canUseUpgradeItem(item("LunarTechPickaxeT2")), "pickaxe upgrade regressed")
expect(not controller._canUseUpgradeItem(item("Pickaxe")), "starter pickaxe uses upgrade path")

env.hoveredWorldItem = t1
local presentation = actions.primary()
expect(type(presentation) == "table", "touch primary must return a structured presentation")
expect(presentation.label == "Equip" and presentation.state == "Ready", "touch hover has no equip action")
controller._requestContextHoveredItem()
expect(
	#packets == 1 and packets[1].action == 6 and packets[1].item == t1 and packets[1].revision == 7,
	"desktop equip did not send validated upgrade request"
)
controller._activatePrimaryInteract()
expect(
	#packets == 2 and packets[2].action == 6 and packets[2].revision == 7,
	"touch hover equip did not send upgrade request"
)
env.hoveredWorldItem = nil
env.activeDraggedItem = t1
env.activeRevision = 8
env.dragUsesTouch = true
t1.attributes.State = "Dragged"
presentation = actions.primary()
expect(presentation.label == "Equip" and presentation.state == "Ready", "touch carried bracelet has no equip action")
controller._activatePrimaryInteract()
expect(
	#packets == 3 and packets[3].action == 6 and packets[3].revision == 8,
	"touch carried equip lost the drag revision"
)
env.dragUsesTouch = false
controller._requestContextHoveredItem()
expect(#packets == 4 and packets[4].revision == 8, "desktop carried equip lost the drag revision")
attributes.HotbarSlot2ItemType = "LunarBraceletT1"
controller._requestUseUpgradeItem(t1, 8)
expect(#packets == 4, "duplicate bracelet sent another equip request")
env.activeDraggedItem = nil
env.hoveredWorldItem = item("OxygenCapacityUpgradeT1")
presentation = actions.primary()
expect(
	presentation.label == "Use" and presentation.state == "Ready",
	"oxygen consumable is mislabeled as storage equipment"
)
print(`PASS {checks} bracelet client acquisition, action presentation and packet checks`)
