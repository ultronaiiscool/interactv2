-- Authorized test environment flight. Execute again or tap Stop to remove it.
local Config={PlaceId=136461034864876,Speed=26,VerticalSpeed=18,Acceleration=120,MaxSpeed=60}
local Core={}
function Core.speed(v) return math.max(4,math.min(Config.MaxSpeed,v)) end
function Core.axis(up,down) return (up and 1 or 0)-(down and 1 or 0) end
function Core.blend(dt) return 1-math.exp(-8*math.max(0,math.min(dt,.1))) end
function Core.disconnect(list) for _,c in ipairs(list) do pcall(function() c:Disconnect() end) end end
if rawget(_G,"__NC_FLY_FIXTURE") then return Core end
local function boot()
local env=type(getgenv)=="function" and getgenv() or _G
local revision="flight-1.1"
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
    root=nil; humanoid=nil; character=nil
end
stop=function(reason)
    if stopped then return end
    stopped=true
    Core.disconnect(connections); release()
    if gui then gui:Destroy() end
    env[key]=nil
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
        enabled=not enabled; upInputs={}; downInputs={}
        if velocity then velocity.Enabled=enabled end
    end)
    local up=button("UP",-204,114)
    local down=button("DOWN",-104,114)
    local minus=button("Speed -",-204,164)
    local plus=button("Speed +",-104,164)
    local close=button("STOP / REMOVE",-204,214,194)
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
    connect(minus.Activated,function() speed=Core.speed(speed-4) end)
    connect(plus.Activated,function() speed=Core.speed(speed+4) end)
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
end)
if not ok then record("error",e); stop("setup error"); return end
record("ready","Controls ready: hold UP to ascend; thumbstick moves horizontally")
end
local ok,e=xpcall(boot,function(message) return tostring(message) end)
if not ok then
    local env=type(getgenv)=="function" and getgenv() or _G
    local status=env.__NinjaFlightLastStatus or {revision="flight-1.1",errors={}}
    status.phase="error"; status.message=tostring(e); status.errors[#status.errors+1]=tostring(e)
    env.__NinjaFlightLastStatus=status
    local f=env.writefile or _G.writefile
    if type(f)=="function" then pcall(f,"NinjaFlightStatus.txt","flight-1.1 | error | "..tostring(e)) end
    warn("Ninja flight startup failed: "..tostring(e))
    pcall(function() game:GetService("StarterGui"):SetCore("SendNotification",{Title="Ninja flight error",Text=tostring(e),Duration=12}) end)
end
