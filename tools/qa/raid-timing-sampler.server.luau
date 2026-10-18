-- Compact I19 sampler for execute_luau (SERVER). Reads replicated attributes only.
local Players = game:GetService("Players")
local CS = game:GetService("CollectionService")
local W = workspace
local marker = W.GameMap.GeneratorMarker
if _G.I19 then _G.I19.running = false end
local probe = { running = true, rows = {}, last = nil, t0 = W:GetServerTimeNow() }
_G.I19 = probe
local function n(i, k) local v = i:GetAttribute(k) return if type(v) == "number" then v else nil end
local function row()
	local now = W:GetServerTimeNow()
	local d1 = n(W, "OpeningDayOneStartedAt")
	local live = 0
	for _, e in CS:GetTagged("Enemy") do
		local h = e:IsA("Model") and e:FindFirstChildOfClass("Humanoid")
		if h and h.Health > 0 and e:GetAttribute("EnemyDead") ~= true then live += 1 end
	end
	local p = Players:GetPlayers()[1]
	local hum = p and p.Character and p.Character:FindFirstChildOfClass("Humanoid")
	return {
		t = math.floor((now - probe.t0) * 10) / 10,
		d1 = if d1 and d1 > 0 then math.floor((now - d1) * 10) / 10 else -1,
		ph = tostring(W:GetAttribute("RunOpeningPhase")),
		day = n(W, "CurrentDay"),
		lvl = n(marker, "Level"),
		fuel = n(marker, "FuelPercent") and math.floor(n(marker, "FuelPercent") * 100) / 100,
		chg = n(marker, "RechargePercent"),
		on = marker:GetAttribute("IsActive") == true,
		cin = W:GetAttribute("RaidCinematicActive") == true,
		raid = tostring(W:GetAttribute("RaidState")),
		wave = n(W, "RaidWave"),
		live = live,
		blk = W:GetAttribute("GeneratorFuelBlocked") == true,
		o2 = p and n(p, "Oxygen"),
		hp = hum and math.floor(hum.Health),
	}
end
local function key(r)
	return table.concat({ r.ph, tostring(r.day), tostring(r.lvl), tostring(r.on), tostring(r.cin), r.raid, tostring(r.wave), tostring(r.live), tostring(r.blk), tostring((r.o2 or 1) <= 0), tostring((r.hp or 1) <= 0) }, "|")
end
task.spawn(function()
	while probe.running and #probe.rows < 3000 do
		local ok, r = pcall(row)
		if ok then
			local k = key(r)
			r.edge = k ~= probe.last
			probe.last = k
			table.insert(probe.rows, r)
			-- Print state changes, and every second once raid enemies are live, so the
			-- data survives Stop (execute_luau's _G is lost with the play session).
			if r.edge or (r.live > 0 and r.d1 > 0) then
				print(string.format("[I19] d1=%.1f ph=%s day=%s lvl=%s fuel=%s on=%s cin=%s raid=%s w=%s live=%d blk=%s o2=%s hp=%s", r.d1, r.ph, tostring(r.day), tostring(r.lvl), tostring(r.fuel), tostring(r.on), tostring(r.cin), r.raid, tostring(r.wave), r.live, tostring(r.blk), tostring(r.o2 and math.floor(r.o2)), tostring(r.hp)))
			end
		else
			probe.err = tostring(r)
			break
		end
		task.wait(1)
	end
end)
return "I19 sampler running"
