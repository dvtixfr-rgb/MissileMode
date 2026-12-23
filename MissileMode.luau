-- MissileMode | G toggles on foot, End leaves one flight. Starts off.
-- Airborne Eclipse: G off fills empty slots on fire. G on controls the camera.
-- FastRocket and MultiRocket share mouse steering, U boost, K precision and L hold.
local Players = game:GetService("Players")
local Input = game:GetService("UserInputService")
local Run = game:GetService("RunService")
local player = Players.LocalPlayer
local guiRoot = player:WaitForChild("PlayerGui")
local K = Enum.KeyCode
local Y = Vector3.yAxis
local HORIZONTAL = true -- false restores the vertical stack
local CRUISE, BOOST, SLOW = 135, 400, 45
local SENSITIVITY = .0032
local MAX_PITCH = math.rad(87)
local NAME = "MissileModeLocal"
local armed = false
local count=0
local clock = os.clock
local live, shot, watch
local hooks = {}
local function bind(signal, fn)
    table.insert(hooks,signal:Connect(fn))
end

-- Replacing this script releases the previous camera before binding new input.
for _,name in ipairs({NAME,"MultiRocketCamLocal","RocketCamLocal"}) do
    local prior = guiRoot:FindFirstChild(name)
    if prior then prior:Destroy() end
end
local gui = Instance.new("ScreenGui")
gui.Name = NAME
gui.DisplayOrder = 10
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Enabled = false
gui.Parent = guiRoot
local function label(width,height,y,offset)
    local l = Instance.new("TextLabel")
    l.AnchorPoint = Vector2.new(.5,.5)
    l.Position = UDim2.new(.5,0,y,offset)
    l.Size = UDim2.fromOffset(width,height)
    l.Font = Enum.Font.Code
    l.TextSize = 15
    l.TextColor3 = Color3.fromRGB(237,255,245)
    l.TextStrokeTransparency = .5
    l.BackgroundColor3 = Color3.fromRGB(10,20,24)
    l.BackgroundTransparency = .25
    l.BorderSizePixel = 0
    l.Text = ""
    l.Parent = gui
    return l
end
local sight = label(24,24,.5,0)
sight.Text, sight.TextSize, sight.BackgroundTransparency = "+",23,1
local telemetry = label(420,25,.82,0)
local legend = label(438,23,.82,25)
legend.TextSize = 13
legend.Text = "U BOOST   K SLOW   L HOLD   END EXIT"


local badge = label(226,22,.12,0)
badge.Text = "G   MISSILE MODE ON"
local function jeepCamera()
    local taxi=guiRoot:FindFirstChild("MetersRunning")
    return taxi and taxi:GetAttribute("JeepCamera")==true
end
local function display()
    gui:SetAttribute("FlightActive",live~=nil)
    gui:SetAttribute("Armed",armed)
    gui.Enabled=armed or count>0
    badge.Visible=armed and not live
    sight.Visible=live~=nil
    telemetry.Visible=live~=nil
    legend.Visible=live~=nil
end
local function pilot()
    local char = player.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    return hum and hum.Health>0 and char:FindFirstChild("HumanoidRootPart")
end

local function path(r)
    local f = r.Parent
    local d = f and f.Parent
    return d and d.Parent==workspace and d.Name=="Debris"
        and f.Name=="Explosives" and r.Name=="Rocket"
end
local function ownerOK(r)
    local uid = r:GetAttribute("ShooterUserId")
    if uid~=nil then return tonumber(uid)==player.UserId end
    local c = r:FindFirstChild("creator") or r:FindFirstChild("Creator")
    if c and c:IsA("ObjectValue") and c.Value then
        return c.Value==player or c.Value==player.Character
    end
    return true
end
local function eligible(r)
    return r and path(r) and not r.Anchored and r.AssemblyRootPart==r
        and r.AssemblyMass>0 and r.AssemblyMass<math.huge and ownerOK(r)
end
-- Capture before the click callback too. Spawn order is not guaranteed.
local function eclipse()
    local taxi=guiRoot:FindFirstChild("MetersRunning")
    if taxi and taxi:GetAttribute("EclipseActive")==true then
        return true
    end
end
local known = setmetatable({}, {__mode="k"})
local recent = {}
local function record(r,baseline)
    if known[r] or not r:IsA("BasePart") or not path(r) then return end
    known[r]=true
    if baseline or live or watch or (not armed and not eclipse()) then return end
    local now=clock()
    for obj,a in pairs(recent) do
        if now-a.time>3 or not obj.Parent then recent[obj]=nil end
    end
    recent[r]={r=r,start=r.Position,time=now}
