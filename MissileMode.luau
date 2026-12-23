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
local message=label(320,22,.12,50)
message.Visible=false
local function display()
    gui:SetAttribute("FlightActive",live~=nil)
    gui:SetAttribute("Armed",armed)
    gui.Enabled=armed or count>0 or message.Visible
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
local function shooterTagMatches(r)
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
        and r.AssemblyMass>0 and r.AssemblyMass<math.huge and shooterTagMatches(r)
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

-- Cancellation must never launch a part or redirect it to a new player.
-- Stop local motion once, then leave disposal to the original game.
local function stopReleasedPart(r)
    if eligible(r) then command(r,Vector3.zero) end
end
local function clearRack()
    for i,a in pairs(reserve) do
        stopReleasedPart(a.r)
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
    if not root or root~=carrier then clearRack() return end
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
    if count==0 then clearRack() return end
    rackLabel.Visible=true
    rackLabel.Text=string.format("AEGIS   %d/%d   %s",ready,count,
        lagging>0 and "RETRYING" or ready<count and "RETURNING" or "LOCAL")
end

-- Connor Vision's active team list. Unknown and neutral teams cannot deploy.
local teams={["Green Team"]=true,["Desert Team"]=true,["Cave Team"]=true,
    ["Jungle Team"]=true,["Snow Team"]=true}
local function team(p)
    local t=p.Team
    return not p.Neutral and t and teams[t.Name] and t.Name or nil
end
local function opponent(p)
    local home,away=team(player),team(p)
    if p==player or p.Parent~=Players or not home or not away or home==away then return end
    local ch=p.Character
    local h=ch and ch:FindFirstChildOfClass("Humanoid")
    if h and h.Health>0 then return ch:FindFirstChild("HumanoidRootPart") end
end
local flights={}
local launchAt=0
-- Read-only client observations. A nearby Explosion is not a hit receipt and
-- neither a local position nor a shooter tag establishes network ownership.
local audits, effects = {}, {}
local function observeVolley(kind,items)
    local batch={kind=kind,session=kind=="RC" and live or nil,total=#items,tracked={},started=0,moved=0,still=0,
        removed=0,hidden=0,visibleFX=0,hiddenFX=0,reasons={},late=0}
    for _,entry in ipairs(items) do
        local a=kind=="H" and reserve[entry] or entry
        local r=a.r
        batch.tracked[r]={slot=kind=="H" and entry or nil,last=r.Position}
    end
    audits[batch]=true
end
local function observeEffect(obj)
    if not next(audits) or not obj:IsA("Explosion") then return end
    if #effects>=128 then table.remove(effects,1) end
    effects[#effects+1]={time=clock(),position=obj.Position,
        visible=obj.Visible and (obj.LocalTransparencyModifier or 0)<1}
end
local function finishSample(batch,s)
    local closest,match=24,nil
    for _,fx in ipairs(effects) do
        if math.abs(fx.time-s.ended)<=.4 then
            local distance=(fx.position-s.last).Magnitude
            if distance<closest then closest,match=distance,fx end
        end
    end
    if match then
        if match.visible then batch.visibleFX=batch.visibleFX+1
        else batch.hiddenFX=batch.hiddenFX+1 end
    end
