local config = { HUD = { DAY_TRANSITION_FADE_IN_SECONDS=.36, DAY_TRANSITION_TICK_SECONDS=.24, DAY_TRANSITION_HOLD_SECONDS=3.2, DAY_TRANSITION_FADE_OUT_SECONDS=.55, DAY_TRANSITION_RAID_GRACE_SECONDS=.35, DAY_TRANSITION_ENTRY_SCALE=.9,DAY_TRANSITION_EXIT_SCALE=1.1,DAY_TRANSITION_NUMBER_TICK_SCALE=1.2 } }
local function load(source,env)
	local fn=assert(loadstring(source))
	setfenv(fn,setmetatable(env or {},{__index=getfenv()}))
	return fn()
end
local rules=load(durationSource,{game={GetService=function()return {Shared={Config={GameConfig="Config"}}}end},require=function()return config end})
assert(math.abs(rules.GetDuration(2,3)-4.35)<.00001,"ordinary next-day duration")
assert(math.abs(rules.GetDuration(2,6)-5.07)<.00001,"rescue bonuses must finish counting before raid")
assert(math.abs(rules.GetDuration(1,1)-4.11)<.00001,"initial Day1 has no count ticks")
local hud=load(hudSource)
assert(not hud.ShouldShowGeneratorUI(nil,false,false),"initial replication must not flash UI")
assert(not hud.ShouldShowGeneratorUI(false,false,false),"hidden construction UI")
assert(not hud.ShouldShowGeneratorUI(true,true,false),"camera cinematic hides UI")
assert(not hud.ShouldShowGeneratorUI(true,false,true),"camera return hides UI")
assert(hud.ShouldShowGeneratorUI(true,false,false),"ready generator shows UI")
local now,cancelled,cinematic=0,false,false
local deadline=4.35
local env={Workspace={GetServerTimeNow=function()return now end},DayCycle={GetPresentationEndsAt=function()return deadline end},GameConfig=config,CONFIG={STATE_POLL_INTERVAL_SECONDS=.1},RunState={IsCinematicActive=function()return cinematic end},isRaidCancelled=function()return cancelled end,task={wait=function(dt) now+=dt;if now>8 then cinematic=false end end}}
local wait=load(waitSource.."\nreturn waitForDayPresentation",env)
assert(wait(1) and now+.000001>=4.7,"raid started before day animation plus replication grace")
now=0;cancelled=true
assert(not wait(1) and now==0,"cancelled raid should not wait or start")
now=0;cancelled=false;cinematic=true
assert(wait(1) and now>=8,"existing cinematic must finish before recurring raid")
now=20;cinematic=false
assert(wait(1) and now==20,"completed day must not add another delay")
local function checkRenderer(startTime,deadline,previousDay,currentDay,opening)
	local time=startTime
	local completion=nil
	local transitions=0
	local renderEnv={
		GameConfig=config,DayTransitionRules=rules,openingDayOneRunningRevision=if opening then 1 else 0,openingDayOneRevision=1,
		workspace={GetAttribute=function()return deadline end,GetServerTimeNow=function()return time end},
		dayTransitionGeneration=1,dayTransitionTargetDay=currentDay,dayTransitionDesktopScale=1,
		dayTransition={Visible=false},dayTransitionValue={},dayTransitionKicker={TextColor3=0},dayTransitionValueColor=0,dayTransitionScale={},dayTransitionValueScale={},
		Enum={EasingStyle={Back=1,Quad=2},EasingDirection={Out=1,In=2},PlaybackState={Completed=1}},
		updateDayTransitionCopy=function()end,applyDayTransitionTransparency=function()end,
		playDayTransitionTween=function(duration)transitions+=1;time+=duration;return 1 end,
		playDayNumberTween=function(duration)time+=duration or config.HUD.DAY_TRANSITION_TICK_SECONDS;return 1 end,
		localPlayer={SetAttribute=function(_,key,value)if key=='doneAt' then completion=value end end},
		OPENING_UI={DAY_ONE_COMPLETED_AT_ATTRIBUTE_NAME='doneAt',DAY_ONE_COMPLETED_REVISION_ATTRIBUTE_NAME='revision',DAY_COUNTER_DELAY_SECONDS=1},
		task={wait=function(duration)time+=duration end,delay=function()end},
	}
	renderEnv.cancelDayTransition=function()renderEnv.dayTransition.Visible=false end
	load(rendererSource.."\nreturn runDayTransition",renderEnv)(previousDay,1)
	assert(not renderEnv.dayTransition.Visible,'announcement must finish hidden')
	return time,completion,transitions
end
local finished=checkRenderer(0,4.35,2,3,false)
assert(math.abs(finished-4.35)<.00001,'ordinary animation must finish by its deadline')
finished=checkRenderer(4.1,4.35,2,3,false)
assert(finished<=4.350001,'late cinematic release must shorten entrance and ticks, not only hold')
local expired,_,expiredTweens=checkRenderer(6,4.35,2,3,false)
assert(expired==6 and expiredTweens==0,'expired announcement must not replay over a raid')
finished=checkRenderer(4.9,5.07,2,6,false)
assert(finished<=5.070001,'late rescue bonus must skip elapsed count ticks')
local openingFinished,openingCompleted=checkRenderer(0,0,1,1,true)
assert(math.abs(openingFinished-4.11)<.00001 and openingCompleted==openingFinished,'Day1 must retain actual local completion')
print("PASS 17 day-before-raid, actual client animation and generator UI cases")