end
local function scanFolders(baseline)
    -- Same-name containers are legal. Look in every matching branch.
    local branches=0
    for _,folder in ipairs(workspace:GetChildren()) do
        if folder.Name=="Debris" then
            for _,bin in ipairs(folder:GetChildren()) do
                if bin.Name=="Explosives" then
                    branches=branches+1
                    for _,part in ipairs(bin:GetChildren()) do record(part,baseline) end
                end
            end
        end
    end
    return branches
end
local function candidate(r)
    if not r:IsA("BasePart") then return end
    if shot and r.Name=="Rocket" and not path(r) then
        shot.other=r:GetFullName()
    end
    record(r,false)
end
local function collect(now)
    if now>=shot.nextScan then
        shot.branches=scanFolders(false)
        shot.nextScan=now+.06
    end
    for r,a in pairs(recent) do
        if a.time>=shot.time-.18 and not shot.items[r] then
            shot.items[r]=a
            shot.seen=shot.seen+1
            recent[r]=nil
        elseif a.time<shot.time-.18 then recent[r]=nil end
    end
end
local function markShot()
    if live or watch or not pilot() or jeepCamera() then return end
    local fast = player.Character:FindFirstChild("FastRocket")
    local multi = player.Character:FindFirstChild("MultiRocket")
    if fast and multi then return end
    local tool = fast or multi
    local handle = tool and tool:FindFirstChild("Handle",true)
    local cam = workspace.CurrentCamera
    if not handle or not handle:IsA("BasePart") or not cam then return end
    local m = Input:GetMouseLocation()
    local ray = cam:ViewportPointToRay(m.X,m.Y)
    if shot and (shot.first or clock()-shot.time<.25) then return end
    shot = {restock=not armed,single=fast~=nil,origin=handle.Position,time=clock(),aim=ray.Direction.Unit,
        right=cam.CFrame.RightVector,items={},seen=0,nextScan=0,branches=0,peak=0}
end
local reserve={}
local own=setmetatable({},{__mode="k"})
local function matches(a)
    local r = a.r
    for _,a in pairs(reserve) do if a.r==r then return false end end
    if not eligible(r) then return false end
    local v = r.AssemblyLinearVelocity
    local nominal=shot.single and 400 or 200
    if math.abs(v.Magnitude-nominal)>(shot.single and 95 or 45) then return false end
    local d = v.Unit
    local delta = a.start-shot.origin
    local along = delta:Dot(d)
    local lateral=(delta-d*along).Magnitude
    -- Outer barrels can start farther sideways than the center barrel.
    local aligned=d:Dot(shot.aim)>.76 and along>=-5 and along<=math.min(90,12+.29*v.Magnitude)
    if not aligned or lateral>(shot.single and 9 or 23) then return false end
    a.core=lateral<=12
    return true
end
local carrier,forward
local function frame()
    local taxi=guiRoot:FindFirstChild("MetersRunning")
    local link=taxi and taxi:FindFirstChild("EclipseRackRoot")
    local root=link and link.Value
    if root and root.Parent and not root.Anchored and eclipse() and pilot() then
        return root,taxi:GetAttribute("EclipseForward") or root.CFrame.LookVector
    end
end
-- Permanent slot IDs. Missing rockets never shift the rest of a wing.
local order={4,3,5,2,6,1,7}
local width=#order
local function slotOffset(i)
    local row=math.floor((i-1)/width)
    local lane=(i-1)%width-3
    local n=math.abs(lane)
    local spread=8+(row%2)*1.25
    return forward:Cross(Y)*(lane*spread)-forward*(17+n*5+row*16)+Y*(10+n*1.5+row*5)
end
local function ease(x)
    x=math.clamp(x,0,1)
    return x*x*(3-2*x)
end
local rackLabel=label(226,22,.12,25)
rackLabel.Visible=false
local function leave(reason)
    local s = live
    live,watch,shot = nil,nil,nil
    display()
    if s then
        local cam = s.cam
        if workspace.CurrentCamera==cam and cam.CameraType==Enum.CameraType.Scriptable then
            cam.CFrame,cam.Focus = s.frame,s.focus
            cam.FieldOfView = s.fov
            cam.CameraType = s.kind
        end
        Input.MouseBehavior = s.mouse
        Input.MouseIconEnabled = s.icon
    end
    if reason then print("[MissileMode] "..reason) end
end

