-- Authorized flight test. Execute again to restore controls; tap STOP to remove.
local Config={PlaceId=136461034864876,Speed=26,VerticalSpeed=18,Acceleration=120,MaxSpeed=120,SampleInterval=0.2,MaxSamples=600,MaxEvents=200}
local Core={}
function Core.speed(v) return math.max(4,math.min(Config.MaxSpeed,v)) end
function Core.axis(up,down) return (up and 1 or 0)-(down and 1 or 0) end
function Core.blend(dt) return 1-math.exp(-8*math.max(0,math.min(dt,.1))) end
function Core.disconnect(list) for _,c in ipairs(list) do pcall(function() c:Disconnect() end) end end
function Core.push(buffer,value,limit)
    buffer.total=buffer.total+1
    local index=(buffer.total-1)%limit+1
    buffer.items[index]=value
end
function Core.ordered(buffer,limit)
    local result={}
    for i=math.max(1,buffer.total-limit+1),buffer.total do result[#result+1]=buffer.items[(i-1)%limit+1] end
    return result
end
if rawget(_G,"__NC_FLY_FIXTURE") then return Core end
local function boot()
local env=type(getgenv)=="function" and getgenv() or _G
local revision="flight-1.6"
local diagnostic={revision=revision,phase="starting",errors={},started=os.clock()}
env.__NinjaFlightLastStatus=diagnostic
local function record(phase,message)
    diagnostic.phase=phase; diagnostic.message=message; diagnostic.time=os.clock()
    if phase=="error" then diagnostic.errors[#diagnostic.errors+1]=tostring(message) end
    local f=env.writefile or _G.writefile
    if type(f)=="function" then pcall(f,"NinjaFlightStatus.txt",revision.." | "..phase.." | "..tostring(message)) end
    print("Ninja flight "..revision.." | "..phase.." | "..tostring(message))
    pcall(function() game:GetService("StarterGui"):SetCore("SendNotification",{Title="Ninja flight "..revision,Text=tostring(message),Duration=8}) end)
end
record("starting","Creating mobile controls")
local key="__NinjaFlightV1"
if env[key] then
    local previous=env[key]
    if previous.revision==revision and previous.show then previous.show(); return end
    previous.stop("upgrade")
    record("starting","Previous revision removed; creating controls")
end
local Players=game:GetService("Players")
local Run=game:GetService("RunService")
local Input=game:GetService("UserInputService")
local player=Players.LocalPlayer
assert(player and game.PlaceId==Config.PlaceId,"Run in the authorized Ninja Civilization client")
local connections,uiConnections={},{}
local controllerFault=false
local buildUI
local restoreLocomotion
local inputWorld=Vector3.zero
local padAxis=Vector3.zero
local padInput,flightPad
local savedControlsEnabled
local savedLocomotion
local controls
local controlSupport={available=false,status="module_not_found"}
local inputSource="Dedicated flight touch joystick"
local renderBinding="NinjaFlightInput_"..tostring(os.clock())
local character,root,humanoid,attachment,velocity,orientation
local stopped=false
local enabled=true
local speed=Core.speed(Config.Speed)
local upInputs,downInputs={},{}
local gui,status
local samples,events={total=0,items={}},{total=0,items={}}
local began=os.clock()
local generation,anomalies=0,0
local origin,previousSample
local function log(kind,detail)
    Core.push(events,{time=os.clock()-began,kind=kind,detail=detail},Config.MaxEvents)
end
local function v3(v) return {x=v.X,y=v.Y,z=v.Z} end
local function api(name) local f=env[name] or _G[name]; return type(f)=="function" and f or nil end
local function export(reason)
    local report={revision=revision,placeId=game.PlaceId,runtime=os.clock()-began,reason=reason,
        config=Config,normalControlSupport=controlSupport,inputSource=inputSource,generations=generation,possibleCorrections=anomalies,errors=diagnostic.errors,
        totalSamples=samples.total,droppedSamples=math.max(0,samples.total-Config.MaxSamples),
        totalEvents=events.total,droppedEvents=math.max(0,events.total-Config.MaxEvents),
        samples=Core.ordered(samples,Config.MaxSamples),events=Core.ordered(events,Config.MaxEvents),
        limitations={"Client observations cannot determine whether a discontinuity is a server correction, teleport, dash or collision.",
        "No server movement validation or network ownership inspection. Increasing speed does not resolve snapback."},export={}}
    local HTTP=game:GetService("HttpService")
    local payload=HTTP:JSONEncode(report)
    local function output(writer,reader,path)
        local write,read=api(writer),api(reader)
        if not write then return {status="unsupported"} end
        local ok,e=pcall(function() if path then write(path,payload) else write(payload) end end)
        if not ok then return {status="error",error=tostring(e)} end
        if not read then return {status="invoked_unverified"} end
        local good,value=pcall(function() return path and read(path) or read() end)
        return {status=good and value==payload and "verified" or "verification_failed"}
    end
    report.export.file=output("writefile","readfile","NinjaFlightDiagnostics.json")
    report.export.clipboard=output("setclipboard","getclipboard")
    payload=HTTP:JSONEncode(report)
    env.__NinjaFlightLastReport=report; env.__NinjaFlightLastJSON=payload
    env.__NinjaFlightExportStatus={file=output("writefile","readfile","NinjaFlightDiagnostics.json"),clipboard=output("setclipboard","getclipboard")}
    print("Flight diagnostics: "..HTTP:JSONEncode(env.__NinjaFlightExportStatus))
end
local function sample()
    local now=os.clock()
    local item={time=now-began,generation=generation,speed=speed,enabled=enabled,hasRoot=root~=nil}
    if root and humanoid then
        local pos,vel=root.Position,root.AssemblyLinearVelocity
        item.position=v3(pos); item.velocity=v3(vel); item.requestedVelocity=velocity and v3(velocity.VectorVelocity)
        item.anchored=root.Anchored; item.mass=root.AssemblyMass; item.gravity=workspace.Gravity
        item.joystickAxis=v3(padAxis); item.normalControlsDisabled=savedControlsEnabled~=nil
        item.joystickWorld=v3(inputWorld); item.ownsPhysicsState=savedLocomotion~=nil
        item.moveDirection=v3(humanoid.MoveDirection); item.walkSpeed=humanoid.WalkSpeed
        item.state=tostring(humanoid:GetState()); item.platformStand=humanoid.PlatformStand; item.sit=humanoid.Sit
        item.health=humanoid.Health; item.constraintEnabled=velocity and velocity.Enabled
        item.maxForce=velocity and velocity.MaxForce; item.floorMaterial=tostring(humanoid.FloorMaterial)
        item.distanceFromStart=(pos-origin).Magnitude
        if previousSample then
            local dt=now-previousSample.time
            item.sampleDt=dt; item.stepDistance=(pos-previousSample.position).Magnitude
            item.motionResidual=(pos-previousSample.position-previousSample.velocity*dt).Magnitude
            item.towardStart=previousSample.distance-item.distanceFromStart
            if dt>0 and dt<=0.5 and item.motionResidual>=8 then
                anomalies=anomalies+1
                log("possible_correction_or_movement_discontinuity",{residual=item.motionResidual,towardStart=item.towardStart,step=item.stepDistance})
            end
        end
        previousSample={position=pos,velocity=vel,time=now,distance=item.distanceFromStart}
        item.attributes={}
        for _,name in ipairs({"StunUntil","CD_Dash"}) do
            local value=character:GetAttribute(name)
            if type(value)=="number" or type(value)=="boolean" then item.attributes[name]=value end
        end
        item.rootConstraints={}
        for _,p in ipairs(root:GetChildren()) do
            if p:IsA("Constraint") or p:IsA("BodyMover") then item.rootConstraints[#item.rootConstraints+1]={name=p.Name,class=p.ClassName} end
        end
    end
    Core.push(samples,item,Config.MaxSamples)
end
local stop
local function connect(signal,fn,ui)
    local list=ui and uiConnections or connections
    list[#list+1]=signal:Connect(function(...)
        if stopped then return end
        local ok,e=pcall(fn,...)
        if not ok then
            record("error",e); controllerFault=true
            if restoreLocomotion then pcall(restoreLocomotion) end
            if velocity then pcall(function() velocity.Enabled=false end) end
            if status then pcall(function() status.Text="ERROR - tap to retry" end) end
        end
    end)
end
restoreLocomotion=function()
    local old=savedLocomotion
    savedLocomotion=nil; inputWorld=Vector3.zero; padAxis=Vector3.zero; padInput=nil
    if savedControlsEnabled~=nil then
        local restore=savedControlsEnabled; savedControlsEnabled=nil
        if restore then pcall(function() controls:Enable() end) end
    end
    if orientation then pcall(function() orientation.Enabled=false end) end
    if not old then return end
    local h=old.humanoid
    pcall(function()
        if h.AutoRotate==false then h.AutoRotate=old.autoRotate end
        if h.Health>0 and not h.Sit and not h.PlatformStand and h:GetState()==Enum.HumanoidStateType.Physics then
            h:ChangeState(old.state)
        end
    end)
end
local function enterPhysics()
    if savedLocomotion then return end
    local state=humanoid:GetState()
    if state==Enum.HumanoidStateType.Physics then error("Character already in external Physics state; flight input paused") end
    if controls and not controlSupport.disableFailed then
        local wasEnabled=controls.controlsEnabled~=false
        local ok,e=pcall(function() controls:Disable() end)
        if ok then
            savedControlsEnabled=wasEnabled
            controlSupport.status=controls.controlsEnabled==false and "disabled_verified" or "disable_invoked_unverified"
        else
            controlSupport.disableFailed=true; controlSupport.status="disable_failed"; controlSupport.error=tostring(e)
            if wasEnabled then pcall(function() controls:Enable() end) end
            log("normal_controls_disable_failed",tostring(e))
        end
    end
    humanoid:Move(Vector3.zero,false)
    savedLocomotion={humanoid=humanoid,autoRotate=humanoid.AutoRotate,state=state}
    humanoid.AutoRotate=false
    humanoid:ChangeState(Enum.HumanoidStateType.Physics)
    log("flight_physics_entered",{previous=tostring(state)})
end
local function release()
    restoreLocomotion()
    upInputs={}; downInputs={}
    if velocity then velocity:Destroy(); velocity=nil end
    if orientation then orientation:Destroy(); orientation=nil end
    if attachment then attachment:Destroy(); attachment=nil end
    root=nil; humanoid=nil; character=nil; origin=nil; previousSample=nil
end
stop=function(reason)
    if stopped then return end
    stopped=true
    Core.disconnect(connections); Core.disconnect(uiConnections)
    pcall(function() Run:UnbindFromRenderStep(renderBinding) end)
    release()
    if gui then gui:Destroy() end
    env[key]=nil
    local ok,e=pcall(export,reason)
    if not ok then warn("Flight report export failed: "..tostring(e)) end
    if reason~="error" and reason~="setup error" then record("stopped",reason) end
end
env[key]={stop=stop,revision=revision,show=function()
    if stopped then return end
    env.__NinjaFlightLastStatus=diagnostic
    local ok,e=pcall(function() buildUI(); record("ready","Flight controls restored") end)
    if not ok then record("error",e) end
end}
local function button(text,x,y,width)
    local b=Instance.new("TextButton")
    b.Size=UDim2.fromOffset(width or 90,44)
    b.Position=UDim2.new(.5,x+104,0,y-30)
    b.Visible=true; b.Active=true; b.ZIndex=10
    b.Text=text; b.TextSize=16; b.TextColor3=Color3.new(1,1,1)
    b.BackgroundColor3=Color3.fromRGB(35,42,55); b.BackgroundTransparency=.12
    b.Parent=gui
    return b
end
local function readPad(input)
    if not flightPad then return end
    local position,size=flightPad.AbsolutePosition,flightPad.AbsoluteSize
    local radius=math.max(1,math.min(size.X,size.Y)*0.4)
    local x=(input.Position.X-position.X-size.X/2)/radius
    local z=(input.Position.Y-position.Y-size.Y/2)/radius
    padAxis=Vector3.new(x,0,z)
    if padAxis.Magnitude>1 then padAxis=padAxis.Unit end
    if padAxis.Magnitude<0.08 then padAxis=Vector3.zero end
end
local uiBuilds=0
buildUI=function()
    Core.disconnect(uiConnections); uiConnections={}; upInputs={}; downInputs={}; padAxis=Vector3.zero; padInput=nil
    if gui then pcall(function() gui:Destroy() end) end
    uiBuilds=uiBuilds+1
    local function uiConnect(signal,fn) connect(signal,fn,true) end
    gui=Instance.new("ScreenGui")
    gui.Name="NinjaFlightTest"; gui.ResetOnSpawn=false
    gui.DisplayOrder=1000000; gui.Enabled=true
    gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
    gui.Parent=player:WaitForChild("PlayerGui",5)
    assert(gui.Parent,"PlayerGui unavailable")
    local title=Instance.new("TextLabel")
    title.Name="FlightTitle"; title.Size=UDim2.fromOffset(200,28)
    title.Position=UDim2.new(.5,-100,0,4); title.Text="NINJA FLIGHT 1.6"
    title.TextSize=18; title.TextColor3=Color3.new(1,1,1)
    title.BackgroundColor3=Color3.fromRGB(25,35,50); title.Parent=gui
    flightPad=Instance.new("TextButton")
    flightPad.Name="FlightJoystick"; flightPad.Text="FLIGHT STICK\nDrag to steer"
    flightPad.TextSize=18; flightPad.TextColor3=Color3.new(1,1,1)
    flightPad.BackgroundColor3=Color3.fromRGB(30,55,75); flightPad.BackgroundTransparency=0.15
    flightPad.Size=UDim2.fromOffset(144,144); flightPad.Position=UDim2.new(0,24,1,-170)
    flightPad.Active=true; flightPad.ZIndex=10; flightPad.Parent=gui
    uiConnect(flightPad.InputBegan,function(input)
        if not enabled or controllerFault or padInput then return end
        if input.UserInputType==Enum.UserInputType.Touch or input.UserInputType==Enum.UserInputType.MouseButton1 then
            padInput=input; readPad(input)
        end
    end)
    status=button("Fly ON",-204,64,194)
    uiConnect(status.Activated,function()
        if controllerFault then controllerFault=false; enabled=true else enabled=not enabled end; upInputs={}; downInputs={}; log("enabled",enabled)
        if velocity then velocity.Enabled=enabled end
        if not enabled then restoreLocomotion() end
    end)
    local up=button("UP",-204,114)
    local down=button("DOWN",-104,114)
    local minus=button("Speed -",-204,164)
    local plus=button("Speed +",-104,164)
    local reportButton=button("EXPORT REPORT",-204,214,194)
    uiConnect(reportButton.Activated,function() export("button"); record("report","Flight report exported; check export statuses") end)
    local close=button("STOP / REMOVE",-204,264,194)
    local function bindHold(b,upward)
        uiConnect(b.InputBegan,function(input)
            if input.UserInputType==Enum.UserInputType.Touch or input.UserInputType==Enum.UserInputType.MouseButton1 then
                if upward then upInputs[input]=true else downInputs[input]=true end
            end
        end)
    end
    bindHold(up,true); bindHold(down,false)
    uiConnect(minus.Activated,function() speed=Core.speed(speed-4); log("speed",speed) end)
    uiConnect(plus.Activated,function() speed=Core.speed(speed+4); log("speed",speed) end)
    uiConnect(close.Activated,function() stop("button") end)
    log("ui_created",{build=uiBuilds})
end
local ok,e=pcall(function()
    buildUI()
    connect(Input.InputChanged,function(input)
        if padInput and (input==padInput or (padInput.UserInputType==Enum.UserInputType.MouseButton1 and input.UserInputType==Enum.UserInputType.MouseMovement)) then readPad(input) end
    end)
    connect(Input.InputEnded,function(input)
        upInputs[input]=nil; downInputs[input]=nil
        if input==padInput or input.UserInputType==Enum.UserInputType.MouseButton1 then padInput=nil; padAxis=Vector3.zero end
    end)
    connect(Input.WindowFocusReleased,function() upInputs={}; downInputs={}; padInput=nil; padAxis=Vector3.zero end)
    connect(player.CharacterRemoving,function(c) if c==character then release() end end)
    local scripts=player:FindFirstChild("PlayerScripts")
    local module=scripts and scripts:FindFirstChild("PlayerModule")
    if module then
        local loaded,result=pcall(function() return require(module):GetControls() end)
        if loaded and result and type(result.Disable)=="function" and type(result.Enable)=="function" then
            controls=result; controlSupport.available=true; controlSupport.status="available"
        else
            controlSupport.status=loaded and "unsupported_control_interface" or "load_failed"
            if not loaded then controlSupport.error=tostring(result) end
            log("normal_controls_optional",controlSupport.status)
        end
    end
    Run:BindToRenderStep(renderBinding,Enum.RenderPriority.Camera.Value+1,function()
        if stopped then return end
        local good,message=pcall(function()
            if not enabled or controllerFault or not root or not humanoid or root.Anchored
                or humanoid.Health<=0 or humanoid.Sit or humanoid.PlatformStand then
                inputWorld=Vector3.zero; return
            end
            local camera=workspace.CurrentCamera
            if camera then inputWorld=camera.CFrame:VectorToWorldSpace(padAxis)
            else inputWorld=padAxis end
            if inputWorld.Magnitude>1 then inputWorld=inputWorld.Unit end
            -- Flight uses only its own touch input; optional normal controls are disabled when supported.
            humanoid:Move(Vector3.zero,false)
        end)
        if not good then
            controllerFault=true; restoreLocomotion()
            if velocity then velocity.Enabled=false end
            record("error","Input capture failed: "..tostring(message))
        end
    end)
    connect(Run.PreSimulation,function(dt)
        if controllerFault then
            if flightPad then flightPad.Visible=false end
            if velocity then velocity.Enabled=false end
            if status then status.Text="ERROR - tap to retry" end
            return
        end
        local c=player.Character
        local h=c and c:FindFirstChildOfClass("Humanoid")
        local r=c and c:FindFirstChild("HumanoidRootPart")
        if not c or not h or not r or h.Health<=0 then
            if root then release() end
            status.Text="Waiting for character"
            return
        end
        if r~=root or h~=humanoid or not velocity or velocity.Parent~=r or not attachment or attachment.Parent~=r then
            release(); character=c; root=r; humanoid=h
            generation=generation+1; origin=r.Position; log("character_bound",{generation=generation})
            attachment=Instance.new("Attachment"); attachment.Name="NinjaFlightAttachment"; attachment.Parent=r
            velocity=Instance.new("LinearVelocity"); velocity.Name="NinjaFlightVelocity"
            velocity.Attachment0=attachment; velocity.RelativeTo=Enum.ActuatorRelativeTo.World
            velocity.VelocityConstraintMode=Enum.VelocityConstraintMode.Vector
            velocity.ForceLimitsEnabled=true; velocity.ForceLimitMode=Enum.ForceLimitMode.Magnitude
            velocity.VectorVelocity=Vector3.zero; velocity.Parent=r
            orientation=Instance.new("AlignOrientation"); orientation.Name="NinjaFlightOrientation"
            orientation.Attachment0=attachment; orientation.Mode=Enum.OrientationAlignmentMode.OneAttachment
            orientation.CFrame=r.CFrame.Rotation; orientation.Responsiveness=20
            orientation.MaxTorque=math.max(1,r.AssemblyMass)*5000
            orientation.MaxAngularVelocity=20; orientation.Enabled=false; orientation.Parent=r
        end
        -- Yield to anchoring, seating, death and ragdoll-style states; do not undo them.
        local paused=r.Anchored or h.Sit or h.PlatformStand
        velocity.Enabled=enabled and not paused
        flightPad.Visible=velocity.Enabled
        status.Text=(not enabled and "Fly OFF" or paused and "Fly PAUSED" or "Fly ON").." | "..speed
        if not velocity.Enabled then velocity.VectorVelocity=Vector3.zero; restoreLocomotion(); return end
        enterPhysics()
        orientation.Enabled=true
        local camera=workspace.CurrentCamera
        if camera then orientation.CFrame=camera.CFrame.Rotation end
        local direction=inputWorld
        if direction.Magnitude>1 then direction=direction.Unit end
        local vertical=Core.axis(next(upInputs)~=nil,next(downInputs)~=nil)
        local desired=direction*speed+Vector3.new(0,vertical*Config.VerticalSpeed,0)
        if desired.Magnitude>Config.MaxSpeed then desired=desired.Unit*Config.MaxSpeed end
        velocity.MaxForce=math.max(1,r.AssemblyMass)*(workspace.Gravity+Config.Acceleration)
        velocity.VectorVelocity=velocity.VectorVelocity:Lerp(desired,Core.blend(dt))
    end)
    local elapsed,uiElapsed=0,0
    local diagnosticFailed=false
    connect(Run.Heartbeat,function(dt)
        elapsed=elapsed+dt
        uiElapsed=uiElapsed+dt
        if uiElapsed>=1 then
            uiElapsed=0
            local pg=player:FindFirstChild("PlayerGui")
            local good=pcall(function()
                if pg and (not gui or gui.Parent~=pg or not status or status.Parent~=gui) then
                    if uiBuilds<12 then buildUI() end
                elseif gui then gui.Enabled=true end
            end)
            if not good then log("ui_recovery_failed",{builds=uiBuilds}) end
        end
        if elapsed>=Config.SampleInterval and not diagnosticFailed then
            elapsed=0
            local good,message=pcall(sample)
            if not good then
                diagnosticFailed=true; record("error","Diagnostics paused: "..tostring(message))
                log("diagnostic_error",tostring(message))
            end
        end
    end)
end)
if not ok then record("error",e); stop("setup error"); return end
record("ready","Controls ready: hold UP to ascend; use the FLIGHT STICK; look up/down to steer vertically")
end
local ok,e=xpcall(boot,function(message) return tostring(message) end)
if not ok then
    local env=type(getgenv)=="function" and getgenv() or _G
    local status=env.__NinjaFlightLastStatus or {revision="flight-1.6",errors={}}
    status.phase="error"; status.message=tostring(e); status.errors[#status.errors+1]=tostring(e)
    env.__NinjaFlightLastStatus=status
    local f=env.writefile or _G.writefile
    if type(f)=="function" then pcall(f,"NinjaFlightStatus.txt","flight-1.6 | error | "..tostring(e)) end
    warn("Ninja flight startup failed: "..tostring(e))
    pcall(function() game:GetService("StarterGui"):SetCore("SendNotification",{Title="Ninja flight error",Text=tostring(e),Duration=12}) end)
end
