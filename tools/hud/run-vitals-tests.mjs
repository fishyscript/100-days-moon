import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { settingsConfigFixture } from './settings-config-fixture.mjs';

// Execute the complete production view using the same engine doubles as the
// hotbar harness. Keep this fixture here so step 3 needs only one new test file.
const sources = Object.fromEntries(Object.entries({
  HUDVitals: 'src/client/UI/HUD/HUDVitals.luau',
  HUDMotion: 'src/client/UI/HUD/HUDMotion.luau',
  HUDConfig: 'src/shared/Config/HUDConfig.luau',
}).map(([name, file]) => [name, fs.readFileSync(file, 'utf8')]));
const gameConfig = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8');
function configTable(name) {
  const start = gameConfig.indexOf(`\t${name} = {`);
  if (start < 0) throw new Error(`Missing GameConfig.${name}`);
  const open = gameConfig.indexOf('{', start);
  let depth = 0;
  for (let index = open; index < gameConfig.length; index++) {
    if (gameConfig[index] === '{') depth++;
    if (gameConfig[index] === '}' && --depth === 0) return gameConfig.slice(open, index + 1);
  }
  throw new Error(`Unclosed GameConfig.${name}`);
}
const quote = (value) => `[====[${value}]====]`;
const hotbarFixture = fs.readFileSync('tools/hud/hotbar-tests.luau', 'utf8');
const prefixEnd = hotbarFixture.indexOf('local localPlayer = Instance.new("Player")');
if (prefixEnd < 0) throw new Error('Missing hotbar engine-double fixture boundary');
const prefix = hotbarFixture.slice(0, prefixEnd)
  .replace('-- LOAD_PRODUCTION_SOURCES', Object.entries(sources).map(([name, source]) => `sources.${name} = ${quote(source)}`).join('\n'))
  .replace('-- LOAD_PRODUCTION_LOADOUT', [
    ...['LOADOUT', 'HUNGER', 'OXYGEN'].map((name) => `GameConfig.${name} = ${configTable(name)}`),
    settingsConfigFixture(),
  ].join('\n'));
