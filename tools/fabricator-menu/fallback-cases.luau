--!strict
-- Execute the production Init router with isolated build/bind failures.
local cases = 0
local function expect(condition: boolean, message: string): ()
	assert(condition, message)
	cases += 1
end
for _, mode in { "success", "build", "bind", "bound" } do
	local CONFIG = loadModule("GameConfig").CRAFTING
	local LOCAL_PLAYER = Instance.new("Player")
	local fixtureGui = add(LOCAL_PLAYER, "PlayerGui", "PlayerGui")
	local stale = add(fixtureGui, "ScreenGui", CONFIG.MENU.SCREEN_GUI_NAME)
	local staleClone = add(fixtureGui, "ScreenGui", CONFIG.MENU.SCREEN_GUI_NAME)
	local unrelated = add(fixtureGui, "SurfaceGui", "UnusedWorldSurface")
	local sameNameFolder = add(fixtureGui, "Folder", CONFIG.MENU.SCREEN_GUI_NAME)
	local exits, clears, bindings, cleanups, viewDestroys, layoutDestroys = 0, 0, 0, 0, 0, 0
	local warnings: { string } = {}
	local menuCleanup: (() -> ())? = nil
	local menuView: any = nil
	local partial: ScreenGui? = nil
	local CraftingUIController = {}
	local CraftingFlowController = {
		ClearPreview = function(): ()
			clears += 1
		end,
	}
	local Network = { CraftingAction = { Exit = 1 } }
	local Packets = {
		CraftingSessionRequest = {
			send = function(packet: { action: number }): ()
				expect(packet.action == Network.CraftingAction.Exit, "Failure sends Exit")
				exits += 1
			end,
		},
	}
	local function warn(message: string): ()
		table.insert(warnings, message)
	end
	local FabricatorMenuLayout = loadModule("FabricatorMenuLayout")
	local realNew = FabricatorMenuLayout.new
	FabricatorMenuLayout.new = function(): any
		partial = add(fixtureGui, "ScreenGui", CONFIG.MENU.SCREEN_GUI_NAME)
		if mode == "build" then
			error("Injected build failure")
		end
		return {
			gui = partial,
			Destroy = function(): ()
				layoutDestroys += 1
				(partial :: ScreenGui):Destroy()
			end,
		}
	end
	local function initMenu(layout: any): ()
		bindings += 1
		if mode == "success" then
			return
		end
		-- Cleanup must disconnect the partial binding before destroying its GUI.
		local connection = layout.gui.Destroying:Connect(function(): ()
			exits += 1
		end)
		menuCleanup = function(): ()
			cleanups += 1
			connection:Disconnect()
			menuCleanup = nil
		end
		if mode == "bound" then
			menuView = {
				Destroy = function(): ()
					viewDestroys += 1
				end,
			}
		end
		error(`Injected {mode} failure`)
	end
	-- Any UI lookup after a failed constructor would reintroduce fallback routing.
	fixtureGui.FindFirstChild = function(): never
		error("Init must not look for a world-space fallback")
	end
	LOCAL_PLAYER:SetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME, true)
	-- INIT_ROUTER
	CraftingUIController.Init()
	FabricatorMenuLayout.new = realNew
	if mode == "success" then
		expect(bindings == 1 and exits == 0 and clears == 0, "Successful binding never exits an active session")
		expect(#warnings == 0 and layoutDestroys == 0 and viewDestroys == 0, "Success is retained without warnings")
	else
		expect(partial ~= nil and partial.Parent == nil, "Failure destroys partial menu")
		expect(stale.Parent == nil and staleClone.Parent == nil, "Failure removes every stale same-name ScreenGui")
		expect(
			unrelated.Parent == fixtureGui and sameNameFolder.Parent == fixtureGui,
			"Failure preserves unrelated instances"
		)
		expect(cleanups == (if mode == "build" then 0 else 1), "Partial bindings are cleaned once")
		expect(layoutDestroys == (if mode == "build" then 0 else 1), "Returned layout is destroyed once")
		expect(
			viewDestroys == (if mode == "bound" then 1 else 0) and menuView == nil,
			"Partial view is destroyed and released"
		)
		expect(
			#warnings == 1 and string.find(warnings[1], `Injected {mode} failure`, 1, true) ~= nil,
			"Warning includes the build/bind error"
		)
		expect(
			string.find(warnings[1], "unavailable this session", 1, true) ~= nil,
			"Warning identifies unavailable menu"
		)
		expect(exits == 1 and clears == 1, "Already-active failure clears preview and exits exactly once")
	end
	LOCAL_PLAYER:SetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME, false)
	expect(exits == (if mode == "success" then 0 else 1), "Inactive transition sends no Exit")
	LOCAL_PLAYER:SetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME, true)
	expect(
		exits == (if mode == "success" then 0 else 2) and clears == exits,
		"Later session clears preview and exits exactly once on failure only"
	)
	expect(#warnings == (if mode == "success" then 0 else 1), "Session changes do not repeat warnings")
	LOCAL_PLAYER:Destroy()
end
print("Fabricator initialization PASS", cases, "checks (production Init routing)")
