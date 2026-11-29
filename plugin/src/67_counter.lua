do
local count_serial = 0

function ilt_commands.cram_tick(s)
    local job = ilt_commands.cram
    if not job then return end
    local owned = {}
    for _, item in ipairs(s.inventory or {}) do owned[item.id] = item end
    local now = s.time or 0
    if job.target then
        local moved = owned[job.ids[job.index]]
        if moved and moved.container == job.target then
            job.index, job.target = job.index + 1, nil
        elseif now >= job.deadline or (s.error or "") ~= "" then
            ilt_commands.cram = nil
            chat_line("AutoCram stopped: " .. ((s.error or "") ~= "" and s.error or "move was not confirmed"))
            return
        else return end
    end
    if s.inventory_busy or #ilt_commands.actions > 0 then return end
    while job.index <= #job.ids do
        local item = owned[job.ids[job.index]]
        if item and not item.equipped and item.container == s.player then
            for _, bag in ipairs(s.packs or {}) do
                if (bag.free or 0) > 0 then
                    job.target, job.deadline = bag.id, now + 15
                    ilt_commands.queue_inventory({action="move_item", item=item.id, container=bag.id, slot=0, merge=false})
                    return
                end
            end
            break
        end
        job.index = job.index + 1
    end
    ilt_commands.cram = nil
    chat_line("AutoCram complete")
end

function ilt_commands.unstack_tick(s)
    local job = ilt_commands.unstack
    if not job then return end
    local item
    for _, entry in ipairs(s.inventory or {}) do
        if entry.id == job.id then item = entry break end
    end
    local now = s.time or 0
    local slots = s.main_pack_slots or 0
    local received = (job.pack_count and s.main_pack_item_count and s.main_pack_item_count > job.pack_count)
        or (job.slots and slots < job.slots)
    local offered = false
    for _, id in ipairs((s.trade or {}).offered or {}) do
        if id == job.id then offered = true break end
    end
    local message
    if offered then
        message = "Unstack: Item is being traded!"
    elseif not item or not s.player or item.equipped then
        message = "Selected stack unavailable"
    elseif job.before and (s.error or "") ~= "" then
        message = "Unstack stopped: " .. s.error
    elseif job.before and (item.count ~= job.before - 1 or not received) then
        if now < job.deadline then return end
        message = "Unstack stopped: split was not confirmed"
    elseif (item.count or 0) < 2 or slots <= 0 or job.remaining <= 0 then
        message = job.before and "Unstack complete" or "Unstack - nothing to do"
    elseif not s.inventory_busy and #ilt_commands.actions == 0 and now >= (job.next_at or 0) then
        job.before, job.slots, job.pack_count = item.count, slots, s.main_pack_item_count
        job.deadline, job.next_at = now + 15, now + 1
        job.remaining = job.remaining - 1
        ilt_commands.queue_inventory({action="split_stack", item=item.id, container=s.player, slot=0, amount=1, merge=false})
    end
    if message then ilt_commands.unstack = nil chat_line(message) end
end

