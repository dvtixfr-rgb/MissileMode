-- ServerScriptService/EclipseProjectiles (ModuleScript). Server callers only.
-- Accepts the actual freshly spawned part, never a client-selected instance.
local Run = game:GetService("RunService")
assert(Run:IsServer(), "EclipseProjectiles runs on the game server")
local Players = game:GetService("Players")
local World = game:GetService("Workspace")
local Storage = game:GetService("ReplicatedStorage")
local impact = Storage:FindFirstChild("EclipseImpactV1")
if not impact then
    impact = Instance.new("RemoteEvent")
    impact.Name = "EclipseImpactV1"
    impact.Parent = Storage
end
assert(impact:IsA("RemoteEvent"), "EclipseImpactV1 name conflict")

local Service = {}
local active, assigned = {}, {}
local sequence = 0
local teams = {
    ["Green Team"]=true, ["Desert Team"]=true, ["Cave Team"]=true,
    ["Jungle Team"]=true, ["Snow Team"]=true,
}
local UP = Vector3.yAxis
local function direction(v)
    if typeof(v) ~= "Vector3" then return nil end
    local d = v.Magnitude
    if d > 0.0001 and d < math.huge then return v.Unit end
end

local function living(p)
    if not p or p.Parent ~= Players then return end
    local c = p.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    if h and h.Health > 0 then return c:FindFirstChild("HumanoidRootPart") end
end

local function enemy(p, other)
    if not other or p == other or p.Neutral or other.Neutral then return end
    local a,b = p.Team, other.Team
    if not a or not b or not teams[a.Name] or not teams[b.Name] or a.Name == b.Name then return end
    return living(other)
end

local function finish(s, reason, hit)
    if active[s.part] ~= s then return end
    active[s.part] = nil
    local bucket = assigned[s.owner]
    if s.target and bucket and bucket[s.target] == s then
        bucket[s.target] = nil
        if not next(bucket) then assigned[s.owner] = nil end
    end
    -- Retire first. Even a reentrant callback cannot produce a second impact.
    if hit then
        impact:FireAllClients(s.id, hit.Position)
    end
    s.part:Destroy()
    if hit and s.onHit then
        task.defer(function()
            local ok, err = pcall(s.onHit, s.owner, hit, s.id)
            if not ok then warn("Eclipse impact handler: " .. tostring(err)) end
        end)
    end
    if s.onEnd then task.defer(s.onEnd, reason, s.id) end
end

-- Angular limit independent of render FPS, including a complete reversal.
local function steer(current,goal,dt)
    local dot = math.clamp(current:Dot(goal),-1,1)
    local angle = math.acos(dot)
    local step = math.min(angle,dt*4.5)
    if angle <= step then return goal end
    local tangent = direction(goal-current*dot)
        or direction(current:Cross(UP)) or Vector3.xAxis
    return (current*math.cos(step)+tangent*math.sin(step)).Unit
end

local function cast(s,from,delta,params)
    local d = delta.Magnitude
    if d < .001 then return nil end
    if d > 900 then delta = delta.Unit*900 end
    return World:Spherecast(from,s.radius,delta,params)
end

-- Guidance may ignore the destination model. The collision sweep never does.
local function plan(s,goal)
    local pos = s.pos
    local function blocked(a,b) return cast(s,a,b-a,s.sight) end
    if s.way and (s.way-pos).Magnitude > 5 and not blocked(pos,s.way) then
        return
    end
    s.way = nil
    local direct = blocked(pos,goal)
    if not direct then return end
    local ray = direction(goal-pos)
    if not ray then return end
    local side = direction(ray:Cross(UP)) or Vector3.xAxis
    local base = pos+ray*math.max(0,direct.Distance-24)
    local cost = math.huge
    for _,span in ipairs({24,52,96}) do
        for _,axis in ipairs({UP,side,-side}) do
            local point = base+axis*span
            local toward = direction(point-pos)
            if toward and not blocked(pos,point) and not blocked(point,goal) then
                local score = (point-pos).Magnitude+(goal-point).Magnitude+18*(1-s.dir:Dot(toward))
                if score < cost then s.way,cost = point,score end
            end
        end
        if s.way then break end
    end
    -- With no navigable detour the swept collision resolves against the wall.
end

