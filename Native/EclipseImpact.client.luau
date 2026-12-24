-- StarterPlayerScripts/EclipseImpact (LocalScript). No client hit reports.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local remote = ReplicatedStorage:WaitForChild("EclipseImpactV1")
local seen = {}
remote.OnClientEvent:Connect(function(id,position)
    if typeof(id)~="number" or typeof(position)~="Vector3" or seen[id] then return end
    seen[id]=true
    task.delay(20,function() seen[id]=nil end)

    -- This is a native visual effect only. Server gameplay stays in onHit.
    -- The world position survives both projectile removal and streaming gaps.
    local burst=Instance.new("Explosion")
    burst.Name="EclipseImpact"
    burst.Position=position
    burst.Visible=true
    burst.BlastRadius=6
    burst.BlastPressure=0
    burst.DestroyJointRadiusPercent=0
    burst.ExplosionType=Enum.ExplosionType.NoCraters
    burst.Parent=workspace
    Debris:AddItem(burst,3)
end)
