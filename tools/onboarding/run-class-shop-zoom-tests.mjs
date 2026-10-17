import fs from 'node:fs';
import {spawnSync} from 'node:child_process';

const source = fs.readFileSync('src/lobby/client/Controllers/ClassMenuController.luau', 'utf8');
const config = fs.readFileSync('src/shared/Config/ClassMenuConfig.luau', 'utf8');
const start = source.indexOf('local function bindZoom(');
const end = source.indexOf('local function bindCamera(', start);
if (start < 0 || end < 0) throw new Error('Class shop has no bounded zoom input handler');
const values = Object.fromEntries([...config.matchAll(/\b(CAMERA_ZOOM_\w+)\s*=\s*([\d.]+)/g)].map(([,key,value]) => [key, Number(value)]));
const program = `
local CONFIG = {${Object.entries(values).map(([k,v])=>`${k}=${v}`).join(',')}}
local Enum = {UserInputType={MouseWheel='wheel'},UserInputState={Begin='begin',Change='change',End='end',Cancel='cancel'}}
local state='Open'
local GuiService={MenuIsOpen=false}
local function signal()
 local event={}
 function event:Connect(callback)
  self.callback=callback
  return {Disconnect=function() self.callback=nil end}
 end
 function event:Fire(...) if self.callback then self.callback(...) end end
 return event
end
local UserInputService={InputChanged=signal(),TouchPinch=signal(),WindowFocusReleased=signal()}
local hit=true
local odds=false
local view={IsPreviewPoint=function() return hit and not odds end,IsOddsOpen=function() return odds end}
UserInputService.GetMouseLocation=function() return {} end
local session={zoomDistance=6.8,zoomTargetDistance=6.8,connections={}}
${source.slice(start,end)}
local count=0
local function check(ok,message) assert(ok,message);count+=1 end
local function wheel(delta,processed)
 UserInputService.InputChanged:Fire({UserInputType='wheel',Position={Z=delta}},processed or false)
end
local function pinch(scale,phase,processed)
 UserInputService.TouchPinch:Fire({{},{}},scale,0,phase,processed or false)
end
bindZoom(session)
wheel(1)
check(session.zoomTargetDistance < 6.8,'wheel up must zoom in')
wheel(-1)
check(math.abs(session.zoomTargetDistance-6.8)<1e-6,'opposite wheel input should reverse zoom')
wheel(1000)
check(session.zoomTargetDistance==CONFIG.CAMERA_ZOOM_MIN_DISTANCE,'wheel escaped near limit')
wheel(-1000)
check(session.zoomTargetDistance==CONFIG.CAMERA_ZOOM_MAX_DISTANCE,'wheel escaped far limit')
wheel(1,true)
check(session.zoomTargetDistance==CONFIG.CAMERA_ZOOM_MAX_DISTANCE,'list scrolling also zoomed camera')
GuiService.MenuIsOpen=true
wheel(1)
check(session.zoomTargetDistance==CONFIG.CAMERA_ZOOM_MAX_DISTANCE,'Roblox menu allowed zoom')
GuiService.MenuIsOpen=false
for _,phase in {'Entering','Opening','Closing','Returning','Closed'} do
 state=phase;wheel(1);pinch(1,'begin');pinch(2,'change')
 check(session.zoomTargetDistance==CONFIG.CAMERA_ZOOM_MAX_DISTANCE,'zoom accepted during '..phase)
end
state='Open'
session.zoomDistance=6.8;session.zoomTargetDistance=6.8
pinch(1,'begin');pinch(1.1,'change')
check(math.abs(session.zoomTargetDistance-6.8/1.1)<1e-6,'pinch did not use starting distance')
pinch(1.1,'change')
check(math.abs(session.zoomTargetDistance-6.8/1.1)<1e-6,'cumulative scale was applied twice')
pinch(1000,'change')
check(session.zoomTargetDistance==CONFIG.CAMERA_ZOOM_MIN_DISTANCE,'pinch escaped near limit')
pinch(0.001,'change')
check(session.zoomTargetDistance==CONFIG.CAMERA_ZOOM_MAX_DISTANCE,'pinch escaped far limit')
for _,bad in {0,-1,math.huge,0/0} do
 pinch(bad,'change')
 check(session.zoomTargetDistance==CONFIG.CAMERA_ZOOM_MAX_DISTANCE,'invalid pinch corrupted camera')
end
pinch(1,'cancel');pinch(2,'change')
check(session.zoomTargetDistance==CONFIG.CAMERA_ZOOM_MAX_DISTANCE,'cancelled pinch kept zooming')
pinch(1,'begin',true);pinch(2,'change',true)
check(session.zoomTargetDistance==CONFIG.CAMERA_ZOOM_MAX_DISTANCE,'processed UI pinch zoomed camera')
hit=false;wheel(1);pinch(1,'begin');pinch(2,'change')
check(session.zoomTargetDistance==CONFIG.CAMERA_ZOOM_MAX_DISTANCE,'UI hit allowed preview zoom')
hit=true;odds=true;wheel(1);pinch(1,'begin');pinch(2,'change')
check(session.zoomTargetDistance==CONFIG.CAMERA_ZOOM_MAX_DISTANCE,'Odds allowed preview zoom')
odds=false
pinch(1,'end');session.zoomTargetDistance=CONFIG.CAMERA_ZOOM_MAX_DISTANCE
pinch(1,'begin');UserInputService.WindowFocusReleased:Fire();pinch(2,'change')
check(session.zoomTargetDistance==CONFIG.CAMERA_ZOOM_MAX_DISTANCE,'lost focus kept a stale pinch')
local old=session
session={zoomDistance=6.8,zoomTargetDistance=6.8,connections={}}
wheel(1);pinch(1,'begin');pinch(2,'change')
check(old.zoomTargetDistance==CONFIG.CAMERA_ZOOM_MAX_DISTANCE and session.zoomTargetDistance==6.8,'old session changed zoom')
for _,connection in old.connections do connection:Disconnect() end
bindZoom(session)
wheel(1)
check(session.zoomTargetDistance<6.8,'reopened shop lost zoom input')
for _,connection in session.connections do connection:Disconnect() end
local final=session.zoomTargetDistance;wheel(-1)
check(session.zoomTargetDistance==final,'closed shop kept an input connection')
print('PASS',count,'class shop zoom bounds, pinch, input scope and cleanup checks')
`;
fs.mkdirSync('tmp/class-shop-zoom',{recursive:true});
const path='tmp/class-shop-zoom/zoom-tests.luau';
fs.writeFileSync(path,program);
const run=spawnSync('tmp/class-integration/luau-cli/luau.exe',[path],{encoding:'utf8'});
process.stdout.write(run.stdout??'');process.stderr.write(run.stderr??'');process.exit(run.status??1);
