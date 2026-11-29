-- InfiniteLeaftide's Split and Jewelry notebooks share one tinker queue.
do
local materials = {
    {name="Silver", id=63, prop="374"}, {name="Copper", id=59, prop="370"},
    {name="Green Jade", key="GreenJade", id=24, prop="371"}, {name="Tourmaline", id=43, prop="375"}
}
local quartz={name="White Quartz",id=46,prop="9031"}
local damage={{"All",0},{"Slash",1},{"Pierce",2},{"Bludgeon",4},{"Cold",8},{"Fire",16},{"Acid",32},{"Electric",64},{"Nether",1024}}
local function setting(m) return "Leaftide.Jewelry"..(m.key or m.name).."Selected" end
local function trinket(item)
    local name=string.lower(item.name or "")
    for _,word in ipairs({"compass","goggles","scarab","watch","puzzle box"}) do
        if string.findplain(name,word) then return true end
    end
    return string.findplain(name,"top") and not string.findplain(name,"topaz")
end
local function needs(job,item)
    local props=item.int_properties or {}
    if not item.identified or item.equipped or (props["171"] or 0)>=10 then return {} end
    if job.kind=="Split" then
        if item.type~=256 or (item.workmanship or 0)<=0 or (job.ignore and (props["179"] or 0)>0) then return {} end
        local dt=item.damage_type or props["45"] or 0
        if job.damage~=0 and dt~=job.damage and not (dt==3 and (job.damage==1 or job.damage==2)) then return {} end
        local count=math.min(job.target-(props["9031"] or 0),10-(props["171"] or 0))
        if count>0 then return {quartz},count end
    elseif item.type==8 and (props["105"] or item.workmanship or 0)>0 and not trinket(item) then
        local missing={}
        for _,m in ipairs(job.materials) do if props[m.prop]~=2 then missing[#missing+1]=m end end
        return missing,#missing
    end
    return {}
end
local function queue_id(id)
    quests.identify_queue=quests.identify_queue or {}
    quests.next_identify=quests.next_identify or 0
    for _,queued in ipairs(quests.identify_queue) do if queued==id then return true end end
    if #quests.identify_queue>0 then return false end
    quests.identify_queue[1]=id
    return true
end
local function finish(job,msg)
    job.phase="done"
    job.status=msg
end
local function inventory(snapshot)
    local items,bags,counts={},{},{}
    for _,item in ipairs(snapshot.inventory or {}) do
        items[item.id]=item
        if item.type==1073741824 and item.structure==100 and item.material and item.resource_available~=false then
            counts[item.material]=(counts[item.material] or 0)+1
            local old=bags[item.material]
            if not old or (item.workmanship or 0)<(old.workmanship or 0) or
                ((item.workmanship or 0)==(old.workmanship or 0) and item.id<old.id) then bags[item.material]=item end
        end
    end
    return items,bags,counts
end
function ilt_commands.ilt_imbue_tick(snapshot)
    local job=ilt_commands.ilt_imbue
    if not job or job.phase=="done" or job.phase=="ready" or not snapshot.inventory then return end
    if not leaftide_active(snapshot.server) then finish(job,"Leaftide features disabled.") return end
    local items,bags,counts=inventory(snapshot)
    local now=snapshot.time or 0
    if job.phase=="scan" then
        for pass=1,32 do
            local id=job.ids[job.cursor]
            if not id then
                job.phase="ready"
                local supply={}
                for _,m in ipairs(job.kind=="Split" and {quartz} or job.materials) do
                    supply[#supply+1]=m.name.." "..(counts[m.id] or 0).."/"..(job.needed[m.id] or 0)
                end
                job.status=#job.rows.." eligible. Full bags available/needed: "..table.concat(supply,", ")
                if job.skipped>0 then job.status=job.status..". Missing appraisals: "..job.skipped end
                break
            end
            local item=items[id]
            if item and not item.identified then
                if not job.requested then
                    if queue_id(id) then job.requested=now+30 end
                    job.status="Waiting for appraisal of "..(item.name or tostring(id))
                    return
                end
                if now<job.requested then return end
                job.skipped=job.skipped+1
            elseif item then
                local missing,count=needs(job,item)
                if #missing>0 then
                    local names={}
                    for _,m in ipairs(missing) do
                        names[#names+1]=m.name
                        job.needed[m.id]=(job.needed[m.id] or 0)+(job.kind=="Split" and count or 1)
                    end
                    local detail=job.kind=="Split" and (count..(count==1 and " split" or " splits")) or table.concat(names,", ")
                    job.rows[#job.rows+1]={id=id,name=item.name or tostring(id),detail=detail}
                end
            end
            job.cursor=job.cursor+1
            job.requested=nil
        end
        return
    end
    local pending=job.pending
    if pending then
        local item=items[pending.id]
        if now>=pending.deadline then finish(job,"Outcome unconfirmed for "..pending.name..". Rescan before restarting.") return end
        if items[pending.bag] then return end
        if not item then finish(job,"Target or salvage left inventory. Inspect "..pending.name..".") return end
        local value=(item.int_properties or {})[pending.prop] or 0
        local confirmed=job.kind=="Split" and value>pending.before or job.kind=="Jewelry" and value==2
        if not item.identified or not confirmed then
            if not pending.asked then pending.asked=queue_id(item.id) end
            return
        end
        job.pending=nil
        job.completed=job.completed+1
    end
    if snapshot.inventory_busy or #ilt_commands.actions>0 or ilt_commands.tink_attempt then return end
    while job.index<=#job.rows do
        local row=job.rows[job.index]
        local item=items[row.id]
        local missing=item and needs(job,item) or {}
        for _,m in ipairs(missing) do
            local bag=bags[m.id]
            if bag then
                job.pending={id=item.id,name=row.name,bag=bag.id,prop=m.prop,before=(item.int_properties or {})[m.prop] or 0,deadline=now+35}
                job.status="Applying "..m.name.." to "..row.name
                ilt_commands.queue_inventory({action="apply_item",item=bag.id,target=item.id})
                return
            end
        end
        if #missing>0 then job.short=job.short+1 end
        job.index=job.index+1
    end
    finish(job,job.completed..(job.completed==1 and " application confirmed." or " applications confirmed.").." "..job.short.." items lacked full salvage bags.")
end
function ilt_commands.ilt_imbue_event(kind,e,snapshot)
    local job=ilt_commands.ilt_imbue
    local active=job and job.phase=="run"
    local id=e.id or ""
    if id=="ub_ltimb_target" and e.type=="change" and not active then
        local n=tonumber(e.value)
        if n and n==math.floor(n) and n>=0 and n<=10 then opt_set("Leaftide.SplitArrowTarget",n) end
    end
    if e.type=="change" and job and job.kind==kind and not active and
        (id=="ub_ltimb_target" or starts_with(id,"ub_opt_Leaftide.Jewelry") or id=="ub_opt_Leaftide.SplitArrowIgnoreImbued") then
        ilt_commands.ilt_imbue=nil
    end
    if e.type~="click" then return end
    if id=="ub_ltimb_filter" and not active then
        ilt_commands.ilt_damage=(ilt_commands.ilt_damage or 1)%#damage+1
        id="ub_ltimb_scan"
    end
    if id=="ub_ltimb_scan" and not active and leaftide_active(snapshot.server) then
        job={kind=kind,phase="scan",ids={},rows={},cursor=1,needed={},skipped=0,page=1,materials={},completed=0,short=0}
        ilt_commands.ilt_imbue=job
        job.target=math.max(0,math.min(10,opt("Leaftide.SplitArrowTarget")))
        job.ignore=opt("Leaftide.SplitArrowIgnoreImbued")
        job.damage=damage[ilt_commands.ilt_damage or 1][2]
        for _,m in ipairs(materials) do if opt(setting(m)) then job.materials[#job.materials+1]=m end end
        if kind=="Jewelry" and #job.materials==0 then finish(job,"Select at least one material.") return end
        for _,item in ipairs(snapshot.inventory or {}) do
            if item.type==(kind=="Split" and 256 or 8) then job.ids[#job.ids+1]=item.id end
        end
        table.sort(job.ids)
    elseif job and job.kind==kind then
        job.page=w_pager_event(e,"ub_ltimb",job.page)
        if id=="ub_ltimb_stop" then
            if active then finish(job,"Stopped. Check the outcome of any application already sent.")
            else ilt_commands.ilt_imbue=nil end
        elseif id=="ub_ltimb_start" and job.phase=="ready" and leaftide_active(snapshot.server) then
            job.index,job.phase=1,"run"
        elseif starts_with(id,"ub_ltimb_remove_") and job.phase=="ready" then
            for i,row in ipairs(job.rows) do if id=="ub_ltimb_remove_"..row.id then table.remove(job.rows,i) break end end
        end
    end
end
function ilt_commands.ilt_imbue_page(kind,snapshot)
    local job=ilt_commands.ilt_imbue
    local running=job and job.phase=="run"
    local rows={}
    if kind=="Split" then
        rows[#rows+1]=w_row("ub_ltimb_options",{
            w_label("ub_ltimb_target_label","Target splits"),
            {id="ub_ltimb_target",type="number",value=opt("Leaftide.SplitArrowTarget"),min=0,max=10,step=1},
            w_button("ub_ltimb_filter","Damage: "..damage[ilt_commands.ilt_damage or 1][1])})
        rows[#rows+1]=w_setting_check("Leaftide.SplitArrowIgnoreImbued","Ignore imbued weapons")
    else
        local choices={}
        for _,m in ipairs(materials) do choices[#choices+1]=w_setting_check(setting(m),m.name) end
        rows[#rows+1]=w_row("ub_ltimb_materials",choices)
    end
    local current=job and job.kind==kind and job
    rows[#rows+1]=w_row("ub_ltimb_controls",{
        w_button("ub_ltimb_scan",kind=="Split" and "Scan weapons" or "Scan jewelry",{enabled=not running and leaftide_active(snapshot.server)}),
        w_button("ub_ltimb_start","Start imbuing",{enabled=current and current.phase=="ready" and #current.rows>0 or false,tooltip="Applies full salvage bags to the listed items. Failed tinkers can destroy the target."}),
        w_button("ub_ltimb_stop",running and "Stop" or "Clear",{enabled=current and true or false})})
    if current then
        rows[#rows+1]=w_text("ub_ltimb_status",current.status or "")
        local pages=math.max(1,math.ceil(#current.rows/10))
        current.page=math.max(1,math.min(pages,current.page))
        for i=(current.page-1)*10+1,math.min(#current.rows,current.page*10) do
            local row=current.rows[i]
            rows[#rows+1]=w_row("ub_ltimb_row"..row.id,{w_text("ub_ltimb_name"..row.id,row.name.." - "..row.detail),
                w_button("ub_ltimb_remove_"..row.id,"Remove",{enabled=current.phase=="ready"})})
        end
        if pages>1 then rows[#rows+1]=w_pager("ub_ltimb",current.page,pages) end
    end
    return rows
end
end

