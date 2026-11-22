// Offline checks for the ambience cue logic: the oxygen refill cue and the critical-oxygen
// notification in VitalsHUDController, and the generator hum and low-fuel notification in
// GeneratorAmbienceController. The production functions are extracted from source and
// run against engine doubles with a fake clock, so hydration guards, hysteresis and
// repeats are exercised without Studio.
//
//   node tools/ambience/run-ambience-tests.mjs
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const read = (file) => fs.readFileSync(file, 'utf8').replaceAll('\r\n', '\n');
const quote = (value) => `[====[${value}]====]`;
function region(source, start, end, label) {
  const first = source.indexOf(start);
  const last = source.indexOf(end, first + start.length);
  if (first < 0 || last < 0) throw new Error(`Missing production region ${label}`);
  return source.slice(first, last);
}

const vitals = read('src/client/Controllers/VitalsHUDController.luau');
const generator = read('src/client/Controllers/GeneratorAmbienceController.luau');
const gameConfig = read('src/shared/Config/GameConfig.luau');
const sources = {
  AmbienceConfig: read('src/shared/Config/AmbienceConfig.luau'),
  // The flat AUDIO.GENERATOR_AMBIENCE table, so the slow-map checks use the real waits.
  GeneratorAmbienceConfig: `return ${region(gameConfig, 'GENERATOR_AMBIENCE = {', '\n\t\t},', 'generator ambience config').slice('GENERATOR_AMBIENCE = '.length)}\n}`,
  VitalsState: region(vitals, 'local cuePreviousValue', '\nlocal function numberAttribute(', 'vitals cue state'),
  VitalsCues: region(vitals, 'local function oxygenCuesAllowed(', '\nfunction VitalsHUDController.Init(', 'vitals cues'),
  GeneratorState: region(generator, 'local humSound: Sound? = nil', '\nlocal function isFinite(', 'generator state'),
  GeneratorSource: region(generator, 'local function waitForSound(', '\nlocal function createHum(', 'generator source'),
  GeneratorHum: region(generator, 'local function createHum(', '\nlocal function setHumActive(', 'generator hum'),
  GeneratorLogic: region(generator, 'local function setHumActive(', '\nlocal function startAmbience(', 'generator logic'),
  GeneratorStart: region(generator, 'local function startAmbience(', '\nfunction GeneratorAmbienceController.Init(', 'generator start'),
};

