local function cmd(text) return {type="command",text="/ub opt set VisualNav."..text} end
local function step(time,cap,visible,events,check)
    return {snapshot={time=time,ucm_route_preview=visible,capabilities={route_style=cap},events=events or {}},
        check=function(out,t) check(out.route_style,t) end}
end
return {name="Retail VisualNav route appearance",steps={
    step(1,false,true,nil,function(style,t) t.ok(not style,"legacy host") end),
    step(2,true,true,nil,function(style,t)
        t.ok(style.active and style.lines and style.line_color==-65281,"retail magenta lines")
        t.ok(style.current and style.current_color==-7722014 and style.scale_current,"retail current waypoint")
        t.ok(style.offset_m==.05,"meters above terrain")
    end),
    step(3,true,true,{cmd("Display.Lines.Enabled false"),cmd("Display.Lines.Color -65536"),cmd("LineOffset 0.25"),
        cmd("ScaleCurrentWaypoint false"),cmd("Display.CurrentWaypoint.Color -16776961")},function(style,t)
        t.ok(not style.lines and style.line_color==-65536 and style.offset_m==.25,"line controls independent")
        t.ok(style.current and not style.scale_current and style.current_color==-16776961,"independent current waypoint style")
    end),
    step(4,true,false,nil,function(style,t) t.ok(style.active==false,"inactive style released") end)
}}
