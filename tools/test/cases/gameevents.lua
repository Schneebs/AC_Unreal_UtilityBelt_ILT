local function handler(kind,action,body)
    return {GameEventType=kind,Action={Type=action,[action==2 and "Command" or "Expression"]=body}}
end
local rules={handler(0,0,"@login=$gevt_name"),handler("LoginComplete",0,"@ready=$gevt_id"),
    handler(2,2,"/say logging out"),handler(3,0,"@drops=$gevt_droppeditems"),handler(3,0,"@death=$gevt_deathmessage")}
local state={ub_settings={},ub_data={event_profiles={["[character]"]=rules}}}
local clock=0
local function signal(name,extra)
    local e=extra or {}
    e.type,e.event,e.name,e.player="character_event",name,"Reawakener",e.player or 812
    return e
end
local function control(list,id)
    for _,c in ipairs(list or {}) do
        if c.id==id then return c end
        local child=control(c.children,id)
        if child then return child end
    end
end
local function step(events,check,old)
    return {snapshot=function()
        clock=clock+3
        return {time=clock,player=812,server="Schneenanigans",character_name="Reawakener",state=state,
            events=events,character_events=not old}
    end,check=function(out,t) state=out.state or state check(out,t) end}
end
local function e(id,value) return {id=id,type=value==nil and "click" or "change",value=value} end
return {name="Retail game event handlers",steps={

    step({e("ub_t_Events")},function(out,t)
        t.ok(control(out.ui,"ub_ge_row_1") and not state.ub_data.pvars,"opening or reloading the page does not fire login")
    end),
    step({signal("Login"),signal("LoginComplete")},function(out,t)
        local vars=state.ub_data.pvars
        t.ok(vars.login=="Reawakener" and vars.ready==812,"distinct native login stages populate expression id and name")
    end),
    step({signal("CharacterDeath",{deathmessage="You fell!",droppeditems="a coin!"})},function(out,t)
        local vars=state.ub_data.pvars
        t.ok(vars.death=="You fell!" and vars.drops=="a coin!","death message and lost items available to every handler")
    end),
    step({signal("CharacterDeath",{player=999,deathmessage="wrong",droppeditems="wrong"})},function(out,t)
        t.ok(state.ub_data.pvars.death=="You fell!","other character event ignored")
    end),
    step({signal("Logout")},function(out,t)
        local sent=false
        for _,r in ipairs(out.requests or {}) do sent=sent or r.text=="logging out" end
        t.ok(sent,"logout invokes shared chat action executor")
    end),
    step({e("ub_ge_kind","CharacterDeath"),e("ub_ge_action","Expression"),e("ub_ge_body","@custom=42"),e("ub_ge_save")},function(out,t)
        local r=state.ub_data.event_profiles["[character]"][6]
        t.ok(r.GameEventType==3 and r.Action.Type==0 and r.Action.Expression=="@custom=42","editor writes retail action representation")
    end),
    step({signal("CharacterDeath",{deathmessage="old",droppeditems=""})},function(out,t)
        t.ok(not state.ub_data.pvars.custom and control(out.ui,"ub_ge_host"),"legacy host leaves handlers editable without fabricated triggers")
    end,true),
    step({e("ub_opt_GameEvents.Enabled",false),signal("CharacterDeath",{})},function(out,t)
        t.ok(not state.ub_data.pvars.custom,"disabled handlers do not fire")
    end),
    step({e("ub_ge_remove_6")},function(out,t)
        t.ok(#state.ub_data.event_profiles["[character]"]==5,"remove handler persists")
    end),
    step({e("ub_opt_GameEvents.Enabled",true),e("ub_ge_kind","Login"),e("ub_ge_body","$gevt_name=edited"),e("ub_ge_save"),
        e("ub_ge_kind","Login"),e("ub_ge_body","@seen=$gevt_name"),e("ub_ge_save"),signal("Login")},function(out,t)
        t.ok(state.ub_data.pvars.seen=="edited","event variables bound once and visible to successive handlers in retail order")
    end)
}}