const fixture = String.raw`
local colors: any = {}
local function color3(r: number, g: number, b: number): any
  return setmetatable({ R = r, G = g, B = b }, { __index = colors })
end
function colors:Lerp(other: any, alpha: number): any
  return color3(self.R + (other.R - self.R) * alpha, self.G + (other.G - self.G) * alpha, self.B + (other.B - self.B) * alpha)
end
local Color3 = {
  new = color3,
  fromRGB = function(r: number, g: number, b: number): any
    return color3(r / 255, g / 255, b / 255)
  end,
}
local localPlayer = Instance.new("Player")
localPlayer:SetAttribute("ReducedHudMotion", true)
localPlayer.CharacterAdded = makeSignal()
localPlayer.CharacterRemoving = makeSignal()
local environment: any = setmetatable({
  TweenInfo = TweenInfo,
  Instance = Instance,
  Vector2 = Vector2,
  UDim = UDim,
  UDim2 = UDim2,
  Color3 = Color3,
  Enum = Enum,
  task = task,
  game = {
    GetService = function(_self: any, name: string): any
      if name == "TweenService" then return TweenService end
      if name == "Players" then
        return { LocalPlayer = localPlayer }
      end
      if name == "ReplicatedStorage" then
        return { Shared = { Config = { HUDConfig = "HUDConfig", GameConfig = "GameConfig" } } }
      end
      error("Unexpected service in event-driven vitals: " .. name)
    end,
  },
}, { __index = getfenv() })
local modules: any = { GameConfig = GameConfig }
local function moduleToken(name: string): any
  return setmetatable({ _path = name }, {
    __index = function(_self: any, key: string): any
      return moduleToken(key)
    end,
  })
end
environment.script = moduleToken("script")
environment.require = function(token: any): any
  local name = if type(token) == "string" then token else token._path
  if modules[name] then
    return modules[name]
  end
  local loaded, message = loadstring(sources[name], "@" .. name)
  assert(loaded, message)
  setfenv(loaded, environment)
  local result = loaded()
  modules[name] = result
  return result
end
local HUDConfig = environment.require("HUDConfig")
local HUDVitals = environment.require("HUDVitals")
local CONFIG = HUDConfig.VITALS
local lowColor = Color3.fromRGB(CONFIG.LOW_COLOR.R, CONFIG.LOW_COLOR.G, CONFIG.LOW_COLOR.B)
local function close(actual: number, expected: number, message: string): ()
  expect(math.abs(actual - expected) < 0.000001, message .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function sameColor(actual: any, expected: any, message: string): ()
  close(actual.R, expected.R, message .. " red")
  close(actual.G, expected.G, message .. " green")
  close(actual.B, expected.B, message .. " blue")
end
local function sameUDim2(actual: any, expected: any, message: string): ()
  close(actual.X.Scale, expected.X.Scale, message .. " X scale")
  close(actual.X.Offset, expected.X.Offset, message .. " X offset")
  close(actual.Y.Scale, expected.Y.Scale, message .. " Y scale")
  close(actual.Y.Offset, expected.Y.Offset, message .. " Y offset")
end
local authored: { [any]: any } = {}
local function fill(holder: any, width: number, offset: number): any
  local object = child(holder, "Frame", "Fill")
  object.Size = UDim2.new(width, offset, 0.81, 12)
  object.Position = UDim2.new(if holder.Name == "OxygenH" then 0.501 else 0.5, 9, 0.905, -3)
  object.AnchorPoint = vector2(0.5, 1)
  object.BackgroundColor3 = Color3.fromRGB(221, 231, 241)
  object.BackgroundTransparency = 0.3
  authored[object] = {
    size = object.Size,
    position = object.Position,
    anchor = object.AnchorPoint,
    color = object.BackgroundColor3,
    isLow = object:GetAttribute(CONFIG.IS_LOW_ATTRIBUTE),
  }
  return object
end
local function makeBars(parent: any): any
  local bars = Instance.new("Frame")
  bars.Name = "Bars"
  child(bars, "UIListLayout", "UIListLayout")
  for _, name in { "HealthH", "HungerH", "OxygenH" } do
    local holder = child(bars, "Frame", name)
    child(holder, "ImageLabel", "Back").ImageColor3 = Color3.fromRGB(42, 52, 62)
    fill(holder, if name == "OxygenH" then 0.951 else 0.81, if name == "OxygenH" then 20 else 8)
    child(holder, "ImageLabel", "Icon")
    if name == "OxygenH" then
      child(holder, "TextLabel", "SlotNumberT").Text = "100"
    end
  end
  bars.Parent = parent
  return bars
end
local function makeRoot(): any
  local main = Instance.new("Frame")
  main.Name = "Main"
  makeBars(main)
  return main
end
local function getFill(main: any, vital: string): any
  return main:FindFirstChild("Bars"):FindFirstChild(vital .. "H"):FindFirstChild("Fill")
end
local function getNumber(main: any): any
  return main:FindFirstChild("Bars"):FindFirstChild("OxygenH"):FindFirstChild("SlotNumberT")
end
local root: any = nil
local groupVisible = true
local registered: { [any]: string } = {}
local registrationCount = 0
local Controller: any = { Changed = makeSignal() }
function Controller.GetRoot(): any
  return root
end
function Controller.IsGroupVisible(group: string): boolean
  expect(group == "vitals", "Vitals requested an unrelated group")
  return groupVisible
end
function Controller.RegisterPiece(group: string, piece: any): () -> ()
  expect(group == "vitals", "Bars must register in the vitals group")
  expect(root ~= nil and piece.Parent == root and piece.Name == "Bars", "Register only current Main.Bars")
  registered[piece] = group
  registrationCount += 1
  piece.Visible = groupVisible
  return function(): ()
    registered[piece] = nil
    piece.Visible = false
  end
end
local function changeRoot(nextRoot: any): ()
  root = nextRoot
  Controller.Changed:Fire()
  advance(0)
end
local function setValue(attribute: string, value: any): ()
  localPlayer:SetAttribute(attribute, value)
  advance(0)
end
local function makeHumanoid(character: any, health: number, maximum: number): any
  local humanoid = Instance.new("Humanoid")
  humanoid.Health = health
  humanoid.MaxHealth = maximum
  humanoid.HealthChanged = makeSignal()
  humanoid.Parent = character
  return humanoid
end
local function setHealth(humanoid: any, value: number): ()
  humanoid.Health = value
  humanoid.HealthChanged:Fire(value)
  advance(0)
end
local function changeCharacter(character: any): ()
  if localPlayer.Character then
    localPlayer.CharacterRemoving:Fire(localPlayer.Character)
  end
  localPlayer.Character = character
  if character then
    localPlayer.CharacterAdded:Fire(character)
  end
  advance(0)
end
local function expectRatio(main: any, vital: string, ratio: number): ()
  local object = getFill(main, vital)
  local captured = authored[object]
  if vital == "Oxygen" then
    close(object.Size.X.Scale, captured.size.X.Scale * ratio, vital .. " width scale")
    close(object.Size.X.Offset, captured.size.X.Offset * ratio, vital .. " width offset")
    close(object.Size.Y.Scale, captured.size.Y.Scale, vital .. " height scale unchanged")
    close(object.Size.Y.Offset, captured.size.Y.Offset, vital .. " height offset unchanged")
    close(object.Position.X.Scale - object.Size.X.Scale * object.AnchorPoint.X,
      captured.position.X.Scale - captured.size.X.Scale * captured.anchor.X, "Oxygen fixed left scale")
    close(object.Position.X.Offset - object.Size.X.Offset * object.AnchorPoint.X,
      captured.position.X.Offset - captured.size.X.Offset * captured.anchor.X, "Oxygen fixed left offset")
    close(object.Position.Y.Scale, captured.position.Y.Scale, "Oxygen Y scale unchanged")
    close(object.Position.Y.Offset, captured.position.Y.Offset, "Oxygen Y offset unchanged")
  else
    close(object.Size.Y.Scale, captured.size.Y.Scale * ratio, vital .. " height scale")
    close(object.Size.Y.Offset, captured.size.Y.Offset * ratio, vital .. " height offset")
    close(object.Size.X.Scale, captured.size.X.Scale, vital .. " width scale unchanged")
    close(object.Size.X.Offset, captured.size.X.Offset, vital .. " width offset unchanged")
    sameUDim2(object.Position, captured.position, vital .. " bottom position unchanged")
  end
  expect(object.AnchorPoint == captured.anchor, vital .. " authored anchor replaced")
  close(object.BackgroundTransparency, 0.3, vital .. " authored transparency changed")
end
local function expectLow(main: any, vital: string, low: boolean): ()
  local object = getFill(main, vital)
  expect(object:GetAttribute(CONFIG.IS_LOW_ATTRIBUTE) == low, vital .. " isLow mismatch")
  local expected = if low then authored[object].color:Lerp(lowColor, CONFIG.LOW_TINT_ALPHA) else authored[object].color
  sameColor(object.BackgroundColor3, expected, vital .. " low tint")
end
local function expectRestored(object: any): ()
  local captured = authored[object]
  sameUDim2(object.Size, captured.size, "Unbound size restored")
  sameUDim2(object.Position, captured.position, "Unbound position restored")
  expect(object.AnchorPoint == captured.anchor, "Unbound authored anchor restored")
  sameColor(object.BackgroundColor3, captured.color, "Unbound authored color restored")
  expect(object:GetAttribute(CONFIG.IS_LOW_ATTRIBUTE) == captured.isLow, "Unbound low-state attribute restored")
end
local function deferRemovingSignals(main: any): ()
  local signal = main.DescendantRemoving
  local fire = signal.Fire
  signal.Fire = function(_self: any, instance: any): ()
    task.defer(function(): ()
      fire(signal, instance)
    end)
  end
end

local stop = HUDVitals.Start(Controller)
expect(type(stop) == "function", "Start must return cleanup")
expect(registrationCount == 0, "Missing root must not register")
local first = makeRoot()
changeRoot(first)
expect(registered[first:FindFirstChild("Bars")] == "vitals", "Late root not registered")
for _, vital in { "Health", "Hunger", "Oxygen" } do
  expectRatio(first, vital, 1)
  expectLow(first, vital, false)
end
setValue("MaxHunger", 100)
setValue("Hunger", 60)
expectRatio(first, "Hunger", 0.6)
setValue("MaxOxygen", 160)
setValue("Oxygen", 120.9)
expectRatio(first, "Oxygen", 120.9 / 160)
expect(getNumber(first).Text == "120", "Oxygen number must floor the raw upgraded-tank value")
local character = Instance.new("Model")
local humanoid = makeHumanoid(character, 80, 200)
changeCharacter(character)
expectRatio(first, "Health", 0.4)
setHealth(humanoid, 10)
expectRatio(first, "Health", 0.05)
expectLow(first, "Health", true)

-- The threshold itself is normal; only values strictly below it are low.
setHealth(humanoid, humanoid.MaxHealth * CONFIG.HEALTH_LOW_RATIO)
expectLow(first, "Health", false)
setHealth(humanoid, humanoid.MaxHealth * CONFIG.HEALTH_LOW_RATIO - 0.01)
expectLow(first, "Health", true)
setValue("Hunger", 100 * GameConfig.HUNGER.LOW_WARNING_RATIO)
expectLow(first, "Hunger", false)
setValue("Hunger", 100 * GameConfig.HUNGER.LOW_WARNING_RATIO - 0.01)
expectLow(first, "Hunger", true)
setValue("Oxygen", 160 * GameConfig.OXYGEN.LOW_WARNING_RATIO)
expectLow(first, "Oxygen", false)
setValue("Oxygen", 160 * GameConfig.OXYGEN.LOW_WARNING_RATIO - 0.01)
expectLow(first, "Oxygen", true)
local tinted = getFill(first, "Oxygen").BackgroundColor3
setValue("ReducedHudMotion", true)
advance(5)
sameColor(getFill(first, "Oxygen").BackgroundColor3, tinted, "Low tint must stay steady without step-11 motion")
setValue("Hunger", 90)
setValue("Oxygen", 120)
setHealth(humanoid, 160)
for _, vital in { "Health", "Hunger", "Oxygen" } do
  expectLow(first, vital, false)
end
humanoid.MaxHealth = 400
advance(0)
expectRatio(first, "Health", 0.4)
setValue("MaxHunger", 180)
expectRatio(first, "Hunger", 0.5)
setValue("MaxOxygen", 240)
expectRatio(first, "Oxygen", 0.5)
expect(getNumber(first).Text == "120", "Capacity changes must not turn raw oxygen into a percentage")

-- Invalid replication is full-safe; finite out-of-range values clamp only fills.
for _, value in { -10, 9999 } do
  setHealth(humanoid, value)
  setValue("Hunger", value)
  setValue("Oxygen", value)
  local ratio = if value < 0 then 0 else 1
  for _, vital in { "Health", "Hunger", "Oxygen" } do
    expectRatio(first, vital, ratio)
  end
  expect(getNumber(first).Text == tostring(math.floor(value)), "Finite raw oxygen must not be clamped for text")
end
for _, value in { 0 / 0, math.huge, -math.huge, "invalid" } do
  setValue("Hunger", value)
  setValue("Oxygen", value)
  expectRatio(first, "Hunger", 1)
  expectRatio(first, "Oxygen", 1)
  expectLow(first, "Hunger", false)
  expectLow(first, "Oxygen", false)
  expect(getNumber(first).Text == "240", "Invalid oxygen must fall back to current maximum")
end
setValue("Hunger", nil)
setValue("Oxygen", nil)
expectRatio(first, "Hunger", 1)
expectRatio(first, "Oxygen", 1)
setHealth(humanoid, 0 / 0)
expectRatio(first, "Health", 1)
expectLow(first, "Health", false)
setValue("MaxHunger", nil)
setValue("MaxOxygen", nil)
setValue("Hunger", GameConfig.HUNGER.MAX / 2)
setValue("Oxygen", GameConfig.OXYGEN.MAX / 2)
expectRatio(first, "Hunger", 0.5)
expectRatio(first, "Oxygen", 0.5)
for _, value in { 0 / 0, math.huge, "invalid" } do
  setValue("MaxHunger", value)
  setValue("MaxOxygen", value)
  expectRatio(first, "Hunger", 0.5)
  expectRatio(first, "Oxygen", 0.5)
end
for _, maximum in { 0, -100 } do
  humanoid.MaxHealth = maximum
  setHealth(humanoid, 10)
  setValue("MaxHunger", maximum)
  setValue("MaxOxygen", maximum)
  for _, vital in { "Health", "Hunger", "Oxygen" } do
    expectRatio(first, vital, 1)
    expectLow(first, vital, false)
  end
end
setValue("MaxHunger", 100)
setValue("Hunger", 10)
setValue("MaxOxygen", 100)
setValue("Oxygen", 10)

-- A removed character may still be Player.Character during CharacterRemoving.
localPlayer.CharacterRemoving:Fire(character)
advance(0)
expectRatio(first, "Health", 1)
expect(humanoid.HealthChanged:Count() == 0, "Removed character retains health subscription")
setHealth(humanoid, 1)
expectRatio(first, "Health", 1)
localPlayer.Character = nil
local delayedCharacter = Instance.new("Model")
changeCharacter(delayedCharacter)
expectRatio(first, "Health", 1)
local delayedHumanoid = makeHumanoid(delayedCharacter, 30, 100)
advance(0)
expectRatio(first, "Health", 0.3)
expectLow(first, "Health", false)
delayedHumanoid.Parent = nil
advance(0)
expectRatio(first, "Health", 1)
expect(delayedHumanoid.HealthChanged:Count() == 0, "Removed Humanoid retains health subscription")
local replacementHumanoid = makeHumanoid(delayedCharacter, 10, 100)
advance(0)
expectRatio(first, "Health", 0.1)
expectLow(first, "Health", true)
setHealth(delayedHumanoid, 90)
expectRatio(first, "Health", 0.1)

-- Stage/spectate visibility is delegated to HUDController; no view can revive it.
groupVisible = false
for piece in registered do
  piece.Visible = false
end
Controller.Changed:Fire()
advance(0)
expect(not first:FindFirstChild("Bars").Visible, "View revived a controller-hidden vital group")
setValue("Oxygen", 12)
expect(not first:FindFirstChild("Bars").Visible, "Value update revived a hidden vital group")
groupVisible = true
for piece in registered do
  piece.Visible = true
end
Controller.Changed:Fire()
advance(0)
expect(first:FindFirstChild("Bars").Visible, "Controller visibility must restore the group")

-- Shared artist names in other top-level groups must not cause a vitals rebind.
local beforeUnrelated = registrationCount
local crew = child(first, "Frame", "CrewmatesH")
local unrelatedBars = child(crew, "Frame", "Bars")
local unrelatedHolder = child(unrelatedBars, "Frame", "OxygenH")
child(unrelatedHolder, "Frame", "Fill")
child(unrelatedHolder, "TextLabel", "SlotNumberT")
advance(0)
unrelatedBars.Parent = nil
advance(0)
expect(registrationCount == beforeUnrelated, "Unrelated descendants rebuilt vitals")

-- Replacing a relevant nested artist instance must restore the detached object.
local oldOxygen = getFill(first, "Oxygen")
oldOxygen.Parent = nil
local oxygenHolder = first:FindFirstChild("Bars"):FindFirstChild("OxygenH")
local newOxygen = fill(oxygenHolder, 0.73, 18)
newOxygen.AnchorPoint = vector2(0.25, 1)
authored[newOxygen].anchor = newOxygen.AnchorPoint
advance(0)
expectRestored(oldOxygen)
expectRatio(first, "Oxygen", 0.12)
expectLow(first, "Oxygen", true)
expect(registrationCount == beforeUnrelated + 1, "Relevant replacements must reconcile once")

-- Incomplete artist structures stay unregistered until their missing piece arrives.
local oldBars = first:FindFirstChild("Bars")
oldBars.Parent = nil
advance(0)
expect(registered[oldBars] == nil, "Detached Bars remained registered")
local partial = makeBars(nil)
local delayedNumber = partial:FindFirstChild("OxygenH"):FindFirstChild("SlotNumberT")
delayedNumber.Parent = nil
partial.Parent = first
advance(0)
expect(registered[partial] == nil, "Incomplete vital hierarchy must not register")
delayedNumber.Parent = partial:FindFirstChild("OxygenH")
advance(0)
expect(registered[partial] == "vitals", "Late required label did not reconcile")
expectRatio(first, "Oxygen", 0.12)

-- Queue work on the old root, replace it, then flush: stale work must be harmless.
local oldHealth = getFill(first, "Health")
local oldHunger = getFill(first, "Hunger")
local oldNumber = getNumber(first)
oldNumber.Parent = nil
local second = makeRoot()
changeRoot(second)
expectRestored(oldHealth)
expectRestored(oldHunger)
expect(oldNumber.Text == "100", "Root replacement must restore authored number text")
expect(registered[partial] == nil, "Old root group remained registered")
expect(first.DescendantAdded:Count() == 0 and first.DescendantRemoving:Count() == 0, "Old root listeners leaked")
expectRatio(second, "Health", 0.1)
expectRatio(second, "Hunger", 0.1)
expectRatio(second, "Oxygen", 0.12)
expect(getNumber(second).Text == "12", "Replacement root did not receive latest oxygen")

-- Deferred engine signals can run after Parent is already nil. Removal alone
-- must unbind stale controls, even with no replacement/add event to rescue it.
deferRemovingSignals(second)
local detachedFill = getFill(second, "Health")
local detachedFillParent = detachedFill.Parent
detachedFill.Parent = nil
advance(0)
expect(registered[second:FindFirstChild("Bars")] == nil, "Deferred detached Fill removal left Bars registered")
expectRestored(detachedFill)
detachedFill.Parent = detachedFillParent
advance(0)
expectRatio(second, "Health", 0.1)
local detachedHolder = second:FindFirstChild("Bars"):FindFirstChild("HungerH")
local detachedHolderParent = detachedHolder.Parent
detachedHolder.Parent = nil
advance(0)
expect(registered[second:FindFirstChild("Bars")] == nil, "Deferred detached holder removal left Bars registered")
expectRestored(detachedHolder:FindFirstChild("Fill"))
detachedHolder.Parent = detachedHolderParent
advance(0)
expectRatio(second, "Hunger", 0.1)
local detachedBars = second:FindFirstChild("Bars")
detachedBars.Parent = nil
advance(0)
expect(registered[detachedBars] == nil, "Deferred detached Bars removal left stale group registered")
expectRestored(detachedBars:FindFirstChild("OxygenH"):FindFirstChild("Fill"))
detachedBars.Parent = second
advance(0)
expect(registered[detachedBars] == "vitals", "Restored Bars did not bind after deferred removal")
expectRatio(second, "Oxygen", 0.12)
changeRoot(nil)
expect(registered[detachedBars] == nil, "Root removal must unregister Bars")
expectRestored(getFill(second, "Oxygen"))
expect(second.DescendantAdded:Count() == 0 and second.DescendantRemoving:Count() == 0, "Root removal leaked structure listeners")
changeRoot(second)
expect(registered[detachedBars] == "vitals", "Returned root must register again")
expectRatio(second, "Health", 0.1)
expectRatio(second, "Hunger", 0.1)
expectRatio(second, "Oxygen", 0.12)

local secondHealth = getFill(second, "Health")
local secondHunger = getFill(second, "Hunger")
local secondOxygen = getFill(second, "Oxygen")
local secondNumber = getNumber(second)
local secondBars = second:FindFirstChild("Bars")
-- Pulse loops are native repeating tweens, and fill/flash use independent channels.
setValue("ReducedHudMotion", false)
local function activePulse(instance: any): any
  for index = #TweenService.created, 1, -1 do
    local tween = TweenService.created[index]
    if tween.instance == instance and not tween.cancelled and tween.info.RepeatCount == -1 then return tween end
  end
  return nil
end
local hungerPulse = activePulse(secondHunger)
expect(hungerPulse ~= nil and hungerPulse.info.Reverses, "Low tint requires a reversing repeating tween")
expect(hungerPulse.info.Time * 2 == HUDConfig.MOTION.VITAL_LOW.CYCLE_SECONDS, "Low pulse must retain the configured full cycle")
expect(hungerPulse.info.EasingStyle == Enum.EasingStyle.Sine and hungerPulse.info.EasingDirection == Enum.EasingDirection.InOut, "Low pulse easing mismatch")
setValue("Hunger", 15)
expectRatio(second, "Hunger", 0.1)
expect(activePulse(secondHunger) == hungerPulse, "Fill changes must not restart or cancel a disjoint tint pulse")
setHealth(replacementHumanoid, 5)
sameColor(secondHealth.BackgroundColor3, Color3.fromRGB(255, 255, 255), "Damage starts the white health flash")
local healthBack = secondHealth.Parent:FindFirstChild(CONFIG.BACK_NAME)
sameColor(healthBack.ImageColor3, Color3.fromRGB(255, 255, 255), "Even a tiny low-health fill must flash the entire Back square white")
advance(HUDConfig.MOTION.HEALTH_FLASH.DURATION)
sameColor(healthBack.ImageColor3, Color3.fromRGB(42, 52, 62), "Health square flash must restore exact authored Back color")
expect(activePulse(secondHealth) ~= nil, "Health flash must resume the low pulse")
advance(HUDConfig.MOTION.VITAL_FILL.DURATION)
expectRatio(second, "Hunger", 0.15)
expectRatio(second, "Health", 0.05)
setValue("Hunger", 17)
localPlayer:SetAttribute("ReducedHudMotion", true)
expectRatio(second, "Hunger", 0.17)
expectLow(second, "Hunger", true)
local hungerIcon = secondHunger.Parent:FindFirstChild(CONFIG.ICON_NAME)
expect(hungerIcon:FindFirstChild(HUDConfig.MOTION.SCALE_NAME).Scale == 1, "Reduced motion must settle low icon scale at one")
expect(activePulse(secondHunger) == nil, "Reduced motion must stop an in-flight repeating pulse")
setValue("ReducedHudMotion", false)
expect(activePulse(secondHunger) ~= nil, "Turning motion back on must resume the low pulse")
local beforeCleanup = registrationCount
secondNumber.Parent = nil
localPlayer:SetAttribute("Oxygen", 4)
stop()
advance(0)
expectRestored(secondHealth)
expectRestored(secondHunger)
expectRestored(secondOxygen)
expect(hungerIcon:FindFirstChild(HUDConfig.MOTION.SCALE_NAME) == nil, "Cleanup leaked low icon runtime scale")
expect(activePulse(secondHunger) == nil, "Cleanup leaked a repeating pulse")
expect(secondNumber.Text == "100", "Cleanup must restore authored oxygen text")
expect(registered[secondBars] == nil and not secondBars.Visible, "Cleanup left Bars registered or visible")
expect(registrationCount == beforeCleanup, "Queued work rebound after cleanup")
localPlayer:SetAttribute("Oxygen", 99)
setHealth(replacementHumanoid, 99)
Controller.Changed:Fire()
advance(0)
expectRestored(secondOxygen)
expectRestored(secondHealth)
expect(registrationCount == beforeCleanup, "Signals mutated cleaned-up view")
local liveConnections = Controller.Changed:Count()
for _, object in allInstances do
  for _, value in object._props do
    if type(value) == "table" and value.connections then
      liveConnections += value:Count()
    end
  end
  for _, signal in object._propertySignals do
    liveConnections += signal:Count()
  end
  for _, signal in object._attributeSignals do
    liveConnections += signal:Count()
  end
end
expect(liveConnections == 0, "Cleanup leaked " .. tostring(liveConnections) .. " event connections")
`;
// The existing survival harness extracts these owners too. Exercise their real
// bodies with the disabled production flags to preserve legacy integration.
const legacySource = fs.readFileSync('src/client/Controllers/VitalsHUDController.luau', 'utf8');
function legacyFunction(name) {
  const start = legacySource.indexOf(`local function ${name}(`);
  if (start < 0) throw new Error(`Missing legacy vitals function ${name}`);
  const tail = legacySource.slice(start);
  const end = tail.search(/^end\r?$/m);
  if (end < 0) throw new Error(`Unclosed legacy vitals function ${name}`);
  return tail.slice(0, end + 3);
}
const legacyFixture = String.raw`
do
  local attrs: any = {
    Oxygen = 100, MaxOxygen = 100, Hunger = 100, MaxHunger = 100,
    RunParticipant = true, IsAlive = true, ActiveRunId = "fixture-run", FixtureOxygenTier = 0,
  }
  local world: any = {
    RunState = "Active",
    [GameConfig.RUN_OPENING.ATTRIBUTES.PHASE] = GameConfig.RUN_OPENING.PHASES.NORMAL_RUN,
    [GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME] = false,
  }
  local localPlayer = {
    GetAttribute = function(_self: any, name: string): any
      return attrs[name]
    end,
    SetAttribute = function(_self: any, name: string, value: any): ()
      attrs[name] = value
    end,
  }
  local workspace = {
    GetAttribute = function(_self: any, name: string): any
      return world[name]
    end,
    GetServerTimeNow = function(): number
      return 0
    end,
  }
  local game = { JobId = "fixture-job" }
  local RunOpeningPresentationRules = {
    ShouldShowOperationalHud = function(phase: string?, powered: boolean): boolean
      return phase == "NormalRun" or phase == "RestoreGenerator" or (phase == nil and powered)
    end,
  }
  local generatorMarker = {
    GetAttribute = function(): boolean
      return true
    end,
  }
  local OXYGEN_UPGRADE_HINT_CONFIG = GameConfig.OXYGEN.UPGRADE_HINT
  local OXYGEN_TIER_ATTRIBUTE_NAME = "FixtureOxygenTier"
  local STORAGE_ITEM_ATTRIBUTE_NAME = "HotbarSlot" .. tostring(GameConfig.LOADOUT.STORAGE_SLOT) .. "ItemType"
  local UpgradeCatalog = {
    IsStorageItem = function(itemType: string): boolean
      return itemType == "LunarBraceletT1"
    end,
  }
  local oxygenHintRunId: string? = nil
  local oxygenHintPreviousValue: number? = nil
  local oxygenHintPreviousMaximum: number? = nil
  -- The source-mapping suite checks copy/kind/lifetime; this owner suite checks delivery.
  local replacementHints: { boolean } = {}
  local HUDNotificationSources = {
    OxygenHint = function(hasBracelet: boolean): boolean return hasBracelet end,
    Publish = function(hasBracelet: boolean): () table.insert(replacementHints, hasBracelet) end,
  }
  local status = { Visible = true }
  local openingFade = { SetAlpha = function(_alpha: number): () end }
  local openingRevealActive, openingRevealed, openingRevealEndsAt = false, false, 0
  local oxygenCaption: any = { Text = "OXYGEN" }
  local oxygenMeter: any = { leftFill = {}, rightFill = {} }
  local oxygenIcon: any, oxygenTrack: any = {}, {}
  local LUNAR_STYLE = { WARNING = "warning", ICE = "ice", CYAN = "cyan", TRACK = "track" }
  local OXYGEN_WARNING_CONFIG = { DEPLETED_TEXT = "OXYGEN DEPLETED", LOW_TEXT = "LOW OXYGEN" }
  local oxygenWarningActive, oxygenPulseElapsed = false, 0
  local audioPlaying = false
  local meterUpdates, pulses = 0, 0
  local function updateOxygenMeter(...: any): ()
    meterUpdates += 1
  end
  local function shouldAnimateMeters(): boolean
    return true
  end
  local function updateOxygenPulse(_dt: number): ()
    pulses += 1
  end
  local function setOxygenWarningSoundPlaying(playing: boolean): ()
    audioPlaying = playing
  end
  local function numberAttribute(name: string, fallback: number): number
    local value = attrs[name]
    return if type(value) == "number" and value == value then value else fallback
  end
  local hungerWarning = { Visible = false }
  local hungerWarningLevel, hungerWarningRevision = 0, 0
  local hungerWarningVisible, hungerWarningStarving = false, false
  local hungerMeter: any, hungerValue: any = {}, {}
  local function setMeterRatio(...: any): () end
  local showCalls = 0
  local VisualSystem = {
    SetHungerWarning = function(warning: any, visible: boolean, _starving: boolean): ()
      warning.Visible = visible
      if visible then
        showCalls += 1
      end
    end,
  }
  local timers: { () -> () } = {}
  local task = {
    delay = function(_seconds: number, callback: () -> ()): ()
      table.insert(timers, callback)
    end,
  }
  local function cancelStatusPositionTween(): () end
  local function updateStatusPosition(...: any): () end
  local VisorController = { IsLocalVisorClosed = function(): boolean return false end }
-- LOAD_LEGACY_FUNCTIONS
  expect(not HUDConfig.LEGACY_ENABLED.VITALS and not HUDConfig.LEGACY_ENABLED.HUNGER_BANNER,
    "Production flags must disable old vitals and hunger banner")
  updateOxygen(false)
  expect(attrs[OXYGEN_UPGRADE_HINT_CONFIG.REVISION_ATTRIBUTE_NAME] == nil, "Initial oxygen snapshot published a hint")
  attrs.Oxygen = 0
  updateOxygen(false)
  expect(audioPlaying, "Depleted oxygen sound must remain enabled")
  expect(attrs[OXYGEN_UPGRADE_HINT_CONFIG.REVISION_ATTRIBUTE_NAME] == 1, "Downward crossing must publish oxygen hint revision")
  expect(attrs[OXYGEN_UPGRADE_HINT_CONFIG.TEXT_ATTRIBUTE_NAME] == OXYGEN_UPGRADE_HINT_CONFIG.BRACELET_FIRST_TEXT,
    "Oxygen hint must still publish storage-bracelet-first copy")
  expect(#replacementHints == 1 and replacementHints[1] == false, "Bracelet-first hint must reach notifications once")
  expect(not oxygenWarningActive and pulses == 0, "Disabled legacy warning must not start its pulse")
  expect(oxygenCaption.Text == "OXYGEN", "Disabled legacy caption must not show depleted copy")
  attrs.Oxygen = 100
  updateOxygen(false)
  expect(not audioPlaying, "Recovered oxygen must stop warning audio")
  expect(meterUpdates == 3, "Legacy meter bindings remain operational")
  attrs.ActiveRunId = "next-fixture-run"
  attrs[STORAGE_ITEM_ATTRIBUTE_NAME] = "LunarBraceletT1"
  updateOxygen(false)
  attrs.Oxygen = 24
  updateOxygen(false)
  expect(audioPlaying and oxygenCaption.Text == "OXYGEN", "Low oxygen keeps audio without legacy caption")
  expect(attrs[OXYGEN_UPGRADE_HINT_CONFIG.REVISION_ATTRIBUTE_NAME] == 2, "New run must publish its hint revision")
  expect(attrs[OXYGEN_UPGRADE_HINT_CONFIG.TEXT_ATTRIBUTE_NAME] == OXYGEN_UPGRADE_HINT_CONFIG.UPGRADE_TEXT,
    "Bracelet owner must still receive tank-upgrade hint")
  expect(#replacementHints == 2 and replacementHints[2] == true, "New run's tank upgrade hint must reach notifications once")
  for _, phase in { "Blackout", "CollectPickaxes", "FirstContact", "RestoreGenerator", "NormalRun" } do
    world[GameConfig.RUN_OPENING.ATTRIBUTES.PHASE] = phase
    status.Visible = true
    updateOpeningPresentation()
    expect(not status.Visible, "Legacy Status was shown at " .. phase)
  end
  expect(not openingRevealActive and not openingRevealed, "Disabled Status must not start reveal")
  world[GameConfig.RUN_OPENING.ATTRIBUTES.PHASE] = nil
  status.Visible = true
  updateOpeningPresentation()
  expect(not status.Visible, "Powered fallback must not show legacy Status")
  world[GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME] = true
  status.Visible = true
  updateOpeningPresentation()
  expect(not status.Visible, "Cinematic must keep legacy Status hidden")
  world[GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME] = false
  world[GameConfig.RUN_OPENING.ATTRIBUTES.PHASE] = "Blackout"
  attrs.Hunger = 10
  updateHunger(false)
  expect(hungerWarningLevel == 0 and hungerWarningRevision == 0, "Hidden phase must not consume hunger crossing")
  world[GameConfig.RUN_OPENING.ATTRIBUTES.PHASE] = "RestoreGenerator"
  updateOpeningPresentation()
  expect(hungerWarningLevel == 1 and hungerWarningRevision == 1, "RestoreGenerator must still arm hunger crossing")
  expect(not hungerWarning.Visible and not hungerWarningVisible and showCalls == 0, "Hunger crossing must not show banner")
  updateHunger(false)
  expect(hungerWarningRevision == 1, "Same hunger level must not retrigger")
  attrs.Hunger = 0
  updateHunger(false)
  expect(hungerWarningLevel == 2 and hungerWarningStarving and hungerWarningRevision == 2, "Starving crossing must stay tracked")
  attrs.Hunger = 100
  updateHunger(false)
  expect(hungerWarningLevel == 0, "Recovery must rearm hunger warning")
  attrs.Hunger = 10
  updateHunger(false)
  expect(hungerWarningLevel == 1 and hungerWarningRevision == 3, "Rearmed crossing must still be tracked")
  expect(showCalls == 0 and not hungerWarning.Visible, "Disabled hunger banner must remain hidden throughout")
  for _, callback in timers do
    callback()
  end
  expect(not hungerWarningVisible and not hungerWarning.Visible, "Warning timers must not re-show banner")
end
print("PASS " .. tostring(assertions) .. " HUD vitals checks")
`.replace('-- LOAD_LEGACY_FUNCTIONS', [
  'updateOxygenUpgradeHint', 'updateOxygen', 'dismissHungerWarning', 'updateHunger', 'updateOpeningPresentation',
].map(legacyFunction).join('\n'));
const output = path.resolve('tmp/hud/vitals-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, prefix + fixture + legacyFixture);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
if (result.error) process.stderr.write(`${result.error.message}\n`);
process.exitCode = result.status ?? 1;
