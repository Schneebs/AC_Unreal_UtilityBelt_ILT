-- Retail alias actions are serialized as Expression=0, ChatExpression=1, ChatCommand=2.
do
    local actions={"Expression","ChatExpression","ChatCommand"}
    local a={}
    settings.aliases=a
    local form,page,installed,bindings,serial,profile
    local shared
    local function clearForm()
        form={pattern="",action="Expression",body="",eat=true,status=""}
    end
    function a.reset()
        page,installed,bindings,serial,profile=1,nil,{},0,nil
        shared={}
        clearForm()
    end
    a.reset()

    local function rows()
        local all=settings.data.alias_profiles
        return all and all[opt("Aliases.Profile")] or {}
    end
    local function store(list,fromDisk,target)
        settings.data.alias_profiles=settings.data.alias_profiles or {}
        local name=target or opt("Aliases.Profile")
        settings.data.alias_profiles[name]=list
        if not fromDisk and name~="[character]" then
            settings.data.alias_unsaved=settings.data.alias_unsaved or {}
            settings.data.alias_unsaved[name]=true
        end
        settings.dirty=true
    end
    local function unpackRule(rule)
        if type(rule)~="table" or type(rule.Action)~="table" then return end
        local t=rule.Action.Type
        if type(t)=="number" then t=actions[t+1] end
        if t~="ChatCommand" and t~="ChatExpression" and t~="Expression" then return end
        local body=t=="ChatCommand" and rule.Action.Command or rule.Action.Expression
        if type(body)~="string" or type(rule.Alias)~="string" then return end
        return rule.Alias,t,body
    end
    function a.import(doc,fromDisk,target)
        if type(doc)~="table" then return end
        local wrapped=doc.Aliases or doc
        local list=type(wrapped)=="table" and (wrapped.DefinedAliases or wrapped)
        if type(list)~="table" then return end
        if list["$values"] then list=list["$values"] end
        if type(list)~="table" or (next(list) and #list==0) then return end
        local copy={}
        for _,rule in ipairs(list) do
            if not unpackRule(rule) then return end
            copy[#copy+1]=deep_copy(rule)
        end
        store(copy,fromDisk,target)
        clearForm()
        return true
    end
    function a.event(e)
        local id=e.id or ""
        if not starts_with(id,"ub_alias_") then return end
        if e.type=="change" then
            if id=="ub_alias_pattern" then form.pattern=tostring(e.value or "") end
            if id=="ub_alias_body" then form.body=tostring(e.value or "") end
            if id=="ub_alias_eat" then form.eat=e.value==true end
            if id=="ub_alias_action" then for _,t in ipairs(actions) do if t==e.value then form.action=t end end end
            return
        end
        if e.type~="click" then return end
        if id=="ub_alias_retry" then shared.stage=nil shared.error=nil return end
        local name=opt("Aliases.Profile")
        if name~="[character]" and (name~=profile or shared.stage~="ready") then return end
        local list=rows()
        if id=="ub_alias_prev" then page=math.max(1,page-1)
        elseif id=="ub_alias_next" then page=page+1
        elseif id=="ub_alias_cancel" then clearForm()
        elseif id=="ub_alias_save" then
            if form.pattern=="" or #form.pattern>256 or not tryregextest or tryregextest("",form.pattern)==nil then
                form.status="Enter a valid regular expression of up to 256 bytes." return
            end
            if form.body=="" or #form.body>4000 then form.status="Enter an action of up to 4000 bytes." return end
            if not form.index and #list>=32 then form.status="A client accepts up to 32 active aliases." return end
            local action={}
            for i,t in ipairs(actions) do if t==form.action then action.Type=i-1 end end
            if form.action=="ChatCommand" then action.Command=form.body else action.Expression=form.body end
            local copy=deep_copy(list)
            copy[form.index or (#copy+1)]={Alias=form.pattern,Action=action,Eat=form.eat}
            store(copy)
            clearForm()
        else
            for i,rule in ipairs(list) do
                if id=="ub_alias_edit_"..i then
                    local pattern,t,body=unpackRule(rule)
                    if pattern then form={index=i,pattern=pattern,action=t,body=body,eat=rule.Eat==true,status=""} end
                    break
                elseif id=="ub_alias_delete_"..i then
                    local copy=deep_copy(list)
                    table.remove(copy,i)
                    store(copy)
                    clearForm()
                    break
                end
            end
        end
    end
    function a.page(s)
        local list=rows()
        local fields={w_setting_check("Aliases.Enabled","Enable aliases"),
            {id="ub_alias_pattern",type="input",text="Alias regex",value=form.pattern},
            {id="ub_alias_action",type="select",text="Action",options=actions,value=form.action},
            {id="ub_alias_body",type="input",text=form.action=="ChatCommand" and "Command" or "Expression",value=form.body},
            {id="ub_alias_eat",type="checkbox",text="Suppress original chat input",value=form.eat},
            w_row("ub_alias_buttons",{w_button("ub_alias_save",form.index and "Update alias" or "Add alias"),
                form.index and w_button("ub_alias_cancel","Cancel")})}
        if profile and profile~="[character]" then
            fields[#fields+1]=w_text("ub_alias_profile","Shared profile "..profile..(shared.error and ("  -  "..shared.error) or (shared.stage=="ready" and "" or " (loading)")))
            if shared.error then fields[#fields+1]=w_button("ub_alias_retry","Retry shared profile") end
        end
        if form.status~="" then fields[#fields+1]=w_text("ub_alias_status",form.status) end
        if not (s.capabilities or {}).chat_aliases then fields[#fields+1]=w_text("ub_alias_host","Typed chat aliases require an updated Unreal client.") end
        local first,last,pages
        first,last,pages,page=w_page_bounds(#list,page,6)
        for i=first,last do
            local pattern,t=unpackRule(list[i])
            fields[#fields+1]=w_row("ub_alias_row_"..i,{
                w_button("ub_alias_edit_"..i,(pattern or "?").."  "..(t or "?")),
                w_button("ub_alias_delete_"..i,"Remove")})
        end
        if pages>1 then fields[#fields+1]=w_row("ub_alias_pages",{w_button("ub_alias_prev","Previous"),w_label("ub_alias_position",page.."/"..pages),w_button("ub_alias_next","Next")}) end
        return fields
    end
    local function dispatch(text,s,requests)
        if type(text)~="string" or text=="" then return end
        local words=split_words(text,2)
        local verb=string.lower(words[1] or "")
        if verb=="/ub" then ub_command(text,requests,s)
        elseif verb=="/say" then if words[2] then game_send(words[2]) end
        elseif verb=="/acueucm" or verb=="/acueitems" then
            ilt_commands.actions[#ilt_commands.actions+1]={action="command",text=text}
        else game_send(text) end
    end
    function a.run(e,s,requests)
        if not opt("Aliases.Enabled") or not (s.capabilities or {}).chat_aliases then return end
        local rule=bindings[e.id]
        if not rule then return end
        quests.variables=quests.variables or {}
        for name,value in pairs(e.captures or {}) do
            if type(value)=="string" then quests.variables["capturegroup_"..tostring(name)]=value end
        end
        ilt_commands.run_action(rule.Action,s,requests)
    end
    function ilt_commands.run_action(action,s,requests)
        local _,t,body=unpackRule({Alias="",Action=action})
        if t=="ChatCommand" then dispatch(body,s,requests)
        elseif t=="Expression" then quests.eval(body,s,0)
        elseif t=="ChatExpression" then
            local value=quests.eval(body,s,0)
            if value~=nil then dispatch(quests.display_value(value,s),s,requests) end
        end
    end
    local config={group="Aliases",field="DefinedAliases",unsaved="alias_unsaved",rows=rows,import=a.import}
    function a.publish(s,out,requests)
        local current=opt("Aliases.Profile")
        if current~=profile then clearForm() page,profile,shared=1,current,{} end
        settings.sync_rule_profile(s,requests,profile,shared,config)
        if not (s.capabilities or {}).chat_aliases then installed,bindings=nil,{} return end
        local ready=current=="[character]" or shared.stage=="ready" or shared.stage=="saving"
        local rules=ready and opt("Aliases.Enabled") and rows() or {}
        if installed and deep_equal(installed,rules) then return end
        local updates={}
        bindings={}
        local skipped=0
        for _,rule in ipairs(rules) do
            local pattern=unpackRule(rule)
            if #updates<32 and pattern and pattern~="" and #pattern<=256 and tryregextest and tryregextest("",pattern)~=nil then
                serial=serial+1
                local id="ub_alias_"..serial
                updates[#updates+1]={id=id,pattern=pattern,eat=rule.Eat==true}
                bindings[id]=rule
            else skipped=skipped+1 end
        end
        if skipped>0 then form.status=tostring(skipped).." aliases exceed client limits or contain unsupported patterns." end
        out.chat_aliases=updates
        installed=deep_copy(rules)
    end
end
