local function step(time,visible,event,expected)
    return {snapshot={time=time,waypoint_arrow_visible=visible,events=event and {event} or {}},check=function(out,t)
        local value
        for _,r in ipairs(out.requests or {}) do if r.operation=="set_arrow_visible" then value=r.visible end end
        t.ok(value==expected,"Waypoint preference request at "..time)
    end}
end
return {name="Waypoint arrow visibility",steps={
    step(1,false,nil,nil),
    step(2,false,{type="command",text="/ub opt toggle Arrow.Enabled"},true),
    step(3,true,{type="change",id="ub_opt_Arrow.Enabled",value=false},false),
    step(4,true,nil,nil)
}}
