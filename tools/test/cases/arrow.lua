return {name="Retail arrow destination",steps={
    {snapshot={time=1,events={{type="command",text="/ub arrow point 32.7s, 45.5w"}}},
        check=function(out,t)
            local coordinates
            for _,request in ipairs(out.requests or {}) do
                if request.service=="waypoint" and request.operation=="set" then coordinates=request.coordinates end
            end
            t.ok(coordinates=="32.7S, 45.5W","sets the Waypoint destination")
        end},
    {snapshot={time=2,events={{type="command",text="/ub arrow FACE"}}},check=function(out,t)
        t.ok(out.action=="command" and out.text=="/acueucm facewaypoint","faces the current native arrow")
    end},
    {snapshot={time=3,events={{type="command",text="/ub arrow point 0n102e"}}},check=function(out,t)
        local coordinates
        for _,request in ipairs(out.requests or {}) do
            if request.service=="waypoint" then coordinates=request.coordinates end
        end
        t.ok(coordinates=="0N, 102E","accepts adjacent retail coordinates")
    end},
    {snapshot={time=4,events={{type="result",id="ub_arrow_2",ok=false}}},check=function(out,t)
        local reported=false
        for _,request in ipairs(out.requests or {}) do
            if request.text and request.text:find("Waypoint could not set",1,true) then reported=true end
        end
        t.ok(reported,"reports a rejected Waypoint destination")
    end},
    {snapshot={time=5,events={{type="command",text="/ub face 450.5"}}},check=function(out,t)
        t.ok(out.action=="command" and out.text=="/acueucm face 90.5","turns to a fractional compass heading")
    end},
    {snapshot={time=6,events={{type="command",text="/ub face -45"}}},check=function(out,t)
        t.ok(out.action~="command","rejects a negative heading")
    end}
}}