end
local function sampleLocalView()
    if not next(audits) then return end
    local now=clock()
    while effects[1] and now-effects[1].time>1.25 do table.remove(effects,1) end
    for batch in pairs(audits) do
        for r,s in pairs(batch.tracked) do
            if s.released and not s.ended then
                if not r:IsDescendantOf(workspace) then
                    batch.removed=batch.removed+1
                    batch.late=batch.late+1
                    s.ended=now
                else
                    s.last=r.Position
                    if now-s.released>=2 then s.ended=now end
                end
            elseif s.ended then
                if now-s.ended>=.45 then
                    if s.started then finishSample(batch,s) end
                    batch.tracked[r]=nil
                end
            else
                local present=r:IsDescendantOf(workspace)
                local slot=s.slot and reserve[s.slot]
                local active=batch.kind=="H" and flights[r]~=nil
                    or batch.kind=="RC" and live==batch.session
                if present and active then
                    local pos=r.Position
                    if batch.kind=="H" then s.flight=flights[r] end
                    if not s.started then
                        s.started=true
                        s.sampleAt=now
                        s.samplePos=pos
                        batch.started=batch.started+1
                    end
                    if not s.hidden and (r.Transparency>=1 or (r.LocalTransparencyModifier or 0)>=1) then
                        s.hidden=true
                        batch.hidden=batch.hidden+1
                    end
                    if not s.moved and (pos-s.samplePos).Magnitude>=1 then
                        s.moved=true
                        batch.moved=batch.moved+1
                    end
                    if batch.kind=="H" and now-s.sampleAt>=.5 then
                        if not s.still and (pos-s.samplePos).Magnitude<1 then
                            s.still=true
                            batch.still=batch.still+1
                        end
                        s.sampleAt,s.samplePos=now,pos
                    end
                    s.last=pos
                elseif not present or batch.kind=="RC" or s.started or not slot or slot.r~=r or not slot.order then
                    if batch.kind=="H" then
                        local reason=s.flight and s.flight.endReason
                        reason=reason or (not present and "removed" or not s.started and "not launched" or "control ended")
                        batch.reasons[reason]=(batch.reasons[reason] or 0)+1
                    end
                    if batch.kind=="H" and present and s.started then
                        s.released=now
                        s.last=r.Position
                    else
                        s.ended=now
                        if not present then batch.removed=batch.removed+1 end
                    end
                end
            end
        end
        if not next(batch.tracked) then
            local stall=batch.kind=="H" and (" | paused motion "..batch.still) or ""
            if batch.kind=="H" then
                local summary={}
                for why,n in pairs(batch.reasons) do table.insert(summary,why.."="..n) end
                table.sort(summary)
                stall=stall.." | "..table.concat(summary,", ").." | late removals "..batch.late
            end
            print(string.format("[Eclipse/local] %s | active %d/%d | moved %d%s | removed %d | transparent %d | endpoints near Explosion (enabled/hidden) %d/%d",
                batch.kind,batch.started,batch.total,batch.moved,stall,batch.removed,batch.hidden,batch.visibleFX,batch.hiddenFX))
            audits[batch]=nil
        end
    end
    if not next(audits) then effects={} end
end
local untilTime=0
local function notify(text)
    message.Text=text
    message.Visible=true
    untilTime=clock()+2
    gui.Enabled=true
