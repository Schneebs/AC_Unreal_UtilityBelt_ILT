local now,request,file=0,nil,nil
local state={ub_settings={},ub_charstate={GameEvents={Profile="Group A"}}}
local function step(events,check)
    return {snapshot=function()
        now=now+2
        return {time=now,player=99,character_name="A",server="test",state=state,character_events=true,
            events=type(events)=="function" and events() or events}
    end,check=function(out,t) state=out.state or state check(out,t) end}
end
local function read(out)
    for _,r in ipairs(out.requests or {}) do if r.group=="GameEvents" then return r end end
end
local function reply(data)
    data.id,data.type,data.ok=request.id,"result",true
    return {data}
end
return {name="Shared game event profile",steps={
    step({{type="character_event",event="Login",name="A",player=99}},function(out,t)
        request=read(out) file=request.name
        t.ok(request.operation=="list","loads named event library before dispatching the login action")
    end),
    step(function() return reply({names={file}}) end,function(out,t)
        request=read(out)
        t.ok(request.operation=="read" and request.name==file,"loads exact shared file")
    end),
    step(function() return reply({data={name="Group A",rules={GameEventHandlers={{GameEventType=0,Action={Type=0,Expression="@joined=$gevt_id"}}}}}}) end,function(out,t)
        t.ok(state.ub_data.pvars.joined==99,"delivers login queued during profile load")
    end),
    step({{id="ub_ge_remove_1",type="click"}},function(out,t)
        t.ok(state.ub_data.event_unsaved["Group A"],"retains pending state before submitting shared file")
    end),
    step({},function(out,t)
        request=read(out)
        t.ok(request.operation=="save" and #request.data.rules.GameEventHandlers==0,"writes edited event rules")
    end),
    step(function() return reply({}) end,function(out,t)
        t.ok(not state.ub_data.event_unsaved["Group A"],"acknowledgement clears pending event edits")
    end)
}}
