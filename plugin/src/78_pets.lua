-- Retail HealingBuddy stores a WCID, optional hexadecimal object ID, and display name.
do
    local kinds={"Healing","Stamina","Cosmetic","Combat"}
    local kind="Healing"
    local switches={Healing="HealingEnabled",Stamina="StaminaEnabled",Cosmetic="CosmeticKeepOut",Combat="CombatEnabled"}
    local attempt,nextUse=nil,0
    local combat={next=0,scan=0,damage="Acid"}
    local elements={"Acid","Bludgeon","Fire","Pierce","Slash","Lightning","Cold"}

    function ilt_commands.pets_reset()
        ilt_commands.summons.reset()
        kind,attempt,nextUse="Healing",nil,0
        combat={next=0,scan=0,damage="Acid"}
        ilt_commands.breeding.reset()
    end

    local function keys()
        return "Pets."..kind.."Pets","Pets.Active"..kind.."PetIndex"
    end

    local function roster()
        local listKey,indexKey=keys()
        local list=opt(listKey)
        return type(list)=="table" and list or {},tonumber(opt(indexKey)) or -1
    end

    local function parse(entry,isCombat)
        if type(entry)~="string" then return end
        local colon=string.findplain(entry,":")
        if not colon then return end
        local key=string.sub(entry,1,colon-1)
        local at=string.findplain(key,"@")
        local id=at and tonumber(string.sub(key,at+1),16) or nil
        local name,damage=string.sub(entry,colon+1),nil
        if isCombat then
            for _,element in ipairs(elements) do
                local suffix=":"..element
                if string.lower(string.sub(name,-#suffix))==string.lower(suffix) then
                    name,damage=string.sub(name,1,-#suffix-1),element
                    break
                end
            end
        end
        return tonumber(at and string.sub(key,1,at-1) or key),id,name,damage
    end

    local function resolve(entry,inventory,isCombat)
        local wcid,id,name=parse(entry,isCombat)
        if not wcid then return end
        local sameName,sameType
        for _,item in ipairs(inventory or {}) do
            if id and item.id==id and item.wcid==wcid then return item end
            if item.wcid==wcid then
                sameType=sameType or item
                if item.name==name then sameName=sameName or item end
            end
        end
        return sameName or (not id and sameType)
    end

    local function activeEntry(mode,list,index,inventory)
        local entry=list[index+1]
        if entry or mode~="Healing" then return entry end
        local wcid=opt("Pets.PetWeenieId")
        if wcid and wcid>0 then return tostring(wcid)..":"..(opt("Pets.PetName") or "") end
        local hint=string.lower(opt("Pets.PetType") or "")
        if hint~="dule" and hint~="healingbuddy" then return end
        for _,item in ipairs(inventory or {}) do
            local name=string.lower(item.name or "")
            if item.id and item.wcid and ((hint=="dule" and string.contains(name,"dule") and string.contains(name,"box"))
                or (hint=="healingbuddy" and string.contains(name,"healing") and string.contains(name,"buddy"))) then
                return string.format("%d@%08X:%s",item.wcid,item.id,item.name)
            end
        end
    end

    local function selected(snapshot)
        local id=snapshot.selected or (snapshot.selection and snapshot.selection.id)
        for _,item in ipairs(snapshot.inventory or {}) do
            if item.id==id and item.wcid and item.wcid>0 then return item end
        end
    end

    local function inferDamage(name)
        local lower=string.lower(name)
        local best,length=nil,0
        for _,pair in ipairs({{"lightning","Lightning"},{"shock","Lightning"},{"bludgeon","Bludgeon"},
            {"acid","Acid"},{"fire","Fire"},{"flame","Fire"},{"pierce","Pierce"},{"slash","Slash"},
            {"frost","Cold"},{"cold","Cold"},{"ice","Cold"}}) do
            if #pair[1]>length and string.contains(lower,pair[1]) then best,length=pair[2],#pair[1] end
        end
        return best
    end

    local function targetMonster(s)
        local range=opt("Pets.CombatMonsterScanRange")
        if range<=0 then range=opt("Pets.PetDetectionRange") end
        local target
        for _,o in ipairs(s.objects or {}) do
            if o.monster and not o.pet and not o.dead and o.distance and o.distance<=math.max(5,range) then
                if o.id==s.selected then return o end
                if not target or o.distance<target.distance then target=o end
            end
        end
        return target
    end

    local function damageOrder(target)
        local name=string.lower(trim(target.name or ""))
        local overrides=ilt_commands.pet_damage_overrides
        if type(overrides)=="table" then
            local order=overrides[name]
            if not order then
                for key,value in pairs(overrides) do
                    if type(key)=="string" and string.lower(trim(key))==name then order=value break end
                end
            end
            if type(order)=="table" and #order>0 then return order end
        end
        local imported=ilt_commands.summons.order(name)
        if imported then return imported end
        if ilt_commands.summons.defaults and not ilt_commands.summons.bundled then return elements end
        local needle="\n"..name.."\n"
        for order,names in pairs(ilt_commands.pet_damage) do
            if string.contains(names,needle) then return split_words(order) end
        end
        return elements
    end

    local function eligible(item,s)
        if not item then return false end
        local ints=item.int_properties or {}
        if item.identified==false then return nil end
        if (s.level or 0)<(ints["369"] or 0) then return false end
        -- The use requirements are checked against current skill and training on the server.
        for _,key in ipairs({"366","368"}) do
            local required=ints[key]
            if required and required>0 then
                local skill=(s.skills or {})[tostring(required)]
                if not skill or (skill.current or 0)<(ints["367"] or 0)
                    or (skill.training or 0)<(key=="368" and 3 or 2) then return false end
            end
        end
        return true
    end

    local function combatItem(s,target)
        local raising,id=ilt_commands.breeding.raisingItem(s)
        if id then
            local usable=eligible(raising,s)
            if usable then return raising end
            if usable==nil then return nil,raising end
            return
        end
        local list=opt("Pets.CombatPets") or {}
        if target and opt("Pets.CombatAutoSelectByMonster") then
            for _,element in ipairs(damageOrder(target)) do
                for _,entry in ipairs(list) do
                    local _,_,_,damage=parse(entry,true)
                    if type(element)=="string" and string.lower(damage or "")==string.lower(trim(element)) then
                        local item=resolve(entry,s.inventory,true)
                        local usable=eligible(item,s)
                        if usable then return item end
                        if usable==nil then return nil,item end
                    end
                end
            end
        end
        local item=resolve(list[opt("Pets.ActiveCombatPetIndex")+1],s.inventory,true)
        local usable=eligible(item,s)
        if usable then return item end
        if usable==nil then return nil,item end
    end

    local function combatUse(s,now,manual,lines,selectedEssence)
        local ownership=(s.capabilities or {}).pet_owner_id==true
        local auto=ownership and opt("Pets.Enabled") and opt("Pets.CombatEnabled")
        if not leaftide_active(s.server) or s.is_portaling
            or not s.player or s.player==0 or not s.health or s.health<=0 then
            combat.item,combat.pet,combat.recalling,combat.pendingManual=nil,nil,nil,nil
            return
        end
        local pending=combat.pendingManual
        if pending and pending.untilTime<now then combat.pendingManual=nil pending=nil end
        if not manual and not auto and not combat.item and not pending then return end
        if not ownership then
            combat.item,combat.pet,combat.recalling=nil,nil,nil
            if not manual and not pending then return end
        elseif not s.objects or s.objects_truncated then return end
        local own
        local detectRange=math.max(10,opt("Pets.CombatPetOwnerFollowDistance"),opt("Pets.CombatMonsterScanRange"),opt("Pets.PetDetectionRange"))
        for _,o in ipairs(ownership and s.objects or {}) do
            if o.pet and not o.dead then
                if not o.pet_owner_id then return end
                if o.pet_owner_id==s.player then
                    -- Outside retail's tracking range the device could already be expiring.
                    if own or (o.distance and o.distance>detectRange) then return end
                    own=o.id
                end
            end
        end
        local raising=opt("Pets.RaisingPetObjectId") or 0
        local immediate=auto and raising~=0 and ilt_commands.breeding.immediate(now)
        if immediate and own and not combat.item and attempt and attempt.pet==own then
            combat.pet,combat.item,combat.started=own,attempt.item,attempt.started
            attempt=nil
        end
        local cooldown=math.max(1,opt("Pets.CombatCooldownSeconds"))
        if combat.item then
            for _,line in ipairs(lines or {}) do
                local lower=string.lower(line)
                if string.contains(lower,"does not have enough charges") or string.contains(lower,"used this item too recently") then
                    combat.next=now+(string.contains(lower,"charges") and 60 or 6)
                    combat.blocked=combat.next
                    if not own then combat.item,combat.pet=nil,nil end
                    return
                elseif string.contains(lower,"cannot recall it") and own==combat.pet then
                    local seconds=1
                    for _,word in ipairs(split_words(lower)) do if tonumber(word) then seconds=math.max(1,tonumber(word)) break end end
                    combat.recalling,combat.retry=nil,now+seconds+0.25
                end
            end
            if combat.pet and combat.pet~=own then
                combat.pet,combat.item,combat.recalling,combat.retry=nil,nil,nil,nil
                combat.next=now+cooldown
                return
            end
            if not combat.pet and own and now-combat.started<=10 then combat.pet=own end
            if not combat.pet and now-combat.started>10 then combat.item=nil end
        end

        if s.inventory_busy~=false or #ilt_commands.actions>0 then return end
        if own then
            if not combat.pet or combat.pet~=own or combat.recalling or (selectedEssence and selectedEssence.id~=combat.item) then return end
            local timed=auto and opt("Pets.AutoDespawnCombatPet") and opt("Pets.CombatPetAutoTimeoutDespawn") and now-combat.started>opt("Pets.CombatPetTimeoutSeconds")
            if combat.retry and now<combat.retry then return end
            if not manual and not timed and not combat.retry and not (immediate and combat.item~=raising) then return end
            for _,item in ipairs(s.inventory or {}) do
                if item.id==combat.item then
                    ilt_commands.queue_inventory({action="use_item",item=item.id})
                    combat.recalling,combat.retry=true,nil
                    return
                end
            end
        elseif not combat.item and (manual or pending or immediate or (auto and now>=combat.next and now>=combat.scan)) then
            if (manual or immediate) and combat.blocked and now<combat.blocked then return end
            combat.scan=now+3
            local target=targetMonster(s)
            if not manual and not pending and not immediate and not target then return end
            local item,unknown
            if selectedEssence then
                if eligible(selectedEssence,s) then item=selectedEssence end
            else item,unknown=combatItem(s,target) end
            if pending and (item or unknown or {}).id~=pending.item then combat.pendingManual=nil return end
            if unknown then
                if combat.appraisal~=unknown.id or now>=(combat.appraiseDue or 0) then
                    quests.identify_queue=quests.identify_queue or {}
                    quests.next_identify=quests.next_identify or 0
                    if #quests.identify_queue==0 then
                        quests.identify_queue[1]=unknown.id
                        combat.appraisal,combat.appraiseDue=unknown.id,now+10
                    end
                end
                if manual then combat.pendingManual={item=unknown.id,untilTime=now+10} end
                return
            end
            combat.pendingManual=nil
            if not item then
                if manual then chat_line("No eligible combat essence in inventory. Check the active pet and its level requirement.") end
                combat.next=now+cooldown
                return
            end
            ilt_commands.queue_inventory({action="use_item",item=item.id})
            if ownership then
                if immediate then ilt_commands.breeding.summoned() end
                combat.item,combat.pet,combat.started=item.id,nil,now
                combat.next,combat.recalling,combat.retry=now+cooldown,nil,nil
            end
        end
    end

    function ilt_commands.pet_use_essence(item,s)
        if item and item.identified then combatUse(s,s.time or 0,true,nil,item) end
    end

    function ilt_commands.pets_page(snapshot)
        if kind=="Breeding" then return ilt_commands.breeding.page(snapshot) end
        local list,index=roster()
        local entry=activeEntry(kind,list,index,snapshot.inventory)
        local _,_,name=parse(entry,kind=="Combat")
        local enabled=leaftide_active(snapshot.server)
        local chosen,unidentified
        local target
        if kind=="Combat" then
            target=targetMonster(snapshot)
            chosen,unidentified=combatItem(snapshot,target)
        end
        local rows={
            w_row("ub_pet_kinds",{
                w_button("ub_pet_Healing","Healing",{bold=kind=="Healing"}),
                w_button("ub_pet_Stamina","Stamina",{bold=kind=="Stamina"}),
                w_button("ub_pet_Cosmetic","Cosmetic",{bold=kind=="Cosmetic"}),
                w_button("ub_pet_Combat","Combat",{bold=kind=="Combat"}),
                w_button("ub_pet_Breeding","Breeding")}),
            w_label("ub_pet_active",name and (kind.." pet "..(list[index+1] and ((index+1).."/"..#list) or "(legacy)").."  "..name) or ("No active "..string.lower(kind).." pet ("..#list.." registered)")),
            w_row("ub_pet_choose",{w_button("ub_pet_prev","Previous",{enabled=#list>0}),
                w_button("ub_pet_next","Next",{enabled=#list>0}),
                w_button("ub_pet_add","Register selected item",{enabled=selected(snapshot)~=nil}),
                w_button("ub_pet_remove","Remove active",{enabled=list[index+1]~=nil})}),
            w_button("ub_pet_auto",opt("Pets.Enabled") and opt("Pets."..switches[kind]) and "Disable automatic "..kind or "Enable automatic "..kind,
                {enabled=enabled and (snapshot.capabilities or {}).pet_owner_id==true}),
            w_button("ub_pet_use",kind=="Combat" and (combat.pet and "Recall combat pet" or "Use combat essence") or "Use pet item",{enabled=enabled and not snapshot.inventory_busy and (kind=="Combat" and (combat.item~=nil or (chosen or unidentified)~=nil) or kind~="Combat" and resolve(entry,snapshot.inventory)~=nil),
                tooltip="Activate the registered inventory item to summon or recall the pet."})
        }
        if kind=="Combat" then
            rows[#rows+1]={id="ub_pet_damage",type="select",text="Register as",value=combat.damage,options=elements}
            rows[#rows+1]=w_setting_check("Pets.CombatAutoSelectByMonster","Choose essence by monster weakness")
            rows[#rows+1]=w_setting_check("Pets.CombatPetAutoTimeoutDespawn","Recall after timeout")
            rows[#rows+1]=w_text("ub_pet_combat_target","Target: "..(target and target.name or "None").."   Essence: "..(chosen and chosen.name or unidentified and (unidentified.name.." (needs appraisal)") or "None"))
        end
        return rows
    end

    function ilt_commands.pets_damage(value)
        for _,element in ipairs(elements) do if element==value then combat.damage=value end end
    end

    function ilt_commands.pets_click(id,snapshot)
        if id=="ub_pet_Breeding" then kind="Breeding" return end
        if kind=="Breeding" then
            if id=="ub_pet_b_back" then kind="Combat" else ilt_commands.breeding.click(id,snapshot) end
            return
        end
        for _,category in ipairs(kinds) do
            if id=="ub_pet_"..category then kind=category return end
        end
        local listKey,indexKey=keys()
        local list,index=roster()
        if id=="ub_pet_next" or id=="ub_pet_prev" then
            if #list>0 then
                local nextIndex
                if index<0 or index>=#list then nextIndex=id=="ub_pet_next" and 0 or #list-1
                else nextIndex=(index+(id=="ub_pet_next" and 1 or -1))%#list end
                opt_set(indexKey,nextIndex)
            end
        elseif id=="ub_pet_add" then
            local item=selected(snapshot)
            if not item then chat_line("Select a pet item in your inventory.") return end
            list=deep_copy(list)
            local name=item.name or "[Unknown]"
            local slot=#list+1
            for i,entry in ipairs(list) do
                local wcid,objectId,oldName=parse(entry,kind=="Combat")
                if (objectId and objectId==item.id) or (not objectId and wcid==item.wcid and name==oldName) then
                    slot=i
                    break
                end
            end
            list[slot]=string.format("%d@%08X:%s",item.wcid,item.id,name)
            if kind=="Combat" then
                combat.damage=inferDamage(name) or combat.damage
                list[slot]=list[slot]..":"..combat.damage
            end
            opt_set(listKey,list)
            opt_set(indexKey,slot-1)
            if kind=="Healing" then
                opt_set("Pets.PetWeenieId",item.wcid)
                opt_set("Pets.PetName",name)
                local lower=string.lower(name)
                if string.contains(lower,"dule") then opt_set("Pets.PetType","dule")
                elseif string.contains(lower,"healing") and string.contains(lower,"buddy") then opt_set("Pets.PetType","healingbuddy") end
            end
        elseif id=="ub_pet_remove" and list[index+1] then
            list=deep_copy(list)
            table.remove(list,index+1)
            opt_set(listKey,list)
            opt_set(indexKey,-1)
        elseif id=="ub_pet_auto" then
            if not leaftide_active(snapshot.server) or not (snapshot.capabilities or {}).pet_owner_id then return end
            local enable=not (opt("Pets.Enabled") and opt("Pets."..switches[kind]))
            for _,category in ipairs(kinds) do opt_set("Pets."..switches[category],enable and category==kind) end
            opt_set("Pets.ActivePetType",enable and kind or "")
            opt_set("Pets.Enabled",enable)
            attempt=nil
        elseif id=="ub_pet_use" then
            if kind=="Combat" then combatUse(snapshot,snapshot.time or 0,true) return end
            if not leaftide_active(snapshot.server) then chat_line("Pet item activation needs Leaftide features.") return end
            if snapshot.inventory_busy or ilt_commands.inventory_action then chat_line("Inventory is busy.") return end
            local item=resolve(activeEntry(kind,list,index,snapshot.inventory),snapshot.inventory)
            if item then
                attempt=nil
                nextUse=(snapshot.time or 0)+5
                ilt_commands.queue_inventory({action="use_item",item=item.id})
            else chat_line("Active pet item is missing from inventory.") end
        end
    end

    local function needsPet(mode,s)
        if mode=="Cosmetic" then return true end
        local health=mode=="Healing"
        local vital=s[health and "health" or "stamina"]
        local maximum=s[health and "max_health" or "max_stamina"]
        if type(vital)~="number" or type(maximum)~="number" or maximum<=0 then return false end
        local threshold=opt(health and "Pets.HealthThresholdPercent" or "Pets.StaminaThresholdPercent")
        return vital*100<maximum*threshold and (not health or vital>=opt("Pets.MinHealthPoints"))
    end

    function ilt_commands.pets_tick(snapshot,now,lines,requests)
        ilt_commands.summons.tick(snapshot,requests)
        ilt_commands.breeding.tick(snapshot,now,kind=="Breeding" and ilt_commands.pet_tab_open,requests,lines)
        combatUse(snapshot,now,false,lines)
        if not opt("Pets.Enabled") or not leaftide_active(snapshot.server)
            or not (snapshot.capabilities or {}).pet_owner_id then attempt=nil return end
        local mode=opt("Pets.ActivePetType")
        if not switches[mode] or not opt("Pets."..switches[mode]) then
            mode=nil
            for _,category in ipairs(kinds) do
                if opt("Pets."..switches[category]) then mode=category break end
            end
        end
        if not mode or mode=="Combat" or not snapshot.player or snapshot.player==0 or not snapshot.health or snapshot.health<=0
            or snapshot.is_portaling then attempt=nil return end
        if snapshot.objects_truncated or not snapshot.objects then return end
        local list=opt("Pets."..mode.."Pets")
        local index=tonumber(opt("Pets.Active"..mode.."PetIndex")) or -1
        local entry=activeEntry(mode,type(list)=="table" and list or {},index,snapshot.inventory)
        if attempt and (attempt.mode~=mode or attempt.entry~=entry) then attempt=nil end
        if not entry then return end

        local own
        for _,obj in ipairs(snapshot.objects) do
            if obj.pet and not obj.dead then
                if not obj.pet_owner_id then return end
                if obj.pet_owner_id==snapshot.player then
                    if own then return end
                    own=obj.id
                end
            end
        end
        local cooldown=mode=="Cosmetic" and 5 or math.max(1,opt(mode=="Healing" and "Pets.HealCooldownSeconds" or "Pets.StaminaCooldownSeconds"))
        if attempt then
            if own and not attempt.pet and now-attempt.started<=10 then attempt.pet=own end
            if attempt.pet and own~=attempt.pet then attempt=nil nextUse=math.max(nextUse,now+opt("Pets.RespawnDelaySeconds")) return end
            if not attempt.pet then
                if now-attempt.started>=10 then attempt=nil end
                return
            end
            if mode=="Cosmetic" or not opt("Pets.AutoDespawn"..mode.."Pet") then return end
            local needle=mode=="Healing" and "points of your health" or "points of your stamina"
            for _,line in ipairs(lines or {}) do
                local lower=string.lower(line)
                if string.contains(lower,"casts") and string.contains(lower,"restores") and string.contains(lower,needle)
                    and (mode~="Healing" or string.contains(lower,"heal other")) then
                    attempt.recall=attempt.recall or (now+1)
                    nextUse=math.max(nextUse,now+cooldown)
                end
            end
            if now<(attempt.recall or (attempt.started+math.max(1,opt("Pets."..mode.."PetTimeoutSeconds")))) then return end
        elseif own or now<nextUse or not needsPet(mode,snapshot) then return end

        if snapshot.inventory_busy~=false or #ilt_commands.actions>0 then return end
        local item=resolve(entry,snapshot.inventory)
        if not item then return end
        if attempt then
            if item.id~=attempt.item then return end
            attempt=nil
            nextUse=math.max(nextUse,now+math.max(1,opt("Pets.RespawnDelaySeconds")))
        else
            attempt={mode=mode,entry=entry,item=item.id,started=now}
            nextUse=now+math.max(10,cooldown)
        end
        ilt_commands.queue_inventory({action="use_item",item=item.id})
    end
end
