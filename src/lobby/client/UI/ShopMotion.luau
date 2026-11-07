--!strict

-- Tween bookkeeping for the lobby shop (docs/specs/lobby-shop.md Motion
-- table). Every tween and loop thread started through a group can be stopped
-- at once, which the view does on a page switch and on close. With reduced
-- motion, tweens jump to their goal and loops never start.

local TweenService = game:GetService("TweenService")

export type Group = {
	Tween: (
		self: Group,
		instance: Instance,
		seconds: number,
		style: Enum.EasingStyle,
		direction: Enum.EasingDirection,
		goal: { [string]: any },
		repeatCount: number?,
		reverses: boolean?,
		delaySeconds: number?
	) -> Tween?,
	Loop: (self: Group, callback: () -> ()) -> (),
	Stop: (self: Group) -> (),
	IsReduced: (self: Group) -> boolean,
}

type GroupState = Group & {
	tweens: { Tween },
	threads: { thread },
	reduced: () -> boolean,
}

local ShopMotion = {}

local function apply(instance: Instance, goal: { [string]: any })
	for property, value in goal do
		(instance :: any)[property] = value
	end
end

function ShopMotion.new(reduced: () -> boolean): Group
	local group = {
		tweens = {},
		threads = {},
		reduced = reduced,
	} :: GroupState

	function group.IsReduced(_self: Group): boolean
		return group.reduced()
	end

	-- A looping tween (repeatCount -1) is skipped entirely with reduced motion,
	-- leaving the property where it is; a one-shot tween jumps to its goal.
	function group.Tween(
		_self: Group,
		instance: Instance,
		seconds: number,
		style: Enum.EasingStyle,
		direction: Enum.EasingDirection,
		goal: { [string]: any },
		repeatCount: number?,
		reverses: boolean?,
		delaySeconds: number?
	): Tween?
		if group.reduced() or seconds <= 0 then
			if repeatCount == nil or repeatCount >= 0 then
				apply(instance, goal)
			end
			return nil
		end
		local tween = TweenService:Create(
			instance,
			TweenInfo.new(seconds, style, direction, repeatCount or 0, reverses == true, delaySeconds or 0),
			goal
		)
		table.insert(group.tweens, tween)
		-- Finished one-shots leave the list; looping tweens stay until Stop.
		local connection: RBXScriptConnection
		connection = tween.Completed:Connect(function()
			connection:Disconnect()
			local index = table.find(group.tweens, tween)
			if index then
				table.remove(group.tweens, index)
			end
		end)
		tween:Play()
		return tween
	end

	-- Loop bodies wait with task.wait between beats; none of them runs per frame.
	function group.Loop(_self: Group, callback: () -> ())
		if group.reduced() then
			return
		end
		table.insert(group.threads, task.spawn(callback))
	end

	function group.Stop(_self: Group)
		local tweens, threads = group.tweens, group.threads
		group.tweens, group.threads = {}, {}
		for _, tween in tweens do
			tween:Cancel()
		end
		for _, thread in threads do
			if coroutine.status(thread) ~= "dead" then
				task.cancel(thread)
			end
		end
	end

	return group
end

return table.freeze(ShopMotion)
