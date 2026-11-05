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
const sources = {
  AmbienceConfig: read('src/shared/Config/AmbienceConfig.luau'),
  VitalsState: region(vitals, 'local cuePreviousValue', '\nlocal function numberAttribute(', 'vitals cue state'),
  VitalsCues: region(vitals, 'local function oxygenCuesAllowed(', '\nfunction VitalsHUDController.Init(', 'vitals cues'),
  GeneratorState: region(generator, 'local humSound: Sound? = nil', '\nlocal function isFinite(', 'generator state'),
  GeneratorLogic: region(generator, 'local function setHumActive(', '\nlocal function startAmbience(', 'generator logic'),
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
expect(AmbienceConfig.OXYGEN.LOW_NOTICE_RATIO == 0.3, "Oxygen Low shows at 30% (release list item 7)")
expect(AmbienceConfig.GENERATOR.LOW_FUEL_PERCENT <= 20, "Low fuel never starts above the restart charge")
expect(#AmbienceConfig.RAID_STATES == 4, "Raid grade states resolve from GameConfig")

-- Vitals: the oxygen refill cue and the critical-oxygen notification.
do
  local attrs: any = { Oxygen = 45, MaxOxygen = 45, RunParticipant = true, IsAlive = true, IsInsideShield = false }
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

  -- Oxygen Low at 30% of 45 (13.5): once per drain, re-armed above 35% (15.75).
  expect(count("oxygen-low") == 0, "No low notice above 30%")
  attrs.IsInsideShield = false
  attrs.Oxygen = 14
  update()
  expect(count("oxygen-low") == 0, "Still above 30%")
  attrs.Oxygen = 13
  update()
  expect(count("oxygen-low") == 1, "Draining through 30% shows Oxygen Low")
  attrs.Oxygen = 12
  update()
  attrs.Oxygen = 13.6
  update()
  attrs.Oxygen = 13
  update()
  expect(count("oxygen-low") == 1, "Bobbing around 30% doesn't repeat it")
  attrs.Oxygen = 16
  update()
  attrs.Oxygen = 13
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
