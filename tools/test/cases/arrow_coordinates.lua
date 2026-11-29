local function command(text) return {type="command",text="/ub opt "..text} end
local function step(time,events,expected)
    return {snapshot={time=time,waypoint_target={ns=42,ew=-33},events=events},check=function(out,t)
        local coordinates
        for _,r in ipairs(out.requests or {}) do if r.service=="waypoint" then coordinates=r.coordinates end end
        t.ok(coordinates==expected,"arrow target at "..time)
    end}
end
return {name="Retail arrow coordinate settings",steps={
    step(1,{command("set Arrow.TargetNS -2.5")},"2.500000S, 33.000000W"),
    step(2,{command("set Arrow.TargetEW 0"),command("set Arrow.TargetNS 1")},"1.000000N, 0.000000E"),
    step(3,{command("set Arrow.TargetEW 103")},nil)
}}
