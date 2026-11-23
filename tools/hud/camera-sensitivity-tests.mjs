import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

// Runs the production CameraSensitivityController against engine doubles: the touch-only
// multiplier on PlayerModule CameraInput.getRotation, setting changes, and failure paths.
const read = (file) => fs.readFileSync(file, 'utf8').replaceAll('\r\n', '\n');

export function runCameraSensitivityTests() {
  const controller = read('src/client/Controllers/CameraSensitivityController.luau').replace('--!strict\n', '');
  assert(controller.includes('HUDConfig.SETTINGS.KEYS.CAMERA_SENSITIVITY'), 'Controller reads the shared setting key');
  // Only the production SETTINGS table: the rest of FoundationConfig needs engine types.
  const settings = read('src/shared/Config/FoundationConfig.luau').match(/\n\tSETTINGS = (table\.freeze\(\{[\s\S]*?\n\t\}\)),/);
  assert(settings, 'Missing FoundationConfig.SETTINGS table');
  const fixture = `--!strict
local checks = 0
local function expect(value: boolean, message: string): ()
  assert(value, message)
  checks += 1
end
local function near(actual: number, expected: number, message: string): ()
  expect(math.abs(actual - expected) < 1e-6, message .. " (" .. tostring(actual) .. ")")
end
local function signal(): any
  local callbacks = {}
  return {
    Connect = function(_self: any, callback: (...any) -> ()): any
      table.insert(callbacks, callback)
      return { Disconnect = function(): () end }
    end,
    Fire = function(_self: any, ...: any): ()
      for _, callback in callbacks do callback(...) end
    end,
  }
end
local vectorMeta: any = {}
local Vector2: any = {}
function Vector2.new(x: number, y: number): any
  return setmetatable({ X = x, Y = y, __type = "Vector2" }, vectorMeta)
end
vectorMeta.__mul = function(a: any, b: any): any
  return Vector2.new(a.X * b, a.Y * b)
end
local function typeof(value: any): string
  return if type(value) == "table" and rawget(value, "__type") then value.__type else type(value)
end
local Enum: any = {
  UserInputType = { Touch = "Touch", MouseMovement = "MouseMovement", Gamepad1 = "Gamepad1", Keyboard = "Keyboard" },
  PreferredInput = { Touch = "PreferTouch", KeyboardAndMouse = "PreferKeyboardAndMouse" },
}
local FoundationConfig = { SETTINGS = ${settings[1]} }
local warnings = 0
local function warn(...: any): ()
  warnings += 1
end

-- One fresh world per scenario: the controller keeps module state.
local function world(options: any): any
  local state: any = { settings = { CameraSensitivity = 0.8 }, lastInput = options.lastInput, preferred = options.preferred }
  local Changed = signal()
  local PlayerSettingsClient = {
    Get = function(name: string): any return state.settings[name] end,
    Changed = Changed,
  }
  local UserInputService: any = { LastInputTypeChanged = signal(), PreferredInput = options.preferred }
  function UserInputService:GetLastInputType(): any
    return state.lastInput
  end
  local calls = {}
  local cameraInput: any = {
    getRotation = function(...: any): any
      table.insert(calls, { ... })
      return options.rotation or Vector2.new(10, 4)
    end,
  }
  if options.frozen then table.freeze(cameraInput) end
  local function node(children: any, value: any?): any
    return {
      __value = value,
      WaitForChild = function(_self: any, name: string, _timeout: number?): any return children[name] end,
      IsA = function(_self: any, class: string): boolean return class == "ModuleScript" and value ~= nil end,
    }
  end
  local cameraInputModule = node({}, cameraInput)
  local playerScripts = if options.missing then nil else node({
    PlayerModule = node({ CameraModule = node({ CameraInput = cameraInputModule }) }),
  })
  local localPlayer = node({ PlayerScripts = playerScripts })
  local services: any = {
    Players = { LocalPlayer = localPlayer },
    ReplicatedStorage = {
      Shared = {
        Config = { FoundationConfig = FoundationConfig, HUDConfig = { SETTINGS = { KEYS = { CAMERA_SENSITIVITY = "CameraSensitivity" } } } },
        Modules = { PlayerSettingsClient = PlayerSettingsClient },
      },
    },
    UserInputService = UserInputService,
  }
  local game = { GetService = function(_self: any, name: string): any return services[name] end }
  local function require(target: any): any
    if type(target) == "table" and rawget(target, "__value") ~= nil then return target.__value end
    return target
  end
  local CameraSensitivityController = (function(): any
${controller}
  end)()
  state.controller = CameraSensitivityController
  state.cameraInput = cameraInput
  state.calls = calls
  state.changed = Changed
  state.input = UserInputService
  return state
end

-- Touch: the rotation is scaled by the saved 0.8 default; arguments pass through.
local touch = world({ lastInput = Enum.UserInputType.Touch })
touch.controller.Init()
touch.controller.Start()
expect(warnings == 0, "A wrap on the default PlayerModule does not warn")
local rotation = touch.cameraInput.getRotation(0.016, true)
near(rotation.X, 8, "Touch rotation X scales by 0.8")
near(rotation.Y, 3.2, "Touch rotation Y scales by 0.8")
expect(touch.calls[1][1] == 0.016 and touch.calls[1][2] == true, "getRotation arguments pass through")
touch.settings.CameraSensitivity = 2
touch.changed:Fire("CameraSensitivity", 2)
near(touch.cameraInput.getRotation(0.016).X, 20, "A changed setting applies at once (live slider preview)")
touch.settings.CameraSensitivity = 0.2
touch.changed:Fire("MusicVolume", 0.5)
near(touch.cameraInput.getRotation(0.016).X, 20, "Unrelated settings leave the multiplier")
touch.changed:Fire("CameraSensitivity", 0.2)
near(touch.cameraInput.getRotation(0.016).X, 2, "Minimum sensitivity slows the camera to 0.2")
-- PC and gamepad keep Roblox's speed.
touch.input.LastInputTypeChanged:Fire(Enum.UserInputType.MouseMovement)
near(touch.cameraInput.getRotation(0.016).X, 10, "Mouse rotation is unscaled")
touch.input.LastInputTypeChanged:Fire(Enum.UserInputType.Gamepad1)
near(touch.cameraInput.getRotation(0.016).X, 10, "Gamepad rotation is unscaled")
touch.input.LastInputTypeChanged:Fire(Enum.UserInputType.Touch)
near(touch.cameraInput.getRotation(0.016).X, 2, "Touch again scales again")
for _, bad in { 0 / 0, math.huge, "1.5" } do
  touch.settings.CameraSensitivity = bad
  touch.changed:Fire("CameraSensitivity", bad)
  near(touch.cameraInput.getRotation(0.016).X, 10, "A bad setting value falls back to Roblox's speed")
end
touch.settings.CameraSensitivity = 9
touch.changed:Fire("CameraSensitivity", 9)
near(touch.cameraInput.getRotation(0.016).X, 20, "An out-of-range value clamps to 2")
local wrappedOnce = touch.cameraInput.getRotation
expect(touch.controller.Wrap(touch.cameraInput) and touch.cameraInput.getRotation == wrappedOnce, "Wrap is idempotent")

-- A desktop starts unscaled; PreferredInput Touch counts before the first touch arrives.
local desktop = world({ lastInput = Enum.UserInputType.MouseMovement, preferred = Enum.PreferredInput.KeyboardAndMouse })
desktop.controller.Init()
desktop.controller.Start()
near(desktop.cameraInput.getRotation(0.016).X, 10, "Desktop starts unscaled")
local phone = world({ lastInput = Enum.UserInputType.Keyboard, preferred = Enum.PreferredInput.Touch })
phone.controller.Init()
phone.controller.Start()
near(phone.cameraInput.getRotation(0.016).X, 8, "A touch-preferred device starts scaled")

-- Non-Vector2 results pass through untouched.
local odd = world({ lastInput = Enum.UserInputType.Touch, rotation = "not a vector" })
odd.controller.Init()
odd.controller.Start()
expect(odd.cameraInput.getRotation(0.016) == "not a vector", "Unknown return types pass through")

-- Failure paths warn once and never error.
local missing = world({ lastInput = Enum.UserInputType.Touch, missing = true })
missing.controller.Init()
missing.controller.Start()
expect(warnings == 1, "A missing PlayerModule warns once")
local frozen = world({ lastInput = Enum.UserInputType.Touch, frozen = true })
frozen.controller.Init()
frozen.controller.Start()
expect(warnings == 2, "A read-only CameraInput warns once")
near(frozen.cameraInput.getRotation(0.016).X, 10, "A failed wrap leaves the camera alone")
print("PASS " .. checks .. " camera sensitivity assertions")
`;
  const output = path.resolve('tmp/hud-step9/camera-sensitivity-tests.luau');
  fs.mkdirSync(path.dirname(output), { recursive: true });
  fs.writeFileSync(output, fixture);
  const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
  process.stdout.write(result.stdout ?? '');
  process.stderr.write(result.stderr ?? '');
  if (result.error) throw result.error;
  assert.equal(result.status, 0, 'Production camera-sensitivity behavior');
  return Number(result.stdout.match(/PASS (\d+)/)?.[1] ?? 0);
}

if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve('tools/hud/camera-sensitivity-tests.mjs')) runCameraSensitivityTests();