local function tickFlight(s,dt)
    if not s.part:IsDescendantOf(World) then return finish(s,"removed") end
    if living(s.owner) ~= s.pilot or s.owner.Team ~= s.team or s.owner.Neutral ~= s.neutral then
        return finish(s,"owner changed")
    end
    if s.target and enemy(s.owner,s.target) ~= s.body then return finish(s,"target lost") end
    s.age = s.age+dt
    if s.age >= 15 then return finish(s,"expired") end
    local aim = s.aim
    if s.body then
        local goal = s.body.Position
        if s.age >= s.check or (s.way and (s.way-s.pos).Magnitude <= 5) then
            plan(s,goal)
            s.check = s.age+.1
        end
        aim = direction((s.way or goal)-s.pos) or s.dir
    end
    local steps = math.max(1,math.ceil(dt*60))
    local step = dt/steps
    for _=1,steps do
        local rate = s.way and 84 or 135
        s.speed = s.speed+(rate-s.speed)*(1-math.exp(-step*7))
        s.dir = steer(s.dir,aim,step)
        local delta = s.dir*(s.speed*step)
        local hit = cast(s,s.pos,delta,s.collision)
        if hit then return finish(s,"impact",hit) end
        s.pos = s.pos+delta
    end
    -- Carry the previous up vector through vertical turns to avoid a roll flip.
    local up = s.up or UP
    if math.abs(s.dir:Dot(up))>.999 then
        up = math.abs(s.dir.Y)>.99 and Vector3.zAxis or UP
    end
    local facing = CFrame.lookAt(s.pos,s.pos+s.dir,up)
    s.up = facing.UpVector
    s.part.CFrame = facing*s.rotation
end

local function filter(ignore,group)
    local p = RaycastParams.new()
    p.FilterType = Enum.RaycastFilterType.Exclude
    p.FilterDescendantsInstances = ignore
    p.CollisionGroup = group
    return p
end

function Service.launch(part,options)
    assert(type(options)=="table","server launch options required")
    local owner = options.owner
    local pilot = living(owner)
    if not pilot then return nil,"owner unavailable" end
    if active[part] then return nil,"already flying" end
    if not part or not part:IsA("BasePart") or not part:IsDescendantOf(World) then
        return nil,"expected server projectile in Workspace"
    end
    local aim = direction(options.direction)
    if not aim then return nil,"invalid direction" end
    local target = options.target
    local body = enemy(owner,target)
    if target then
        if not body then return nil,"invalid target" end
        if assigned[owner] and assigned[owner][target] then return nil,"already assigned" end
    end
    local ignore = {part,owner.Character}
    if options.vehicle then table.insert(ignore,options.vehicle) end
    local collision = filter(ignore,part.CollisionGroup)
    local sightIgnore = {part,owner.Character}
    if options.vehicle then table.insert(sightIgnore,options.vehicle) end
    if body then table.insert(sightIgnore,target.Character) end
    local sight = filter(sightIgnore,part.CollisionGroup)
    sequence = sequence+1
    local s = {
        id=sequence,part=part,owner=owner,pilot=pilot,team=owner.Team,neutral=owner.Neutral,
        target=target,body=body,pos=part.Position,dir=aim,aim=aim,speed=60,
        age=0,check=0,collision=collision,sight=sight,rotation=options.rotation or CFrame.identity,
        radius=math.clamp(options.radius or .65,.1,4),onHit=options.onHit,onEnd=options.onEnd,
    }
    -- Server kinematics with swept contact. No Touched or duplicate physics mover.
    part.Anchored=true
    part.CanCollide=false
    part.CanTouch=false
    part.CanQuery=false
    active[part]=s
    if target then
        assigned[owner]=assigned[owner] or {}
        assigned[owner][target]=s
    end
    local handle={id=s.id}
    function handle:aim(v)
        local d=direction(v)
        if not d or active[part]~=s or s.target then return false end
        s.aim=d
        return true
    end
    function handle:cancel()
        finish(s,"cancelled")
    end
    return handle
end

Run.Heartbeat:Connect(function(dt)
    if dt<=0 then return end
    for _,s in pairs(active) do
        local ok,err=pcall(tickFlight,s,math.min(dt,.25))
        if not ok then
            warn("Eclipse flight "..s.id..": "..tostring(err))
            finish(s,"error")
        end
    end
end)
return Service
