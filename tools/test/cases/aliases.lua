local now=0
local state={ub_settings={}}
local rules
local function click(id) return {type="click",id=id} end
local function change(id,value) return {type="change",id=id,value=value} end
local function step(events,check,cap)
    return {snapshot=function()
        now=now+3
        return {time=now,server="test",character_name="alias tester",events=type(events)=="function" and events() or events,
            state=state,capabilities={chat_aliases=cap~=false}}
    end,check=function(out,t)
        state=out.state or state
        check(out,t)
    end}
end
local function capture(id,caps) return {type="alias",id=id,captures=caps} end
local function chat(out,expected)
    for _,r in ipairs(out.requests or {}) do if r.service=="chat" and r.text==expected then return true end end
end
return {name="Retail typed chat aliases",tryregextest=function(text,pattern)
    if pattern=="[" then return nil end
    return false
end,steps={
    step({click("ub_t_Aliases")},function(out,t) t.ok(out.ui and out.chat_aliases and #out.chat_aliases==0,"opens alias page") end),
    step({change("ub_alias_pattern","["),click("ub_alias_save")},function(out,t) t.ok(out.chat_aliases==nil and not state.ub_data,"rejects bad pattern") end),
    step({change("ub_alias_pattern","^/target (?<name>.*)$"),change("ub_alias_body","setvar[remember,getvar[capturegroup_name]]"),click("ub_alias_save")},function(out,t)
        t.ok(#out.chat_aliases==1 and out.chat_aliases[1].eat,"registers consuming expression")
        t.ok(state.ub_data.alias_profiles["[character]"][1].Action.Type==0,"saves retail action type")
    end),
    step({change("ub_alias_action","ChatExpression"),change("ub_alias_eat",false),change("ub_alias_pattern","^/target (?<name>.*)$"),change("ub_alias_body","getvar[remember]"),click("ub_alias_save")},function(out,t)
        rules=out.chat_aliases
        t.ok(#rules==2 and not rules[2].eat,"independent actions can match one input")
    end),
    step(function() return {capture(rules[1].id,{["0"]="/target Bob",["1"]="Bob",name="Bob"}),capture(rules[2].id,{})} end,function(out,t)
        t.ok(chat(out,"Bob"),"first expression capture reaches second action's chat expression")
    end),
    step({click("ub_alias_edit_2"),change("ub_alias_action","ChatCommand"),change("ub_alias_body","/say updated"),click("ub_alias_save")},function(out,t)
        rules=out.chat_aliases
        t.ok(#rules==2 and state.ub_data.alias_profiles["[character]"][2].Action.Command=="/say updated","edits without reordering")
    end),
    step(function() return {capture(rules[2].id,{})} end,function(out,t) t.ok(chat(out,"updated"),"runs chat command") end),
    step({click("ub_alias_delete_1")},function(out,t) t.ok(#out.chat_aliases==1,"removes a single alias") end),
    step({change("ub_opt_Aliases.Enabled",false)},function(out,t) t.ok(#out.chat_aliases==0,"disabling clears host rules") end),
    step({},function(out,t) t.ok(out.chat_aliases==nil,"old host receives no unsupported fields") end,false)
}}
