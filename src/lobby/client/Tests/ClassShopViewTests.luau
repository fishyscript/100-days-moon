--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClassMenuView = require(script.Parent.Parent.UI.ClassMenuView)
local CONFIG = require(ReplicatedStorage.Shared.Config.GameConfig).LOBBY_CLASSES
local Tests = {}

function Tests.Run(): { casesTested: number }
	local source = Players.LocalPlayer.PlayerGui:WaitForChild(CONFIG.GUI_NAME) :: SurfaceGui
	local gui = source:Clone()
	gui.Name = "ClassShopViewTest"
	gui.Enabled = false
	gui.Parent = Players.LocalPlayer.PlayerGui
	local cases = 0
	local view = ClassMenuView.new(gui, CONFIG, function() end, function() end)
	local root = gui:WaitForChild("Root")
	assert(root:IsA("Frame"), "Class shop root must be a Frame")
	local actionSlot = root:WaitForChild("ActionSlot")
	assert(actionSlot:IsA("Frame"), "ActionSlot must be a Frame")
	local action = actionSlot:WaitForChild("PrimaryAction")
	assert(action:IsA("ImageButton"), "PrimaryAction must be an ImageButton")
	local variants = action:WaitForChild("Variants")
	assert(variants:IsA("Frame"), "PrimaryAction.Variants must be a Frame")
	local affordable = variants:WaitForChild("Affordable")
	assert(affordable:IsA("Frame"), "Affordable variant must be a Frame")
	local affordablePrice = affordable:WaitForChild("Price")
	assert(affordablePrice:IsA("TextLabel"), "Affordable.Price must be a TextLabel")
	local function check(condition: boolean, message: string)
		assert(condition, message)
		cases += 1
	end
	local ok, err = pcall(function()
		view:SetInteractive(true)
		check(not action.Interactable and action:GetAttribute("ActionState") == "LOADING", "Loading enabled a mutation")
		local snapshot = {
			ready = true,
			starDust = 0,
			equippedClassId = "Astronaut",
			ownedClassIds = { "Astronaut" },
			busy = false,
			message = "",
		}
		view:SetShopSnapshot(snapshot)
		check(
			action:GetAttribute("ActionState") == "EQUIPPED" and not action.Interactable,
			"Default class did not show equipped"
		)
		view:SetClass("Medic")
		check(
			action:GetAttribute("ActionState") == "NOT ENOUGH STARDUST" and not action.Interactable,
			"Unaffordable class enabled purchase"
		)
		check(action:GetAttribute("VisualState") == "Unaffordable", "Unaffordable class is not gray")
		snapshot.starDust = CONFIG.DEFINITIONS.Medic.cost
		view:SetShopSnapshot(snapshot)
		check(
			action.Interactable and action:GetAttribute("ActionState") == "UNLOCK CLASS",
			"Exact balance did not enable unlock"
		)
		check(gui:GetAttribute("EquippedClassId") == "Astronaut", "Preview changed equipped class")
		snapshot.busy = true
		view:SetShopSnapshot(snapshot)
		check(
			not action.Interactable and action:GetAttribute("ActionState") == "SAVING",
			"Pending save allowed repeat action"
		)
		snapshot.busy = false
		table.insert(snapshot.ownedClassIds, "Medic")
		view:SetShopSnapshot(snapshot)
		check(
			action.Interactable and action:GetAttribute("ActionState") == "EQUIP CLASS",
			"Owned class did not offer equip"
		)
		check(not affordablePrice.Visible, "Owned class retained its purchase price")
		snapshot.equippedClassId = "Medic"
		view:SetShopSnapshot(snapshot)
		check(
			not action.Interactable and action:GetAttribute("ActionState") == "EQUIPPED",
			"Equipped class allowed repeat equip"
		)
		view:SetClass("Prospector")
		snapshot.starDust = CONFIG.DEFINITIONS.Prospector.cost
		view:SetShopSnapshot(snapshot)
		view:SetInteractive(false)
		check(not action.Interactable, "Closed menu allowed purchase")
		local classListSection = root:WaitForChild("ClassListSection")
		assert(classListSection:IsA("Frame"), "ClassListSection must be a Frame")
		local listViewport = classListSection:WaitForChild("ListViewport")
		assert(listViewport:IsA("Frame"), "ListViewport must be a Frame")
		local classList = listViewport:WaitForChild("ClassList")
		assert(classList:IsA("ScrollingFrame"), "ClassList must be a ScrollingFrame")
		local medicRow = classList:WaitForChild("Medic")
		assert(medicRow:IsA("ImageButton"), "Medic row must be an ImageButton")
		check(medicRow.Size.Y.Offset == 96, "Class row height changed")

		local delayedGui = source:Clone()
		delayedGui.Name = "ClassShopDelayedReadyTest"
		delayedGui.Parent = Players.LocalPlayer.PlayerGui
		local delayedView = ClassMenuView.new(delayedGui, CONFIG, function() end, function() end)
		delayedView:SetShopSnapshot({
			ready = true,
			starDust = 500,
			equippedClassId = "Medic",
			ownedClassIds = { "Astronaut", "Medic" },
			busy = false,
			message = "",
		})
		check(delayedGui:GetAttribute("SelectedClassId") == "Medic", "Delayed ready did not select saved class")
		delayedView:Destroy()
		delayedGui:Destroy()

		local explicitGui = source:Clone()
		explicitGui.Name = "ClassShopExplicitPreviewTest"
		explicitGui.Parent = Players.LocalPlayer.PlayerGui
		local explicitView = ClassMenuView.new(explicitGui, CONFIG, function() end, function() end)
		check(explicitView:SetClass("Prospector"), "Pre-ready explicit preview was rejected")
		explicitView:SetShopSnapshot({
			ready = true,
			starDust = 500,
			equippedClassId = "Medic",
			ownedClassIds = { "Astronaut", "Medic" },
			busy = false,
			message = "",
		})
		check(
			explicitGui:GetAttribute("SelectedClassId") == "Prospector",
			"First ready snapshot replaced an explicit preview"
		)
		explicitView:Destroy()
		explicitGui:Destroy()
	end)
	view:Destroy()
	gui:Destroy()
	if not ok then
		error(err)
	end
	return { casesTested = cases }
end

return Tests
