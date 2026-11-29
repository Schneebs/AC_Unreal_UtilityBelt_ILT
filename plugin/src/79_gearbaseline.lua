do
local gear={serial=0,status="No baseline loaded"}
ilt_commands.gearbaseline=gear
function gear.reset()
    if gear.store then gear.store.reset() end
    if gear.history_reset then gear.history_reset() end
    gear.capture,gear.pending,gear.saved,gear.request=nil,nil,nil,nil
    gear.observed,gear.last_observation={},nil
    gear.comparison,gear.result=nil,nil
    gear.status="No baseline loaded"
end
local function worn(s)
    local rows={}
    for _,item in ipairs(s.inventory or {}) do
        local class=item.object_class or 0
        if item.id and class>=2 and class<=4 and (item.equipped_slot or 0)~=0 then rows[#rows+1]=item end
    end
    table.sort(rows,function(a,b)return a.id<b.id end)
    return rows
end
local function report(text) gear.status=text;chat_line(text) end
local function loot_report(row,verdict,explanation)
    local mode=opt("GearBrowser.UpgradeMode"..row.category) or 2
    local native=row.action=="keep" or row.action=="keepupto"
    local outcome
    if mode==0 or row.protected or verdict=="NotManaged" then outcome="unchanged"
    elseif mode==1 then outcome="would reject"
    elseif verdict=="InsufficientData" then outcome="insufficient data"
    elseif verdict=="ClearUpgrade" or verdict=="NeedsReview" then outcome="would keep"
    else outcome="would reject" end
    local reason=string.format("%s Â· %s Â· %s%s Â· %s%s",row.name or "Item",outcome,row.action,row.rule~="" and " ("..row.rule..")" or "",verdict or "",row.protected and " Â· protected rule" or "")
    local new_record={id=row.id,name=row.name,category=row.category,explanation=explanation,outcome=outcome,actual=row.action,amount=row.amount,rule=row.rule,protected=row.protected,native_keep=native,verdict=verdict,message=reason}
    gear.store.add(new_record,row.token)
    gear.last_observation=reason
end
local gear_categories={ring="Ring",bracelet="Bracelet",trinket="Trinket",necklace="Necklace",armor="Armor",underclothes="Underclothes"}
function gear.upgrade(rest,s)
    if not leaftide_active(s.server) then report("Gear upgrade reports require InfiniteLeaftide or ForceLeaftideFeatures.") return end
    local w=split_words(string.lower(rest));local cmd=w[1] or "status"
    local function put(k,v) settings_put(settings.by_name["gearbrowser."..string.lower(k)],v) end
    if cmd=="on" or cmd=="off" then put("UpgradeDryRun",cmd=="on");gear.observed={}
    elseif cmd=="preset" and ({balanced=0,damage=1,survival=2})[w[2]] then put("UpgradePreset",({balanced=0,damage=1,survival=2})[w[2]])
    elseif cmd=="mode" and gear_categories[w[2]] and ({existing=0,off=1,upgrade=2})[w[3]] then put("UpgradeMode"..gear_categories[w[2]],({existing=0,off=1,upgrade=2})[w[3]])
    elseif cmd~="status" then report("Usage: /ub gearupgrade on|off|status|preset balanced|damage|survival|mode <category> existing|off|upgrade") return end
    report("Loot comparison dry run "..(opt("GearBrowser.UpgradeDryRun") and "on" or "off").." Â· "..#gear.store.view().." recent decisions")
end

local function send(operation,requests,extra)
    gear.serial=gear.serial+1
    local r=extra or {}
    r.id,r.service,r.operation="ub_gear_"..gear.serial,"import","gear_"..operation
    requests[#requests+1]=r
    gear.request={id=r.id,operation=operation,deadline=game.now+30}
end
local function details(document,s,compare)
    local rows,there,carried={}, {},{}
    for _,item in ipairs(s.inventory or {}) do carried[item.id]=true end
    for _,item in ipairs(worn(s)) do there[item.id]=item.name end
    for _,piece in ipairs(document.pieces or {}) do
        local label=piece.name.." ["..string.format("%08X",piece.id).."]"
        local slots={}
        local bits=piece.object_class==4 and {{0x40000,"left ring"},{0x80000,"right ring"},{0x10000,"left bracelet"},{0x20000,"right bracelet"},{0x8000,"necklace"},{0x4000000,"trinket"}}
            or {{0x4000,"head"},{0x400,"chest"},{0x800,"abdomen"},{0x1000,"upper arms"},{0x2000,"lower arms"},{0x8000,"hands"},{0x100,"upper legs"},{0x200,"lower legs"},{0x10000,"feet"},{8,"under chest"},{16,"under abdomen"},{32,"under upper arms"},{64,"under lower arms"},{2,"under upper legs"},{4,"under lower legs"}}
        local mask=(piece.object_class==4 and piece.equipped_slot or piece.coverage) or 0
        for _,slot in ipairs(bits) do if mask & slot[1] ~=0 then slots[#slots+1]=slot[2] end end
        if #slots>0 then label=label.." · "..table.concat(slots,", ") end
        if (piece.tier or 0)>0 then label=label.." · T"..piece.tier end
        if (piece.spell_count or 0)>0 then label=label.." · "..piece.spell_count.." spells" end
        if piece.modifiers and piece.modifiers~="" then label=label.." · "..piece.modifiers end
        if not piece.identified then label=label.." (unappraised)"
        elseif piece.imported then label=label.." (imported appraisal)"
        elseif not piece.fresh then label=label.." (cached appraisal)" end
        if compare and not there[piece.id] then
            label=label..(not s.inventory and " — inventory unavailable" or carried[piece.id] and " — still carried, not worn" or ilt_commands.inventory_truncated(s) and " — absent from visible inventory" or " — no longer carried")
        end
        rows[#rows+1]=label
        there[piece.id]=nil
    end
    if compare then
        for _,item in ipairs(worn(s)) do if there[item.id] then rows[#rows+1]="Worn now, outside baseline: "..item.name end end
    end
    return rows
end
function gear.command(rest,s,requests)
    if not leaftide_active(s.server) then report("Gear baseline requires InfiniteLeaftide or ForceLeaftideFeatures.") return end
    if not (s.capabilities or {}).gear_baseline then report("Gear baseline storage requires an updated client.") return end
    local op=string.lower(trim(rest))
    local preset=(string.sub(op,1,6)=="check " and trim(string.sub(op,7))) or (op=="check" and "balanced")
    if preset then
        if not (s.capabilities or {}).gear_check then report("Selected item comparison requires the matching Windows client.") return end
        if preset~="balanced" and preset~="damage" and preset~="survival" then report("Choose balanced, damage or survival.") return end
        if gear.capture or gear.request or gear.comparison then report("A gear operation is already in progress.") return end
        local picked
        for _,item in ipairs(s.inventory or {}) do if item.id==s.selected then picked=item break end end
        if not picked then report("Select an item in your inventory.") return end
        gear.result=nil
        gear.comparison={id=picked.id,name=picked.name or "selected item",preset=preset,deadline=game.now+15}
        report("Checking "..(picked.name or "selected item").." ("..preset..")")
        return
    end
    if gear.comparison then report("A gear comparison is in progress.") return end
    if op=="cancel" then
        if gear.request and gear.request.operation=="confirm" then report("The baseline save is already in progress.") return end
        gear.capture,gear.pending=nil,nil
        send("cancel",requests);return
    end
    if gear.capture or gear.request then report("A gear baseline operation is already in progress.") return end
    if op=="save" then
        if not s.player or s.player==0 or not s.inventory or ilt_commands.inventory_truncated(s) then
            report("The complete worn inventory is required for a gear baseline.") return
        end
        local capture={}
        for _,item in ipairs(worn(s)) do capture[#capture+1]={id=item.id,before=item.appraisal_received_at or 0} end
        gear.pending=nil
        if #capture==0 then report("You are not wearing armor, clothing or jewelry.") return end
        gear.capture={rows=capture,deadline=game.now+12,queued={}}
        report("Reading "..#capture.." worn pieces. Confirm the preview to save it.")
    elseif op=="confirm" then
        if not gear.pending then report("Run /ub gearbaseline save to preview your worn gear first.") return end
        send("confirm",requests,{token=gear.pending.token})
    elseif op=="show" or op=="" then send("show",requests)
    else report("Usage: /ub gearbaseline show|save|confirm|cancel|check [balanced|damage|survival]") end
end
function gear.tick(s,requests)
    gear.store.tick(s,requests)
    for _,e in ipairs(s.events or {}) do
        gear.history_event(e,s)
        if e.type=="gear_observation" and opt("GearBrowser.UpgradeDryRun") and leaftide_active(s.server) and gear_categories[string.lower(e.category or "")] then
            gear.observed=gear.observed or {}
            if #gear.observed<64 then gear.observed[#gear.observed+1]=e end
        elseif e.type=="click" and e.id=="ub_gear_observe" then gear.upgrade(opt("GearBrowser.UpgradeDryRun") and "off" or "on",s)
        elseif e.type=="click" and e.id=="ub_gear_check" then gear.command("check",s,requests)
        elseif e.type=="click" and e.id=="ub_gear_save" then gear.command(gear.pending and "confirm" or "save",s,requests)
        elseif e.type=="click" and e.id=="ub_gear_show" then gear.command("show",s,requests)
        elseif e.type=="click" and e.id=="ub_gear_cancel" then gear.command("cancel",s,requests)
        elseif e.type=="result" and gear.request and e.id==gear.request.id then
            local op=gear.request.operation;gear.request=nil
            if not e.ok then gear.comparison=nil;report(e.error or "Gear baseline operation failed.")
            elseif op=="check" or op=="check_result" then
                local cmp,data=gear.comparison,e.data or {}
                if cmp then
                    if data.token then cmp.token=data.token;cmp.poll=game.now+0.1
                    elseif data.waiting then cmp.poll=game.now+0.25
                    elseif type(data.lines)=="table" and #data.lines>0 then
                        gear.comparison=nil
                        if cmp.observation then
                            local verdict=split_words(data.lines[1])[1] or "InsufficientData"
                            if string.sub(verdict,-1)==":" then verdict=string.sub(verdict,1,-2) end
                            if opt("GearBrowser.UpgradeDryRun") then loot_report(cmp.observation,verdict,data.lines) end
                        else gear.result=data.lines;report(cmp.name.." ("..cmp.preset.."): "..data.lines[1])
                        for i=2,#data.lines do chat_line(data.lines[i]) end end
                    else gear.comparison=nil;report("Gear comparison returned an incomplete response.") end
                end
            elseif op=="cancel" then report("Gear baseline preview canceled.")
            elseif op=="show" or op=="preview" or op=="confirm" then
                local doc=e.data
                if type(doc)~="table" then report("Gear baseline response was incomplete.") return end
                if op=="preview" then gear.pending=doc;report("Gear baseline preview. Use /ub gearbaseline confirm to save.")
                else gear.saved=doc
                    if op=="confirm" then gear.pending=nil end
                    report(doc.revision==0 and "No saved gear baseline." or "Gear baseline revision "..tostring(doc.revision).." · "..tostring(doc.saved_at or ""))
                end
                for _,line in ipairs(details(doc,s,op~="preview" and doc.revision~=0)) do chat_line(line) end
            end
        end
    end
    if gear.request and game.now>=gear.request.deadline then
        local compare=gear.request.operation=="check" or gear.request.operation=="check_result"
        gear.request=nil
        if compare then gear.comparison=nil;report("Gear comparison request timed out.")
        else report("Gear baseline request timed out. Use show to check the saved revision.") end
    end
    if not gear.comparison and not gear.request and not gear.capture and gear.observed and #gear.observed>0 and opt("GearBrowser.UpgradeDryRun") then
        local row=table.remove(gear.observed,1)
        if opt("GearBrowser.UpgradeMode"..row.category)~=2 then loot_report(row,nil)
        else
            local preset=({"balanced","damage","survival"})[(opt("GearBrowser.UpgradePreset") or 0)+1] or "balanced"
            gear.comparison={id=row.id,preset=preset,observation=row,deadline=game.now+20}
            send("check",requests,{item=row.id,preset=preset,observation=row.token})
        end
    end
    local cmp=gear.comparison
    if cmp and not gear.request then
        if cmp.token then
            if game.now>=cmp.deadline then gear.comparison=nil;report("Gear comparison timed out.")
            elseif game.now>=(cmp.poll or 0) then send("check_result",requests,{token=cmp.token}) end
        else
            local current
            for _,item in ipairs(s.inventory or {}) do if item.id==cmp.id then current=item break end end
            if not current then gear.comparison=nil;report("Selected item left your inventory.")
            elseif current.identified or game.now>=cmp.deadline then
                send("check",requests,{item=cmp.id,preset=cmp.preset});cmp.deadline=game.now+20
            elseif not cmp.queued and #quests.identify_queue==0 then
                quests.identify_queue[1]=cmp.id;cmp.queued=true
            end
        end
    end
    local capture=gear.capture
    if not capture then return end
    local current=worn(s)
    if #current~=#capture.rows or ilt_commands.inventory_truncated(s) then gear.capture=nil;report("Worn gear changed during capture.") return end
    local fresh=true
    for i,item in ipairs(current) do
        local row=capture.rows[i]
        if row.id~=item.id then gear.capture=nil;report("Worn gear changed during capture.") return end
        if (item.appraisal_received_at or 0)<=row.before then
            fresh=false
            if not capture.queued[item.id] and game.now<capture.deadline and #quests.identify_queue==0 then
                quests.identify_queue[1]=item.id;capture.queued[item.id]=true
            end
        end
    end
    if fresh or game.now>=capture.deadline then
        gear.capture=nil;send("preview",requests,{pieces=capture.rows})
    end
end
function gear.page(s)
    local history=gear.history_page();if history then return history end
    local rows={w_row("ub_gear_buttons",{
        w_button("ub_gear_save",gear.pending and "Confirm baseline" or "Preview worn gear",{enabled=not gear.request and not gear.capture}),
        w_button("ub_gear_show","Show saved baseline"),w_button("ub_gear_cancel","Cancel preview",{enabled=gear.pending~=nil or gear.capture~=nil})}),
        w_text("ub_gear_state",gear.status)}
    rows[#rows+1]=w_button("ub_gear_observe",opt("GearBrowser.UpgradeDryRun") and "Stop loot comparison" or "Observe loot decisions")
    if gear.last_observation then rows[#rows+1]=w_text("ub_gear_observation",gear.last_observation) end
    rows[#rows+1]=w_button("ub_gear_check","Check selected item",{enabled=not gear.comparison and not gear.request and not gear.capture})
    for i,line in ipairs(gear.result or {}) do rows[#rows+1]=w_text("ub_gear_result_"..i,line) end
    if gear.upgrade then rows[#rows+1]=w_button("ub_gh_open","Upgrade history and priorities") end
    local doc=gear.pending or gear.saved
    if doc and (gear.pending or doc.revision~=0) then
        for i,text in ipairs(details(doc,s,gear.pending==nil)) do rows[#rows+1]=w_text("ub_gear_row_"..i,text) end
    end
    return rows
end
end

