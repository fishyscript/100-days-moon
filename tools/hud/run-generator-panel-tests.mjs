import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';

const read = file => fs.readFileSync(file, 'utf8');
assert.ok(fs.existsSync('src/shared/Modules/GeneratorPanelRules.luau'), 'GeneratorPanelRules must replace controller formatting');
const quote = text => `[====[${text}]====]`;
const code = `
local Rules = assert(loadstring(${quote(read('src/shared/Modules/GeneratorPanelRules.luau'))}))()
local constants = {STARTING_LEVEL=0,FIRST_ACTIVE_LEVEL=1,MAX_FUEL_PERCENT=100}
local checks = 0
local function expect(value, message) checks += 1; assert(value, message) end
local function resolve(level, restarting, fuel, recharge, active)
 return Rules.Resolve(level, restarting, fuel, recharge, active, constants)
end
for _, case in {
 {0,false,99.99,0,false,'Startup','Charge to 100%',99,'White'},
 {3,true,12,99.99,false,'Recharge','Recharge to 100%',99,'White'},
 {3,false,71.5,0,true,'Fuel','Shield Online',72,'Green'},
 {3,false,71.49,0,false,'Fuel','Shield Offline',71,'Red'},
 {0,true,100,100,false,'Recharge','Recharge to 100%',99,'White'},
 {3,false,100,0,true,'Fuel','Shield Online',100,'Green'},
 {0,false,100,0,false,'Startup','Charge to 100%',99,'White'},
 {0,false,50,0,true,'Startup','Charge to 100%',50,'Green'},
} do
 local state=resolve(case[1],case[2],case[3],case[4],case[5])
 expect(state.mode==case[6],'mode precedence')
 expect(state.statusText==case[7],'status precedence')
 expect(state.percent==case[8] and state.percentText==tostring(case[8])..'%','rounding')
 expect(state.fillTone==case[9],'fill color')
 expect(state.active==case[5],'active flag')
 expect(state.ratio==(if case[2] then case[4] else case[3])/100,'unrounded ratio')
end
for _,case in {{-1,-20,0,0},{999,120,99,1},{3.9,0,3,0}} do
 local state=resolve(case[1],false,case[2],0,false)
 expect(state.level==case[3] and state.ratio==case[4],'clamping/floor')
end
for _,invalid in {false,'bad',0/0} do
 local state=resolve(invalid,false,invalid,invalid,false)
 expect(state.level==0 and state.percent==0 and state.ratio==0,'invalid attributes')
end
expect(resolve(3,false,0,99,false).levelText=='Lv 03','two digit level')
expect(resolve(3,true,10,64.9,false).percent==64,'recharge uses recharge attribute')
expect(resolve(nil,false,nil,nil,false).mode=='Startup','missing attributes')
print('PASS '..checks..' generator panel rules checks')
`;
const survival = read('src/client/Controllers/SurvivalHUDController.luau');
function region(source, first, last) {
 const a=source.indexOf(first), b=source.indexOf(last,a+first.length);
 assert.ok(a>=0 && b>a, `Missing controller region ${first}`);
 return source.slice(a,b);
}
assert.ok(!survival.includes('LunarHUDPresentation') && !survival.includes('sourcePanel:Clone()'), 'Retire old template styling');
assert.ok(survival.includes('GeneratorStatusPanel.new(surface)') && survival.includes('HologramReveal.new(surface, panel.Root)'), 'Keep new content in existing reveal');
assert.ok(survival.includes('"Level", "FuelPercent", "RechargePercent", "RestartRequired", "IsActive"'), 'Keep live marker subscriptions');
assert.ok(!survival.includes('WaitForChild("GeneratorPanel")'), 'Missing Studio panel must not block Init');
const config = read('src/shared/Config/GameConfig.luau');
const start = config.indexOf('STYLE = {', config.indexOf('GENERATOR_BILLBOARD = {'));
const open = config.indexOf('{', start);
let end = open, depth = 0;
for (; end < config.length; end++) {
  if (config[end] === '{') depth++;
  if (config[end] === '}' && --depth === 0) break;
}
const harness = read('tools/hud/hotbar-tests.luau').split('local localPlayer = Instance.new("Player")')[0];
const viewCode = harness + `
vectorMeta.__div = function(a,b) return Vector2.new(a.X/b,a.Y/b) end
local Color3={new=function(r,g,b)return {R=r,G=g,B=b}end,fromRGB=function(r,g,b)return {R=r/255,G=g/255,B=b/255}end}
local Font={new=function(id,weight)return {Family=id,Weight=weight}end}
local UDim={new=function(scale,offset)return {Scale=scale,Offset=offset}end}
GameConfig.HUD={GENERATOR_BILLBOARD={STYLE=${config.slice(open, end + 1)}}}
GameConfig.FOUNDATION={TUTORIAL={GUIDANCE_STYLE={COLOR={R=1,G=212/255,B=59/255}},DAY_ONE_LESSONS={PANEL_FLASH_SECONDS=0.25,PANEL_FLASH_REPEATS=2}}}
local player=Instance.new('Player')
local rules=assert(loadstring(${quote(read('src/shared/Modules/GeneratorPanelRules.luau'))}))()
local moduleEnv=setmetatable({Instance=Instance,Vector2=Vector2,UDim2=UDim2,UDim=UDim,Enum=Enum,Font=Font,TweenInfo=TweenInfo,
 game={GetService=function(_,name)
  if name=='Players' then return {LocalPlayer=player} elseif name=='TweenService' then return TweenService
  else return {Shared={Config={GameConfig='config'},Modules={GeneratorPanelRules='rules'}}} end
 end},require=function(name)return if name=='config' then GameConfig else rules end},{__index=getfenv()})
local chunk=assert(loadstring(${quote(read('src/client/UI/GeneratorStatusPanel.luau'))}))
setfenv(chunk,moduleEnv)
local View=chunk()
local host=Instance.new('SurfaceGui')
local panel=View.new(host)
local root=panel.Root
local function find(name)return assert(root:FindFirstChild(name,true),name)end
local function state(level,ratio,mode,active)return {level=level,ratio=ratio,percent=math.floor(ratio*100),mode=mode,active=active}end
panel:Update(state(3,.72,'Fuel',true))
expect(find('Level').Text=='Lv 03' and find('Percent').Text=='72%','value labels')
expect(find('Status').Text=='Shield Online' and find('Mode').Text=='Fuel','copy')
expect(find('Backing').BackgroundTransparency==GameConfig.HUD.GENERATOR_BILLBOARD.STYLE.BACKING_TRANSPARENCY and find('EdgeTop').Image==GameConfig.HUD.GENERATOR_BILLBOARD.STYLE.EDGE_LINE_IMAGE and find('EdgeBottom'),'dark plate with brush edges')
expect(find('FillClip').Size.X.Scale==.72 and #TweenService.created==0,'first render settles')
expect(find('Progress').ClassName=='CanvasGroup' and find('Track').Parent==find('Progress'),'bar clipping rasterized before reveal rotation')
find('Track').AbsoluteSize=Vector2.new(600,38)
local BAR=GameConfig.HUD.GENERATOR_BILLBOARD.STYLE.BAR_SIZE
expect(find('Fill').Size.X.Offset==BAR.X,'full width fill')
find('Track').AbsoluteSize=Vector2.new(300,19)
expect(find('Fill').Size.X.Offset==BAR.X and find('Fill').Size.Y.Offset==BAR.Y,'reveal scale must not shrink the logical fill twice')
for _,case in {{'Startup',false,'Charge to 100%','White'},{'Recharge',false,'Recharge to 100%','White'},{'Fuel',false,'Shield Offline','Red'},{'Fuel',true,'Shield Online','Green'}} do
 panel:Update(state(3,.72,case[1],case[2]))
 expect(find('Status').Text==case[3] and find('Fill').BackgroundColor3==GameConfig.HUD.GENERATOR_BILLBOARD.STYLE[case[4]],'mode colors/copy')
 expect(find('StatusDot').ImageColor3==GameConfig.HUD.GENERATOR_BILLBOARD.STYLE[if case[2] then 'Green' else 'Red'],'dot color')
end
panel:Update(state(4,.8,'Fuel',true))
expect(#TweenService.created==2,'fill and level tweens')
expect(TweenService.created[1].info.Time==.25 and TweenService.created[1].info.EasingStyle==Enum.EasingStyle.Quad,'fill tween timing')
advance(.125)
expect(find('Level'):FindFirstChildOfClass('UIScale').Scale==1.15,'level pop peak')
advance(.125)
expect(find('Level'):FindFirstChildOfClass('UIScale').Scale==1 and find('FillClip').Size.X.Scale==.8,'animation settles')
local count=#TweenService.created
panel:Update(state(4,.8,'Fuel',true))
expect(#TweenService.created==count,'unchanged values do not tween')
panel:Update(state(5,.9,'Fuel',true))
local previousFill=TweenService.created[count+1]
panel:Update(state(6,.4,'Fuel',true))
expect(previousFill.cancelled,'superseded fill cancelled')
player:SetAttribute('ReducedHudMotion',true)
expect(find('FillClip').Size.X.Scale==.4 and find('Level'):FindFirstChildOfClass('UIScale').Scale==1,'live reduced motion settles')
count=#TweenService.created
panel:Update(state(7,.6,'Fuel',true))
expect(#TweenService.created==count and find('FillClip').Size.X.Scale==.6,'reduced motion skips tweens')
player:SetAttribute('ReducedHudMotion',false)
panel:Update(state(8,.7,'Fuel',true))
advance(1)
-- The fuel lesson's payoff flashes the fill in the tutorial colour; a mode change during the
-- flash lands once it ends.
local green=GameConfig.HUD.GENERATOR_BILLBOARD.STYLE.Green
count=#TweenService.created
panel:Flash()
local flash=TweenService.created[count+1]
expect(flash and flash.instance==find('Fill') and flash.props.BackgroundColor3==GameConfig.FOUNDATION.TUTORIAL.GUIDANCE_STYLE.COLOR,'payoff flash targets the fill')
expect(flash.info.Reverses and flash.info.RepeatCount==GameConfig.FOUNDATION.TUTORIAL.DAY_ONE_LESSONS.PANEL_FLASH_REPEATS,'flash reverses and repeats')
panel:Update(state(8,.7,'Fuel',false))
advance(.25*3*2)
expect(find('Fill').BackgroundColor3==GameConfig.HUD.GENERATOR_BILLBOARD.STYLE.Red,'the colour set during the flash lands after it')
panel:Update(state(8,.7,'Fuel',true))
expect(find('Fill').BackgroundColor3==green,'updates apply again after the flash')
player:SetAttribute('ReducedHudMotion',true)
count=#TweenService.created
panel:Flash()
expect(#TweenService.created==count,'reduced motion skips the flash')
player:SetAttribute('ReducedHudMotion',false)
panel:Destroy();panel:Destroy();advance(1)
expect(root.Parent==nil and player:GetAttributeChangedSignal('ReducedHudMotion'):Count()==0,'destroy cleanup')
do
 local gameHUD
 local GameConfig={HUD={VISIBILITY_OWNER_ATTRIBUTE_NAME='Owned',GENERATOR_BILLBOARD={ENABLED=false}}}
 local applyFullscreenInsets=function()end
 ${region(survival, 'local function bindGameHUD(', 'function SurvivalHUDController.Init(')}
 local gui=Instance.new('ScreenGui')
 bindGameHUD(gui)
 local old=child(gui,'Frame','GeneratorPanel')
 bindGameHUD(gui)
 expect(not old.Visible and old:GetAttribute('Owned')==true,'retired panel stays hidden')
 local replacement=Instance.new('ScreenGui')
 bindGameHUD(replacement)
 expect(gameHUD==replacement,'HUD replacement tolerates missing panel')
 local function createGeneratorSurface(playerGui,gameMap)
 ${region(survival, '\tlocal config = GameConfig.HUD.GENERATOR_BILLBOARD', '\tif\n\t\tnot isFinitePositiveNumber')}
 error('disabled billboard must return before creating content')
 end
 createGeneratorSurface(gui,nil)
 expect(#gui:GetChildren()==1,'disabled billboard creates no new content')
end
print('PASS '..assertions..' generator panel view/motion checks (offline engine doubles)')
`;
const output = path.resolve('tmp/hud/generator-panel-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, code + viewCode);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
if (result.error) process.stderr.write(`${result.error.message}\n`);
process.exitCode = result.status ?? 1;
