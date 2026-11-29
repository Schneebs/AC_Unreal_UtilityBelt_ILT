-- Decal Assessor.SkippableObjectClasses. Crafting ingredients and finished
-- crafted goods use different classes; retail only skips the finished goods.
do
    local skip={[6]=true,[7]=true,[10]=true,[12]=true,[13]=true,[15]=true,
        [16]=true,[17]=true,[21]=true,[22]=true,[23]=true,[29]=true,[30]=true,
        [33]=true,[38]=true,[40]=true,[42]=true}
    function ilt_commands.assessor_class_allowed(class) return not skip[class] end
    local inventory,container,scanned,last,next_send

    local recent,prune_at={},0
    local refresh
    function ilt_commands.clearbugged(s)
        if refresh then chat_line("ClearBugged is already running.") return end
        if not s.inventory then chat_line("Inventory unavailable.") return end
        local ids,seen={},{}
        for _,item in ipairs(s.inventory) do
            if item.id and item.id~=0 and not seen[item.id] then
                ids[#ids+1]=item.id
                seen[item.id]=true
            end
        end
        chat_line(string.format("ClearBugged: identifying %d inventory items.",#ids))
        refresh={ids=ids,index=1,waiting={},confirmed=0,unconfirmed=0}
    end

    function ilt_commands.assessor_reset()
        refresh=nil
        recent,prune_at={},0
        inventory,container,scanned,last,next_send=nil,nil,{},nil,0
    end
    ilt_commands.assessor_reset()

    local function eligible(item)
        return item.id and item.id~=0 and item.identified==false and not skip[item.object_class]
    end

    function ilt_commands.assessor_tick(s,out,now)
        if now>=prune_at then
            for id,at in pairs(recent) do if now-at>=15 then recent[id]=nil end end
            prune_at=now+15
        end
        local function record(id)
            recent[id]=now
            ilt_commands.autosalvage.appraisal_sent(id,now)
        end
        if out.action=="identify" and out.target then record(out.target) end
        local scan_inventory=opt("Assessor.ScanInventory")
        local open=opt("Assessor.ScanContainers") and (s.container or 0) or 0
        if not scan_inventory then inventory=nil end
        if open~=container then container,scanned=open,{} end
        if last and starts_with(s.error or "","Identify rate limit") then
            recent[last.id]=nil
            ilt_commands.autosalvage.appraisal_sent(last.id,nil)
            if last.refresh and refresh then refresh.index=refresh.index-1;refresh.waiting[last.id]=nil
            elseif last.container==0 and inventory then inventory[last.id]=true
            elseif open~=0 and open==last.container then scanned[last.id]=nil end
        end
        last=nil
        if refresh and s.inventory and not s.is_portaling then
            if out.action or now<next_send or now<(quests.next_identify or 0) then return end
            local present={}
            for _,item in ipairs(s.inventory) do if item.id then present[item.id]=item end end
            for id,request in pairs(refresh.waiting) do
                local row=present[id]
                if row and (row.appraisal_received_at or 0)>request.before then
                    if row.identified then refresh.confirmed=refresh.confirmed+1 else refresh.unconfirmed=refresh.unconfirmed+1 end
                    refresh.waiting[id]=nil
                elseif not row or now>=request.deadline then
                    refresh.unconfirmed=refresh.unconfirmed+1
                    refresh.waiting[id]=nil
                end
            end
            while refresh.ids[refresh.index] do
                local id=refresh.ids[refresh.index]
                refresh.index=refresh.index+1
                if present[id] then
                    record(id)
                    out.action,out.target="identify",id
                    refresh.waiting[id]={before=present[id].appraisal_received_at or 0,deadline=now+15}
                    last,next_send={id=id,refresh=true},now+1
                    quests.next_identify=next_send
                    return
                end
                refresh.unconfirmed=refresh.unconfirmed+1
            end
            if next(refresh.waiting) then return end
            chat_line(string.format("ClearBugged: %d confirmed, %d unconfirmed.",refresh.confirmed,refresh.unconfirmed))
            refresh=nil
        end
        local wanted=ilt_commands.autosalvage.appraisal_target(s,now,recent)
        if not wanted and not scan_inventory and open==0 then return end
        if scan_inventory and not inventory and s.inventory and #s.inventory>0 then
            inventory={}
            for _,item in ipairs(s.inventory) do if eligible(item) then inventory[item.id]=true end end
        end
        if out.action or now<next_send or now<(quests.next_identify or 0) then return end
        local target=wanted and {id=wanted,container=0} or nil
        if wanted and inventory then inventory[wanted]=nil end
        if not target and open~=0 then
            for _,item in ipairs(s.contents or {}) do
                if item.container==open and eligible(item) and not scanned[item.id] then
                    scanned[item.id]=true
                    target={id=item.id,container=open}
                    break
                end
            end
        end
        if not target and inventory and next(inventory) then
            for _,item in ipairs(s.inventory or {}) do
                if inventory[item.id] and eligible(item) and not recent[item.id] then
                    inventory[item.id]=nil
                    target={id=item.id,container=0}
                    break
                end
            end
            if not target then inventory={} end
        end
        if target then
            record(target.id)
            out.action,out.target="identify",target.id
            last,next_send=target,now+1
            quests.next_identify=next_send
        end
    end
end