-- Retail Counter calls ToolBase.ChatThink, a private tell to the current
-- character. Retail metas match the server echo, including the Counter prefix.
function ilt_commands.give_summary(job,snapshot)
    local seconds=math.floor(math.max(0,(snapshot.time or 0)-job.started))
    local parts={}
    for _,unit in ipairs({{86400,"d"},{3600,"h"},{60,"m"},{1,"s"}}) do
        local whole=math.floor(seconds/unit[1])
        if whole>0 then parts[#parts+1]=whole..unit[2] end
        seconds=seconds%unit[1]
    end
    local duration=#parts>0 and table.concat(parts," ") or "0s"
    local text=string.format("ItemGiver finished: %s to %s. took %s to give %d item(s). %d",
        job.label,job.recipient,duration,job.index-1,job.before and 1 or 0)
    if settings_get(settings.by_name["inventorymanager.igthink"]) and job.owner and job.owner~=""
        and job.owner==snapshot.character_name and job.server==snapshot.server and #text<=500 then
        game.sends[#game.sends+1]={recipient=job.owner,text=text}
    else chat_line(text) end
end

function ilt_commands.think_or_write(s,setting,message)
    if settings_get(settings.by_name[setting]) and s.character_name and s.character_name~="" and #message<=500 then
        game.sends[#game.sends+1]={recipient=s.character_name,text=message}
    else chat_line(message) end
end
function ilt_commands.counter_result(snapshot,text)
    chat_line(text)
    local name=snapshot.character_name
    local message="Counter: "..text
    if type(name)=="string" and name~="" and #name<=80 and #message<=500 then
        game.sends[#game.sends+1]={recipient=name,text=message}
    end
end

function ilt_commands.count_profile(name, requests, snapshot)
    if string.lower(string.sub(name, -4)) ~= ".utl" then chat_line("Usage: /ub count profile <file.utl>") return end
    count_serial = count_serial + 1
    local id = "ub_count_profile_" .. count_serial
    ilt_commands.profile_scan = { name = name, id = id, deadline = (snapshot.time or 0) + 30,
        index = 1, rule = 1, state = {}, totals = {}, total = 0 }
    requests[#requests + 1] = { id = id, service = "import", operation = "convert", source = "itemgiver", name = name }
end

local function count_stop(snapshot,message)
    local scan=ilt_commands.profile_scan
    if scan and scan.giver then ilt_commands.give_summary(scan.giver,snapshot) end
    ilt_commands.profile_scan = nil
    chat_line(message)
end

function ilt_commands.profile_count_tick(snapshot)
    local scan = ilt_commands.profile_scan
    if not scan then return end
    local now = snapshot.time or 0
    if not scan.rules then
        for _, event in ipairs(snapshot.events or {}) do
            if event.type == "result" and event.id == scan.id then
                if not event.ok or not event.data or type(event.data.loot_rules) ~= "table" then
                    count_stop(snapshot,"Could not load " .. scan.name .. ": " .. ((event.issues or {})[1] or event.error or "missing loot rules"))
                    return
                end
                if (event.issues or {})[1] then
                    local tool = scan.trade and "AutoTrade" or scan.giver and "ItemGiver" or "Counter"
                    count_stop(snapshot,tool.." could not convert the full profile: "..event.issues[1])
                    return
                end
                scan.rules = event.data.loot_rules
            end
        end
        if not scan.rules then
            if now >= scan.deadline then count_stop(snapshot,"Loot profile request timed out: " .. scan.name) end
            return
        end
    end
    if not snapshot.inventory then count_stop(snapshot,"Inventory unavailable") return end
    local by_id = {}
    if not scan.ids then scan.ids = {} end
    for _, item in ipairs(snapshot.inventory) do
        if item.id and not item.equipped and (not scan.trade or ilt_commands.trade_safe(item,snapshot)) then
            by_id[item.id] = item
            if not scan.started then scan.ids[#scan.ids + 1] = item.id end
        end
    end
    if not scan.started then scan.limited = ilt_commands.inventory_truncated(snapshot) end
    if scan.trade and not scan.started then
        table.sort(scan.ids,function(a,b)
            local ac,bc=by_id[a].count or 1,by_id[b].count or 1
            return ac<bc or ac==bc and a<b
        end)
    end
    scan.started = true
    while scan.index <= #scan.ids and workavailable() do
        local item = by_id[scan.ids[scan.index]]
        local rule = scan.rules[scan.rule]
        if item and rule then
            local matched = false
            if scan.trade and not item.identified then matched=nil
            elseif rule.enabled ~= false then matched = lootmatch(rule, item, snapshot, scan.state) end
            if matched == "pending" then return end
            if matched == nil then
                if not scan.appraisal then
                    quests.identify_queue=quests.identify_queue or {}
                    quests.next_identify=quests.next_identify or 0
                    quests.identify_queue[#quests.identify_queue + 1] = item.id
                    scan.appraisal = now + 30
                elseif now >= scan.appraisal then
                    count_stop(snapshot,"Appraisal unavailable: " .. item.name)
                end
                scan.state = {}
                return
            end
            if matched and (rule.action or "keep") == "keep" then
                local qty = (item.max_stack or 0) > 1 and math.max(1, item.count or 1) or 1
                if scan.giver then
                    local units = scan.stacks and 1 or qty
                    local key = rule.label or scan.rule
                    local seen = scan.totals[key] or 0
                    local give = units
                    if rule.keep_up_to then
                        if rule.keep_up_to < 0 then
                            give = units - math.min(units,math.max(0,-rule.keep_up_to-seen))
                        else give = math.min(units,math.max(0,rule.keep_up_to-seen)) end
                    end
                    scan.totals[key] = seen + units
                    if give > 0 then
                        local row={id=item.id,amount=scan.stacks and qty or give}
                        if scan.trade then row.name,row.wcid,row.count,row.rule=item.name,item.wcid,qty,rule.label or ("Rule "..scan.rule) end
                        table.insert(scan.giver.rows,row)
                    end
                else
                    scan.totals[item.name] = (scan.totals[item.name] or 0) + qty
                    scan.total = scan.total + qty
                end
            end
            if matched then scan.rule = #scan.rules + 1 else scan.rule = scan.rule + 1 end
            scan.state = {}
        else
            scan.index, scan.rule, scan.state, scan.appraisal = scan.index + 1, 1, {}, nil
        end
    end
    if scan.index <= #scan.ids then return end
    if scan.trade then
        if scan.limited then count_stop(snapshot,"AutoTrade stopped: inventory scan limit reached") return end
        ilt_commands.trade_job=scan.trade
        ilt_commands.profile_scan=nil
        return
    end
    if scan.giver then
        if scan.limited then count_stop(snapshot,"ItemGiver stopped: inventory scan limit reached") return end
        if #scan.giver.rows==0 then count_stop(snapshot,"No carried items matched the give profile") return end
        ilt_commands.give_job=scan.giver
        ilt_commands.profile_scan=nil
        return
    end
    local names = {}
    for name in pairs(scan.totals) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do ilt_commands.counter_result(snapshot,"Item Count: " .. name .. " - " .. scan.totals[name]) end
    if #names == 0 then ilt_commands.counter_result(snapshot,"Item Count: " .. scan.name .. " - 0") end
    ilt_commands.profile_scan=nil
    ilt_commands.counter_result(snapshot,"Total Item Count: " .. scan.total .. (scan.limited and " (inventory scan limit reached)" or ""))
end

end
