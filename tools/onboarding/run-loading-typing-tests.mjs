import fs from "node:fs";
import path from "node:path";
import { spawnSync } from "node:child_process";

const source = fs.readFileSync(process.argv[2] ?? "src/loading/LoadingScreen.luau", "utf8");
const config = fs.readFileSync("src/shared/Config/GameConfig.luau", "utf8");
const helperStart = source.indexOf("local function playTypingSound()");
const helperEnd = source.indexOf("type LoadingScreenProps", helperStart);
// Normalize CRLF so the effect boundary matches on Windows and other hosts.
const normalized = source.replaceAll("\r\n", "\n");
const start = normalized.indexOf("\tReact.useEffect(function()\n\t\tlocal cancelled = false\n\t\tlocal typingThread");
const end = normalized.indexOf("\n\tReact.useEffect(function()", start + 1);
if (helperStart < 0 || helperEnd < 0 || start < 0 || end < 0) throw Error("Missing loading typing source boundary");
const fields = ["HEADER_ENTRY_SECONDS", "READY_TIMING_SCALE", "READY_CHARACTER_BATCH_SIZE", "SPACE_CHARACTER_SECONDS", "CHARACTER_SECONDS", "PUNCTUATION_PAUSE_SECONDS", "LINE_PAUSE_SECONDS", "FINAL_HOLD_SECONDS"];
const loadingConfig = config.slice(config.indexOf("\t\tLOADING_SCREEN = {"));
const settings = fields.map(name => {
  const match = loadingConfig.match(new RegExp(`\\b${name} = ([^,\\r\\n]+),`));
  if (!match) throw Error(`Missing loading config ${name}`);
  return `${name} = ${match[1]}`;
}).join(",\n");

