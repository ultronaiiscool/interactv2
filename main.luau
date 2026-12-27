-- Execute once to start; execute the same script again to stop and export.
local Config = {
    ExpectedPlaceId = 136461034864876,
    AllowOtherPlace = false,
    Tick = 0.15,
    Interval = 0.65,
    RetryCooldown = 2,
    MaxBackoff = 30,
    ObservationSeconds = 1.5,
    ManualSeconds = 20, -- 0 disables comparison; interact normally during this phase
    Methods = {"hold", "fireproximityprompt", "instant", "fireclickdetector"},
    Roots = {"Resources", "Drops"}, -- empty = all workspace targets
    IncludeNames = {}, -- lowercase substrings; empty = all
    ExcludeNames = {},
    OutOfRangeBudget = 0, -- opt in: total bounded probes per run
    OutOfRangeMaxDistance = 20,
    MaxRecords = 1000,
    MaxEventsPerRecord = 40,
    InventoryAttributes = {}, -- exact replicated Player attribute names to observe
    InventoryValues = {"leaderstats", "Inventory"}, -- numeric ValueBases under Player
    FileName = "NinjaDiagnostics.json",
}

local Core = {}
function Core.classify(a)
    if a.error then return "EXECUTOR_ERROR" end
    if a.unsupported then return "UNSUPPORTED_METHOD" end
    if a.disabled then return "DISABLED" end
    if a.inventory then return "CONFIRMED_INVENTORY_CHANGE" end
    if a.resource then return "OBSERVED_RESOURCE_CHANGE" end
    if a.unloaded then return "UNLOADED" end
    if a.outOfRange then return "OUT_OF_RANGE" end
    if a.triggered then return "LOCAL_EVENT_ONLY" end
    if a.interrupted then return "INCONCLUSIVE" end
    return "NO_RESPONSE"
end
function Core.due(r, now, distance, limit)
    local inside = distance <= limit
    if inside and not r.inside then r.nextAt = now end
    r.inside = inside
    return inside and now >= r.nextAt
end
function Core.backoff(failures)
    return math.min(Config.MaxBackoff, Config.RetryCooldown * 2 ^ math.min(failures, 8))
end
function Core.disconnect(list)
    for _, c in ipairs(list) do pcall(function() c:Disconnect() end) end
end
-- Local fixtures load this exact source without requiring Roblox services.
if rawget(_G, "__NC_FIXTURE") then return Core end

local env = (type(getgenv) == "function" and getgenv()) or _G
local key = "__NinjaDiagnostics_v1"
if env[key] then env[key].stop("toggle"); return end
local Players = game:GetService("Players")
local PPS = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local HTTP = game:GetService("HttpService")
local player = Players.LocalPlayer
assert(player, "Run on the client")
assert(Config.AllowOtherPlace or game.PlaceId == Config.ExpectedPlaceId, "Unexpected PlaceId")
local clock = os.clock
local start = clock()
local running, active, busy = true, nil, false
local tracked, connections = {}, {}
local nextId, nextAttempt, nextGlobal, probes = 0, 0, 0, 0
local heldPrompt
local report = {
    version = 1, placeId = game.PlaceId, config = Config,
    capabilities = {}, attempts = {}, lifecycle = {}, errors = {},
    discoveredPrompts = 0, discoveredClickDetectors = 0,
    counts = {}, byMethod = {}, resourceTypes = {}, totalAttempts = 0,
    droppedRecords = 0, droppedLifecycle = 0, eventTotals = {},
    export = {}, notes = {
        "Inventory increases are observed client state; causal attribution is not guaranteed.",
        "Disappearance cannot distinguish depletion from streaming without server instrumentation.",
        "No server remotes are discovered or invoked. No activation distances are modified.",
    },
}
local apis = {}
for _, name in ipairs({"fireproximityprompt", "fireclickdetector", "setclipboard", "getclipboard", "writefile", "readfile"}) do
    local f = env[name] or _G[name]
    apis[name] = type(f) == "function" and f or nil
    report.capabilities[name] = {available = apis[name] ~= nil, calls = 0, errors = 0}
