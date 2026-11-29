local function step(time,visible,event,expected)
    return {snapshot={time=time,ucm_route_preview=visible,events=event and {event} or {}},check=function(out,t)
        local value
        for _,r in ipairs(out.requests or {}) do
            if r.service=="route" and r.operation=="set_preview_visible" then value=r.visible end
        end
        t.ok(value==expected,"UCM route preview at "..time)
    end}
end
return {name="Retail Visual Nav route visibility",steps={
    step(1,false,nil,nil),
    step(2,false,{type="command",text="/ub opt toggle VisualNav.Enabled"},true),
    step(3,true,{type="change",id="ub_opt_VisualNav.Enabled",value=false},false),
    step(4,false,nil,nil),
    step(5,nil,{type="change",id="ub_opt_VisualNav.Enabled",value=true},nil)
}}
