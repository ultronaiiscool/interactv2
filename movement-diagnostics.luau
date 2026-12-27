-- Passive movement diagnostics. Execute again to stop early and export.
local Config = {
    PlaceId = 136461034864876,
    Duration = 45,
    SampleInterval = 0.25,
    MaxSamples = 200,
    MaxEvents = 400,
    MaxTracked = 128,
    ResidualThreshold = 8, -- studs: anomaly heuristic, not proof of correction
    FileName = "NinjaMovementDiagnostics.json",
}
local Core = {}
function Core.append(list, value, limit)
    if #list >= limit then return false end
    list[#list+1] = value
    return true
end
function Core.anomaly(dt, residual)
    return dt > 0 and dt <= 0.5 and residual >= Config.ResidualThreshold
end
function Core.disconnect(list)
    for _,c in ipairs(list) do pcall(function() c:Disconnect() end) end
end
if rawget(_G,"__NC_MOVEMENT_FIXTURE") then return Core end
local env = type(getgenv)=="function" and getgenv() or _G
local key = "__NinjaMovementDiagnostics"
if env[key] then env[key].stop("toggle"); return end
local Players=game:GetService("Players")
local Run=game:GetService("RunService")
local Input=game:GetService("UserInputService")
local HTTP=game:GetService("HttpService")
local player=Players.LocalPlayer
assert(player and game.PlaceId==Config.PlaceId,"Run in the authorized Ninja Civilization client")
local start=os.clock()
local report={version=1,kind="passive_movement",placeId=game.PlaceId,config=Config,
    events={},samples={},errors={},droppedEvents=0,droppedSamples=0,trackingOverflow=0,
    generations=0,anomalies=0,export={},limitations={
        "Passive client observations only; no flight or movement properties are changed.",
        "Motion residuals may be dashes, teleports, collisions or corrections; source cannot be determined here.",
        "Server movement validation and network ownership are not inspected.",
        "Only local character descendants and replicated properties are observed; script source is not read.",
    }}
local globalConnections,characterConnections,tracked={},{},{}
local character,root,humanoid,previous
local stopped=false
local function log(kind,detail)
    if not Core.append(report.events,{time=os.clock()-start,kind=kind,detail=detail},Config.MaxEvents) then
        report.droppedEvents=report.droppedEvents+1
    end
end
local function errorLog(where,e)
    local keyName=where..": "..tostring(e)
    report.errors[keyName]=(report.errors[keyName] or 0)+1
end
local function connect(signal,fn,list)
    local c=signal:Connect(function(...)
        if stopped then return end
        local ok,e=pcall(fn,...)
        if not ok then errorLog("event",e) end
    end)
    list[#list+1]=c
end
local function vector(v) return {x=v.X,y=v.Y,z=v.Z} end
local properties={"Enabled","Active","Anchored","CanCollide","CollisionGroup","Disabled",
    "WalkSpeed","JumpPower","JumpHeight","UseJumpPower","AutoRotate","PlatformStand","Sit",
    "EvaluateStateMachine","HipHeight","Health","RigType","RootPriority","Massless",
    "Velocity","VectorVelocity","RelativeTo","MaxForce","Force","Torque","MaxTorque",
    "Position","Responsiveness","Mode","PrimaryAxisOnly","ApplyAtCenterOfMass"}
local changedProperties={Enabled=true,Anchored=true,CanCollide=true,CollisionGroup=true,Disabled=true,
    WalkSpeed=true,JumpPower=true,JumpHeight=true,UseJumpPower=true,AutoRotate=true,
    PlatformStand=true,Sit=true,EvaluateStateMachine=true,Health=true}
local function readable(v)
    local t=typeof(v)
    if t=="number" then return v==v and math.abs(v)<math.huge and v or "nonfinite" end
    if t=="boolean" or t=="string" then return v end
    return tostring(v)
end
local function describe(p)
    local out={name=p.Name,class=p.ClassName,path=p:GetFullName()}
    for _,name in ipairs(properties) do
        local ok,v=pcall(function() return p[name] end)
        if ok then out[name]=readable(v) end
    end
    -- Only names associated with movement, rather than arbitrary attributes.
    local attrs={}
    for name,v in pairs(p:GetAttributes()) do
        local lower=string.lower(name)
        if lower:find("move",1,true) or lower:find("dash",1,true) or lower:find("stun",1,true)
            or lower:find("sprint",1,true) or lower:find("climb",1,true) or lower:find("ragdoll",1,true) then
            attrs[name]=readable(v)
        end
    end
    out.movementAttributes=attrs
    return out
end
local trackedCount=0
local function relevant(p)
    return p:IsA("Humanoid") or p:IsA("BasePart") or p:IsA("Constraint")
        or p:IsA("BodyMover") or p:IsA("LocalScript") or p:IsA("ControllerManager")
end
local function remove(p)
    local list=tracked[p]
    if list then Core.disconnect(list); tracked[p]=nil; trackedCount=trackedCount-1; log("removed",p.Name) end
    if p==root then root=nil; previous=nil end
    if p==humanoid then humanoid=nil end
end
local function add(p)
    if p.Name=="HumanoidRootPart" and p:IsA("BasePart") then root=p; previous=nil end
    if p:IsA("Humanoid") then humanoid=p end
    if tracked[p] or not relevant(p) then return end
    if trackedCount>=Config.MaxTracked then report.trackingOverflow=report.trackingOverflow+1; return end
    local list={}; tracked[p]=list; trackedCount=trackedCount+1
    log("observed_instance",describe(p))
    connect(p.Changed,function(name)
        if changedProperties[name] then
            local ok,v=pcall(function() return p[name] end)
            log("property",{path=p:GetFullName(),property=name,value=ok and readable(v) or "unavailable"})
        end
    end,list)
    if p:IsA("Humanoid") then
        connect(p.StateChanged,function(old,new) log("humanoid_state",{from=tostring(old),to=tostring(new)}) end,list)
    end
end
local function clearCharacter()
    Core.disconnect(characterConnections); characterConnections={}
    for _,list in pairs(tracked) do Core.disconnect(list) end
    tracked={}; trackedCount=0; root=nil; humanoid=nil; previous=nil; character=nil
end
local function bind(c)
    clearCharacter(); character=c
    report.generations=report.generations+1
    log("character",{generation=report.generations,name=c.Name})
    log("character_properties",describe(c))
    connect(c.DescendantAdded,add,characterConnections)
    connect(c.DescendantRemoving,remove,characterConnections)
    for _,p in ipairs(c:GetDescendants()) do add(p) end
end
local function sample()
    local now=os.clock()
    local s={time=now-start,generation=report.generations,gravity=workspace.Gravity,
        hasCharacter=character~=nil,hasRoot=root~=nil,hasHumanoid=humanoid~=nil}
    local camera=workspace.CurrentCamera
    if camera then s.cameraType=tostring(camera.CameraType); s.cameraLook=vector(camera.CFrame.LookVector) end
    if root then
        local pos,vel=root.Position,root.AssemblyLinearVelocity
        s.position=vector(pos); s.velocity=vector(vel); s.angularVelocity=vector(root.AssemblyAngularVelocity)
        s.anchored=root.Anchored; s.mass=root.AssemblyMass; s.rootCFrame=tostring(root.CFrame)
        if previous then
            local dt=now-previous.time
            local residual=(pos-previous.position-previous.velocity*dt).Magnitude
            s.sampleDt=dt; s.motionResidual=residual
            if Core.anomaly(dt,residual) then report.anomalies=report.anomalies+1; log("motion_anomaly",{residual=residual,dt=dt}) end
        end
        previous={time=now,position=pos,velocity=vel}
    end
    if humanoid then
        s.humanoidState=tostring(humanoid:GetState()); s.moveDirection=vector(humanoid.MoveDirection)
        s.floorMaterial=tostring(humanoid.FloorMaterial); s.walkSpeed=humanoid.WalkSpeed
        s.platformStand=humanoid.PlatformStand; s.autoRotate=humanoid.AutoRotate; s.health=humanoid.Health
        s.sit=humanoid.Sit; s.jump=humanoid.Jump
    end
    s.controllers={}
    for p in pairs(tracked) do
        if p:IsA("Constraint") or p:IsA("BodyMover") or p:IsA("ControllerManager") then
            s.controllers[#s.controllers+1]=describe(p)
        end
    end
    if not Core.append(report.samples,s,Config.MaxSamples) then report.droppedSamples=report.droppedSamples+1 end
end
local function api(name) local f=env[name] or _G[name]; return type(f)=="function" and f or nil end
local function export()
    report.runtime=os.clock()-start
    local payload=HTTP:JSONEncode(report)
    local function output(writer,reader,path)
        local write,read=api(writer),api(reader)
        if not write then return {status="unsupported"} end
        local ok,e=pcall(function() if path then write(path,payload) else write(payload) end end)
        if not ok then return {status="error",error=tostring(e)} end
        if not read then return {status="invoked_unverified"} end
        local good,value=pcall(function() if path then return read(path) else return read() end end)
        return {status=good and value==payload and "verified" or "verification_failed"}
    end
    report.export.clipboard=output("setclipboard","getclipboard")
    report.export.file=output("writefile","readfile",Config.FileName)
    payload=HTTP:JSONEncode(report)
    local final={clipboard=output("setclipboard","getclipboard"),file=output("writefile","readfile",Config.FileName)}
    env.__NinjaMovementLastReport=report; env.__NinjaMovementLastJSON=payload
    env.__NinjaMovementExportStatus=final
    print("Movement diagnostics exported: "..HTTP:JSONEncode(final))
end
local function stop(reason)
    if stopped then return end
    stopped=true; report.stopReason=reason
    Core.disconnect(globalConnections); clearCharacter(); env[key]=nil
    local ok,e=pcall(export)
    if not ok then env.__NinjaMovementLastReport=report; warn("Movement export failed: "..tostring(e)) end
end
-- Install toggle before connecting; one Heartbeat, no polling tasks.
env[key]={stop=stop}
connect(player.CharacterAdded,bind,globalConnections)
connect(player.CharacterRemoving,function(c) if c==character then log("character_removing",c.Name); clearCharacter() end end,globalConnections)
connect(Input.JumpRequest,function() log("jump_request",{}) end,globalConnections)
connect(Input.InputBegan,function(input,processed)
    log("input_began",{kind=tostring(input.UserInputType),key=tostring(input.KeyCode),processed=processed})
end,globalConnections)
local accumulated=0
connect(Run.Heartbeat,function(dt)
    accumulated=accumulated+dt
    if accumulated>=Config.SampleInterval then accumulated=0; sample() end
    if os.clock()-start>=Config.Duration then stop("duration") end
end,globalConnections)
if player.Character then bind(player.Character) end
print("Passive movement diagnostics: 45 seconds. Walk, jump, sprint/dash and climb normally. Execute again to stop early.")
