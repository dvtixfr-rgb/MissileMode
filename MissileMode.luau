-- MissileMode | G toggles on foot, End leaves one flight. Starts off.
-- [Eclipse off] -- Airborne Eclipse: G off fills empty slots on fire. G on controls the camera.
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
-- [Eclipse off] local count=0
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
-- [Eclipse off] local message=label(320,22,.12,50)
-- [Eclipse off] message.Visible=false
local function display()
    gui:SetAttribute("FlightActive",live~=nil)
    gui:SetAttribute("Armed",armed)
-- [Eclipse off]     gui.Enabled=armed or count>0 or message.Visible
    gui.Enabled=armed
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
-- [Eclipse off] local function eclipse()
-- [Eclipse off]     local taxi=guiRoot:FindFirstChild("MetersRunning")
-- [Eclipse off]     if taxi and taxi:GetAttribute("EclipseActive")==true then
-- [Eclipse off]         return true
-- [Eclipse off]     end
-- [Eclipse off] end
local known = setmetatable({}, {__mode="k"})
local recent = {}
local function record(r,baseline)
    if known[r] or not r:IsA("BasePart") or not path(r) then return end
    known[r]=true
-- [Eclipse off]     if baseline or live or watch or (not armed and not eclipse()) then return end
    if baseline or live or watch or not armed then return end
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
-- [Eclipse off]     shot = {restock=not armed,single=fast~=nil,origin=handle.Position,time=clock(),aim=ray.Direction.Unit,
    shot = {single=fast~=nil,origin=handle.Position,time=clock(),aim=ray.Direction.Unit,
        right=cam.CFrame.RightVector,items={},seen=0,nextScan=0,branches=0,peak=0}
end
-- [Eclipse off] local reserve={}

local function matches(a)
    local r = a.r
-- [Eclipse off]     for _,a in pairs(reserve) do if a.r==r then return false end end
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
-- [Eclipse off] local carrier,forward
-- [Eclipse off] local function frame()
-- [Eclipse off]     local taxi=guiRoot:FindFirstChild("MetersRunning")
-- [Eclipse off]     local link=taxi and taxi:FindFirstChild("EclipseRackRoot")
-- [Eclipse off]     local root=link and link.Value
-- [Eclipse off]     if root and root.Parent and not root.Anchored and eclipse() and pilot() then
-- [Eclipse off]         return root,taxi:GetAttribute("EclipseForward") or root.CFrame.LookVector
-- [Eclipse off]     end
-- [Eclipse off] end
-- [Eclipse off] -- Permanent slot IDs. Missing rockets never shift the rest of a wing.
-- [Eclipse off] local order={4,3,5,2,6,1,7}
-- [Eclipse off] local width=#order
-- [Eclipse off] local function slotOffset(i)
-- [Eclipse off]     local row=math.floor((i-1)/width)
-- [Eclipse off]     local lane=(i-1)%width-3
-- [Eclipse off]     local n=math.abs(lane)
-- [Eclipse off]     local spread=8+(row%2)*1.25
-- [Eclipse off]     return forward:Cross(Y)*(lane*spread)-forward*(17+n*5+row*16)+Y*(10+n*1.5+row*5)
-- [Eclipse off] end
-- [Eclipse off] local function ease(x)
-- [Eclipse off]     x=math.clamp(x,0,1)
-- [Eclipse off]     return x*x*(3-2*x)
-- [Eclipse off] end
-- [Eclipse off] local rackLabel=label(226,22,.12,25)
-- [Eclipse off] rackLabel.Visible=false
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

-- [Eclipse off] -- Cancellation must never launch a part or redirect it to a new player.
-- [Eclipse off] -- Stop local motion once, then leave disposal to the original game.
-- [Eclipse off] local function stopReleasedPart(r)
-- [Eclipse off]     if eligible(r) then command(r,Vector3.zero) end
-- [Eclipse off] end
-- [Eclipse off] local function clearRack()
-- [Eclipse off]     for i,a in pairs(reserve) do
-- [Eclipse off]         stopReleasedPart(a.r)
-- [Eclipse off]         reserve[i]=nil
-- [Eclipse off]     end
-- [Eclipse off]     count,carrier,forward=0,nil,nil
-- [Eclipse off]     rackLabel.Visible=false
-- [Eclipse off]     display()
-- [Eclipse off] end
-- [Eclipse off] local function storeFlight(s)
-- [Eclipse off]     local root,axis=frame()
-- [Eclipse off]     if not root or (carrier and root~=carrier) then return end
-- [Eclipse off]     carrier,forward=root,forward or axis
-- [Eclipse off]     local right=forward:Cross(Y)
-- [Eclipse off]     local incoming,slots={},{}
-- [Eclipse off]     for _,a in ipairs(s.items) do
-- [Eclipse off]         if eligible(a.r) then table.insert(incoming,a.r) end
-- [Eclipse off]     end
-- [Eclipse off]     local row=0
-- [Eclipse off]     while #slots<#incoming do
-- [Eclipse off]         for _,lane in ipairs(order) do
-- [Eclipse off]             if #slots==#incoming then break end
-- [Eclipse off]             local i=row*width+lane
-- [Eclipse off]             if not reserve[i] then table.insert(slots,i) end
-- [Eclipse off]         end
-- [Eclipse off]         row=row+1
-- [Eclipse off]     end
-- [Eclipse off]     local ceiling=33+5*math.max(0,row-1)
-- [Eclipse off]     for _,a in pairs(reserve) do
-- [Eclipse off]         ceiling=math.max(ceiling,a.dest.Y+18)
-- [Eclipse off]     end
-- [Eclipse off]     table.sort(slots,function(a,b)
-- [Eclipse off]         local x,y=slotOffset(a):Dot(right),slotOffset(b):Dot(right)
-- [Eclipse off]         return x<y or (x==y and a<b)
-- [Eclipse off]     end)
-- [Eclipse off]     table.sort(incoming,function(a,b)
-- [Eclipse off]         return (a.Position-b.Position):Dot(right)<0
-- [Eclipse off]     end)
-- [Eclipse off]     -- The volley rises together, crosses above the rider, then descends in parallel.
-- [Eclipse off]     local lift,travel=.46,.55
-- [Eclipse off]     for j,i in ipairs(slots) do
-- [Eclipse off]         local r=incoming[j]
-- [Eclipse off]         local start=r.Position-root.Position
-- [Eclipse off]         local flat=start-Y*start.Y
-- [Eclipse off]         local dest=slotOffset(i)
-- [Eclipse off]         local level=ceiling+7*(j-1)
-- [Eclipse off]         local out=flat
-- [Eclipse off]         if flat.Magnitude<44 then
-- [Eclipse off]             local dir=s.dir-Y*s.dir.Y
-- [Eclipse off]             out=flat+(dir.Magnitude>.1 and dir.Unit or forward)*32
-- [Eclipse off]         end
-- [Eclipse off]         local top=out+Y*level
-- [Eclipse off]         local above=dest+Y*(level-dest.Y)
-- [Eclipse off]         lift=math.max(lift,(top-start).Magnitude/154)
-- [Eclipse off]         travel=math.max(travel,(above-top).Magnitude/154)
-- [Eclipse off]         reserve[i]={r=r,start=start,top=top,above=above,dest=dest,t=0,stall=0}
-- [Eclipse off]         count=count+1
-- [Eclipse off]     end
-- [Eclipse off]     for _,i in ipairs(slots) do
-- [Eclipse off]         reserve[i].lift=lift
-- [Eclipse off]         reserve[i].travel=travel
-- [Eclipse off]         reserve[i].finish=lift+travel+.62
-- [Eclipse off]     end
-- [Eclipse off] end
-- [Eclipse off] 
-- [Eclipse off] local function pathPoint(a,t)
-- [Eclipse off]     if t>=a.finish then return a.dest end
-- [Eclipse off]     if t<a.lift then return a.start:Lerp(a.top,ease(t/a.lift)) end
-- [Eclipse off]     t=t-a.lift
-- [Eclipse off]     if t<a.travel then return a.top:Lerp(a.above,ease(t/a.travel)) end
-- [Eclipse off]     return a.above:Lerp(a.dest,ease((t-a.travel)/.62))
-- [Eclipse off] end
-- [Eclipse off] 
-- [Eclipse off] local function stepRack(dt)
-- [Eclipse off]     if count==0 then return end
-- [Eclipse off]     local root=frame()
-- [Eclipse off]     if not root or root~=carrier then clearRack() return end
-- [Eclipse off]     local p,v=root.Position,root.AssemblyLinearVelocity
-- [Eclipse off]     dt=math.clamp(dt,.001,.1)
-- [Eclipse off]     local ready,lagging=0,0
-- [Eclipse off]     for i,a in pairs(reserve) do
-- [Eclipse off]         local r=a.r
-- [Eclipse off]         if not eligible(r) then
-- [Eclipse off]             reserve[i]=nil
-- [Eclipse off]             count=count-1
-- [Eclipse off]         else
-- [Eclipse off]             local offset=pathPoint(a,a.t)
-- [Eclipse off]             local errorPos=p+offset-r.Position
-- [Eclipse off]             local d=errorPos.Magnitude
-- [Eclipse off]             local done=a.t>=a.finish
-- [Eclipse off]             if done and d<1.5 then ready=ready+1 end
-- [Eclipse off]             -- Freeze the approach clock during a stall so recovery follows the same lane.
-- [Eclipse off]             if d<7 then a.t=math.min(a.t+dt,a.finish) end
-- [Eclipse off]             local drift=(pathPoint(a,a.t)-offset)*(1/dt)
-- [Eclipse off]             local correction=errorPos*math.min(12,.75/dt,165/math.max(.01,d))
-- [Eclipse off]             command(r,v+drift+correction)
-- [Eclipse off]             a.stall=d>7 and a.stall+dt or 0
-- [Eclipse off]             if a.stall>1.5 then lagging=lagging+1 end
-- [Eclipse off]         end
-- [Eclipse off]     end
-- [Eclipse off]     if count==0 then clearRack() return end
-- [Eclipse off]     rackLabel.Visible=true
-- [Eclipse off]     rackLabel.Text=string.format("AEGIS   %d/%d   %s",ready,count,
-- [Eclipse off]         lagging>0 and "RETRYING" or ready<count and "RETURNING" or "LOCAL")
-- [Eclipse off] end
-- [Eclipse off] 
-- [Eclipse off] -- Connor Vision's active team list. Unknown and neutral teams cannot deploy.
-- [Eclipse off] local teams={["Green Team"]=true,["Desert Team"]=true,["Cave Team"]=true,
-- [Eclipse off]     ["Jungle Team"]=true,["Snow Team"]=true}
-- [Eclipse off] local function team(p)
-- [Eclipse off]     local t=p.Team
-- [Eclipse off]     return not p.Neutral and t and teams[t.Name] and t.Name or nil
-- [Eclipse off] end
-- [Eclipse off] local function opponent(p)
-- [Eclipse off]     local home,away=team(player),team(p)
-- [Eclipse off]     if p==player or p.Parent~=Players or not home or not away or home==away then return end
-- [Eclipse off]     local ch=p.Character
-- [Eclipse off]     local h=ch and ch:FindFirstChildOfClass("Humanoid")
-- [Eclipse off]     if h and h.Health>0 then return ch:FindFirstChild("HumanoidRootPart") end
-- [Eclipse off] end
-- [Eclipse off] local flights={}
-- [Eclipse off] local launchAt=0
-- [Eclipse off] -- Read-only client observations. A nearby Explosion is not a hit receipt and
-- [Eclipse off] -- neither a local position nor a shooter tag establishes network ownership.
-- [Eclipse off] local audits, effects = {}, {}
-- [Eclipse off] local function observeVolley(kind,items)
-- [Eclipse off]     local batch={kind=kind,session=kind=="RC" and live or nil,total=#items,tracked={},started=0,moved=0,still=0,
-- [Eclipse off]         removed=0,hidden=0,visibleFX=0,hiddenFX=0,reasons={},late=0}
-- [Eclipse off]     for _,entry in ipairs(items) do
-- [Eclipse off]         local a=kind=="H" and reserve[entry] or entry
-- [Eclipse off]         local r=a.r
-- [Eclipse off]         batch.tracked[r]={slot=kind=="H" and entry or nil,last=r.Position}
-- [Eclipse off]     end
-- [Eclipse off]     audits[batch]=true
-- [Eclipse off] end
-- [Eclipse off] local function observeEffect(obj)
-- [Eclipse off]     if not next(audits) or not obj:IsA("Explosion") then return end
-- [Eclipse off]     if #effects>=128 then table.remove(effects,1) end
-- [Eclipse off]     effects[#effects+1]={time=clock(),position=obj.Position,
-- [Eclipse off]         visible=obj.Visible and (obj.LocalTransparencyModifier or 0)<1}
-- [Eclipse off] end
-- [Eclipse off] local function finishSample(batch,s)
-- [Eclipse off]     local closest,match=24,nil
-- [Eclipse off]     for _,fx in ipairs(effects) do
-- [Eclipse off]         if math.abs(fx.time-s.ended)<=.4 then
-- [Eclipse off]             local distance=(fx.position-s.last).Magnitude
-- [Eclipse off]             if distance<closest then closest,match=distance,fx end
-- [Eclipse off]         end
-- [Eclipse off]     end
-- [Eclipse off]     if match then
-- [Eclipse off]         if match.visible then batch.visibleFX=batch.visibleFX+1
-- [Eclipse off]         else batch.hiddenFX=batch.hiddenFX+1 end
-- [Eclipse off]     end
-- [Eclipse off] end
-- [Eclipse off] local function sampleLocalView()
-- [Eclipse off]     if not next(audits) then return end
-- [Eclipse off]     local now=clock()
-- [Eclipse off]     while effects[1] and now-effects[1].time>1.25 do table.remove(effects,1) end
-- [Eclipse off]     for batch in pairs(audits) do
-- [Eclipse off]         for r,s in pairs(batch.tracked) do
-- [Eclipse off]             if s.released and not s.ended then
-- [Eclipse off]                 if not r:IsDescendantOf(workspace) then
-- [Eclipse off]                     batch.removed=batch.removed+1
-- [Eclipse off]                     batch.late=batch.late+1
-- [Eclipse off]                     s.ended=now
-- [Eclipse off]                 else
-- [Eclipse off]                     s.last=r.Position
-- [Eclipse off]                     if now-s.released>=2 then s.ended=now end
-- [Eclipse off]                 end
-- [Eclipse off]             elseif s.ended then
-- [Eclipse off]                 if now-s.ended>=.45 then
-- [Eclipse off]                     if s.started then finishSample(batch,s) end
-- [Eclipse off]                     batch.tracked[r]=nil
-- [Eclipse off]                 end
-- [Eclipse off]             else
-- [Eclipse off]                 local present=r:IsDescendantOf(workspace)
-- [Eclipse off]                 local slot=s.slot and reserve[s.slot]
-- [Eclipse off]                 local active=batch.kind=="H" and flights[r]~=nil
-- [Eclipse off]                     or batch.kind=="RC" and live==batch.session
-- [Eclipse off]                 if present and active then
-- [Eclipse off]                     local pos=r.Position
-- [Eclipse off]                     if batch.kind=="H" then s.flight=flights[r] end
-- [Eclipse off]                     if not s.started then
-- [Eclipse off]                         s.started=true
-- [Eclipse off]                         s.sampleAt=now
-- [Eclipse off]                         s.samplePos=pos
-- [Eclipse off]                         batch.started=batch.started+1
-- [Eclipse off]                     end
-- [Eclipse off]                     if not s.hidden and (r.Transparency>=1 or (r.LocalTransparencyModifier or 0)>=1) then
-- [Eclipse off]                         s.hidden=true
-- [Eclipse off]                         batch.hidden=batch.hidden+1
-- [Eclipse off]                     end
-- [Eclipse off]                     if not s.moved and (pos-s.samplePos).Magnitude>=1 then
-- [Eclipse off]                         s.moved=true
-- [Eclipse off]                         batch.moved=batch.moved+1
-- [Eclipse off]                     end
-- [Eclipse off]                     if batch.kind=="H" and now-s.sampleAt>=.5 then
-- [Eclipse off]                         if not s.still and (pos-s.samplePos).Magnitude<1 then
-- [Eclipse off]                             s.still=true
-- [Eclipse off]                             batch.still=batch.still+1
-- [Eclipse off]                         end
-- [Eclipse off]                         s.sampleAt,s.samplePos=now,pos
-- [Eclipse off]                     end
-- [Eclipse off]                     s.last=pos
-- [Eclipse off]                 elseif not present or batch.kind=="RC" or s.started or not slot or slot.r~=r or not slot.order then
-- [Eclipse off]                     if batch.kind=="H" then
-- [Eclipse off]                         local reason=s.flight and s.flight.endReason
-- [Eclipse off]                         reason=reason or (not present and "removed" or not s.started and "not launched" or "control ended")
-- [Eclipse off]                         batch.reasons[reason]=(batch.reasons[reason] or 0)+1
-- [Eclipse off]                     end
-- [Eclipse off]                     if batch.kind=="H" and present and s.started then
-- [Eclipse off]                         s.released=now
-- [Eclipse off]                         s.last=r.Position
-- [Eclipse off]                     else
-- [Eclipse off]                         s.ended=now
-- [Eclipse off]                         if not present then batch.removed=batch.removed+1 end
-- [Eclipse off]                     end
-- [Eclipse off]                 end
-- [Eclipse off]             end
-- [Eclipse off]         end
-- [Eclipse off]         if not next(batch.tracked) then
-- [Eclipse off]             local stall=batch.kind=="H" and (" | paused motion "..batch.still) or ""
-- [Eclipse off]             if batch.kind=="H" then
-- [Eclipse off]                 local summary={}
-- [Eclipse off]                 for why,n in pairs(batch.reasons) do table.insert(summary,why.."="..n) end
-- [Eclipse off]                 table.sort(summary)
-- [Eclipse off]                 stall=stall.." | "..table.concat(summary,", ").." | late removals "..batch.late
-- [Eclipse off]             end
-- [Eclipse off]             print(string.format("[Eclipse/local] %s | active %d/%d | moved %d%s | removed %d | transparent %d | endpoints near Explosion (enabled/hidden) %d/%d",
-- [Eclipse off]                 batch.kind,batch.started,batch.total,batch.moved,stall,batch.removed,batch.hidden,batch.visibleFX,batch.hiddenFX))
-- [Eclipse off]             audits[batch]=nil
-- [Eclipse off]         end
-- [Eclipse off]     end
-- [Eclipse off]     if not next(audits) then effects={} end
-- [Eclipse off] end
-- [Eclipse off] local untilTime=0
-- [Eclipse off] local function notify(text)
-- [Eclipse off]     message.Text=text
-- [Eclipse off]     message.Visible=true
-- [Eclipse off]     untilTime=clock()+2
-- [Eclipse off]     gui.Enabled=true
-- [Eclipse off] end
-- [Eclipse off] local function deploy()
-- [Eclipse off]     local root=frame()
-- [Eclipse off]     if not root then return end
-- [Eclipse off]     -- Repeated H presses must not stack orders for the same player.
-- [Eclipse off]     local busy={}
-- [Eclipse off]     for _,a in pairs(reserve) do
-- [Eclipse off]         if a.order then busy[a.order.p]=true end
-- [Eclipse off]     end
-- [Eclipse off]     for _,a in pairs(flights) do busy[a.p]=true end
-- [Eclipse off]     local targets,slots={},{}
-- [Eclipse off]     for _,other in ipairs(Players:GetPlayers()) do
-- [Eclipse off]         local body=opponent(other)
-- [Eclipse off]         if body and not busy[other] then table.insert(targets,{p=other,body=body,d=(body.Position-root.Position).Magnitude}) end
-- [Eclipse off]     end
-- [Eclipse off]     if #targets==0 then notify("ECLIPSE   NO NEW TARGETS") return end
-- [Eclipse off]     table.sort(targets,function(a,b)return a.d<b.d end)
-- [Eclipse off]     for i,a in pairs(reserve) do
-- [Eclipse off]         if not a.order and a.t>=a.finish and eligible(a.r)
-- [Eclipse off]           and (a.r.Position-root.Position-a.dest).Magnitude<2 then table.insert(slots,i) end
-- [Eclipse off]     end
-- [Eclipse off]     if #slots==0 then notify("ECLIPSE   NO READY ROCKETS") return end
-- [Eclipse off]     table.sort(slots)
-- [Eclipse off]     while #slots>#targets do table.remove(slots) end
-- [Eclipse off]     launchAt=math.max(launchAt,clock())
-- [Eclipse off]     for j,i in ipairs(slots) do
-- [Eclipse off]         local a=reserve[i]
-- [Eclipse off]         local t=targets[j]
-- [Eclipse off]         a.order={p=t.p,body=t.body,at=launchAt}
-- [Eclipse off]         launchAt=launchAt+.14
-- [Eclipse off]     end
-- [Eclipse off]     observeVolley("H",slots)
-- [Eclipse off]     notify(string.format("ECLIPSE   %d QUEUED   %d TARGETS",#slots,math.min(#targets,#slots)))
-- [Eclipse off] end
-- [Eclipse off] -- Look for a clear detour above or around the first obstacle. Keep it until
-- [Eclipse off] -- passed so small changes to the camera or target don't flip the route.
-- [Eclipse off] local function route(a,pos,goal)
-- [Eclipse off]     local function blocked(from,to)
-- [Eclipse off]         local d=to-from
-- [Eclipse off]         if d.Magnitude<.1 then return nil end
-- [Eclipse off]         return workspace:Spherecast(from,2.5,d.Unit*math.min(350,d.Magnitude),a.params)
-- [Eclipse off]     end
-- [Eclipse off]     if a.way and (a.way-pos).Magnitude>4 and not blocked(pos,a.way) then return a.way end
-- [Eclipse off]     local hit=blocked(pos,goal)
-- [Eclipse off]     if not hit then a.way=nil return goal end
-- [Eclipse off]     a.way=nil
-- [Eclipse off]     local dir=(goal-pos).Unit
-- [Eclipse off]     local side=dir:Cross(Y)
-- [Eclipse off]     side=side.Magnitude>.01 and side.Unit or Vector3.new(1,0,0)
-- [Eclipse off]     local before=pos+dir*math.max(0,hit.Distance-15)
-- [Eclipse off]     local best,score=nil,math.huge
-- [Eclipse off]     for _,span in ipairs({26,55,100}) do
-- [Eclipse off]         for _,axis in ipairs({Y,side,-side}) do
-- [Eclipse off]             local point=before+axis*span
-- [Eclipse off]             if not blocked(pos,point) then
-- [Eclipse off]                 local nextHit=blocked(point,goal)
-- [Eclipse off]                 local cost=(point-pos).Magnitude+(goal-point).Magnitude+(nextHit and 500 or 0)
-- [Eclipse off]                 if cost<score then best,score=point,cost end
-- [Eclipse off]             end
-- [Eclipse off]         end
-- [Eclipse off]         if best and not blocked(best,goal) then break end
-- [Eclipse off]     end
-- [Eclipse off]     a.way=best
-- [Eclipse off]     return best
-- [Eclipse off] end
-- [Eclipse off] local function cancelFlights()
-- [Eclipse off]     for r in pairs(flights) do
-- [Eclipse off]         stopReleasedPart(r)
-- [Eclipse off]         flights[r].endReason="Eclipse ended"
-- [Eclipse off]         flights[r]=nil
-- [Eclipse off]     end
-- [Eclipse off]     launchAt=0
-- [Eclipse off] end
-- [Eclipse off] local function commandStep(dt)
-- [Eclipse off]     local now=clock()
-- [Eclipse off]     if message.Visible and now>=untilTime then message.Visible=false display() end
-- [Eclipse off]     if not next(flights) and count==0 then return end
-- [Eclipse off]     local root=frame()
-- [Eclipse off]     if not root then cancelFlights() return end
-- [Eclipse off]     for i,a in pairs(reserve) do
-- [Eclipse off]         local order=a.order
-- [Eclipse off]         if order and opponent(order.p)~=order.body then
-- [Eclipse off]             a.order=nil
-- [Eclipse off]         elseif order and now>=order.at then
-- [Eclipse off]             local r=a.r
-- [Eclipse off]             a.order=nil
-- [Eclipse off]             if eligible(r) then
-- [Eclipse off]                 local params=RaycastParams.new()
-- [Eclipse off]                 params.FilterType=Enum.RaycastFilterType.Exclude
-- [Eclipse off]                 params.FilterDescendantsInstances={r,order.p.Character}
-- [Eclipse off]                 params.RespectCanCollide=true
-- [Eclipse off]                 flights[r]={p=order.p,body=order.body,params=params,start=now,check=0,
-- [Eclipse off]                     vel=root.AssemblyLinearVelocity+Y*55,
-- [Eclipse off]                     side=forward:Cross(Y)*(((i-1)%width-3)*6)}
-- [Eclipse off]                 reserve[i]=nil
-- [Eclipse off]                 count=count-1
-- [Eclipse off]             end
-- [Eclipse off]         end
-- [Eclipse off]     end
-- [Eclipse off]     if count==0 and carrier then clearRack() end
-- [Eclipse off]     for r,a in pairs(flights) do
-- [Eclipse off]         local age=now-a.start
-- [Eclipse off]         if not eligible(r) then
-- [Eclipse off]             a.endReason=r:IsDescendantOf(workspace) and "part changed" or "removed"
-- [Eclipse off]             flights[r]=nil
-- [Eclipse off]         elseif opponent(a.p)~=a.body or age>15 then
-- [Eclipse off]             a.endReason=age>15 and "timeout" or "target unavailable"
-- [Eclipse off]             stopReleasedPart(r)
-- [Eclipse off]             flights[r]=nil
-- [Eclipse off]         else
-- [Eclipse off]             local pos=r.Position
-- [Eclipse off]             local desired
-- [Eclipse off]             if age<.38 then
-- [Eclipse off]                 desired=root.AssemblyLinearVelocity+Y*62+a.side
-- [Eclipse off]             else
-- [Eclipse off]                 local goal=a.body.Position
-- [Eclipse off]                 if now>=a.check or (a.way and (a.way-pos).Magnitude<4) then
-- [Eclipse off]                     a.check=now+.09
-- [Eclipse off]                     a.blocked=not route(a,pos,goal)
-- [Eclipse off]                 end
-- [Eclipse off]                 local delta=(a.way or goal)-pos
-- [Eclipse off]                 if a.blocked or delta.Magnitude<.05 then
-- [Eclipse off]                     desired=Vector3.zero
-- [Eclipse off]                 else
-- [Eclipse off]                     desired=delta.Unit*(a.way and math.clamp(delta.Magnitude*3,30,105) or CRUISE)
-- [Eclipse off]                 end
-- [Eclipse off]             end
-- [Eclipse off]             a.vel=a.vel:Lerp(desired,1-math.exp(-dt*(a.way and 18 or 11)))
-- [Eclipse off]             command(r,a.vel)
-- [Eclipse off]         end
-- [Eclipse off]     end
-- [Eclipse off] end
-- [Eclipse off] 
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
-- [Eclipse off]         if #w.items<((w.restock or w.single) and 1 or 2) then
        if #w.items<(w.single and 1 or 2) then
            for _,a in ipairs(w.items) do command(a.r,a.velocity) end
            leave("No responsive group. Flight cancelled.")
            return
        end
-- [Eclipse off]         if w.restock then
-- [Eclipse off]             watch=nil
-- [Eclipse off]             if eclipse() then storeFlight(w) else
-- [Eclipse off]                 for _,a in ipairs(w.items) do command(a.r,a.velocity) end
-- [Eclipse off]             end
-- [Eclipse off]             display()
-- [Eclipse off]             return
-- [Eclipse off]         end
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
-- [Eclipse off]             observeVolley("RC",live.items)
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
-- [Eclipse off]     if shot.restock and now-shot.first<.16 then return end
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
-- [Eclipse off]     watch={restock=shot.restock,single=shot.single,seen=shot.seen,matched=#items,items=items,dir=dir,start=shot.origin,time=now,frames=0,gap=gap}
    watch={single=shot.single,seen=shot.seen,matched=#items,items=items,dir=dir,start=shot.origin,time=now,frames=0,gap=gap}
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
-- [Eclipse off]     if not armed then
-- [Eclipse off]         if not watch and not shot then return end
-- [Eclipse off]         if not eclipse() then leave() return end
-- [Eclipse off]     end
    if not armed then return end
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
-- [Eclipse off] bind(workspace.DescendantAdded,observeEffect)
-- [Eclipse off] bind(Run.Heartbeat,sampleLocalView)
scanFolders(true)
bind(Input.InputBegan,function(key,processed)
    if key.KeyCode==K.End and (live or watch or shot) then
-- [Eclipse off]         local s=live
        leave()
-- [Eclipse off]         if s and s.paused then storeFlight(s) end
        return
    end
    if processed or Input:GetFocusedTextBox() then return end
-- [Eclipse off]     if key.KeyCode==K.H and not live then deploy() return end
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
-- [Eclipse off]     if not armed then
-- [Eclipse off]         if key.UserInputType==Enum.UserInputType.MouseButton1 and eclipse() then markShot() end
-- [Eclipse off]         return
-- [Eclipse off]     end
    if not armed then return end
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
-- [Eclipse off] bind(player.CharacterRemoving,function() cancelFlights() clearRack() leave() end)
-- [Eclipse off] bind(Run.PreSimulation,commandStep)
-- [Eclipse off] bind(Run.PreSimulation,stepRack)
bind(player.CharacterRemoving,function() leave() end)
bind(Run.PreSimulation,flight)
bind(Run.PreRender,render)
bind(gui.Destroying,function()
-- [Eclipse off]     cancelFlights()
-- [Eclipse off]     clearRack()
    armed=false
    leave()
    for _,connection in ipairs(hooks) do connection:Disconnect() end
end)
if typeof(script)=="Instance" and script:IsA("LocalScript") then
    bind(script.Destroying,function() gui:Destroy() end)
end
print("[MissileMode] Ready. G toggles Missile Mode. End leaves the current flight.")