local function enter(w)
    local cam = workspace.CurrentCamera
    if not cam or not pilot() or jeepCamera() then leave() return end
    local yaw = math.atan2(-w.dir.X,-w.dir.Z)
    local pitch = math.clamp(math.asin(math.clamp(w.dir.Y,-1,1)),-MAX_PITCH,MAX_PITCH)
    local rotation = CFrame.Angles(0,yaw,0)*CFrame.Angles(pitch,0,0)
    live = {r=w.r,items=w.items,gap=w.gap,cam=cam,frame=cam.CFrame,focus=cam.Focus,kind=cam.CameraType,
        mouse=Input.MouseBehavior,icon=Input.MouseIconEnabled,fov=cam.FieldOfView,
        yaw=yaw,pitch=pitch,heading=yaw,elevation=pitch,dir=rotation.LookVector,
        speed=CRUISE,bank=0,first=true,updateAt=0,launch=w.start,
        morph=0,origin=w.origin,center=w.r.Position}
    watch,shot = nil,nil
    cam.CameraType = Enum.CameraType.Scriptable
    Input.MouseBehavior = Enum.MouseBehavior.LockCenter
    Input.MouseIconEnabled = false
    display()
end
local function command(r,v)
    r:ApplyImpulse((v-r.AssemblyLinearVelocity)*r.AssemblyMass)