const body = `--!strict
-- Executes the production sound helpers and typing effect with sound/task boundary doubles.
local checks = 0
local function expect(value, message)
 checks += 1
 assert(value, message)
end
local now = 0
local sound
local candidate
local soundFolder = {FindFirstChild = function() return candidate end}
local SoundService = {FindFirstChild = function() return soundFolder end}
local AUDIO = {FOLDER_NAME = "General", TYPE_SOUND_NAME = "typeSound"}
local typingSound = nil
local function newSound()
 local result = {Parent = soundFolder, Looped = true, TimePosition = 0.5, IsPlaying = false, plays = 0, collisions = 0, finishesAt = 0}
 function result:IsA(class) return class == "Sound" end
 function result:Play()
  if self.IsPlaying then self.collisions += 1 end
  self.plays += 1
  self.IsPlaying = true
  self.finishesAt = now + 0.04
 end
 function result:Stop()
  self.IsPlaying = false
  self.TimePosition = 0
 end
 return result
end
${source.slice(helperStart, helperEnd)}
sound = newSound(); candidate = sound
playTypingSound()
expect(sound.plays == 1 and sound.IsPlaying, "Idle sound must play immediately")
expect(not sound.Looped and sound.TimePosition == 0, "Typing must play the authored sound as a one-shot from its start")
sound.TimePosition = 0.02
playTypingSound(); playTypingSound()
expect(sound.plays == 1 and sound.collisions == 0, "Characters must not retrigger an in-flight typing one-shot")
expect(sound.TimePosition == 0.02, "A skipped character must not reset active audio")
sound.IsPlaying = false
playTypingSound()
expect(sound.plays == 2 and sound.TimePosition == 0, "The next character after audio ends must start a new one-shot")
sound.Parent = nil
local replacement = newSound(); candidate = replacement
playTypingSound()
expect(replacement.plays == 1 and sound.plays == 2, "Destroyed cached sounds must reacquire the replacement template")
replacement.Parent = nil; candidate = nil
expect(pcall(playTypingSound), "Missing sound must not interrupt text")
candidate = {IsA = function() return false end}
expect(pcall(playTypingSound), "A non-Sound template must not interrupt text")

local CONFIG = {${settings}}
local LINES = {"AB C"}
local LINE_CHARACTERS = {{"A", "B", " ", "C"}}
local TOTAL_CHARACTER_COUNT = 4
local readyRef = {current = false}
local reducedMotionRef = {current = false}
local activeText, progress, completedCount, sequenceComplete = "", 0, 0, false
local function setActiveIndex(_) end
local function setActiveText(value) activeText = value end
local function setProgress(value) progress = value end
local function setCompletedCount(value) completedCount = value end
local function setSequenceComplete(value) sequenceComplete = value end
local typingThread
local task = {}
function task.wait(seconds) return coroutine.yield(seconds) end
function task.spawn(callback)
 typingThread = coroutine.create(callback)
 local ok, waitSeconds = coroutine.resume(typingThread)
 assert(ok, waitSeconds)
 return typingThread
end
function task.cancel(thread) coroutine.close(thread) end
local function cancelThread(threadToCancel)
 if coroutine.status(threadToCancel) ~= "dead" and coroutine.running() ~= threadToCancel then
  task.cancel(threadToCancel)
 end
end
local sequenceEffect
local React = {useEffect = function(callback) sequenceEffect = callback end}
${normalized.slice(start, end)}
local function startSequence(ready, reduced)
 now = 0; typingSound = nil; sound = newSound(); candidate = sound
 readyRef.current = ready; reducedMotionRef.current = reduced
 activeText = ""; progress = 0; completedCount = 0; sequenceComplete = false
 return sequenceEffect()
end
local function advance(seconds)
 now += seconds
 if sound.IsPlaying and now >= sound.finishesAt then sound.IsPlaying = false end
 local ok, waitSeconds = coroutine.resume(typingThread)
 assert(ok, waitSeconds)
 return waitSeconds
end
local cleanup = startSequence(false, false)
local nextWait = advance(CONFIG.HEADER_ENTRY_SECONDS)
expect(activeText == "A" and sound.plays == 1, "Normal typing must show and sound the first character")
nextWait = advance(nextWait)
expect(activeText == "AB" and sound.plays == 1, "Normal text must keep advancing while the first sound finishes")
while coroutine.status(typingThread) ~= "dead" do nextWait = advance(nextWait) end
expect(sequenceComplete and progress == 1 and completedCount == 1, "Audio gating must preserve sequence completion")
expect(sound.plays == 1 and sound.collisions == 0, "Rapid normal typing must keep one sound active")
cleanup()

cleanup = startSequence(true, false)
advance(CONFIG.HEADER_ENTRY_SECONDS * CONFIG.READY_TIMING_SCALE)
expect(activeText == "AB" and sound.plays == 1 and sound.collisions == 0, "Ready batches must emit one audible sound and preserve two-character text cadence")
cleanup()
expect(not sound.IsPlaying, "Unmount must stop the currently playing typing sound")
expect(coroutine.status(typingThread) == "dead", "Unmount must cancel the typing worker")
local playsBefore = sound.plays
expect(not coroutine.resume(typingThread) and sound.plays == playsBefore, "Cancelled workers must not restart audio")
cleanup()
expect(not sound.IsPlaying, "Repeated cleanup must remain safe")

cleanup = startSequence(false, true)
nextWait = advance(0)
while coroutine.status(typingThread) ~= "dead" do nextWait = advance(nextWait) end
expect(sequenceComplete and progress == 1 and sound.plays == 0, "Reduced motion must finish text silently")
cleanup()
print("PASS", checks, "loading typing audio checks")
`;
const directory = "tmp/loading-typing";
fs.mkdirSync(directory, { recursive: true });
const output = path.join(directory, "tests.luau");
fs.writeFileSync(output, body);
const executable = process.env.LUAU_EXECUTABLE ?? "tmp/class-integration/luau-cli/luau.exe";
const result = spawnSync(executable, [output], { encoding: "utf8" });
process.stdout.write(result.stdout ?? "");
process.stderr.write(result.stderr ?? "");
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
