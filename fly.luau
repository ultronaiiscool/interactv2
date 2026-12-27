-- Authorized test environment flight. Execute again or tap Stop to remove it.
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
local revision="flight-1.2"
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
    previous.stop("toggle")
    if previous.revision==revision then record("stopped","toggle"); return end
    record("starting","Previous revision removed; creating controls")
end
local Players=game:GetService("Players")
local Run=game:GetService("RunService")
local Input=game:GetService("UserInputService")
local player=Players.LocalPlayer
assert(player and game.PlaceId==Config.PlaceId,"Run in the authorized Ninja Civilization client")
local connections={}
local character,root,humanoid,attachment,velocity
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
        config=Config,generations=generation,possibleCorrections=anomalies,errors=diagnostic.errors,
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
local function connect(signal,fn)
    connections[#connections+1]=signal:Connect(function(...)
        if stopped then return end
        local ok,e=pcall(fn,...)
        if not ok then record("error",e); stop("error") end
    end)
end
local function release()
    upInputs={}; downInputs={}
    if velocity then velocity:Destroy(); velocity=nil end
    if attachment then attachment:Destroy(); attachment=nil end
    root=nil; humanoid=nil; character=nil; origin=nil; previousSample=nil
end
stop=function(reason)
    if stopped then return end
    stopped=true
    Core.disconnect(connections); release()
    if gui then gui:Destroy() end
    env[key]=nil
    local ok,e=pcall(export,reason)
    if not ok then warn("Flight report export failed: "..tostring(e)) end
    if reason~="error" and reason~="setup error" then record("stopped",reason) end
end
env[key]={stop=stop,revision=revision}
local function button(text,x,y,width)
    local b=Instance.new("TextButton")
    b.Size=UDim2.fromOffset(width or 90,44)
    b.Position=UDim2.new(1,x,0,y)
    b.Text=text; b.TextSize=16; b.TextColor3=Color3.new(1,1,1)
    b.BackgroundColor3=Color3.fromRGB(35,42,55); b.BackgroundTransparency=.12
    b.Parent=gui
    return b
end
local ok,e=pcall(function()
    gui=Instance.new("ScreenGui")
    gui.Name="NinjaFlightTest"; gui.ResetOnSpawn=false
    gui.DisplayOrder=10000; gui.Enabled=true
    gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
    gui.Parent=player:WaitForChild("PlayerGui",5)
    assert(gui.Parent,"PlayerGui unavailable")
    status=button("Fly ON",-204,64,194)
    connect(status.Activated,function()
        enabled=not enabled; upInputs={}; downInputs={}; log("enabled",enabled)
        if velocity then velocity.Enabled=enabled end
    end)
    local up=button("UP",-204,114)
    local down=button("DOWN",-104,114)
    local minus=button("Speed -",-204,164)
    local plus=button("Speed +",-104,164)
    local reportButton=button("EXPORT REPORT",-204,214,194)
    connect(reportButton.Activated,function() export("button"); record("report","Flight report exported; check export statuses") end)
    local close=button("STOP / REMOVE",-204,264,194)
    local function bindHold(b,upward)
        connect(b.InputBegan,function(input)
            if input.UserInputType==Enum.UserInputType.Touch or input.UserInputType==Enum.UserInputType.MouseButton1 then
                if upward then upInputs[input]=true else downInputs[input]=true end
            end
        end)
    end
    bindHold(up,true); bindHold(down,false)
    connect(Input.InputEnded,function(input) upInputs[input]=nil; downInputs[input]=nil end)
    connect(Input.WindowFocusReleased,function() upInputs={}; downInputs={} end)
    connect(minus.Activated,function() speed=Core.speed(speed-4); log("speed",speed) end)
    connect(plus.Activated,function() speed=Core.speed(speed+4); log("speed",speed) end)
    connect(close.Activated,function() stop("button") end)
    connect(player.CharacterRemoving,function(c) if c==character then release() end end)
    connect(Run.PreSimulation,function(dt)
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
        end
        -- Yield to anchoring, seating, death and ragdoll-style states; do not undo them.
        local paused=r.Anchored or h.Sit or h.PlatformStand
        velocity.Enabled=enabled and not paused
        status.Text=(not enabled and "Fly OFF" or paused and "Fly PAUSED" or "Fly ON").." | "..speed
        if not velocity.Enabled then velocity.VectorVelocity=Vector3.zero; return end
        local move=h.MoveDirection
        local horizontal=Vector3.new(move.X,0,move.Z)
        if horizontal.Magnitude>1 then horizontal=horizontal.Unit end
        local vertical=Core.axis(next(upInputs)~=nil,next(downInputs)~=nil)
        local desired=horizontal*speed+Vector3.new(0,vertical*Config.VerticalSpeed,0)
        if desired.Magnitude>Config.MaxSpeed then desired=desired.Unit*Config.MaxSpeed end
        velocity.MaxForce=math.max(1,r.AssemblyMass)*(workspace.Gravity+Config.Acceleration)
        velocity.VectorVelocity=velocity.VectorVelocity:Lerp(desired,Core.blend(dt))
    end)
    local elapsed=0
    connect(Run.Heartbeat,function(dt)
        elapsed=elapsed+dt
        if elapsed>=Config.SampleInterval then elapsed=0; sample() end
    end)
end)
if not ok then record("error",e); stop("setup error"); return end
record("ready","Controls ready: hold UP to ascend; thumbstick moves horizontally")
end
local ok,e=xpcall(boot,function(message) return tostring(message) end)
if not ok then
    local env=type(getgenv)=="function" and getgenv() or _G
    local status=env.__NinjaFlightLastStatus or {revision="flight-1.2",errors={}}
    status.phase="error"; status.message=tostring(e); status.errors[#status.errors+1]=tostring(e)
    env.__NinjaFlightLastStatus=status
    local f=env.writefile or _G.writefile
    if type(f)=="function" then pcall(f,"NinjaFlightStatus.txt","flight-1.2 | error | "..tostring(e)) end
    warn("Ninja flight startup failed: "..tostring(e))
    pcall(function() game:GetService("StarterGui"):SetCore("SendNotification",{Title="Ninja flight error",Text=tostring(e),Duration=12}) end)
end