end
report.capabilities.hold = {available = true, status = "ProximityPrompt InputHoldBegin/End; invocation verified per attempt"}
report.capabilities.instant = {available = true, status = "InputHoldBegin/End immediately; does not bypass server hold requirements"}
local function bounded(list, value, max)
    if #list < max then list[#list + 1] = value; return true end
    return false
end
local function err(where, message)
    local s = tostring(message)
    local k = where .. ": " .. s
    report.errors[k] = (report.errors[k] or 0) + 1
end
local function connect(signal, fn, list)
    local c = signal:Connect(fn)
    list[#list + 1] = c
end
local function lifecycle(r, kind, detail)
    if not bounded(report.lifecycle, {time = clock()-start, id = r.id, kind = kind, detail = detail}, Config.MaxRecords) then
        report.droppedLifecycle = report.droppedLifecycle + 1
    end
end
local function position(target)
    local p = target.Parent
    if p and p:IsA("Attachment") then return p.WorldPosition end
    if p and p:IsA("BasePart") then return p.Position end
    if p and p:IsA("Model") then return p:GetPivot().Position end
end
local function rootPosition()
    local c = player.Character
    local root = c and c:FindFirstChild("HumanoidRootPart")
    return root and root.Position
end
local function distance(target)
    local a, b = rootPosition(), position(target)
    return a and b and (a-b).Magnitude or math.huge
end
local function eligible(target)
    local world = workspace:FindFirstChild("SHC_World")
    if #Config.Roots > 0 then
        if not world then return false end
        local found = false
        for _, name in ipairs(Config.Roots) do
            local root = world:FindFirstChild(name)
            if root and target:IsDescendantOf(root) then found = true; break end
        end
        if not found then return false end
    end
    local name = string.lower(target:GetFullName())
    for _, s in ipairs(Config.ExcludeNames) do if string.find(name, s, 1, true) then return false end end
    if #Config.IncludeNames == 0 then return true end
    for _, s in ipairs(Config.IncludeNames) do if string.find(name, s, 1, true) then return true end end
    return false
end
local function state(r)
    local p = r.instance
    local s = {loaded = p:IsDescendantOf(workspace), distance = distance(p), parent = p.Parent and p.Parent:GetFullName() or "nil"}
    if r.prompt then
        s.enabled, s.hold, s.limit = p.Enabled, p.HoldDuration, p.MaxActivationDistance
        s.lineOfSight, s.action, s.object = p.RequiresLineOfSight, p.ActionText, p.ObjectText
    else s.enabled, s.hold, s.limit = true, 0, p.MaxActivationDistance end
    if s.distance == math.huge then s.distance = -1 end
    return s
end
local function inventory()
    local result = {}
    local backpack = player:FindFirstChildOfClass("Backpack")
    for _, container in ipairs({backpack or false, player.Character or false}) do
        if container then
            for _, item in ipairs(container:GetChildren()) do
                if item:IsA("Tool") then
                    local k = "tool:" .. item.Name
                    result[k] = (result[k] or 0) + 1
                end
            end
        end
    end
    for _, name in ipairs(Config.InventoryValues) do
        local folder = player:FindFirstChild(name)
        if folder then
            for _, v in ipairs(folder:GetDescendants()) do
                if v:IsA("IntValue") or v:IsA("NumberValue") then result[v:GetFullName()] = v.Value end
            end
        end
    end
    for _, name in ipairs(Config.InventoryAttributes) do
        local v = player:GetAttribute(name)
        if type(v) == "number" then result["attribute:"..name] = v end
    end
    return result
end
local function event(r, name)
    report.eventTotals[name] = (report.eventTotals[name] or 0) + 1
    if active and active.id == r.id then
        local t = clock()
        bounded(active.events, {name = name, time = t-start, elapsed = t-active.started,
            distance = distance(r.instance)}, Config.MaxEventsPerRecord)
        if name == "PromptTriggered" or name == "MouseClick" then active.triggered = true end
        if name == "PromptButtonHoldBegan" then active.holdBegan = t-start end
        if name == "PromptButtonHoldEnded" then active.holdEnded = t-start end
    end
end
local finish, beginAttempt
local function track(p)
    if tracked[p] or not (p:IsA("ProximityPrompt") or p:IsA("ClickDetector")) then return end
    nextId = nextId + 1
    local r = {instance=p, id=nextId, prompt=p:IsA("ProximityPrompt"), connections={}, nextAt=0,
        failures=0, methodIndex=0, inside=false}
    tracked[p] = r
    local field = r.prompt and "discoveredPrompts" or "discoveredClickDetectors"
    report[field] = report[field] + 1
    local resourceType = p.Parent and p.Parent.Name or p.Name
    r.resourceType = resourceType
    report.resourceTypes[resourceType] = (report.resourceTypes[resourceType] or 0) + 1
    lifecycle(r, "loaded_or_respawned", p:GetFullName())
    connect(p.Changed, function(property)
        if property == "Enabled" or property == "HoldDuration" or property == "MaxActivationDistance"
            or property == "RequiresLineOfSight" or property == "Parent" or property == "ActionText" or property == "ObjectText" then
            r.nextAt, r.failures = 0, 0
            lifecycle(r, "property", property)
            if property == "Enabled" and active and active.id == r.id then active.resource = true end
        end
    end, r.connections)
    if not r.prompt then
        connect(p.MouseClick, function(who)
            if who == player then
                if not active and clock()-start < Config.ManualSeconds and eligible(p) then beginAttempt(r,"manual",true) end
                event(r,"MouseClick")
            end
        end, r.connections)
    end
end
local function untrack(p)
    local r = tracked[p]
    if not r then return end
    lifecycle(r,"unloaded_or_destroyed",p.Name)
    if active and active.id == r.id then active.unloaded = true end
    Core.disconnect(r.connections)
    tracked[p] = nil
end
local function invoke(a, fn)
    a.invocationPending = true
    local t = clock()
    local ok, value = pcall(fn)
    a.invocationPending = nil
    a.invocationSeconds = clock()-t
    a.returnValue = tostring(value)
    a.returnType = typeof(value)
    a.invocations = a.invocations or {}
    a.invocations[#a.invocations+1] = {duration=a.invocationSeconds, ok=ok, value=a.returnValue, valueType=a.returnType}
    if not ok then a.error = tostring(value); err(a.method,value) end
    local cap = report.capabilities[a.method]
    if cap then cap.calls = (cap.calls or 0)+1; cap.errors = (cap.errors or 0)+(ok and 0 or 1) end
end
beginAttempt = function(r, method, manual)
    if active then return end
    nextAttempt = nextAttempt+1
    local before = state(r)
    local a = {number=nextAttempt, id=r.id, path=r.instance:GetFullName(), resourceType=r.resourceType,
        method=method, started=clock(), time=clock()-start, before=before, inventoryBefore=inventory(),
        events={}, manual=manual or false, outOfRange=before.distance < 0 or before.distance > before.limit,
        startPosition=rootPosition(), deadline=clock()+Config.ObservationSeconds}
    active, busy = a, true
    if not before.loaded then a.unloaded=true
    elseif not before.enabled then a.disabled=true
    elseif not manual then
        if method == "hold" or method == "instant" then
            if not r.prompt then a.unsupported=true
            else
                invoke(a,function() r.instance:InputHoldBegin() end)
                if not a.error then
                    heldPrompt = r.instance
                    a.releaseAt = clock() + (method == "hold" and before.hold or 0)
                    a.deadline = a.releaseAt + Config.ObservationSeconds
                end
            end
        elseif method == "fireproximityprompt" and r.prompt and apis[method] then
            invoke(a,function() return apis[method](r.instance) end)
        elseif method == "fireclickdetector" and not r.prompt and apis[method] then
            invoke(a,function() return apis[method](r.instance) end)
        else a.unsupported=true end
    end
end
finish = function(reason)
    local a = active
    if not a then return end
    a.interrupted = reason ~= nil
    local r
    for _, item in pairs(tracked) do if item.id == a.id then r=item; break end end
    if r then
        a.after=state(r)
        if a.after.enabled ~= a.before.enabled then a.resource=true end
    else a.unloaded=true end
    a.inventoryAfter=inventory()
    a.inventoryDelta={}
    for k,v in pairs(a.inventoryAfter) do
        local d=v-(a.inventoryBefore[k] or 0)
        if d ~= 0 then a.inventoryDelta[k]=d end
        if d > 0 then a.inventory=true end
    end
    local pos=rootPosition()
    a.movementStuds = pos and a.startPosition and (pos-a.startPosition).Magnitude or nil
    a.startPosition=nil
    a.latency=clock()-a.started
    a.started=nil
    a.classification=Core.classify(a)
    a.observationTimedOut=not a.inventory and not a.resource and not a.unloaded
    report.totalAttempts=report.totalAttempts+1
    report.counts[a.classification]=(report.counts[a.classification] or 0)+1
    local m=report.byMethod[a.method] or {attempts=0, totalLatency=0, results={}}
    report.byMethod[a.method]=m
    m.attempts=m.attempts+1; m.totalLatency=m.totalLatency+a.latency
    m.averageLatency=m.totalLatency/m.attempts
    m.results[a.classification]=(m.results[a.classification] or 0)+1
    local range=a.outOfRange and "outOfRange" or "inRange"
    report[range]=(report[range] or 0)+1
    if not bounded(report.attempts,a,Config.MaxRecords) then report.droppedRecords=report.droppedRecords+1 end
    if r then
        r.failures=(a.inventory or a.resource) and 0 or r.failures+1
        r.nextAt=clock()+Core.backoff(r.failures)
    end
    active,busy=nil,false
    nextGlobal=clock()+Config.Interval
end
for _, definition in ipairs({
    {PPS.PromptButtonHoldBegan,"PromptButtonHoldBegan"},
    {PPS.PromptButtonHoldEnded,"PromptButtonHoldEnded"},
    {PPS.PromptTriggered,"PromptTriggered"},
}) do
    connect(definition[1],function(p, who)
        if who and who ~= player then return end
        local r=tracked[p]
        if not r then return end
        if not active and clock()-start < Config.ManualSeconds and eligible(p) then beginAttempt(r,"manual",true) end
        event(r,definition[2])
        if active and active.id==r.id and active.manual then
            active.deadline=clock()+Config.ObservationSeconds+
                (definition[2]=="PromptButtonHoldBegan" and p.HoldDuration or 0)
        end
    end,connections)
end
connect(workspace.DescendantAdded,track,connections)
connect(workspace.DescendantRemoving,untrack,connections)
for _,p in ipairs(workspace:GetDescendants()) do track(p) end

local accumulator=0
local function step(dt)
    if not running then return end
    accumulator=accumulator+dt
    if accumulator < Config.Tick then return end
    accumulator=0
    local now=clock()
    if active then
        if active.invocationPending then
            if now >= active.deadline then
                active.invocationTimeout=true
                -- Stop rather than accumulating concurrent blocked executor calls.
                if env[key] then env[key].stop("activation invocation timeout") end
            end
            return
        end
        if active.releaseAt and now >= active.releaseAt then
            local p=heldPrompt
            heldPrompt=nil; active.releaseAt=nil
            invoke(active,function() return p:InputHoldEnd() end)
        end
        if now >= active.deadline then finish() end
        return
    end
    if busy or now < nextGlobal or now-start < Config.ManualSeconds or not rootPosition() then return end
    local best,bestDistance,probe=nil,math.huge,nil
    for p,r in pairs(tracked) do
        if eligible(p) then
            local d=distance(p)
            local enabled=not r.prompt or p.Enabled
            local due=Core.due(r,now,d,p.MaxActivationDistance)
            if enabled and due and d < bestDistance then best,bestDistance=r,d end
            if enabled and not r.inside and now >= r.nextAt and d <= Config.OutOfRangeMaxDistance then probe=r end
        end
    end
    if not best and probes < Config.OutOfRangeBudget then best=probe; if best then probes=probes+1 end end
    if best then
        local methods={}
        for _,m in ipairs(Config.Methods) do
            if (best.prompt and m ~= "fireclickdetector") or (not best.prompt and m == "fireclickdetector") then methods[#methods+1]=m end
        end
        if #methods > 0 then
            best.methodIndex=best.methodIndex % #methods+1
            beginAttempt(best,methods[best.methodIndex],false)
        end
    end
end
connect(RunService.Heartbeat,function(dt)
    local ok,e=pcall(step,dt)
    if not ok then err("scheduler",e); if active then active.error=tostring(e); finish("scheduler error") end end
end,connections)

local function export()
    report.runtime=clock()-start
    report.explanations={
        "NO_RESPONSE may indicate input focus, method incompatibility, cooldown, depletion, or unobservable server rejection; client evidence cannot distinguish these.",
        "LOCAL_EVENT_ONLY proves client event handling only. OUT_OF_RANGE is geometry, even if a local event fires.",
        "Compare byMethod and ordered events against manual records. Missing manual records may indicate observation setup or no manual interaction.",
        "Repeated in-range failures with successful manual records implicate activation or server validation; no definitive server diagnosis is possible here.",
    }
    local function encode() return HTTP:JSONEncode(report) end
    local function output(name, reader, value)
        if not apis[name] then return {status="unsupported"} end
        local ok,e=pcall(apis[name], value)
        if not ok then return {status="error",error=tostring(e)} end
        if not apis[reader] then return {status="invoked_unverified"} end
        local readOk,read=pcall(apis[reader])
        return {status=readOk and read==value and "verified" or "verification_failed"}
    end
    -- Two passes: the final payload contains initial read-back results.
    -- Final write results are also printed and retained in getgenv().
    local payload=encode()
    report.export.clipboard=output("setclipboard","getclipboard",payload)
    local function file(value)
        if not apis.writefile then return {status="unsupported"} end
        local ok,e=pcall(apis.writefile,Config.FileName,value)
        if not ok then return {status="error",error=tostring(e)} end
        if not apis.readfile then return {status="invoked_unverified"} end
        local good,read=pcall(apis.readfile,Config.FileName)
        return {status=good and read==value and "verified" or "verification_failed"}
    end
    report.export.file=file(payload)
    payload=encode()
    local finalClipboard=output("setclipboard","getclipboard",payload)
    local finalFile=file(payload)
    env.__NinjaDiagnosticsLastReport=report
    env.__NinjaDiagnosticsLastJSON=payload
    env.__NinjaDiagnosticsExportStatus={clipboard=finalClipboard,file=finalFile}
    print("Ninja diagnostics stopped: "..report.totalAttempts.." attempts; export "..HTTP:JSONEncode(env.__NinjaDiagnosticsExportStatus))
end
local stopping=false
env[key]={stop=function(reason)
    if stopping then return end
    stopping=true; running=false
    Core.disconnect(connections)
    if heldPrompt then pcall(function() heldPrompt:InputHoldEnd() end); heldPrompt=nil end
    if active then finish(reason or "stop") end
    for _,r in pairs(tracked) do Core.disconnect(r.connections) end
    tracked={}
    env[key]=nil
    local ok,e=pcall(export)
    if not ok then env.__NinjaDiagnosticsLastReport=report; warn("Export failed: "..tostring(e)) end
end}
print("Ninja diagnostics enabled. Manual comparison: "..Config.ManualSeconds.."s. Execute again to stop/export.")