const fixture = String.raw`
local sources: any = {}
-- LOAD_PRODUCTION_SOURCES
local assertions = 0
local function expect(condition: boolean, message: string): ()
  assertions += 1
  if not condition then
    error("FAIL " .. message, 2)
  end
end

local host = getfenv(1)
local function loadSource(source: string, env: any): any
  local chunk = assert(loadstring(source))
  setfenv(chunk, setmetatable(env, { __index = host }))
  return chunk()
end

-- Engine doubles.
local EnumProxy = setmetatable({}, {
  __index = function(_, group: string): any
    return setmetatable({}, { __index = function(_, item: string): string return group .. "." .. item end })
  end,
})
local Color3 = { fromRGB = function(r: number, g: number, b: number): any return { r, g, b } end }
local now = 0
local scheduled: { { at: number, run: () -> () } } = {}
local fakeTask = {
  delay = function(seconds: number, run: () -> ()): ()
    table.insert(scheduled, { at = now + seconds, run = run })
  end,
}
local fakeOs = { clock = function(): number return now end }
local function advance(seconds: number): ()
  local target = now + seconds
  while true do
    local index, due = nil, nil
    for i, entry in scheduled do
      if entry.at <= target and (due == nil or entry.at < due.at) then
        index, due = i, entry
      end
    end
    if index == nil then
      break
    end
    table.remove(scheduled, index)
    now = math.max(now, due.at)
    due.run()
  end
  now = target
end
local function attributeHolder(values: any): any
  return {
    GetAttribute = function(_self: any, name: string): any return values[name] end,
    GetAttributeChangedSignal = function(): any
      return { Connect = function(): any return { Disconnect = function() end } end }
    end,
  }
end
local played: { string } = {}
local SoundCues = {
  play = function(name: string): any table.insert(played, name) return {} end,
  playAt = function(name: string, _target: any): any table.insert(played, name) return {} end,
}
-- Notifications are recorded by key, next to the sound cues.
local HUDNotificationSources = {
  Publish = function(message: any): () table.insert(played, message.key) end,
  OxygenLow = function(): any return { key = "oxygen-low" } end,
  OxygenCritical = function(): any return { key = "oxygen-critical" } end,
  GeneratorLowFuel = function(): any return { key = "generator-low-fuel" } end,
}
local function count(name: string): number
  local total = 0
  for _, entry in played do
    if entry == name then
      total += 1
    end
  end
  return total
end

local GameConfigStub = {
  RAIDS = {
    GAME_MAP_NAME = "GameMap",
    STATES = { WARNING = "Warning", DROPPING = "Dropping", ACTIVE = "Active", INTERMISSION = "Intermission" },
  },
}
local AmbienceConfig = loadSource(sources.AmbienceConfig, {
  script = { Parent = { GameConfig = GameConfigStub } },
  require = function(module: any): any return module end,
  Color3 = Color3,
  Enum = EnumProxy,
})
expect(AmbienceConfig.OXYGEN.CRITICAL_RATIO < 0.25, "Critical oxygen sits below the low warning")
expect(AmbienceConfig.OXYGEN.LOW_NOTICE_RATIO == 0.35, "Oxygen Low shows at 35% (TromsDev feedback, 2026-11-10)")
expect(AmbienceConfig.GENERATOR.LOW_FUEL_PERCENT <= 20, "Low fuel never starts above the restart charge")
expect(#AmbienceConfig.RAID_STATES == 4, "Raid grade states resolve from GameConfig")

-- Vitals: the oxygen refill cue and the critical-oxygen notification.
do
  local attrs: any = { Oxygen = 45, MaxOxygen = 45, RunParticipant = true, IsAlive = true, IsInsideShield = false, IsInsideAirZone = false }
  local world: any = { RunState = "Active", RunOpeningPhase = "NormalRun", RaidCinematicActive = false }
  local env: any = {
    localPlayer = attributeHolder(attrs),
    workspace = attributeHolder(world),
    GameConfig = {
      RUN_OPENING = { ATTRIBUTES = { PHASE = "RunOpeningPhase" } },
      RUN = { CINEMATIC_ACTIVE_ATTRIBUTE_NAME = "RaidCinematicActive" },
    },
    RunOpeningPresentationRules = {
      ShouldShowOperationalHud = function(phase: any): boolean return phase == "NormalRun" end,
    },
    SoundCues = SoundCues,
    HUDNotificationSources = HUDNotificationSources,
    OXYGEN_CUES = AmbienceConfig.OXYGEN,
    AIR_ZONE_ATTRIBUTE_NAME = "IsInsideAirZone",
    task = fakeTask,
    os = fakeOs,
  }
  local update = loadSource(sources.VitalsState .. "\n" .. sources.VitalsCues .. "\nreturn updateOxygenCues", env)
  table.clear(played)
  update()
  expect(#played == 0, "The first oxygen snapshot plays nothing")
  attrs.Oxygen = 30
  update()
  attrs.IsInsideShield = true
  attrs.Oxygen = 33.75
  update()
  expect(count("oxygen_refill") == 0, "The refill cue waits for the visor to open")
  advance(AmbienceConfig.OXYGEN.REFILL_DELAY_SECONDS)
  expect(count("oxygen_refill") == 1, "A rise after a fall inside the dome plays the refill cue")
  attrs.Oxygen = 37.5
  update()
  advance(AmbienceConfig.OXYGEN.REFILL_DELAY_SECONDS)
  expect(count("oxygen_refill") == 1, "A continuing refill plays the cue once")
  attrs.Oxygen = 30
  update()
  attrs.Oxygen = 33.75
  update()
  advance(AmbienceConfig.OXYGEN.REFILL_DELAY_SECONDS)
  expect(count("oxygen_refill") == 1, "Refill cues respect their minimum interval")
  advance(5)
  attrs.Oxygen = 30
  update()
  attrs.Oxygen = 33.75
  update()
  advance(AmbienceConfig.OXYGEN.REFILL_DELAY_SECONDS)
  expect(count("oxygen_refill") == 2, "A later refill plays again")
  attrs.Oxygen = 30
  update()
  advance(5)
  attrs.Oxygen = 33.75
  update()
  attrs.IsInsideShield = false
  advance(AmbienceConfig.OXYGEN.REFILL_DELAY_SECONDS)
  expect(count("oxygen_refill") == 2, "Leaving the dome before the delay cancels the refill cue")
  attrs.IsInsideShield = true

  attrs.IsAlive = false
  update()
  attrs.Oxygen = 0
  update()
  attrs.IsAlive = true
  update()
  attrs.Oxygen = 45
  update()
  expect(count("oxygen_refill") == 2, "A respawn refill is a snapshot, not a refill cue")

  -- A finished beacon's air zone refills like the dome, so the cue plays there too
  -- (docs/specs/beacon-oxygen-zone.md).
  attrs.IsInsideShield = false
  advance(5)
  attrs.Oxygen = 30
  update()
  attrs.IsInsideAirZone = true
  attrs.Oxygen = 33.75
  update()
  advance(AmbienceConfig.OXYGEN.REFILL_DELAY_SECONDS)
  expect(count("oxygen_refill") == 3, "A rise after a fall inside a beacon's air zone plays the refill cue")
  advance(5)
  attrs.Oxygen = 30
  update()
  attrs.Oxygen = 33.75
  update()
  attrs.IsInsideAirZone = false
  advance(AmbienceConfig.OXYGEN.REFILL_DELAY_SECONDS)
  expect(count("oxygen_refill") == 3, "Leaving the air zone before the delay cancels the refill cue")
  attrs.Oxygen = 45
  update()
  attrs.IsInsideShield = true

  -- Oxygen Low at 35% of 45 (15.75): once per drain, re-armed above 40% (18).
  expect(count("oxygen-low") == 0, "No low notice above 35%")
  attrs.IsInsideShield = false
  attrs.Oxygen = 16.5
  update()
  expect(count("oxygen-low") == 0, "Still above 35%")
  attrs.Oxygen = 15
  update()
  expect(count("oxygen-low") == 1, "Draining through 35% shows Oxygen Low")
  attrs.Oxygen = 14
  update()
  attrs.Oxygen = 15.9
  update()
  attrs.Oxygen = 15
  update()
  expect(count("oxygen-low") == 1, "Bobbing around 35% doesn't repeat it")
  attrs.Oxygen = 18.5
  update()
  attrs.Oxygen = 15
  update()
  expect(count("oxygen-low") == 2, "Refilling past the hysteresis re-arms it")

  attrs.Oxygen = 10
  update()
  attrs.Oxygen = 4
  update()
  expect(count("oxygen-critical") == 1, "Draining through the critical ratio plays at once")
  advance(AmbienceConfig.OXYGEN.CRITICAL_REPEAT_SECONDS)
  expect(count("oxygen-critical") == 2, "Critical oxygen repeats")
  attrs.Oxygen = 5.4
  update()
  advance(AmbienceConfig.OXYGEN.CRITICAL_REPEAT_SECONDS)
  expect(count("oxygen-critical") == 3, "Hysteresis keeps the repeat just above the ratio")
  attrs.Oxygen = 6.5
  update()
  advance(AmbienceConfig.OXYGEN.CRITICAL_REPEAT_SECONDS * 3)
  expect(count("oxygen-critical") == 3, "Recovering past the hysteresis stops the repeat")

  world.RunState = "Intermission"
  update()
  attrs.Oxygen = 3
  world.RunState = "Active"
  update()
  expect(count("oxygen-critical") == 3, "A snapshot already critical does not play on hydration")
  expect(count("oxygen-low") == 2, "A snapshot already low does not show Oxygen Low on hydration")
  advance(AmbienceConfig.OXYGEN.CRITICAL_REPEAT_SECONDS)
  expect(count("oxygen-critical") == 4, "A snapshot already critical arms the repeat")
  world.RaidCinematicActive = true
  update()
  advance(AmbienceConfig.OXYGEN.CRITICAL_REPEAT_SECONDS * 3)
  expect(count("oxygen-critical") == 4, "Cinematics silence the critical repeat")
end

-- Generator: hum power state and the low-fuel notification.
do
  local world: any = { RunState = "Active" }
  local function newSound(): any
    return { Volume = 0.6, PlaybackSpeed = 1, playing = false,
      Resume = function(self: any) self.playing = true end,
      Pause = function(self: any) self.playing = false end }
  end
  local TweenService = {
    Create = function(_self: any, instance: any, _info: any, goal: any): any
      local callbacks = {}
      return {
        Completed = { Once = function(_s: any, callback: any) table.insert(callbacks, callback) end },
        Play = function(): ()
          for key, value in goal do
            instance[key] = value
          end
          for _, callback in callbacks do
            callback("PlaybackState.Completed")
          end
        end,
        Cancel = function() end,
      }
    end,
  }
  local anchor = { Parent = {}, IsA = function(_self: any, className: string): boolean return className == "BasePart" end }
  local env: any = {
    Workspace = attributeHolder(world),
    TweenService = TweenService,
    TweenInfo = { new = function(): any return {} end },
    Enum = EnumProxy,
    HUDNotificationSources = HUDNotificationSources,
    FUEL = AmbienceConfig.GENERATOR,
    MAX_FUEL_PERCENT = 100,
    task = fakeTask,
    os = fakeOs,
    isFinite = function(value: number): boolean return value == value and math.abs(value) < math.huge end,
  }
  local api = loadSource(sources.GeneratorState .. "\n" .. sources.GeneratorLogic .. [[
    return {
      bind = bindMarker,
      refresh = refresh,
      setup = function(sound: any, part: any)
        humSound = sound
        humBaseVolume = sound.Volume
        humBaseSpeed = sound.PlaybackSpeed
      end,
    }
  ]], env)
  local sound = newSound()
  api.setup(sound, anchor)
  local markerValues: any = { IsActive = true, FuelPercent = 50 }
  table.clear(played)
  api.bind(attributeHolder(markerValues))
  expect(sound.playing and sound.Volume == 0.6, "An active generator hums at its authored volume on bind")
  expect(#played == 0, "Binding a healthy generator plays nothing")
  markerValues.FuelPercent = 25
  api.refresh(false)
  expect(sound.PlaybackSpeed < 1, "The hum pitch sags as fuel drains")
  markerValues.FuelPercent = 19
  api.refresh(false)
  expect(count("generator-low-fuel") == 1, "Draining below the threshold chirps at once")
  advance(AmbienceConfig.GENERATOR.LOW_FUEL_REPEAT_SECONDS)
  expect(count("generator-low-fuel") == 2, "Low fuel repeats")
  markerValues.FuelPercent = 22
  api.refresh(false)
  advance(AmbienceConfig.GENERATOR.LOW_FUEL_REPEAT_SECONDS)
  expect(count("generator-low-fuel") == 3, "Hysteresis keeps the warning through small refuels")
  markerValues.FuelPercent = 30
  api.refresh(false)
  advance(AmbienceConfig.GENERATOR.LOW_FUEL_REPEAT_SECONDS * 3)
  expect(count("generator-low-fuel") == 3, "Refuelling past the hysteresis stops the warning")
  markerValues.FuelPercent = 10
  api.refresh(false)
  expect(count("generator-low-fuel") == 4, "A second drain chirps again")
  markerValues.FuelPercent = 0
  markerValues.IsActive = false
  api.refresh(false)
  expect(not sound.playing and sound.Volume == 0, "An offline generator fades the hum out and pauses it")
  advance(AmbienceConfig.GENERATOR.LOW_FUEL_REPEAT_SECONDS * 3)
  expect(count("generator-low-fuel") == 4, "An offline generator stops the warning")
  markerValues.FuelPercent = 20
  markerValues.IsActive = true
  api.refresh(false)
  expect(sound.playing and sound.Volume == 0.6, "A restart fades the hum back in")
  expect(count("generator-low-fuel") == 4, "A restart at the restart charge does not chirp")

  local streamed: any = { IsActive = true, FuelPercent = 8 }
  api.bind(attributeHolder(streamed))
  expect(count("generator-low-fuel") == 4, "A snapshot already low does not chirp on bind")
  advance(AmbienceConfig.GENERATOR.LOW_FUEL_REPEAT_SECONDS)
  expect(count("generator-low-fuel") == 5, "A snapshot already low arms the repeat")
  world.RunState = "Won"
  api.refresh(false)
  advance(AmbienceConfig.GENERATOR.LOW_FUEL_REPEAT_SECONDS * 3)
  expect(count("generator-low-fuel") == 5, "The warning stops when the run ends")
end

-- Generator: the real startAmbience against a GameMap whose anchor the server makes after
-- a slow map build (16.7 s in the 2026-11-07 Studio run that lost ambience to a 10 s wait).
do
  local CONFIG = loadSource(sources.GeneratorAmbienceConfig, {})
  expect(CONFIG.ANCHOR_WARNING_SECONDS > 17, "The anchor warning waits past the slowest measured map build")
  expect(CONFIG.ANCHOR_WARNING_SECONDS > CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS, "The anchor warning comes after the marker fallback")

  -- Instance doubles: Parent writes keep children lists and fire ChildAdded/ChildRemoved,
  -- and SetAttribute fires GetAttributeChangedSignal, so subscriptions run for real.
  local function signal(): any
    local handlers: { any } = {}
    return {
      Connect = function(_self: any, handler: any): any
        table.insert(handlers, handler)
        return { Disconnect = function()
          local index = table.find(handlers, handler)
          if index then table.remove(handlers, index) end
        end }
      end,
      Fire = function(_self: any, ...: any): () for _, handler in table.clone(handlers) do handler(...) end end,
      count = function(): number return #handlers end,
    }
  end
  local methods: any = {}
  local function newInstance(className: string, name: string, props: any?): any
    local raw: any = { ClassName = className, Name = name, Archivable = true, children = {}, attrs = {},
      attrSignals = {}, ChildAdded = signal(), ChildRemoved = signal() }
    for key, value in props or {} do raw[key] = value end
    local proxy: any
    proxy = setmetatable({}, {
      __index = function(_, key: string): any return if methods[key] ~= nil then methods[key] else raw[key] end,
      __newindex = function(_, key: string, value: any): ()
        if key ~= "Parent" then raw[key] = value return end
        local old = raw.Parent
        if old == value then return end
        raw.Parent = value
        if old ~= nil then
          table.remove(old.children, table.find(old.children, proxy))
          old.ChildRemoved:Fire(proxy)
        end
        if value ~= nil then
          table.insert(value.children, proxy)
          value.ChildAdded:Fire(proxy)
        end
      end,
    })
    return proxy
  end
  function methods.IsA(self: any, className: string): boolean
    return self.ClassName == className or (className == "BasePart" and self.ClassName == "Part")
  end
  function methods.FindFirstChild(self: any, name: string): any
    for _, child in self.children do if child.Name == name then return child end end
    return nil
  end
  function methods.WaitForChild(self: any, name: string, _timeout: number): any return self:FindFirstChild(name) end
  function methods.GetFullName(self: any): string return self.Name end
  function methods.GetAttribute(self: any, key: string): any return self.attrs[key] end
  function methods.GetAttributeChangedSignal(self: any, key: string): any
    local existing = self.attrSignals[key]
    if existing == nil then
      existing = signal()
      self.attrSignals[key] = existing
    end
    return existing
  end
  function methods.SetAttribute(self: any, key: string, value: any): ()
    self.attrs[key] = value
    local changed = self.attrSignals[key]
    if changed ~= nil then changed:Fire() end
  end
  function methods.Destroy(self: any): () self.Parent = nil; self.destroyed = true end
  function methods.Stop(self: any): () self.playing = false end
  function methods.Resume(self: any): () self.playing = true end
  function methods.Pause(self: any): () self.playing = false end
  function methods.Clone(self: any): any
    return newInstance(self.ClassName, self.Name, { Volume = self.Volume, PlaybackSpeed = self.PlaybackSpeed, SoundId = self.SoundId, playing = false })
  end

  -- Tweens reach their goal only in finishTweens(), so a snap and a fade differ. Completed
  -- fires there too, deferred like Roblox's default: Cancelled for a cancelled tween.
  local tweens: { any } = {}
  local TweenService = {
    Create = function(_self: any, instance: any, _info: any, goal: any): any
      local tween: any = { instance = instance, goal = goal, cancelled = false, finished = false, callbacks = {} }
      tween.Completed = { Once = function(_s: any, callback: any) table.insert(tween.callbacks, callback) end }
      tween.Play = function(): () tween.played = true end
      tween.Cancel = function(): () tween.cancelled = true end
      table.insert(tweens, tween)
      return tween
    end,
  }
  local function finishTweens(): ()
    for _, tween in tweens do
      if not tween.finished and (tween.played or tween.cancelled) then
        tween.finished = true
        if not tween.cancelled then
          for key, value in tween.goal do tween.instance[key] = value end
        end
        local state = if tween.cancelled then "PlaybackState.Cancelled" else "PlaybackState.Completed"
        for _, callback in tween.callbacks do callback(state) end
      end
    end
  end

  local warnings: { string } = {}
  local function warned(fragment: string): number
    local total = 0
    for _, message in warnings do
      if string.find(message, fragment, 1, true) then total += 1 end
    end
    return total
  end
  local MARKER, ANCHOR, HUM = "GeneratorMarker", "GeneratorVisualAnchor", CONFIG.RUNTIME_SOUND_NAME

  -- A fresh controller, Workspace and SoundService per scenario, on a clean clock.
  local function load(withSource: boolean?): any
    table.clear(scheduled)
    table.clear(warnings)
    table.clear(tweens)
    table.clear(played)
    local workspaceDouble = newInstance("Workspace", "Workspace")
    workspaceDouble.attrs.RunState = "Active"
    local soundService = newInstance("SoundService", "SoundService")
    local general = newInstance("Folder", "General")
    general.Parent = soundService
    if withSource ~= false then
      newInstance("Sound", "generatorAmbience", { Volume = 0.6, PlaybackSpeed = 1, SoundId = "rbxassetid://1" }).Parent = general
    end
    local api = loadSource(sources.GeneratorState .. "\n" .. sources.GeneratorSource .. "\n" .. sources.GeneratorHum
      .. "\n" .. sources.GeneratorLogic .. "\n" .. sources.GeneratorStart .. [[
      return { start = startAmbience, hum = function(): any return humSound end }
    ]], {
      Workspace = workspaceDouble,
      SoundService = soundService,
      TweenService = TweenService,
      TweenInfo = { new = function(): any return {} end },
      Enum = EnumProxy,
      HUDNotificationSources = HUDNotificationSources,
      AmbienceConfig = AmbienceConfig,
      GameConfig = GameConfigStub,
      CONFIG = CONFIG,
      GENERAL_AUDIO = { FOLDER_NAME = "General", GENERATOR_AMBIENCE_SOUND_NAME = "generatorAmbience" },
      GENERATOR_VISUALS = { VISUAL_ANCHOR_NAME = ANCHOR },
      FUEL = AmbienceConfig.GENERATOR,
      MAX_FUEL_PERCENT = 100,
      task = fakeTask,
      os = fakeOs,
      warn = function(message: string): () table.insert(warnings, message) end,
      isFinite = function(value: number): boolean return value == value and math.abs(value) < math.huge end,
    })
    return { api = api, workspace = workspaceDouble }
  end
  local function newMap(parent: any, marker: any?, anchor: any?): any
    local map = newInstance("Folder", "GameMap")
    if marker then marker.Parent = map end
    if anchor then anchor.Parent = map end
    map.Parent = parent
    return map
  end
  local function newMarker(active: boolean?, fuel: number?): any
    local marker = newInstance("Part", MARKER)
    marker.attrs.IsActive = active
    marker.attrs.FuelPercent = fuel
    return marker
  end
  local function newAnchor(): any return newInstance("Part", ANCHOR) end

  -- 1. The marker is authored; the anchor comes after the old 10 s wait.
  local ctx = load()
  local marker = newMarker(true, 8)
  local map = newMap(ctx.workspace, marker)
  ctx.api.start()
  expect(ctx.api.hum() == nil, "No hum exists before the anchor does")
  local missingFor = math.max(16.7, AmbienceConfig.GENERATOR.LOW_FUEL_REPEAT_SECONDS)
  expect(missingFor < CONFIG.ANCHOR_WARNING_SECONDS, "The slow-map window ends before the anchor warning")
  advance(missingFor)
  expect(count("generator-low-fuel") == 1, "Low fuel still follows the marker while the anchor is missing")
  expect(#warnings == 0, "Passing the old 10 s wait warns about nothing")
  local chirps = count("generator-low-fuel")
  local anchor = newAnchor()
  anchor.Parent = map
  local hum = anchor:FindFirstChild(HUM)
  expect(hum ~= nil and ctx.api.hum() == hum, "An anchor made after 16.7 s still gets the hum")
  expect(hum.attrs[CONFIG.OWNED_ATTRIBUTE_NAME] == true and hum.Looped == true, "The late hum is the owned looping clone")
  expect(hum.playing and hum.Volume == 0.6 and hum.PlaybackSpeed < 1, "The late hum snaps to the marker's power and fuel")
  expect(#tweens == 0, "A late bind snaps without tweening")
  expect(count("generator-low-fuel") == chirps, "Binding the anchor late does not chirp again")
  advance(CONFIG.ANCHOR_WARNING_SECONDS)
  expect(#warnings == 0, "A bound anchor never warns")

  marker:SetAttribute("IsActive", false)
  finishTweens()
  expect(not hum.playing and hum.Volume == 0, "The late hum follows the marker's power signal")
  marker:SetAttribute("IsActive", true)
  finishTweens()
  expect(hum.playing and hum.Volume == 0.6, "The late hum fades back in")
  marker:SetAttribute("IsActive", false)
  marker:SetAttribute("IsActive", true)
  finishTweens()
  expect(hum.playing and hum.Volume == 0.6, "Power returning mid-fade-out keeps the hum playing")
  chirps = count("generator-low-fuel")
  ctx.workspace:SetAttribute("RunState", "Won")
  advance(AmbienceConfig.GENERATOR.LOW_FUEL_REPEAT_SECONDS * 2)
  expect(count("generator-low-fuel") == chirps, "The RunState signal still ends the low-fuel repeat")
  ctx.workspace:SetAttribute("RunState", "Active")

  -- Streaming the anchor out mid-fade cancels the fade and drops the hum.
  marker:SetAttribute("IsActive", false)
  local fade = tweens[#tweens]
  anchor.Parent = nil
  expect(fade.cancelled, "A streamed-out anchor cancels its running fade")
  expect(hum.destroyed and ctx.api.hum() == nil, "A streamed-out anchor drops its hum")
  marker:SetAttribute("IsActive", true)
  local tweensBefore = #tweens
  local returned = newAnchor()
  returned.Parent = map
  local rebuilt = returned:FindFirstChild(HUM)
  expect(rebuilt ~= nil and rebuilt ~= hum and rebuilt.playing and rebuilt.Volume == 0.6, "A returning anchor hums again")
  expect(#tweens == tweensBefore, "A returning anchor snaps without tweening")
  expect(#returned.children == 1, "The returning anchor holds one hum")
  finishTweens()
  expect(rebuilt.playing, "The cancelled fade never pauses the new hum")

  -- The marker streaming out unsubscribes it; a new one takes over.
  marker.Parent = nil
  expect(marker.attrSignals.IsActive.count() == 0 and marker.attrSignals.FuelPercent.count() == 0, "A removed marker is unsubscribed")
  local nextMarker = newMarker(false, 50)
  nextMarker.Parent = map
  expect(not rebuilt.playing, "A replacement marker drives the hum")

  -- Losing the map drops everything and disconnects; a new map binds again.
  map.Parent = nil
  expect(rebuilt.destroyed and ctx.api.hum() == nil, "Losing the map drops the hum")
  expect(map.ChildAdded.count() == 0 and map.ChildRemoved.count() == 0, "Losing the map disconnects its listeners")
  expect(nextMarker.attrSignals.IsActive.count() == 0, "Losing the map unsubscribes its marker")
  local secondAnchor = newAnchor()
  newMap(ctx.workspace, newMarker(true, 50), secondAnchor)
  expect(ctx.api.hum() ~= nil and ctx.api.hum().Parent == secondAnchor and ctx.api.hum().playing, "A new map gets the hum")

  -- 2. An anchor bound early and streamed out when the warning runs is not "missing".
  ctx = load()
  anchor = newAnchor()
  map = newMap(ctx.workspace, newMarker(true, 50), anchor)
  ctx.api.start()
  advance(CONFIG.ANCHOR_WARNING_SECONDS / 2)
  anchor.Parent = nil
  advance(CONFIG.ANCHOR_WARNING_SECONDS)
  expect(#warnings == 0, "A streamed-out anchor that once bound never warns")

  -- 3. A wrong-class anchor never binds; the late warning says so once and keeps waiting.
  ctx = load()
  map = newMap(ctx.workspace, newMarker(true, 50))
  newInstance("Folder", ANCHOR).Parent = map
  ctx.api.start()
  expect(ctx.api.hum() == nil, "A Folder named like the anchor gets no hum")
  advance(CONFIG.ANCHOR_WARNING_SECONDS)
  expect(#warnings == 1 and warned(ANCHOR) == 1, "A missing anchor warns once, late")
  newAnchor().Parent = map
  expect(ctx.api.hum() ~= nil and ctx.api.hum().playing, "An anchor after the warning still binds")
  advance(CONFIG.ANCHOR_WARNING_SECONDS * 2)
  expect(#warnings == 1, "The anchor warning does not repeat")

  -- 4. No marker: the old always-on fallback after its wait, until a marker binds.
  ctx = load()
  anchor = newAnchor()
  map = newMap(ctx.workspace, nil, anchor)
  ctx.api.start()
  expect(ctx.api.hum() ~= nil and not ctx.api.hum().playing, "Without a marker the hum waits for the fallback")
  advance(CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS)
  expect(warned("hum stays on") == 1 and ctx.api.hum().playing, "A missing marker keeps the old always-on hum")
  anchor.Parent = nil
  anchor.Parent = map
  expect(ctx.api.hum() ~= nil and ctx.api.hum().playing, "The fallback hum survives an anchor round trip")
  marker = newMarker(false, 0)
  marker.Parent = map
  expect(not ctx.api.hum().playing, "A late marker takes over the power state")
  marker.Parent = nil
  anchor.Parent = nil
  anchor.Parent = map
  expect(ctx.api.hum() ~= nil and not ctx.api.hum().playing, "Once a marker has bound, the fallback stays off")
  marker:SetAttribute("IsActive", true)
  marker.Parent = map
  expect(ctx.api.hum().playing, "The returning marker drives the hum")

  -- 5. A bound marker streamed out at the fallback check is not "missing".
  ctx = load()
  marker = newMarker(false, 0)
  map = newMap(ctx.workspace, marker, newAnchor())
  ctx.api.start()
  marker.Parent = nil
  advance(CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS)
  expect(warned("hum stays on") == 0 and not ctx.api.hum().playing, "A marker that once bound never triggers the fallback")

  -- 6. No GameMap at the fallback check: a map without a marker that comes later still hums.
  ctx = load()
  ctx.api.start()
  advance(CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS)
  expect(warned("hum stays on") == 1, "A missing map counts as a missing marker")
  anchor = newAnchor()
  newMap(ctx.workspace, nil, anchor)
  expect(ctx.api.hum() ~= nil and ctx.api.hum().Parent == anchor and ctx.api.hum().playing, "A late map without a marker gets the fallback hum")

  -- 7. No hum source: its own warning only; the anchor still binds, so no anchor warning.
  ctx = load(false)
  map = newMap(ctx.workspace, newMarker(true, 50), newAnchor())
  ctx.api.start()
  advance(CONFIG.ANCHOR_WARNING_SECONDS)
  expect(ctx.api.hum() == nil and #warnings == 1 and warned("generator ambience disabled") == 1, "A missing sound source leaves only its own warning")
end

print("PASS " .. tostring(assertions) .. " ambience cue checks")
`.replace('-- LOAD_PRODUCTION_SOURCES',
  Object.entries(sources).map(([name, source]) => `sources.${name} = ${quote(source)}`).join('\n'));

const output = path.resolve('tmp/ambience/ambience-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, fixture);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
if (result.error) process.stderr.write(`${result.error.message}\n`);
process.exitCode = result.status ?? 1;
