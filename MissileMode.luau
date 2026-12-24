-- MissileMode | G toggles on foot, End leaves one flight. Starts off.
-- FastRocket and MultiRocket share mouse steering, U boost, K precision and L hold.
local Players = game:GetService("Players")
local Input = game:GetService("UserInputService")
local Run = game:GetService("RunService")
local player = Players.LocalPlayer
local guiRoot = player:WaitForChild("PlayerGui")
local K = Enum.KeyCode
local Y = Vector3.yAxis
local spacing=5
local CRUISE, BOOST, SLOW = 135, 400, 45
local SENSITIVITY = .0032
local MAX_PITCH = math.rad(87)
local NAME = "MissileModeLocal"
local VERSION="2.2.0"
if shared.ApogeeMissile then shared.ApogeeMissile() end
local armed = false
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
gui:SetAttribute('Version',VERSION)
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
local telemetry = label(438,25,.82,0)
local legend = label(438,23,.82,25)
legend.TextSize = 13
legend.Text = "R LOCK  U BOOST  K SLOW  L HOLD  [ ] GAP   END EXIT"


local badge = label(226,22,.12,0)
badge.Text = "G   MISSILE  2.2.0"
local function jeepCamera()
    local taxi=guiRoot:FindFirstChild("MetersRunning")
    return taxi and taxi:GetAttribute("JeepCamera")==true
end
local function display()
    gui:SetAttribute("FlightActive",live~=nil)
    gui:SetAttribute("Armed",armed)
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
local known = setmetatable({}, {__mode="k"})
local recent = {}
local function record(r,baseline)
    if known[r] or not r:IsA("BasePart") or not path(r) then return end
    known[r]=true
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
    shot = {single=fast~=nil,origin=handle.Position,time=clock(),aim=ray.Direction.Unit,
        right=cam.CFrame.RightVector,items={},seen=0,nextScan=0,branches=0,peak=0}
end

local function matches(a)
    local r = a.r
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
local function releaseDetached(s)
    local a=s.detached
    s.detached=nil
    if a and eligible(a.r) then a.r.AssemblyAngularVelocity=Vector3.zero end
end