end
local function center(items)
    local total = Vector3.zero
    for _,a in ipairs(items) do total = total+a.r.Position end
    return total*(1/#items)
end

-- Never transfer the reserve to a character or another Jeep.
local function clearRack(release)
    local nearest,dist=nil,math.huge
    if release and count>0 then
        local origin=carrier and carrier.Position
        if origin then
            for _,other in ipairs(Players:GetPlayers()) do
                local ch=other~=player and other.Character
                local h=ch and ch:FindFirstChildOfClass("Humanoid")
                local body=ch and ch:FindFirstChild("HumanoidRootPart")
                if body and h and h.Health>0 then
                    local d=(body.Position-origin).Magnitude
                    if d<dist then nearest,dist=body.Position,d end
                end
            end
        end
    end
    for i,a in pairs(reserve) do
        if eligible(a.r) then
            local delta=nearest and nearest-a.r.Position or -Y
            local dir=delta.Magnitude>.01 and delta.Unit or -Y
            command(a.r,release and dir*CRUISE or Vector3.zero)
        end
        reserve[i]=nil
    end
    count,carrier,forward=0,nil,nil
    rackLabel.Visible=false
    display()
end

local function storeFlight(s)
    local root,axis=frame()
    if not root or (carrier and root~=carrier) then return end
    carrier,forward=root,forward or axis
    local right=forward:Cross(Y)
    local incoming,slots={},{}
    for _,a in ipairs(s.items) do
        if eligible(a.r) then table.insert(incoming,a.r) end
    end
    local row=0
    while #slots<#incoming do
        for _,lane in ipairs(order) do
            if #slots==#incoming then break end
            local i=row*width+lane
            if not reserve[i] then table.insert(slots,i) end
        end
        row=row+1
    end
    local ceiling=33+5*math.max(0,row-1)
    for _,a in pairs(reserve) do
        ceiling=math.max(ceiling,a.dest.Y+18)
    end
    table.sort(slots,function(a,b)
        local x,y=slotOffset(a):Dot(right),slotOffset(b):Dot(right)
        return x<y or (x==y and a<b)
    end)
    table.sort(incoming,function(a,b)
        return (a.Position-b.Position):Dot(right)<0
    end)
    -- The volley rises together, crosses above the rider, then descends in parallel.
    local lift,travel=.46,.55
    for j,i in ipairs(slots) do
        local r=incoming[j]
        local start=r.Position-root.Position
        local flat=start-Y*start.Y
        local dest=slotOffset(i)
        local level=ceiling+7*(j-1)
        local out=flat
        if flat.Magnitude<44 then
            local dir=s.dir-Y*s.dir.Y
            out=flat+(dir.Magnitude>.1 and dir.Unit or forward)*32
        end
        local top=out+Y*level
        local above=dest+Y*(level-dest.Y)
        lift=math.max(lift,(top-start).Magnitude/154)
        travel=math.max(travel,(above-top).Magnitude/154)
        reserve[i]={r=r,start=start,top=top,above=above,dest=dest,t=0,stall=0}
        count=count+1
    end
    for _,i in ipairs(slots) do
        reserve[i].lift=lift
        reserve[i].travel=travel
        reserve[i].finish=lift+travel+.62
    end
end

local function pathPoint(a,t)
    if t>=a.finish then return a.dest end
    if t<a.lift then return a.start:Lerp(a.top,ease(t/a.lift)) end
    t=t-a.lift
    if t<a.travel then return a.top:Lerp(a.above,ease(t/a.travel)) end
    return a.above:Lerp(a.dest,ease((t-a.travel)/.62))
end

local function stepRack(dt)
    if count==0 then return end
    local root=frame()
    if not root or root~=carrier then clearRack(true) return end
    local p,v=root.Position,root.AssemblyLinearVelocity
    dt=math.clamp(dt,.001,.1)
    local ready,lagging=0,0
    for i,a in pairs(reserve) do
        local r=a.r
        if not eligible(r) then
            reserve[i]=nil
            count=count-1
        else
            local offset=pathPoint(a,a.t)
            local errorPos=p+offset-r.Position
            local d=errorPos.Magnitude
            local done=a.t>=a.finish
            if done and d<1.5 then ready=ready+1 end
            -- Freeze the approach clock during a stall so recovery follows the same lane.
            if d<7 then a.t=math.min(a.t+dt,a.finish) end
            local drift=(pathPoint(a,a.t)-offset)*(1/dt)
            local correction=errorPos*math.min(12,.75/dt,165/math.max(.01,d))
            command(r,v+drift+correction)
            a.stall=d>7 and a.stall+dt or 0
            if a.stall>1.5 then lagging=lagging+1 end
        end
    end
    if count==0 then clearRack(false) return end
    rackLabel.Visible=true
    rackLabel.Text=string.format("AEGIS   %d/%d   %s",ready,count,
        lagging>0 and "RETRYING" or ready<count and "RETURNING" or "IN PLACE")
end

-- Track only the projectile containers used by this place. Never steer incoming parts.
local threats=setmetatable({},{__mode='k'})
local handled=setmetatable({},{__mode="k"})
local counterAt={}
local nextCheck,dodgeAt=0,0
local function observe(obj)
    local bin=obj.Parent
    local debris=bin and bin.Parent
    if not debris or debris.Name~="Debris" or debris.Parent~=workspace then return end
    local bullet=bin.Name=="Projectiles" and obj.Name=="Bullet"
    if not bullet and not (bin.Name=="Explosives" and
        (obj.Name=="Rocket" or obj.Name=="Missile" or obj.Name=="Part")) then return end
    if not threats[obj] and (obj:IsA("BasePart") or obj:IsA("Model")) then
        threats[obj]={bin=bin,bullet=bullet}
    end
end
local function source(obj,part)
    local id,conflict
    local function add(value)
        local uid=tonumber(value)
        if not uid or (id and uid~=id) then conflict=true else id=uid end
    end
    local function read(o)
        local uid=o:GetAttribute("ShooterUserId")
        if uid~=nil then add(uid) end
        for _,key in ipairs({"creator","Creator"}) do
            local c=o:FindFirstChild(key)
            if c and c:IsA("ObjectValue") and c.Value then
                local pl=c.Value:IsA("Player") and c.Value or Players:GetPlayerFromCharacter(c.Value)
                if pl then add(pl.UserId) else conflict=true end
            end
        end
    end
    read(obj)
    if obj~=part then read(part) end
    if not conflict then return id end
end
local function dodge(now,relative,miss)
    if now<dodgeAt then return end
    local axis=relative:Cross(Y)
    if axis.Magnitude<.1 then axis=forward and forward:Cross(Y) or Vector3.new(1,0,0) end
    axis=axis.Unit
    if axis:Dot(miss)>0 then axis=-axis end
    gui:SetAttribute("EvadeAxis",axis)
    gui:SetAttribute("EvadeTime",now)
    gui:SetAttribute("EvadeToken",now)
    dodgeAt=now+.85
end
-- Check a straight flight segment against the Jeep and other occupied slots.
local function clearPath(start,goal,root)
    local delta=goal-start
    local len=delta:Dot(delta)
    if len<1 then return false end
    local function near(point,radius)
        local k=math.clamp((point-start):Dot(delta)/len,0,1)
        return (start+delta*k-point).Magnitude<radius
    end
    if near(root.Position+Y*3,10) then return false end
    for _,a in pairs(reserve) do
        if (a.r.Position-start).Magnitude>.01 and near(a.r.Position,5) then return false end
    end
    return true
end
local function send(root,target,speed,deadline)
    local chosen,velocity,best=nil,nil,math.huge
    for i,a in pairs(reserve) do
        if a.t>=a.finish and eligible(a.r) and (a.r.Position-root.Position-a.dest).Magnitude<2 then
            local start=a.r.Position
            local delta=target.Position-start
            local v=target.AssemblyLinearVelocity
            local a2=speed*speed-v:Dot(v)
            local b=delta:Dot(v)
            local c=delta:Dot(delta)
            local discriminant=b*b+a2*c
            local denom=discriminant>=0 and math.sqrt(discriminant)-b or 0
            local flightTime=denom>.001 and c/denom or math.huge
            local aim=target.Position+v*math.min(flightTime,deadline)
            if flightTime<best and flightTime<deadline
                and clearPath(start,aim,root) then
                chosen,velocity,best=i,(aim-start).Unit*speed,flightTime
            end
        end
    end
    if not chosen then return end
    local r=reserve[chosen].r
    reserve[chosen]=nil
    count=count-1
    own[r]=true
    command(r,velocity)
    if count==0 then clearRack(false) end
    return r,best
end
local pending={}
local burst={}
local pressureUntil=0
local function pressure(now,part,diff,rel,eta)
    local a=threats[part]
    if a.seen then return end
    a.seen=true
    for i=#burst,1,-1 do
        if now-burst[i]>.8 then table.remove(burst,i) end
    end
    table.insert(burst,now)
    if #burst>=3 or now<pressureUntil or (count<2 and #burst>=2) then
        local side=rel:Cross(Y)
        if side.Magnitude<.01 then side=Vector3.new(1,0,0) end
        side=side.Unit
        if side:Dot(diff)>0 then side=-side end
        pressureUntil=now+math.clamp(eta+.32,.95,1.75)
        gui:SetAttribute("BreakAxis",side)
        gui:SetAttribute("BreakUntil",pressureUntil)
    end
end
-- Launching is not confirmation. Keep watching until the projectile leaves
-- the collision course, disappears, or exhausts its two attempts.
local function missed(state,part,now)
    local r=state.interceptor
    if not r then return false end
    if not r.Parent or now>=state.due then return true end
    if now<state.sent+.075 then return false end
    local gap=part.Position-r.Position
    local rel=part.AssemblyLinearVelocity-r.AssemblyLinearVelocity
    local t=-gap:Dot(rel)/math.max(.01,rel:Dot(rel))
    return t<0 or (gap+rel*t).Magnitude>5
end
local function defend()
    local root=frame()
    if not root then
        if next(pending) then pending={} end
        if next(handled) then handled=setmetatable({},{__mode="k"}) end
        if pressureUntil>0 or #burst>0 then
            burst={} pressureUntil=0 gui:SetAttribute("BreakUntil",0)
        end
        return
    end
    local now=clock()
    if now>=nextCheck then
        nextCheck=now+.25
        for _,d in ipairs(workspace:GetChildren()) do
            if d.Name=="Debris" then
                for _,f in ipairs(d:GetChildren()) do
                    if f.Name=="Explosives" or f.Name=="Projectiles" then
                        for _,obj in ipairs(f:GetChildren()) do observe(obj) end
                    end
                end
            end
        end
    end
    local queue={}
    for obj,a in pairs(threats) do
        if obj.Parent~=a.bin or not a.bin.Parent or a.bin.Parent.Parent~=workspace or own[obj] then
            threats[obj]=nil
            handled[obj]=nil
        else
            local part=obj:IsA("BasePart") and obj or obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart",true)
            if part and not part.Anchored and not own[part] and part.AssemblyLinearVelocity.Magnitude>8 then
                local rel=part.AssemblyLinearVelocity-root.AssemblyLinearVelocity
                local diff=part.Position-root.Position-Y*3
                local eta=-diff:Dot(rel)/math.max(.01,rel:Dot(rel))
                -- A stream aimed at the current location can miss a moving Jeep.
                -- Keep moving until those rounds pass, without spending rockets on misses.
                local travel=part.AssemblyLinearVelocity
                local aimTime=-diff:Dot(travel)/travel:Dot(travel)
                if not a.bullet and not a.seen and aimTime>0 and aimTime<1.65
                    and (diff+travel*aimTime).Magnitude<14 then
                    local who=source(obj,part)
                    if not who or who~=player.UserId then pressure(now,obj,diff,travel,aimTime) end
                end
                if eta>0 and eta<1.65 then
                    local miss=diff+rel*eta
                    if miss.Magnitude<9 then
                        local uid=source(obj,part)
                        if not uid or uid~=player.UserId then
                            if not a.bullet then pressure(now,obj,diff,part.AssemblyLinearVelocity,eta) end
                            table.insert(queue,{obj=obj,part=part,uid=uid,bullet=a.bullet,eta=eta,rel=rel,miss=miss})
                        end
                    end
                end
            end
        end
    end
    table.sort(queue,function(a,b)return a.eta<b.eta end)
    local breaking=now<pressureUntil
    local urgent=breaking
    for _,q in ipairs(queue) do
        local state=handled[q.obj]
        if not state then
            state={attempts=0,retry=0}
            handled[q.obj]=state
        end
        if missed(state,q.part,now) then
            state.interceptor=nil
            state.failed=true
        end
        local defer=breaking and q.eta>.55 and state.attempts==0
        if not q.bullet and not defer and not state.interceptor and state.attempts<2
            and q.eta>.14 and now>=state.retry and count>0 then
            local r,time=send(root,q.part,BOOST,q.eta-.06)
            state.retry=now+.065
            if r then
                state.interceptor=r
                state.sent=now
                state.due=now+time+.04
                state.attempts=state.attempts+1
            end
        end
        if not defer and (q.bullet or state.failed or not state.interceptor or q.eta<.45) then
            urgent=true
            dodge(now,q.rel,q.miss)
        end
        -- Queue once per confirmed attack. A follow-up during cooldown may
        -- still get a response if it is fresh when the reserve becomes free.
        if not q.bullet and q.uid and not state.queued then
            local pl=Players:GetPlayerByUserId(q.uid)
            if pl and pl~=player and pl.Character then
                state.queued=true
                local old=pending[q.uid]
                if old and old.char==pl.Character then
                    old.expires=now+1.1
                else
                    pending[q.uid]={pl=pl,char=pl.Character,at=math.max(now+.36,counterAt[q.uid] or 0),expires=now+1.1}
                end
            end
        end
    end
    for uid,a in pairs(pending) do
        if now>a.expires or a.pl.Parent~=Players or a.pl.Character~=a.char then
            pending[uid]=nil
        elseif not urgent and count>=3 and now>=a.at then
            local h=a.char:FindFirstChildOfClass("Humanoid")
            local target=a.char:FindFirstChild("HumanoidRootPart")
            a.at=now+.1
            if h and h.Health>0 and target and send(root,target,BOOST,5) then
                pending[uid]=nil
                counterAt[uid]=now+1
                break
            end
        end
    end
end

local function acquire()
    if watch then
        local w=watch
        w.frames=w.frames+1
        if w.frames<2 and clock()-w.time<.04 then return end
        local waiting=false
        for i=#w.items,1,-1 do
            local a=w.items[i]
            if not eligible(a.r) then
                table.remove(w.items,i)
            elseif not a.ok then
                local v=a.r.AssemblyLinearVelocity
                if math.abs(v:Dot(a.direction)-a.test)<=a.speed*.13 then
                    a.ok=true
                elseif clock()-w.time<.14 then
                    command(a.r,a.direction*a.test)
                    waiting=true
                else
                    table.remove(w.items,i)
                end
            end
        end
        if waiting then return end
        print(string.format("[MissileMode] Saw %d | matched %d | responsive %d",w.seen,w.matched,#w.items))
        if #w.items<((w.restock or w.single) and 1 or 2) then
            for _,a in ipairs(w.items) do command(a.r,a.velocity) end
            leave("No responsive group. Flight cancelled.")
            return
        end
        if w.restock then
            watch=nil
            if eclipse() then storeFlight(w) else
                for _,a in ipairs(w.items) do command(a.r,a.velocity) end
            end
            display()
            return
        end
        local c=center(w.items)
        for _,a in ipairs(w.items) do
            a.startOffset=a.r.Position-c
            a.lost=0
            command(a.r,w.dir*CRUISE)
        end
        w.r=w.items[math.ceil(#w.items/2)].r
        w.origin=c
        enter(w)
        if live then live.center=c end
        return
    end
    if not shot then return end
    local now=clock()
    collect(now)
    local items={}
    for _,a in pairs(shot.items) do
        if now-a.time>=.016 and matches(a) then
            if not shot.first then shot.first=now end
            table.insert(items,a)
        end
    end
    -- Admit a wide barrel only if it belongs to a tight burst with central shots.
    local core={}
    for _,a in ipairs(items) do if a.core then table.insert(core,a) end end
    for i=#items,1,-1 do
        local a=items[i]
        if not a.core then
            local paired=false
            for _,b in ipairs(core) do
                if math.abs(a.time-b.time)<=.32 and math.abs(a.start.Y-b.start.Y)<8
                    and a.r.AssemblyLinearVelocity.Unit:Dot(b.r.AssemblyLinearVelocity.Unit)>.85 then
                    paired=true break
                end
            end
            if not paired or #core<2 then table.remove(items,i) end
        end
    end
    shot.peak=math.max(shot.peak,#items)
    if not shot.first or now-shot.first<(shot.single and .015 or .065) then
        if now-shot.time>2.6 then
            leave(string.format("Folders %d | new rockets %d | launch matches %d | other path %s",
                shot.branches,shot.seen,shot.peak,shot.other or "-"))
        end
        return
    end
    if shot.restock and now-shot.first<.16 then return end
    if not shot.single and #items<7 and now-shot.first<.34 then return end
    if (shot.single and #items~=1) or (not shot.single and (#items<2 or #items>10)) then
        leave(string.format("No clear volley (%d matching rockets).",#items))
        return
    end
    local dir=Vector3.zero
    local gap=5
    for _,a in ipairs(items) do
        a.velocity=a.r.AssemblyLinearVelocity
        a.speed=a.velocity.Magnitude
        a.direction=a.velocity.Unit
        dir=dir+a.direction
        gap=math.max(gap,a.r.Size.Magnitude+.75)
    end
    dir=dir.Unit
    local right=dir:Cross(Y)
    right=right.Magnitude>.1 and right.Unit or shot.right
    for _,a in ipairs(items) do
        if dir:Dot(a.direction)<.82 then leave("Scattered fragments ignored.") return end
        a.side=(a.r.Position-shot.origin):Dot(right)
    end
    table.sort(items,function(a,b) return a.side<b.side end)
    watch={restock=shot.restock,single=shot.single,seen=shot.seen,matched=#items,items=items,dir=dir,start=shot.origin,time=now,frames=0,gap=gap}
    print(string.format("[MissileMode] %d outgoing rockets",#items))
    shot=nil
    for _,a in ipairs(items) do
        own[a.r]=true
        a.test=a.speed*.72
        command(a.r,a.direction*a.test)
    end
end

local function smooth(t)
    t=math.clamp(t,0,1)
    return t*t*(3-2*t)
end
local function prune(s,dt)
    local n=#s.items
    for i=n,1,-1 do
        local a=s.items[i]
        if dt and a.expected and eligible(a.r) then
            local diff=(a.r.AssemblyLinearVelocity-a.expected).Magnitude
            a.lost=diff>math.max(36,a.expected.Magnitude*.38) and a.lost+dt or 0
        end
        if not eligible(a.r) or a.lost>.25 then table.remove(s.items,i) end
    end
    if #s.items==0 then leave("Volley ended.") return false end
    if #s.items~=n then
        print(string.format("[MissileMode] In flight: %d -> %d",n,#s.items))
        -- Never reorder survivors: closing a hole should not cross two paths.
        s.center=center(s.items)
        if s.paused then s.hold=s.center end
        s.r=s.items[math.ceil(#s.items/2)].r
        for _,a in ipairs(s.items) do a.startOffset=a.r.Position-s.center end
        s.morph=0
    end
    return true
end

local function flight(dt)
    if not armed then
        if not watch and not shot then return end
        if not eclipse() then leave() return end
    end
    if not pilot() or Input:GetFocusedTextBox() then
        if live or watch or shot then leave() end
        return
    end
    local s=live
    if not s then acquire() return end
    if s.cam~=workspace.CurrentCamera or s.cam.CameraType~=Enum.CameraType.Scriptable then leave() return end
    if not prune(s,dt) then return end
    local items=s.items
    local c=center(items)
    s.center=c
    local v
    if s.paused then
        local delta=s.hold-c
        s.speed=0
        v=delta*math.min(10,32/math.max(delta.Magnitude,.001))
    else
        local target=Input:IsKeyDown(K.K) and SLOW or Input:IsKeyDown(K.U) and BOOST or CRUISE
        s.speed=s.speed+math.clamp(target-s.speed,-1450*dt,850*dt)
        v=s.dir*s.speed
    end

    -- Separate the heights first, then draw in the lateral spread.
    -- Lift the center for a level launch so the lowest member clears the ground.
    local half=(#items-1)*s.gap*.5
    local desiredLift=half*math.clamp(1-math.abs(s.dir.Y)*3,0,1)
    if not HORIZONTAL and not s.paused and not s.formed then
        local remaining=s.origin.Y+desiredLift-c.Y
        if remaining>.2 and s.dir.Y>-.08 then
            v=v+Y*math.min(55,remaining*10)
        else
            s.formed=true
        end
    end
    s.morph=s.morph+dt
    local raise=smooth(s.morph/.36)
    local close=smooth((s.morph-.25)/.37)
    local step=math.min(15,.85/math.max(dt,.001))
    local side=Vector3.new(math.cos(s.heading),0,-math.sin(s.heading))
    local blend=smooth(s.morph/.38)
    local peak=0
    for i,a in ipairs(items) do
        local y=(i-(#items+1)*.5)*s.gap
        local from=a.startOffset
        local offset
        if HORIZONTAL then
            -- World-level wing line: yaw follows flight, camera roll stays visual.
            offset=from*(1-blend)+side*(y*blend)
        else
            offset=(from-Y*from.Y)*(1-close)+Y*(from.Y+(y-from.Y)*raise)
        end
        a.correction=(offset-(a.r.Position-c))*step
        peak=math.max(peak,a.correction.Magnitude)
    end
    -- Common scaling keeps the corrections balanced around the group center.
    local factor=math.min(1,110/math.max(peak,.001))
    for _,a in ipairs(items) do
        a.expected=v+a.correction*factor
        command(a.r,a.expected)
    end
end

local function render(dt)
    local s = live
    if not s then return end
    local cam = s.cam
    if not prune(s) then return end
    if cam~=workspace.CurrentCamera or cam.CameraType~=Enum.CameraType.Scriptable then
        leave()
        return
    end
    Input.MouseBehavior = Enum.MouseBehavior.LockCenter
    local move = Input:GetMouseDelta()
    if not s.first then
        s.yaw = s.yaw-move.X*SENSITIVITY
        s.pitch = math.clamp(s.pitch-move.Y*SENSITIVITY,-MAX_PITCH,MAX_PITCH)
    end
    s.first = false
    local rate = 1-math.exp(-17*dt)
    local dx = math.clamp((s.yaw-s.heading)*rate,-5*dt,5*dt)
    s.heading = s.heading+dx
    s.elevation = s.elevation+math.clamp((s.pitch-s.elevation)*rate,-5*dt,5*dt)
    local roll = math.clamp(dx/math.max(dt,.001)*.078,-.34,.34)
    s.bank = s.bank+(roll-s.bank)*(1-math.exp(-8*dt))
    local rot = CFrame.Angles(0,s.heading,0)*CFrame.Angles(s.elevation,0,s.bank)
    s.dir = rot.LookVector
    local p = s.r.Position
    local eye = p+s.dir*(s.r.Size.Magnitude*.5+.3)
    cam.CFrame = CFrame.new(eye)*rot
    cam.Focus = CFrame.new(p+s.dir*45)
    cam.FieldOfView = cam.FieldOfView+(75+12*math.clamp(s.speed/BOOST,0,1)-cam.FieldOfView)*(1-math.exp(-7*dt))
    if clock()>=s.updateAt then
        s.updateAt = clock()+.1
        telemetry.Text = string.format("%s   x%d   %03d st/s   %d st from launch",
            s.paused and "HOLD" or #s.items==1 and "RC" or HORIZONTAL and "LINE" or "STACK", #s.items, math.floor(s.speed+.5),
            math.floor((p-s.launch).Magnitude+.5))
    end
end

display()
bind(workspace.DescendantAdded,candidate)
bind(workspace.DescendantAdded,observe)
scanFolders(true)
bind(Input.InputBegan,function(key,processed)
    if key.KeyCode==K.End and (live or watch or shot) then
        local s=live
        leave()
        if s and s.paused then storeFlight(s) end
        return
    end
    if processed or Input:GetFocusedTextBox() then return end
    if key.KeyCode==K.G then
        local char=player.Character
        local hum=char and char:FindFirstChildOfClass("Humanoid")
        if hum and hum.SeatPart and not live then return end
        badge.Text="G   MISSILE MODE ON"
        if shot or watch then leave() end
        armed=not armed
        recent={}
        if armed then scanFolders(true) display() else leave() end
        return
    end
    if not armed then
        if key.UserInputType==Enum.UserInputType.MouseButton1 and eclipse() then markShot() end
        return
    end
    if live then
        if key.KeyCode==K.L then
            live.paused=not live.paused
            live.hold=center(live.items)
        end
    elseif key.UserInputType==Enum.UserInputType.MouseButton1 then
        badge.Text="G   MISSILE MODE ON"
        markShot()
    end
end)
bind(Input.WindowFocusReleased,function() leave() end)
bind(Input.TextBoxFocused,function() leave() end)
bind(game:GetService("GuiService").MenuOpened,function() leave() end)
bind(player.CharacterRemoving,function() clearRack(true) leave() end)
bind(Run.PreSimulation,defend)
bind(Run.PreSimulation,stepRack)
bind(Run.PreSimulation,flight)
bind(Run.PreRender,render)
bind(gui.Destroying,function()
    clearRack()
    armed=false
    leave()
    for _,connection in ipairs(hooks) do connection:Disconnect() end
end)
if typeof(script)=="Instance" and script:IsA("LocalScript") then
    bind(script.Destroying,function() gui:Destroy() end)
end
print("[MissileMode] Ready. G toggles Missile Mode. End leaves the current flight.")
