--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local View = require(script.Parent.Parent.UI.LobbyPlayerListView)
local UI = require(ReplicatedStorage.Shared.Config.GameConfig).LOBBY_QUEUE.PLAYER_LIST_UI
local Tests = {}

function Tests.Run(): { casesTested: number }
	local source = StarterGui:FindFirstChild(UI.SCREEN_GUI_NAME)
	assert(source and source:IsA("ScreenGui"), "Authored roster is missing")
	local gui = source:Clone()
	gui.Name = "LobbyRosterViewTest"
	gui.Parent = Players.LocalPlayer.PlayerGui
	local releases = Instance.new("BindableEvent")
	local view = View.new(gui, function() end, {
		localUserId = 1,
		displayName = function(member)
			return `Display {member.userId}`
		end,
		fetchThumbnail = function(userId)
			if userId == 1 then
				releases.Event:Wait()
			end
			if userId == 4 then
				error("Thumbnail service failure fixture")
			end
			return `rbxassetid://{userId}`, userId ~= 2
		end,
	})
	local cases = 0
	local function check(value: boolean, message: string)
		assert(value, message)
		cases += 1
	end
	local ok, err = pcall(function()
		local roster: View.Roster = { active = true, locked = false, capacity = 6, leaderUserId = 1, members = {} }
		for id = 1, 6 do
			table.insert(
				roster.members,
				{ userId = id, username = if id == 1 then string.rep("a", 20) else `User{id}` }
			)
		end
		view:Render(roster, false, false)
		task.wait()
		local container = gui.RosterSafeArea.Container
		local main = container.RosterViewport.MainH
		check(container.TopH.PartyT.Text == "YOUR PARTY 6/6", "Party count did not update")
		check(not main.PlayerTemplate.Visible, "Prototype appeared as a member")
		check(gui:FindFirstChild("PartyActions", true) == nil, "Legacy action menu remains")
		for id = 1, 6 do
			local row = main:FindFirstChild(`Member_{id}`)
			assert(row and row:IsA("Frame"), "Member row missing")
			check(row.Visible and row.LayoutOrder == id, "Member order or row visibility changed")
			check(
				row.AbsoluteSize.X > 0 and row.AbsoluteSize.Y >= UI.MIN_ROW_HEIGHT_PIXELS - 1,
				"Member row collapsed or is too small to tap"
			)
			local holder = row:FindFirstChild("Holder") :: ImageLabel
			check(row:FindFirstChild("RowAction") == nil, "Whole row is still clickable")
			local action = holder:FindFirstChild("ExitParty") :: TextButton
			check(action.Visible and action.Interactable, "Leader is missing a circular action")
			check(action:GetAttribute("TargetUserId") == id, "Circular action targets the wrong member")
			check(
				action:GetAttribute("Action") == (if id == 1 then "Disband" else "Kick"),
				"Leader circular action has the wrong behavior"
			)
			check((holder:FindFirstChild("PlayerNameT") :: TextLabel).Text == `Display {id}`, "Display name missing")
			local icon = holder:FindFirstChild("PlayerIcon") :: ImageLabel
			check((icon:FindFirstChild("RoleNameT") :: TextLabel).Visible == (id == 1), "Leader badge on wrong member")
		end
		check(
			main.Member_1.Holder.PlayerUsernameT.Text == "@" .. string.rep("a", 16) .. "...",
			"Username line too long"
		)
		check(
			main.Member_2.Holder.PlayerIcon.Image == main.PlayerTemplate.Holder.PlayerIcon.Image,
			"Unready thumbnail replaced placeholder"
		)
		check(
			main.Member_4.Holder.PlayerIcon.Image == main.PlayerTemplate.Holder.PlayerIcon.Image,
			"Failed thumbnail request replaced placeholder"
		)
		roster.leaderUserId = 2
		view:Render(roster, false, false)
		for id = 1, 6 do
			local action = main:FindFirstChild(`Member_{id}`).Holder.ExitParty
			check(action.Visible == (id == 1), "Member can see someone else's circular action")
		end
		check(main.Member_1.Holder.ExitParty:GetAttribute("Action") == "Leave", "Member cannot leave through X")
		roster.leaderUserId = 1
		view:Render(roster, true, false)
		check(not main.Member_2.Holder.ExitParty.Interactable, "Pending request permits a second kick")
		view:Render(roster, false, false)
		check(main.Member_2.Holder.ExitParty.Visible, "Leader promotion did not restore kick buttons")
		roster = {
			active = true,
			locked = false,
			capacity = 6,
			leaderUserId = 3,
			members = { { userId = 3, username = "Third" } },
		}
		view:Render(roster, false, false)
		releases:Fire()
		task.wait()
		check(
			main:FindFirstChild("Member_1") == nil and main:FindFirstChild("Member_2") == nil,
			"Departed rows remained"
		)
		check(main.Member_3.Holder.PlayerIcon.Image == "rbxassetid://3", "Late thumbnail overwrote another member")
		check(not main.Member_3.Holder.ExitParty.Interactable, "Nonleader may act on another player")
		view:Render(roster, false, true)
		check(not gui.Enabled, "Roster appeared over class shop")
		view:Render(roster, false, false)
		check(gui.Enabled, "Roster did not return after class shop")
		roster.locked = true
		view:Render(roster, false, false)
		check(not main.Member_3.Holder.ExitParty.Interactable, "Locked roster retained input")
		view:Render({ active = false, locked = false, capacity = 0, leaderUserId = 0, members = {} }, false, false)
		check(not gui.Enabled and main:FindFirstChild("Member_3") == nil, "Inactive party remained visible")
	end)
	view:Destroy()
	releases:Fire()
	releases:Destroy()
	gui:Destroy()
	if not ok then
		error(err)
	end
	return { casesTested = cases }
end

return Tests
