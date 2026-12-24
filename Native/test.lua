-- Run with Lua 5.1 from the Native directory. No Roblox session required.
-- A deterministic mock, not a network or rendering test.
local V={}
function V.new(x,y,z) return setmetatable({X=x,Y=y,Z=z},V) end
function V.__add(a,b) return V.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
function V.__sub(a,b) return V.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
function V.__mul(a,b) return V.new(a.X*b,a.Y*b,a.Z*b) end
function V.__index(a,k)
 if k=="Magnitude" then return math.sqrt(a.X^2+a.Y^2+a.Z^2) end
 if k=="Unit" then return a*(1/a.Magnitude) end
 return V[k]
end
function V:Cross(b) return V.new(self.Y*b.Z-self.Z*b.Y,self.Z*b.X-self.X*b.Z,self.X*b.Y-self.Y*b.X) end
function V:Lerp(b,t) return self+(b-self)*t end
local Vector3=V
local Y,ZERO=V.new(0,1,0),V.new(0,0,0)
math.clamp=function(t,a,b) return math.min(b,math.max(a,t)) end


function V.__unm(a) return a*(-1) end
function V:Dot(b) return self.X*b.X+self.Y*b.Y+self.Z*b.Z end
local X,F=V.new(1,0,0),V.new(0,0,-1)
V.zAxis=-F
V.xAxis=X
V.yAxis=Y
local function typeof(o) return getmetatable(o)==V and "Vector3" or type(o) end
local identity=setmetatable({},{__mul=function(a)return a end})
local CFrame={identity=identity,lookAt=function(p,goal,up)
    local dir=(goal-p).Unit
    local axis=dir:Cross(up)
    assert(axis.Magnitude>.0001)
    return setmetatable({Position=p,LookVector=dir,UpVector=axis.Unit:Cross(dir)},{__mul=function(a)return a end})
end}
local RaycastParams={new=function()return {} end}
local Enum={RaycastFilterType={Exclude=1},ExplosionType={NoCraters=2}}
local delayed,callbacks,deliveries={},{},{}
local heartbeat={}
function heartbeat:Connect(callback) self.tick=callback end
local run={IsServer=function()return true end,Heartbeat=heartbeat}
local event={OnClientEvent={}}
function event:IsA(c)return c=="RemoteEvent" end
function event.OnClientEvent:Connect(callback)table.insert(callbacks,callback)end
function event:FireAllClients(id,pos)
    assert(type(id)=="number" and typeof(pos)=="Vector3")
    assert(not deliveries[id],"duplicate broadcast")
    deliveries[id]=pos
end
local function deliver(id)
    assert(deliveries[id],"no impact")
    for _,fn in ipairs(callbacks)do fn(id,deliveries[id]) end
end
local storage={FindFirstChild=function()return event end,WaitForChild=function()return event end}
local World={}
local players={}
local services={Players=players,ReplicatedStorage=storage,Workspace=World,RunService=run,Debris={AddItem=function()end}}
local game={GetService=function(_,name)return services[name]end}
local deferred={}
local task={defer=function(fn,...) table.insert(deferred,{fn,...}) end,delay=function(_,fn)table.insert(delayed,fn)end}
local function flush()
    for _,f in ipairs(deferred)do f[1](unpack(f,2)) end
    deferred={}
end
local warnings={}
local function warn(s) table.insert(warnings,s) end
local function loadNative(file,extra)
    local env=setmetatable({game=game,Enum=Enum,task=task,Vector3=V,typeof=typeof,CFrame=CFrame,
        workspace=World,RaycastParams=RaycastParams,warn=warn},{__index=_G})
    for k,v in pairs(extra or {})do env[k]=v end
    local fn=assert(loadfile(file))
    setfenv(fn,env)
    return fn()
end
local service=loadNative("EclipseProjectiles.luau")
local function observer()
    local effects={}
    loadNative("EclipseImpact.client.luau",{Instance={new=function(class)
        assert(class=="Explosion")
        local burst={}
        table.insert(effects,burst)
        return burst
    end}})
    return effects
end
local left,right=observer(),observer()
local function member(team,position)
    local body={Position=position}
    local hum={Health=100}
    local char={FindFirstChild=function()return body end,FindFirstChildOfClass=function()return hum end}
    return {Character=char,Parent=players,Team={Name=team},Neutral=false},body,hum
