local now=0
local state={ub_settings={},ub_charstate={Aliases={Profile="Group A"}}}
local file,request
local function step(events,check)
    return {snapshot=function()
        now=now+3
        return {time=now,character_name="Named alias tester",server="test",state=state,capabilities={chat_aliases=true},
            events=type(events)=="function" and events() or events}
    end,check=function(out,t) state=out.state or state check(out,t) end}
end
local function profileRequest(out)
    for _,r in ipairs(out.requests or {}) do if r.group=="Aliases" then return r end end
end
local function reply(fields)
    fields.type,fields.id,fields.ok="result",request.id,true
    return {fields}
end
return {name="Shared retail alias profile",tryregextest=function() return false end,steps={
    step({{type="click",id="ub_t_Aliases"}},function(out,t)
        request=profileRequest(out)
        t.ok(request.operation=="list","checks shared library before allowing edits")
        file=request.name
    end),
    step(function() return {{type="result",id=request.id,ok=false,error="Service rate limit; retry after 0.5 seconds"}} end,function(out,t)
        t.ok(profileRequest(out)==nil,"rate-limited lookup backs off")
    end),
    step({},function(out,t)
        local retried=profileRequest(out)
        t.ok(retried and retried.operation=="list" and retried.id~=request.id,"named profile load recovers with a fresh request")
        request=retried
    end),
    step(function() return reply({names={"another-profile"},exists=true}) end,function(out,t)
        request=profileRequest(out)
        t.ok(request.operation=="read" and request.name==file,"loads an existing named alias profile outside the first list page")
    end),
    step(function() return reply({data={name="Group A",rules={DefinedAliases={{Alias="^test$",Eat=true,Action={Type=2,Command="/say testing"}}}}}}) end,function(out,t)
        t.ok(#out.chat_aliases==1,"registers shared rule after read")
    end),
    step({{type="click",id="ub_alias_delete_1"}},function(out,t)
        request=profileRequest(out)
        t.ok(request.operation=="save" and #request.data.rules.DefinedAliases==0,"writes cleared profile back to shared library")
        t.ok(state.ub_data.alias_unsaved["Group A"],"retains pending write until acknowledgment")
    end),
    step(function() return reply({}) end,function(out,t)
        t.ok(not state.ub_data.alias_unsaved["Group A"],"acknowledged write clears local retry state")
    end)
}}