end
local function deploy()
    local root=frame()
    if not root then return end
    -- Repeated H presses must not stack orders for the same player.
    local busy={}
    for _,a in pairs(reserve) do
        if a.order then busy[a.order.p]=true end
    end
    for _,a in pairs(flights) do busy[a.p]=true end
    local targets,slots={},{}
    for _,other in ipairs(Players:GetPlayers()) do
        local body=opponent(other)
        if body and not busy[other] then table.insert(targets,{p=other,body=body,d=(body.Position-root.Position).Magnitude}) end
    end
    if #targets==0 then notify("ECLIPSE   NO NEW TARGETS") return end
    table.sort(targets,function(a,b)return a.d<b.d end)
    for i,a in pairs(reserve) do
        if not a.order and a.t>=a.finish and eligible(a.r)
          and (a.r.Position-root.Position-a.dest).Magnitude<2 then table.insert(slots,i) end
    end
    if #slots==0 then notify("ECLIPSE   NO READY ROCKETS") return end
    table.sort(slots)
    while #slots>#targets do table.remove(slots) end
    launchAt=math.max(launchAt,clock())
    for j,i in ipairs(slots) do
        local a=reserve[i]
        local t=targets[j]
        a.order={p=t.p,body=t.body,at=launchAt}
        launchAt=launchAt+.14
    end
    observeVolley("H",slots)
    notify(string.format("ECLIPSE   %d QUEUED   %d TARGETS",#slots,math.min(#targets,#slots)))
end
-- Look for a clear detour above or around the first obstacle. Keep it until
-- passed so small changes to the camera or target don't flip the route.
local function route(a,pos,goal)
    local function blocked(from,to)
        local d=to-from
        if d.Magnitude<.1 then return nil end
        return workspace:Spherecast(from,2.5,d.Unit*math.min(350,d.Magnitude),a.params)
    end
    if a.way and (a.way-pos).Magnitude>4 and not blocked(pos,a.way) then return a.way end
    local hit=blocked(pos,goal)
    if not hit then a.way=nil return goal end
    a.way=nil
    local dir=(goal-pos).Unit
    local side=dir:Cross(Y)
    side=side.Magnitude>.01 and side.Unit or Vector3.new(1,0,0)
    local before=pos+dir*math.max(0,hit.Distance-15)
    local best,score=nil,math.huge
    for _,span in ipairs({26,55,100}) do
        for _,axis in ipairs({Y,side,-side}) do
            local point=before+axis*span
            if not blocked(pos,point) then
                local nextHit=blocked(point,goal)
                local cost=(point-pos).Magnitude+(goal-point).Magnitude+(nextHit and 500 or 0)
                if cost<score then best,score=point,cost end
            end
        end
        if best and not blocked(best,goal) then break end
    end
    a.way=best
    return best
end
local function cancelFlights()
    for r in pairs(flights) do
        stopReleasedPart(r)
        flights[r].endReason="Eclipse ended"
        flights[r]=nil
    end
    launchAt=0
end
local function commandStep(dt)
    local now=clock()
    if message.Visible and now>=untilTime then message.Visible=false display() end
    if not next(flights) and count==0 then return end
    local root=frame()
    if not root then cancelFlights() return end
    for i,a in pairs(reserve) do
        local order=a.order
        if order and opponent(order.p)~=order.body then
            a.order=nil
        elseif order and now>=order.at then
            local r=a.r
            a.order=nil
            if eligible(r) then
                local params=RaycastParams.new()
                params.FilterType=Enum.RaycastFilterType.Exclude
                params.FilterDescendantsInstances={r,order.p.Character}
                params.RespectCanCollide=true
                flights[r]={p=order.p,body=order.body,params=params,start=now,check=0,
                    vel=root.AssemblyLinearVelocity+Y*55,
                    side=forward:Cross(Y)*(((i-1)%width-3)*6)}
                reserve[i]=nil
                count=count-1
            end
        end
    end
    if count==0 and carrier then clearRack() end
    for r,a in pairs(flights) do
        local age=now-a.start
        if not eligible(r) then
            a.endReason=r:IsDescendantOf(workspace) and "part changed" or "removed"
            flights[r]=nil
        elseif opponent(a.p)~=a.body or age>15 then
            a.endReason=age>15 and "timeout" or "target unavailable"
            stopReleasedPart(r)
            flights[r]=nil
        else
            local pos=r.Position
            local desired
            if age<.38 then
                desired=root.AssemblyLinearVelocity+Y*62+a.side
            else
                local goal=a.body.Position
                if now>=a.check or (a.way and (a.way-pos).Magnitude<4) then
                    a.check=now+.09
                    a.blocked=not route(a,pos,goal)
                end
                local delta=(a.way or goal)-pos
                if a.blocked or delta.Magnitude<.05 then
                    desired=Vector3.zero
                else
                    desired=delta.Unit*(a.way and math.clamp(delta.Magnitude*3,30,105) or CRUISE)
                end
            end
            a.vel=a.vel:Lerp(desired,1-math.exp(-dt*(a.way and 18 or 11)))
            command(r,a.vel)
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
        print(string.format("[MissileMode] Saw %d | matched %d | local response %d",w.seen,w.matched,#w.items))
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
        if live then
            live.center=c
            observeVolley("RC",live.items)
        end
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
bind(workspace.DescendantAdded,observeEffect)
bind(Run.Heartbeat,sampleLocalView)
scanFolders(true)
bind(Input.InputBegan,function(key,processed)
    if key.KeyCode==K.End and (live or watch or shot) then
        local s=live
        leave()
        if s and s.paused then storeFlight(s) end
        return
    end
    if processed or Input:GetFocusedTextBox() then return end
    if key.KeyCode==K.H and not live then deploy() return end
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
bind(player.CharacterRemoving,function() cancelFlights() clearRack() leave() end)
bind(Run.PreSimulation,commandStep)
bind(Run.PreSimulation,stepRack)
bind(Run.PreSimulation,flight)
bind(Run.PreRender,render)
bind(gui.Destroying,function()
    cancelFlights()
    clearRack()
    armed=false
    leave()
    for _,connection in ipairs(hooks) do connection:Disconnect() end
end)
if typeof(script)=="Instance" and script:IsA("LocalScript") then
    bind(script.Destroying,function() gui:Destroy() end)
end
print("[MissileMode] Ready. G toggles Missile Mode. End leaves the current flight.")