end
local pilot=member("Green Team",ZERO)
local target,body,health=member("Desert Team",X*100)
local function missile()
    local r={Position=ZERO,CollisionGroup="Default",alive=true}
    function r:IsA(c)return c=="BasePart"end
    function r:IsDescendantOf(w)return w==World and self.alive end
    function r:Destroy() assert(self.alive) self.alive=false end
    return r
end
local wall,goalX,wallHeight
function World:Spherecast(start,radius,delta,params)
    assert(radius>0 and delta.Magnitude<=901)
    local function hitAt(x,height)
        if not x or delta.X<=0 or start.X>=x or start.X+delta.X<x then return end
        local p=start+delta*((x-start.X)/delta.X)
        if height and p.Y>height then return end
        return {Position=p,Distance=(p-start).Magnitude}
    end
    local hit=hitAt(wall,wallHeight)
    if hit then return hit end
    for _,item in ipairs(params.FilterDescendantsInstances)do
        if item==target.Character then return end
    end
    return hitAt(goalX)
end
local hits=0
local function damage(owner,result,id)
    assert(owner==pilot and deliveries[id]==result.Position)
    hits=hits+1
end
local function launch(r,to,cb)
    return service.launch(r,{owner=pilot,direction=X,target=to,onHit=cb or damage})
end
local function sim(fps,seconds)
    for _=1,math.ceil(fps*seconds) do heartbeat.tick(1/fps) flush() end
end
for _,fps in ipairs({30,60,144}) do
    -- Both observers receive the exact same point after the part is gone.
    for mode=1,2 do
        local oldHits,oldFX=hits,#left
        local r=missile()
        local t
        if mode==2 then t=target end
        wall,goalX,wallHeight=nil,70,nil
        local h=assert(launch(r,t))
        assert(not launch(r,t))
        sim(fps,1.5)
        assert(not r.alive and hits==oldHits+1)
        h:cancel()
        deliver(h.id) deliver(h.id)
        assert(#left==oldFX+1 and #right==#left)
        for _,list in ipairs({left,right})do
            local fx=list[#list]
            assert(fx.Parent==World and fx.Position.X==70 and fx.Visible)
            assert(fx.BlastPressure==0 and fx.DestroyJointRadiusPercent==0)
        end
    end
    -- Real wall in the mock, not the destination plane. Verify it was cleared.
    wall,wallHeight,goalX=45,5,100
    local r=missile()
    local h=assert(launch(r,target))
    assert(not launch(missile(),target))
    sim(fps,3)
    assert(deliveries[h.id] and deliveries[h.id].X==100,"detour failed")
    wall,wallHeight,goalX=nil,nil,nil
    local first,second=missile(),missile()
    local a=assert(launch(first,target))
    local b=assert(launch(second))
    assert(not a:aim(Y) and b:aim(-X) and not b:aim(ZERO))
    heartbeat.tick(1/fps)
    assert(second.CFrame.LookVector:Dot(X)>.95)
    health.Health=0
    sim(fps,.25)
    assert(not first.alive and second.alive and not deliveries[a.id])
    health.Health=100
    b:cancel() b:cancel()
    assert(not deliveries[b.id])
    local c=assert(launch(missile(),target))
    target.Team=pilot.Team
    sim(fps,.1)
    assert(not deliveries[c.id] and not launch(missile(),target))
    target.Team={Name="Desert Team"}
    target.Neutral=true
    assert(not launch(missile(),target))
    target.Neutral=false
    local vertical=missile()
    local d=assert(launch(vertical))
    assert(d:aim(Y))
    sim(fps,.6)
    assert(vertical.CFrame.LookVector.Y>.99)
    sim(fps,14.6)
    assert(not deliveries[d.id] and not d:aim(X))
    print("Both modes and cancellation passed",fps)
end
goalX=2
local h=assert(launch(missile(),nil,function()error("mock failure")end))
heartbeat.tick(.2)
assert(deliveries[h.id])
flush()
assert(#warnings==1 and warnings[1]:find("mock failure"))
deliver(h.id)
assert(#left==7 and #right==7)
for _,fn in ipairs(delayed)do fn() end
print("Impact deduplication and callback isolation passed")
