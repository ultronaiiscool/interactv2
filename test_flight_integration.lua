local source='main.luau'
_G.__NC_FIXTURE=true
local core=assert(loadfile(source))()
local n=0
local function check(value, message) assert(value,message); n=n+1 end
for _,case in ipairs({
 {{inventory=true},'CONFIRMED_INVENTORY_CHANGE'},{{resource=true},'OBSERVED_RESOURCE_CHANGE'},
 {{triggered=true},'LOCAL_EVENT_ONLY'},{{},'NO_RESPONSE'},{{outOfRange=true,triggered=true},'OUT_OF_RANGE'},
 {{disabled=true},'DISABLED'},{{unloaded=true},'UNLOADED'},{{error='exact'},'EXECUTOR_ERROR'},
 {{unsupported=true},'UNSUPPORTED_METHOD'},{{interrupted=true},'INCONCLUSIVE'},
}) do check(core.classify(case[1])==case[2],case[2]) end
local r={inside=false,nextAt=100}
check(not core.due(r,1,932,7),'far blocked')
check(core.due(r,2,5,7),'approach immediately retries')
r.nextAt=20
check(not core.due(r,3,5,7),'cooldown')
check(core.due(r,21,5,7),'cooldown retry')
check(core.backoff(100)==30,'bounded backoff')
local disconnected=0
core.disconnect({{Disconnect=function() disconnected=disconnected+1 end},{Disconnect=function() disconnected=disconnected+1 end}})
check(disconnected==2,'cleanup core')
_G.__NC_FIXTURE=nil
-- Roblox service fixtures: actual production tracking/scheduling code runs below.
local allSignals={}
local function signal()
 local s={listeners={}}; allSignals[#allSignals+1]=s
 function s:Connect(fn)
  local c={fn=fn,connected=true}; self.listeners[#self.listeners+1]=c
  function c:Disconnect() self.connected=false end
  return c
 end
 function s:fire(...)
  for _,c in ipairs(self.listeners) do if c.connected then c.fn(...) end end
 end
 return s
end
local vecMT={__sub=function(a,b) return {Magnitude=math.abs(a.x-b.x)} end}
local function vec(x) return setmetatable({x=x},vecMT) end
local function node(name,class,parent)
 local o={Name=name,ClassName=class,Parent=parent,children={},Changed=signal()}
 if parent then parent.children[#parent.children+1]=o end
 function o:IsA(c) return self.ClassName==c end
 function o:IsDescendantOf(p) local q=self.Parent; while q do if q==p then return true end; q=q.Parent end; return false end
 function o:GetChildren() return self.children end
 function o:GetDescendants() local a={}; local function visit(q) for _,v in ipairs(q.children) do a[#a+1]=v; visit(v) end end; visit(self); return a end
 function o:FindFirstChild(s) for _,v in ipairs(self.children) do if v.Name==s then return v end end end
 function o:FindFirstChildOfClass(s) for _,v in ipairs(self.children) do if v.ClassName==s then return v end end end
 function o:GetFullName() return (self.Parent and self.Parent:GetFullName()..'.' or '')..self.Name end
 function o:GetAttribute() return nil end
 function o:GetAttributes() return {} end
 return o
end
workspace=node('Workspace','Workspace')
workspace.DescendantAdded=signal(); workspace.DescendantRemoving=signal()
local world=node('SHC_World','Folder',workspace)
local resources=node('Resources','Folder',world)
local pl=node('Player','Player')
pl.Character=node('Character','Model')
local root=node('HumanoidRootPart','BasePart',pl.Character); root.Position=vec(0)
local inventory=node('Inventory','Folder',pl)
local count=node('Ore','IntValue',inventory); count.Value=0
local pps={PromptButtonHoldBegan=signal(),PromptButtonHoldEnded=signal(),PromptTriggered=signal()}
local run={Heartbeat=signal()}
local now=0; os.clock=function() return now end
local exports={}
setclipboard=function(s) exports.clip=s end; getclipboard=function() return exports.clip end
writefile=function(path,s) exports[path]=s end; readfile=function(path) return exports[path] end
getgenv=function() return _G end
typeof=type; warn=print
local http={JSONEncode=function(_,obj) return 'mock-json:'..tostring(obj)..':'..tostring(now) end}
game={PlaceId=136461034864876,GetService=function(_,s)
 return ({Players={LocalPlayer=pl},ProximityPromptService=pps,RunService=run,HttpService=http})[s]
end}
local function prompt(name,x)
 local part=node(name,'BasePart',resources); part.Position=vec(x)
 local p=node('Prompt','ProximityPrompt',part)
 p.Enabled=true; p.HoldDuration=.45; p.MaxActivationDistance=7; p.RequiresLineOfSight=false
 p.ActionText='Harvest'; p.ObjectText=name
 function p:InputHoldBegin() pps.PromptButtonHoldBegan:fire(self,pl) end
 function p:InputHoldEnd() pps.PromptButtonHoldEnded:fire(self,pl); pps.PromptTriggered:fire(self,pl) end
 return p
end
local p=prompt('Ore',932)
local function tick(dt) now=now+dt; run.Heartbeat:fire(dt) end
assert(loadfile(source))()
tick(21); tick(1)
check(_G.__NinjaDiagnostics_v1~=nil,'enabled')
p.Parent.Position=vec(3)
tick(.2); tick(.6); tick(2)
-- Dynamic loading while the script is active.
local q=prompt('Ore',2); workspace.DescendantAdded:fire(q)
tick(1); tick(.6); count.Value=1; tick(2)
-- Removing q disconnects only q's connections.
workspace.DescendantRemoving:fire(q); q.Parent=nil
-- Force a property transition, which should reset retry scheduling.
p.Enabled=false; p.Changed:fire('Enabled'); tick(1)
p.Enabled=true; p.Changed:fire('Enabled'); tick(1); tick(.6); tick(2)
assert(loadfile(source))() -- toggle off
local report=_G.__NinjaDiagnosticsLastReport
check(report.discoveredPrompts==2,'instance identity and dynamic discovery')
check(report.totalAttempts>=3,'continuous retry scheduler')
check((report.counts.LOCAL_EVENT_ONLY or 0)>=1,'local event correlation')
check((report.counts.CONFIRMED_INVENTORY_CHANGE or 0)==1,'inventory snapshot')
check(report.export.clipboard.status=='verified','clipboard readback path')
check(_G.__NinjaDiagnosticsExportStatus.file.status=='verified','file readback path')
check(_G.__NinjaDiagnostics_v1==nil,'toggle cleanup')
local connected=0
for _,s in ipairs(allSignals) do for _,c in ipairs(s.listeners) do if c.connected then connected=connected+1 end end end
check(connected==0,'all connections disconnected')
check(report.byMethod.hold.attempts>=1,'hold method exercised')
check(report.byMethod.fireproximityprompt.results.UNSUPPORTED_METHOD>=1,'unsupported API')
print('PASS '..n..' assertions; simulated attempts='..report.totalAttempts)

_G.__NC_MOVEMENT_FIXTURE=true
local movement=assert(loadfile('movement-diagnostics.luau'))()
_G.__NC_MOVEMENT_FIXTURE=nil
check(movement.anomaly(.25,9),'motion threshold')
check(not movement.anomaly(2,100),'long-frame anomaly suppression')
local bounded={}; check(movement.append(bounded,1,1),'bounded append'); check(not movement.append(bounded,2,1),'bounded rejection')
vecMT.__sub=function(a,b) return setmetatable({x=a.x-b.x},vecMT) end
vecMT.__mul=function(a,b) return setmetatable({x=a.x*b},vecMT) end
vecMT.__index=function(a,k) if k=='Magnitude' then return math.abs(a.x) end; if k=='X' then return a.x end; return 0 end
root.AssemblyLinearVelocity=vec(0); root.AssemblyAngularVelocity=vec(0)
root.Anchored=false; root.AssemblyMass=10; root.CFrame='fixture CFrame'
workspace.Gravity=196.2
pl.CharacterAdded=signal(); pl.CharacterRemoving=signal()
pl.Character.DescendantAdded=signal(); pl.Character.DescendantRemoving=signal()
local input={JumpRequest=signal(),InputBegan=signal()}
local oldGet=game.GetService
game.GetService=function(self,name) if name=='UserInputService' then return input end; return oldGet(self,name) end
assert(loadfile('movement-diagnostics.luau'))()
tick(.25)
input.JumpRequest:fire()
root.Position=vec(20); tick(.25)
assert(loadfile('movement-diagnostics.luau'))()
local movementReport=_G.__NinjaMovementLastReport
check(#movementReport.samples==2,'movement sampling')
check(movementReport.anomalies==1,'root discontinuity logged')
check(root.Anchored==false and root.Position.x==20,'passive observer')
check(_G.__NinjaMovementExportStatus.file.status=='verified','movement export readback')
check(_G.__NinjaMovementDiagnostics==nil,'movement toggle cleanup')
local remaining=0
for _,s in ipairs(allSignals) do for _,c in ipairs(s.listeners) do if c.connected then remaining=remaining+1 end end end
check(remaining==0,'movement all signals disconnected')
check(next(movementReport.errors)==nil,'movement fixture no errors')
assert(loadfile('movement-diagnostics.luau'))()
tick(46)
check(_G.__NinjaMovementDiagnostics==nil,'automatic duration stop')
print('PASS '..n..' combined assertions')

-- Flight integration mocks: execute the actual startup and frame callbacks.
Enum=setmetatable({}, {__index=function(t,k)
 local group=setmetatable({}, {__index=function(g,v) rawset(g,v,k..'.'..v); return k..'.'..v end})
 rawset(t,k,group); return group
end})
Enum.RenderPriority={Camera={Value=200}}
UDim2={fromOffset=function(...) return {...} end,new=function(...) return {...} end}
Color3={new=function(...) return {...} end,fromRGB=function(...) return {...} end}
local made={}
Instance={new=function(class)
 local o=node(class,class)
 o.Activated=signal(); o.InputBegan=signal()
 function o:Destroy() self.destroyed=true; self.Parent=nil end
 made[#made+1]=o
 return o
end}
local vmt={}
local function v3(x,y,z) return setmetatable({X=x,Y=y,Z=z},vmt) end
vmt.__sub=function(a,b) return v3(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
vmt.__add=function(a,b) return v3(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
vmt.__mul=function(a,b) return v3(a.X*b,a.Y*b,a.Z*b) end
vmt.__index=function(a,k)
 if k=='Magnitude' then return math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z) end
 if k=='Unit' then local m=a.Magnitude; return v3(a.X/m,a.Y/m,a.Z/m) end
 if k=='Lerp' then return function(self,b,t) return v3(self.X+(b.X-self.X)*t,self.Y+(b.Y-self.Y)*t,self.Z+(b.Z-self.Z)*t) end end
end
Vector3={new=v3,zero=v3(0,0,0)}
local pg=node('PlayerGui','PlayerGui',pl)
function pl:WaitForChild(name) return self:FindFirstChild(name) end
local hum=node('Humanoid','Humanoid',pl.Character)
hum.Health=100; hum.Sit=false; hum.PlatformStand=false; hum.MoveDirection=v3(1,0,0)
root.Anchored=false
root.CFrame={Rotation="fixture rotation"}
root.Position=v3(0,0,0); root.AssemblyLinearVelocity=v3(0,0,0)
function hum:GetState() return 'Running' end
hum.WalkSpeed=16; hum.AutoRotate=true
hum.currentState=Enum.HumanoidStateType.Running
function hum:GetState() return self.currentState end
function hum:ChangeState(state) self.currentState=state end
function hum:Move(direction) self.MoveDirection=direction end
local joystick=v3(1,0,0)
local ps=node('PlayerScripts','PlayerScripts',pl)
local pm=node('PlayerModule','ModuleScript',ps)
local animateFixture=node('Animate','LocalScript',pl.Character); animateFixture.Disabled=false
local walkingControls={controlsEnabled=true}
function walkingControls:Disable() self.controlsEnabled=false end
function walkingControls:Enable() self.controlsEnabled=true end
require=function(module)
 assert(module==pm)
 return {GetControls=function() return walkingControls end}
end
local bound={}
function run:BindToRenderStep(name,priority,fn) bound[name]=fn end
function run:UnbindFromRenderStep(name) bound[name]=nil end
input.InputEnded=signal(); input.InputChanged=signal(); input.WindowFocusReleased=signal()
run.PreSimulation=signal()
local function frame() for _,fn in pairs(bound) do fn() end; run.PreSimulation:fire(.016) end
local function latest(class,text)
 for i=#made,1,-1 do local o=made[i]; if o.ClassName==class and (not text or o.Text==text) and not o.destroyed then return o end end
end
assert(loadfile('fly.luau'))()
check(_G.__NinjaFlightLastStatus.phase=='ready','flight startup ready')
check(latest('ScreenGui').DisplayOrder==1000000,'visible GUI priority')
local session=_G.__NinjaFlightV1
local firstGui=latest('ScreenGui')
assert(loadfile('fly.luau'))()
check(_G.__NinjaFlightV1==session and firstGui.destroyed,'reexecute restores controls without stopping')
frame()
local removedGui=latest('ScreenGui'); removedGui:Destroy(); tick(1)
check(latest('ScreenGui')~=removedGui and _G.__NinjaFlightV1==session,'removed GUI recovery')
latest('ScreenGui').Enabled=false; tick(1)
check(latest('ScreenGui').Enabled==true,'disabled GUI recovery')
frame()
local pad=latest('TextButton','FLIGHT STICK\nDrag to steer')
pad.AbsolutePosition={X=0,Y=0}; pad.AbsoluteSize={X=144,Y=144}
local steering={UserInputType=Enum.UserInputType.Touch,Position={X=129.6,Y=72}}
pad.InputBegan:fire(steering); frame()
local lv=latest('LinearVelocity'); check(lv and lv.Enabled,'constraint enabled')
check(lv.VectorVelocity.X>0,'thumbstick velocity')
check(hum.MoveDirection.Magnitude==0,'joystick does not command walking')
check(walkingControls.controlsEnabled==false,'normal walking controls disabled')
check(animateFixture.Disabled==false,'animations are not suppressed')
check(hum:GetState()==Enum.HumanoidStateType.Physics,'flight uses Physics state')
check(hum.AutoRotate==false and hum.WalkSpeed==16,'rotation controlled without WalkSpeed change')
check(latest('AlignOrientation').Enabled,'flight orientation stabilizer')
local touch={UserInputType=Enum.UserInputType.Touch}
latest('TextButton','UP').InputBegan:fire(touch); frame()
check(lv.VectorVelocity.Y>0,'touch ascent')
input.InputEnded:fire(touch)
local cameraBasis={Rotation='camera rotation',LookVector=v3(0,.6,-.8),RightVector=v3(1,0,0)}
function cameraBasis:VectorToWorldSpace(v) return self.RightVector*v.X+self.LookVector*(-v.Z) end
workspace.CurrentCamera={CFrame=cameraBasis}
steering.Position={X=72,Y=14.4}; input.InputChanged:fire(steering)
frame(); check(lv.VectorVelocity.Y>0,'look up and push forward ascends')
cameraBasis.LookVector=v3(0,-.6,-.8)
for i=1,30 do frame() end
check(lv.VectorVelocity.Y<0,'look down and push forward descends')
steering.Position={X=129.6,Y=72}; input.InputChanged:fire(steering)
frame(); tick(.25)
check(_G.__NinjaFlightV1~=nil,'dedicated stick keeps controller alive')
input.InputEnded:fire(steering)
for i=1,30 do frame() end
check(lv.VectorVelocity.Magnitude<1,'releasing flight stick requests hover')
workspace.CurrentCamera=nil
tick(.25); root.Position=v3(30,0,0); tick(.25)
latest('TextButton','EXPORT REPORT').Activated:fire()
local flightReport=_G.__NinjaFlightLastReport
check(#flightReport.samples>=2,'integrated samples')
check(flightReport.possibleCorrections==1,'integrated discontinuity observation')
check(flightReport.samples[#flightReport.samples].requestedVelocity~=nil,'requested velocity captured')
check(_G.__NinjaFlightExportStatus.file.status=='verified','flight report export readback')
check(_G.__NinjaFlightV1~=nil,'export keeps flight running')
latest('TextButton','Fly ON | 26').Activated:fire()
check(hum.AutoRotate==true and hum:GetState()==Enum.HumanoidStateType.Running,'off restores locomotion')
check(walkingControls.controlsEnabled,'off restores walking controls')
frame()
latest('TextButton','Fly OFF | 26').Activated:fire(); frame()
root.Anchored=true; frame(); check(not lv.Enabled,'anchored pause')
root.Anchored=false
latest('TextButton','STOP / REMOVE').Activated:fire()
check(_G.__NinjaFlightV1==nil and lv.destroyed,'stop removes controller')
check(latest('AlignOrientation')==nil,'orientation cleaned up')
check(next(bound)==nil,'render input binding removed')
check(hum.AutoRotate==true,'stop restores AutoRotate')
check(walkingControls.controlsEnabled,'stop restores walking controls')
assert(loadfile('fly.luau'))()
frame()
-- Inject a frame error; production callback must export error and clean up.
local faultPad=latest('TextButton','FLIGHT STICK\nDrag to steer')
faultPad.InputBegan:fire({UserInputType=Enum.UserInputType.Touch})
frame()
check(_G.__NinjaFlightLastStatus.phase=='error','callback error retained')
check(_G.__NinjaFlightV1~=nil and not latest('ScreenGui').destroyed,'callback error keeps controls visible')
check(exports['NinjaFlightStatus.txt']:find('error',1,true)~=nil,'error status file')
latest('TextButton','STOP / REMOVE').Activated:fire()
check(_G.__NinjaFlightV1==nil,'explicit error cleanup')
local countConnected=0
for _,s in ipairs(allSignals) do for _,c in ipairs(s.listeners) do if c.connected then countConnected=countConnected+1 end end end
check(countConnected==0,'flight connection cleanup')
check(hum.AutoRotate==true and next(bound)==nil,'input fault restores locomotion and final stop unbinds')
-- Missing and custom PlayerModule interfaces must not block the flight stick.
local originalRequire=require
local failedControls={controlsEnabled=true}
function failedControls:Disable() self.controlsEnabled=false; error('fixture Disable failure') end
function failedControls:Enable() self.controlsEnabled=true end
for _,mode in ipairs({'missing','custom','disable_error'}) do
 if mode=='missing' then pm.Name='MissingPlayerModule' else
  pm.Name='PlayerModule'; require=function() return {GetControls=function() return mode=='disable_error' and failedControls or {} end} end
 end
 assert(loadfile('fly.luau'))()
 frame()
 local pad=latest('TextButton','FLIGHT STICK\nDrag to steer')
 pad.AbsolutePosition={X=0,Y=0}; pad.AbsoluteSize={X=144,Y=144}
 pad.InputBegan:fire({UserInputType=Enum.UserInputType.Touch,Position={X=129.6,Y=72}})
 frame()
 check(_G.__NinjaFlightLastStatus.phase=='ready','optional controls startup '..mode)
 check(latest('LinearVelocity').Enabled and latest('LinearVelocity').VectorVelocity.X>0,'independent flight input '..mode)
 latest('TextButton','EXPORT REPORT').Activated:fire()
 local support=_G.__NinjaFlightLastReport.normalControlSupport
 check(support.available==(mode=='disable_error') and support.status~='disabled_verified','controls availability accurately reported '..mode)
 if mode=='disable_error' then check(failedControls.controlsEnabled,'partial control disable restored') end
 latest('TextButton','STOP / REMOVE').Activated:fire()
 check(_G.__NinjaFlightV1==nil and next(bound)==nil,'optional controls cleanup '..mode)
end
pm.Name='PlayerModule'; require=originalRequire
print('PASS '..n..' combined integration assertions')
