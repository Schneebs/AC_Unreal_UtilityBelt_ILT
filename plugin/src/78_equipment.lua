do
local eq={serial=0}
ilt_commands.equipment=eq
local classes={[1]=true,[2]=true,[3]=true,[4]=true,[9]=true,[11]=true,[31]=true}
local function candidate(i)
    return classes[i.object_class] and (i.slots or (i.int_properties or {})["218103822"] or 0)~=0
end
local function stop(text)
    eq.job=nil
    if text then chat_line("Equipment Manager: "..text) end
end
function eq.command(rest,s,requests)
    if eq.job then chat_line("Equipment Manager is busy") return end
    rest=trim(rest or "")
    local space=string.findplain(rest," ")
    local verb=string.lower(space and string.sub(rest,1,space-1) or rest)
    local name=trim(space and string.sub(rest,space+1) or "")
    if verb~="test" and verb~="list" and verb~="create" and verb~="load" then chat_line("Usage: /ub equip test|load|create [profile] or /ub equip list [filter]") return end
    if verb=="load" and not (s.capabilities or {}).equipment_profile_load then
        stop("loading equipment requires an updated client with inventory permission")
        return
    end
    if verb~="list" then
        if name=="" then name=s.character_name or "" end
        if name=="" then stop("character unavailable") return end
        if not string.findplain(name,".") then name=name..".utl" end
    end
    eq.serial=eq.serial+1
    local id="ub_equipment_"..eq.serial
    eq.job={id=id,verb=verb,name=name,started=s.time or 0,owner=s.character_name,server=s.server,deadline=(s.time or 0)+30}
    if verb=="create" then
        if not s.inventory or ilt_commands.inventory_truncated(s) then stop("a complete inventory snapshot is required") return end
        local doc={format="utl",rules={},extras={{name="SalvageCombine",body="1\r\n\r\n0\r\n0\r\n"}}}
        for _,i in ipairs(s.inventory) do
            if i.equipped then
                local rule={label=i.name,expression="",priority=0,action_id=1,requirements={}}
                local ints=i.int_properties or {}
                for _,kv in ipairs({{218103822,i.slots},{218103808,i.wcid},{218103809,(i.icon or 0)%65536},{19,i.value},{131,i.material}}) do
                    local value=ints[tostring(kv[1])] or kv[2] or 0
                    if kv[1]~=131 or value~=0 then
                        rule.requirements[#rule.requirements+1]={type=12,body=string.format("%.0f\r\n%d\r\n",value,kv[1])}
                    end
                end
                doc.rules[#doc.rules+1]=rule
            end
        end
        requests[#requests+1]={id=id,service="import",operation="equipment_create",name=name,data=doc}
        return
    end
    requests[#requests+1]={id=id,service="import",operation=verb=="list" and "equipment_list" or "equipment_profile",name=name}
end
local function advance_load(s,j,now)
    if s.is_portaling or not s.inventory or ilt_commands.inventory_truncated(s) then stop("equipment change interrupted") return end
    local by={}
    for _,i in ipairs(s.inventory) do by[i.id]=i end
    local next_item=j.operations[j.next]
    if not next_item then
        local missing=0
        for _,op in ipairs(j.operations) do
            local live=by[op.id]
            by[op.id]=nil
            if not live or live.wcid~=op.wcid or (live.equipped==true)~=op.equip then missing=missing+1 end
        end
        for _,item in pairs(by) do
            if item.equipped then missing=missing+1 end
        end
        if missing>0 then stop("finished with "..missing.." unmatched items") return end
        if opt("EquipmentManager.Think") and j.owner and j.owner~="" and j.owner==s.character_name and j.server==s.server then
            local seconds=math.max(0,now-j.started)
            game.sends[#game.sends+1]={recipient=j.owner,text=string.format("Equipment Manager: Finished equipping items in %gs",seconds)}
            stop()
        else stop("equipment profile loaded: "..j.file) end
        return
    end
    local live=by[next_item.id]
    if not live or live.wcid~=next_item.wcid then stop("planned item changed: "..next_item.name) return end
    if (live.equipped==true)==next_item.equip then
        j.next,j.sent,j.tries=j.next+1,nil,0
        j.deadline=now+10
        return
    end
    if now>=j.deadline then stop("equipment action timed out: "..live.name) return end
    if s.inventory_busy or s.cast_busy or #ilt_commands.actions>0 or ilt_commands.inventory_action then return end
    if j.sent and now-j.sent<(next_item.equip and 1 or .5) then return end
    if j.tries>=4 then
        chat_line("Skipping unconfirmed equipment change: "..live.name.." <"..live.id..">")
        j.next,j.sent,j.tries=j.next+1,nil,0
        j.deadline=now+10
        return
    end
    ilt_commands.queue_inventory({action=next_item.equip and "profile_equip" or "profile_unequip",item=live.id,wcid=live.wcid})
    j.sent,j.tries=now,j.tries+1
end
function eq.tick(s)
    local j=eq.job
    if not j then return end
    local now=s.time or 0
    if j.operations then advance_load(s,j,now) return end
    if not j.rules then
        for _,e in ipairs(s.events or {}) do
            if e.type=="result" and e.id==j.id then
                if not e.ok then stop(e.error or "profile request failed") return end
                if j.verb=="create" then stop("profile created: "..(e.file or j.name)) return end
                if j.verb=="list" then
                    chat_line("Equip Profiles:")
                    for _,f in ipairs(e.files or {}) do chat_line(" * "..f.name.." ("..f.scope..")") end
                    stop() return
                end
                j.rules=(e.data or {}).loot_rules
                if type(j.rules)~="table" then stop("profile did not contain loot rules") return end
                j.file=e.file or j.name
                j.deadline=now+30
                break
            end
        end
        if not j.rules then if now>=j.deadline then stop("profile request timed out") end return end
    end
    if not s.inventory or ilt_commands.inventory_truncated(s) then stop("a complete inventory snapshot is required") return end
    if not j.items then
        local items,unknown={},0
        local unidentified
        for _,i in ipairs(s.inventory) do
            if candidate(i) then
                if i.identified then items[#items+1]=i else
                    unknown=unknown+1
                    if not unidentified and not (j.requested or {})[i.id] then unidentified=i.id end
                end
            end
        end
        if unknown>0 then
            if j.unknown and unknown<j.unknown then j.deadline=now+30 end
            j.unknown=unknown
            if j.verb=="load" and unidentified and now>=(quests.next_identify or 0) and #ilt_commands.actions==0 then
                j.requested=j.requested or {}
                j.requested[unidentified]=true
                quests.next_identify=now+1
                ilt_commands.queue_inventory({action="identify",target=unidentified})
            end
            if now>=j.deadline then stop("timed out waiting for "..unknown.." equipment appraisals") end
            return
        end
        j.items,j.index,j.rule,j.state,j.rows=items,1,1,{},{}
    end
    while j.index<=#j.items and workavailable() do
        local i=j.items[j.index]
        local rule=j.rules[j.rule]
        local matched=false
        if rule and rule.enabled~=false then matched=lootmatch(rule,i,s,j.state) end
        if matched=="pending" then return end
        if rule and matched==false then j.rule=j.rule+1 j.state={}
        else
            if rule and matched==nil then stop("unresolved rule for "..i.name.." <"..i.id..">") return end
            if matched and (rule.action or "keep")=="keep" and rule.keep_up_to==nil then j.rows[#j.rows+1]=i end
            j.index,j.rule,j.state=j.index+1,1,{}
        end
    end
    if j.index<=#j.items then return end
    table.sort(j.rows,function(a,b)
        local la=(a.int_properties or {})["109"] or 0
        local lb=(b.int_properties or {})["109"] or 0
        if la~=lb then return la<lb end
        return a.id<b.id
    end)
    if j.verb=="load" then
        local matched={}
        for _,i in ipairs(j.rows) do matched[i.id]=true end
        j.operations,j.next,j.tries,j.deadline={},1,0,now+10
        for _,i in ipairs(s.inventory) do
            if i.equipped and not matched[i.id] then j.operations[#j.operations+1]={id=i.id,wcid=i.wcid,name=i.name,equip=false} end
        end
        for _,i in ipairs(j.rows) do j.operations[#j.operations+1]={id=i.id,wcid=i.wcid,name=i.name,equip=true} end
        advance_load(s,j,now)
        return
    end
    chat_line("Will attempt to equip the following items in order ("..j.file.."):")
    for _,i in ipairs(j.rows) do chat_line(" * "..i.name.." <"..i.id..">") end
    stop()
end
end