local function leave(reason)
    local s = live
    live,watch,shot = nil,nil,nil
    sight.Text="+"
    sight.TextColor3=Color3.fromRGB(237,255,245)
    badge.Text="G   MISSILE  2.2.0"
    display()
    if s then
        releaseDetached(s)
        for _,a in ipairs(s.items) do
            if eligible(a.r) then a.r.AssemblyAngularVelocity=Vector3.zero end
        end
        local cam = s.cam
        if cam.CameraType==Enum.CameraType.Scriptable then
            cam.CFrame,cam.Focus = s.frame,s.focus
            cam.FieldOfView = s.fov
            local ch=player.Character
            local h=ch and ch:FindFirstChildOfClass("Humanoid")
            if s.subject and s.subject.Parent then cam.CameraSubject=s.subject
            elseif h then cam.CameraSubject=h end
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
    live = {r=w.r,items=w.items,gap=math.max(spacing,w.gap),minimum=w.gap,turn=0,subject=cam.CameraSubject,cam=cam,frame=cam.CFrame,focus=cam.Focus,kind=cam.CameraType,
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
        if #w.items<(w.single and 1 or 2) then
            for _,a in ipairs(w.items) do command(a.r,a.velocity) end
            leave("No responsive group. Flight cancelled.")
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
    if not shot.single and #items<7 and now-shot.first<.34 then return end
    if (shot.single and #items~=1) or (not shot.single and (#items<2 or #items>10)) then
        leave(string.format("No clear volley (%d matching rockets).",#items))
        return
    end
    local dir=Vector3.zero
    local gap=3
    for _,a in ipairs(items) do
        a.velocity=a.r.AssemblyLinearVelocity
        a.speed=a.velocity.Magnitude
        a.direction=a.velocity.Unit
        -- Preserve the launcher's local nose axis even on sideways meshes.
        local facing=CFrame.lookAt(Vector3.zero,a.direction,math.abs(a.direction.Y)>.999 and shot.right or Y)
        a.mount=facing:ToObjectSpace(a.r.CFrame.Rotation)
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
local function regroup(s)
    -- Never reorder survivors: closing a hole should not cross two paths.
    s.center=center(s.items)
    if s.paused then s.hold=s.center end
    s.r=s.items[math.ceil(#s.items/2)].r
    for _,a in ipairs(s.items) do a.startOffset=a.r.Position-s.center end
    s.morph=0
    s.updateAt=0
end

local function prune(s,dt)
    local n=#s.items
    for i=n,1,-1 do
        local a=s.items[i]
        local valid=eligible(a.r)
        if a.expected and valid then
            local diff=(a.r.AssemblyLinearVelocity-a.expected).Magnitude
            a.lost=diff>math.max(36,a.expected.Magnitude*.38) and a.lost+dt or 0
        end
        if not valid or a.lost>.25 then table.remove(s.items,i) end
    end
    if #s.items==0 then leave("Volley ended.") return false end
    if #s.items~=n then
        print(string.format("[MissileMode] In flight: %d -> %d",n,#s.items))
        regroup(s)
    end
    return true
end

-- One explicit selection per R press. Never transfer a lock to a respawn.
local function opponent(other)
    if other==player or other.Parent~=Players then return end
    if player.Team and other.Team==player.Team and not player.Neutral and not other.Neutral then return end
    local ch=other.Character
    if not ch or not ch:IsDescendantOf(workspace) then return end
    local hum=ch:FindFirstChildOfClass("Humanoid")
    local root=ch:FindFirstChild("HumanoidRootPart")
    if hum and hum.Health>0 and root then return root end
end

local helicopters={SmallHelicopter=true,BigHelicopter=true,VipHelicopter=true,VIPHelicopter=true,Helicopter=true}
local function aircraft(root)
    local h=root.Parent:FindFirstChildOfClass("Humanoid")
    local node=h and h.SeatPart
    while node and node~=workspace do
        if helicopters[node.Name] and node:IsA("Model") then return node end
        node=node.Parent
    end
end

-- Ignore only the current occupant's airframe. Cast the entire ray so
-- walls between a rotor and the actual passenger still block selection.
local function visible(origin,root,params)
    local heli=aircraft(root)
    local original=params.FilterDescendantsInstances
    if heli then
        local list={heli}
        for _,obj in ipairs(original) do table.insert(list,obj) end
        params.FilterDescendantsInstances=list
    end
    local hit=workspace:Raycast(origin,root.Position-origin,params)
    if heli then params.FilterDescendantsInstances=original end
    return not hit or hit.Instance:IsDescendantOf(root.Parent)
end

local function unlock(s,message)
    if s.detached then releaseDetached(s)
    else s.yaw,s.pitch=s.heading,s.elevation end
    s.lock=nil
    sight.Text="+"
    sight.TextColor3=Color3.fromRGB(237,255,245)
    badge.Visible=true
    badge.Text=message
    s.noticeUntil=clock()+.85
end

local function toggleLock(s)
    if s.lock then return unlock(s,"MANUAL") end
    local origin=s.cam.CFrame.Position
    local params=RaycastParams.new()
    local exclude={player.Character}
    for _,a in ipairs(s.items) do table.insert(exclude,a.r) end
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances=exclude
    local best=math.cos(math.rad(7))
    local chosen
    for _,other in ipairs(Players:GetPlayers()) do
        local root=opponent(other)
        if root then
            local delta=root.Position-origin
            local score=delta.Magnitude>.1 and delta.Unit:Dot(s.dir) or -1
            if score>best and visible(origin,root,params) then
                best=score
                chosen={player=other,root=root,params=params}
            end
        end
    end
    if not chosen then return unlock(s,"NO VISIBLE TARGET") end
    if #s.items>1 then
        local index=math.ceil(#s.items/2)
        local a=s.items[index]
        if not eligible(a.r) or not visible(a.r.Position,chosen.root,params) then
            return unlock(s,"LAUNCH BLOCKED")
        end
        a.course=s.dir
        a.expected=nil
        a.lost=0
        s.detached=table.remove(s.items,index)
        s.paused=true
        s.speed=0
        regroup(s)
    end
    s.lock=chosen
    badge.Visible=true
    badge.Text=(s.detached and "1 OUT  @" or "LOCK  @")..chosen.player.Name
    sight.Text="◇"
    sight.TextColor3=Color3.fromRGB(255,201,95)
end

local function guide(s,origin)
    local lock=s.lock
    local root=opponent(lock.player)
    if root~=lock.root or not visible(origin,root,lock.params) then
        return unlock(s,"LOCK LOST")
    end
    local offset=root.Position-origin
    if offset.Magnitude<.1 or offset:Dot(s.dir)<=0 then return unlock(s,"MANUAL") end
    -- Single rocket stays camera-guided.
    local anchor=s.items[math.ceil(#s.items/2)].r
    local delta=root.Position-anchor.Position
    local lead=math.min(.4,delta.Magnitude/math.max(CRUISE,s.speed))
    local aim=delta+root.AssemblyLinearVelocity*lead
    if aim.Magnitude<.1 or aim:Dot(s.dir)<=0 then return unlock(s,"MANUAL") end
    local yaw=math.atan2(-aim.X,-aim.Z)
    local difference=yaw-s.heading
    s.yaw=s.heading+math.atan2(math.sin(difference),math.cos(difference))
    s.pitch=math.clamp(math.asin(math.clamp(aim.Unit.Y,-1,1)),-MAX_PITCH,MAX_PITCH)
end

local function flyDetached(s,dt)
    local a,lock=s.detached,s.lock
    local r=a.r
    if not eligible(r) then return unlock(s,"ROCKET GONE") end
    if a.expected then
        local errorSpeed=(r.AssemblyLinearVelocity-a.expected).Magnitude
        a.lost=errorSpeed>BOOST*.38 and a.lost+dt or 0
        if a.lost>.25 then return unlock(s,"SIGNAL LOST") end
    end
    local root=opponent(lock.player)
    if root~=lock.root or not visible(r.Position,root,lock.params) then
        return unlock(s,"LOCK LOST")
    end
    local delta=root.Position-r.Position
    if delta.Magnitude<.1 or delta:Dot(a.course)<=0 then return unlock(s,"PASS COMPLETE") end
    local goal=delta+root.AssemblyLinearVelocity*math.min(.4,delta.Magnitude/BOOST)
    if goal.Magnitude<.1 or goal:Dot(a.course)<=0 then return unlock(s,"LOCK LOST") end
    local angle=math.acos(math.clamp(a.course:Dot(goal.Unit),-1,1))
    a.course=a.course:Lerp(goal.Unit,math.min(1,dt*7/math.max(.001,angle))).Unit
    local up=math.abs(a.course.Y)>.999 and Vector3.new(1,0,0) or Y
    local facing=CFrame.lookAt(Vector3.zero,a.course,up)
    local axis,theta=(facing*a.mount*r.CFrame.Rotation:Inverse()):ToAxisAngle()
    r.AssemblyAngularVelocity=axis*math.min(18,theta*math.min(24,.9/math.max(dt,.001)))
    a.expected=a.course*BOOST
    command(r,a.expected)
end

local function flight(dt)
    if not armed or not (live or watch or shot) then return end
    if not pilot() or Input:GetFocusedTextBox() then
        if live or watch or shot then leave() end
        return
    end
    local s=live
    if not s then acquire() return end
    if s.cam~=workspace.CurrentCamera or s.cam.CameraType~=Enum.CameraType.Scriptable then leave() return end
    if not prune(s,dt) then return end
    if s.detached then flyDetached(s,dt) end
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

    s.gap=s.gap+(math.max(spacing,s.minimum)-s.gap)*(1-math.exp(-7*dt))
    s.morph=s.morph+dt
    local step=math.min(15,.85/math.max(dt,.001))
    local side=Vector3.new(math.cos(s.heading),0,-math.sin(s.heading))
    local blend=smooth(s.morph/.38)
    local peak=0
    for i,a in ipairs(items) do
        local y=(i-(#items+1)*.5)*s.gap
        local offset=a.startOffset*(1-blend)+side*(y*blend)
        a.correction=(offset-(a.r.Position-c))*step
        peak=math.max(peak,a.correction.Magnitude)
    end
    -- Common scaling keeps the corrections balanced around the group center.
    local factor=math.min(1,110/math.max(peak,.001))
    local facing=CFrame.lookAt(Vector3.zero,s.dir,Y)
    for _,a in ipairs(items) do
        local axis,angle=(facing*a.mount*a.r.CFrame.Rotation:Inverse()):ToAxisAngle()
        a.r.AssemblyAngularVelocity=axis*math.min(18,angle*math.min(24,.9/math.max(dt,.001)))
        a.expected=v+a.correction*factor
        command(a.r,a.expected)
    end
end

local function render(dt)
    local s = live
    if not s then return end
    local cam = s.cam
    if cam~=workspace.CurrentCamera or cam.CameraType~=Enum.CameraType.Scriptable then
        leave()
        return
    end
    Input.MouseBehavior = Enum.MouseBehavior.LockCenter
    local move = Input:GetMouseDelta()
    if s.lock and not s.detached then
        guide(s,cam.CFrame.Position)
    elseif not s.first then
        s.yaw = s.yaw-move.X*SENSITIVITY
        s.pitch = math.clamp(s.pitch-move.Y*SENSITIVITY,-MAX_PITCH,MAX_PITCH)
    end
    if not s.lock and clock()>=(s.noticeUntil or 0) then badge.Visible=false end
    s.first = false
    local rate = 1-math.exp(-17*dt)
    -- Limit turn speed to what the outer rocket can follow.
    local span=(#s.items-1)*s.gap*.5
    local turnLimit=math.min(5,92/math.max(span,1))*dt
    local dx = math.clamp((s.yaw-s.heading)*rate,-turnLimit,turnLimit)
    s.heading = s.heading+dx
    s.elevation = s.elevation+math.clamp((s.pitch-s.elevation)*rate,-5*dt,5*dt)
    s.turn=s.turn+(dx/math.max(dt,.001)-s.turn)*(1-math.exp(-12*dt))
    local roll = math.clamp(s.turn*.06,-.25,.25)
    s.bank = s.bank+(roll-s.bank)*(1-math.exp(-8*dt))
    local rot = CFrame.Angles(0,s.heading,0)*CFrame.Angles(s.elevation,0,s.bank)
    s.dir = rot.LookVector
    local target=center(s.items)
    local delta=target-(s.eyeCenter or target)
    -- Follow forward motion immediately and damp sideways recentering.
    local forward=s.dir*delta:Dot(s.dir)
    local p=target-(delta-forward)*math.exp(-22*dt)
    s.eyeCenter=p
    local eye = p+s.dir*(s.r.Size.Magnitude*.5+.3)
    cam.CFrame = CFrame.new(eye)*rot
    cam.Focus = CFrame.new(p+s.dir*45)
    cam.FieldOfView = cam.FieldOfView+(75+12*math.clamp(s.speed/BOOST,0,1)-cam.FieldOfView)*(1-math.exp(-7*dt))
    if clock()>=s.updateAt then
        s.updateAt = clock()+.1
        local velocity=Vector3.zero
        for _,a in ipairs(s.items) do velocity=velocity+a.r.AssemblyLinearVelocity end
        telemetry.Text=string.format("%s  |  %d st/s  |  %d st  |  %d left",
            s.paused and "HOLD" or #s.items==1 and "RC" or "LINE",
            math.floor(velocity.Magnitude/#s.items+.5),math.floor((target-s.launch).Magnitude+.5),#s.items)
        local action=s.lock and "DROP" or #s.items>1 and "SEND" or "LOCK"
        legend.Text=string.format("R %s  U BOOST  K SLOW  L %s  [ ] GAP %.1f  END EXIT",action,s.paused and "GO" or "HOLD",s.gap)
    end
end

display()
local scanner
local function listen(active)
    if scanner then scanner:Disconnect() scanner=nil end
    if active then
        scanner=workspace.DescendantAdded:Connect(candidate)
        scanFolders(true)
    end
end
bind(Input.InputBegan,function(key,processed)
    if key.KeyCode==K.End and (live or watch or shot) then
        leave()
        return
    end
    if processed or Input:GetFocusedTextBox() then return end
    if key.KeyCode==K.G then
        local char=player.Character
        local hum=char and char:FindFirstChildOfClass("Humanoid")
        if hum and hum.SeatPart and not live then return end
        badge.Text="G   MISSILE  2.2.0"
        if shot or watch then leave() end
        armed=not armed
        recent={}
        listen(armed)
        if armed then display() else leave() end
        return
    end
    if not armed then return end
    if key.KeyCode==K.LeftBracket or key.KeyCode==K.RightBracket then
        local base=live and math.max(spacing,live.minimum) or spacing
        spacing=math.clamp(base+(key.KeyCode==K.LeftBracket and -1 or 1),3,16)
        if not live then badge.Text=string.format("MISSILE 2.2.0  GAP %.1f",spacing) end
        return
    end
    if live then
        if key.KeyCode==K.R then toggleLock(live) return end
        if key.KeyCode==K.L then
            live.paused=not live.paused
            live.hold=center(live.items)
        end
    elseif key.UserInputType==Enum.UserInputType.MouseButton1 then
        badge.Text="G   MISSILE  2.2.0"
        markShot()
    end
end)
bind(Input.WindowFocusReleased,function() leave() end)
bind(Input.TextBoxFocused,function() leave() end)
bind(game:GetService("GuiService").MenuOpened,function() leave() end)
bind(player.CharacterRemoving,function() leave() end)
bind(Run.PreSimulation,flight)
bind(Run.PreRender,render)
local function shutdown()
    if shared.ApogeeMissile~=shutdown then return end
    shared.ApogeeMissile=nil
    listen(false)
    armed=false
    leave()
    for _,connection in ipairs(hooks) do connection:Disconnect() end
    if gui.Parent then gui:Destroy() end
end
shared.ApogeeMissile=shutdown
bind(gui.Destroying,shutdown)
bind(Players.PlayerRemoving,function(p) if p==player then shutdown() end end)
if typeof(script)=="Instance" and script:IsA("LocalScript") then
    bind(script.Destroying,shutdown)
end
print("[MissileMode 2.2.0] Ready. G toggles Missile Mode. R toggles lock in flight. End exits.")
