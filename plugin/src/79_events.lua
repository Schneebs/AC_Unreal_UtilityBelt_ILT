do
    local g={}
    settings.gameevents=g
    local kinds={"Login","LoginComplete","Logout","CharacterDeath"}
    local actions={"Expression","ChatExpression","ChatCommand"}
    local profile,shared,form,page,pending
    local function reset_form()
        form={kind="Login",action="Expression",body=""}
    end
    function g.reset()
        profile,shared,page,pending=nil,{},1,{}
        reset_form()
    end
    g.reset()

    local function enum(value,list)
        if type(value)=="number" then return list[value+1] end
        for _,name in ipairs(list) do if name==value then return name end end
    end
    local function rows()
        local all=settings.data.event_profiles or {}
        return all[opt("GameEvents.Profile")] or {}
    end
    local function store(list,from_disk,name)
        name=name or opt("GameEvents.Profile")
        settings.data.event_profiles=settings.data.event_profiles or {}
        settings.data.event_profiles[name]=list
        if not from_disk and name~="[character]" then
            settings.data.event_unsaved=settings.data.event_unsaved or {}
            settings.data.event_unsaved[name]=true
        end
        data_changed()
    end
    local function unpack_handler(rule)
        if type(rule)~="table" or type(rule.Action)~="table" then return end
        local kind,action=enum(rule.GameEventType,kinds),enum(rule.Action.Type,actions)
        if not kind or not action then return end
        local body=action=="ChatCommand" and rule.Action.Command or rule.Action.Expression
        if type(body)~="string" then return end
        return kind,action,body
    end
    function g.import(doc,from_disk,name)
        if type(doc)~="table" then return end
        local group=doc.GameEvents or doc
        if type(group)~="table" then return end
        local list=group.GameEventHandlers or group
        if type(list)~="table" then return end
        list=list["$values"] or list
        if type(list)~="table" or (next(list) and #list==0) then return end
        for _,rule in ipairs(list) do if not unpack_handler(rule) then return end end
        store(deep_copy(list),from_disk,name)
        return true
    end
    local config={group="GameEvents",field="GameEventHandlers",unsaved="event_unsaved",rows=rows,import=g.import}
    local function edit(e)
        local id=e.id or ""
        if not starts_with(id,"ub_ge_") then return end
        if e.type=="change" then
            if id=="ub_ge_kind" then form.kind=enum(e.value,kinds) or form.kind
            elseif id=="ub_ge_action" then form.action=enum(e.value,actions) or form.action
            elseif id=="ub_ge_body" then form.body=tostring(e.value or "") end
        elseif e.type=="click" then
            if id=="ub_ge_retry" then shared.stage,shared.error=nil,nil return end
            if profile~="[character]" and shared.stage~="ready" then return end
            local list=rows()
            if id=="ub_ge_save" then
                if trim(form.body)=="" or #form.body>4000 then form.error="Enter an action of up to 4000 bytes." return end
                local action={}
                for i,name in ipairs(actions) do if name==form.action then action.Type=i-1 end end
                if form.action=="ChatCommand" then action.Command=form.body else action.Expression=form.body end
                local copy=deep_copy(list)
                for i,name in ipairs(kinds) do if name==form.kind then copy[form.index or (#copy+1)]={GameEventType=i-1,Action=action} end end
                store(copy)
                reset_form()
            elseif id=="ub_ge_cancel" then reset_form()
            elseif id=="ub_ge_prev" then page=math.max(1,page-1)
            elseif id=="ub_ge_next" then page=page+1
            else
                for i,rule in ipairs(list) do
                    if id=="ub_ge_edit_"..i then
                        local kind,action,body=unpack_handler(rule)
                        if kind then form={kind=kind,action=action,body=body,index=i} end
                        break
                    elseif id=="ub_ge_remove_"..i then
                        local copy=deep_copy(list)
                        table.remove(copy,i)
                        store(copy)
                        reset_form()
                        break
                    end
                end
            end
        end
    end
    local function fire(e,s,requests)
        local bound=false
        for _,rule in ipairs(rows()) do
            if enum(rule.GameEventType,kinds)==e.event then
                if not bound then
                    quests.variables=quests.variables or {}
                    if e.event=="CharacterDeath" then
                        quests.variables.gevt_deathmessage=e.deathmessage or ""
                        quests.variables.gevt_droppeditems=e.droppeditems or ""
                    else
                        quests.variables.gevt_id=e.player
                        quests.variables.gevt_name=e.name or ""
                    end
                    bound=true
                end
                ilt_commands.run_action(rule.Action,s,requests)
            end
        end
    end
    function g.tick(s,requests)
        local name=opt("GameEvents.Profile")
        if profile~=name then profile,shared,page,pending=name,{},1,{} reset_form() end
        settings.sync_rule_profile(s,requests,profile,shared,config)
        local ready=profile=="[character]" or shared.stage=="ready" or shared.stage=="saving"
        if not opt("GameEvents.Enabled") or shared.error then pending={} end
        if ready then
            for _,e in ipairs(pending) do fire(e,s,requests) end
            pending={}
        end
        for _,e in ipairs(s.events or {}) do
            edit(e)
            if e.type=="character_event" and s.character_events and e.player==s.player and enum(e.event,kinds)
                and opt("GameEvents.Enabled") and not shared.error then
                if ready then fire(e,s,requests) else pending[#pending+1]=e end
            end
        end
    end

    function g.page(s)
        local result={w_setting_check("GameEvents.Enabled","Enable game events"),
            {type="select",id="ub_ge_kind",text="Event",value=form.kind,options=kinds},
            {type="select",id="ub_ge_action",text="Action",value=form.action,options=actions},
            {type="input",id="ub_ge_body",text=form.action=="ChatCommand" and "Command" or "Expression",value=form.body},
            w_text("ub_ge_vars",form.kind=="CharacterDeath" and "$gevt_deathmessage, $gevt_droppeditems" or "$gevt_id, $gevt_name"),
            w_row("ub_ge_editor",{w_button("ub_ge_save",form.index and "Update handler" or "Add handler"),
                form.index and w_button("ub_ge_cancel","Cancel")})}
        if form.error then result[#result+1]=w_text("ub_ge_error",form.error) end
        if not s.character_events then result[#result+1]=w_text("ub_ge_host","Game event delivery requires the updated Unreal client.") end
        if profile and profile~="[character]" then
            result[#result+1]=w_text("ub_ge_profile","Shared profile "..profile..(shared.error and ("  "..shared.error) or ""))
            if shared.error then result[#result+1]=w_button("ub_ge_retry","Retry shared profile") end
        end
        local list=rows()
        local first,last,pages
        first,last,pages,page=w_page_bounds(#list,page,6)
        for i=first,last do
            local kind,action,body=unpack_handler(list[i])
            if kind then result[#result+1]=w_row("ub_ge_row_"..i,{w_button("ub_ge_edit_"..i,kind.."  "..action.."  "..body),
                w_button("ub_ge_remove_"..i,"Remove")}) end
        end
        if pages>1 then result[#result+1]=w_pager("ub_ge",page,pages) end
        return result
    end
end
