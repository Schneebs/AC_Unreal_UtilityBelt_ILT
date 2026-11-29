-- The trade planner shares the counted Keep-rule scanner with ItemGiver.
do
local trade=ilt_commands
function trade.trade_safe(item,s)
    local ints=item.int_properties or {}
    return not item.equipped and not item.retained and not item.attuned and item.resource_available~=false
        and item.object_class~=38 and item.object_class~=10 and item.type~=512
        and (ints["114"] or 0)==0 and (ints["171"] or 0)<=1 and (ints["179"] or 0)<=1
        and ((item.string_properties or {})["7"] or "")==""
        and (not opt("AutoTrade.OnlyFromMainPack") or item.container==s.player)
end
local function same(a,b) return a and b and a.partner==b.partner and a.stamp==b.stamp end
function trade.trade_start(name,s,requests,auto)
    if not s.trade or not s.trade.partner then
        if not auto then chat_line("AutoTrade requires an open trade window on a compatible client") end
        return
    end
    if trade.profile_scan or trade.trade_job then
        if not auto then chat_line("Another profile scan or trade is in progress") end
        return
    end
    if not auto and string.lower(string.sub(name,-4))~=".utl" then chat_line("Usage: /ub autotrade <file.utl>") return end
    name=auto and (s.trade.name..".utl") or name
    trade.count_profile(name,requests,s)
    local scan=trade.profile_scan
    local r=requests[#requests]
    r.operation="autotrade"
    scan.trade={partner=s.trade.partner,stamp=s.trade.stamp,rows={},index=1,test=opt("AutoTrade.TestMode"),auto=auto}
    scan.trade.initial_offer={}
    for _,id in ipairs(s.trade.offered or {}) do scan.trade.initial_offer[id]=true end
    scan.giver=scan.trade
    trade.trade_seen=s.trade
end
function trade.trade_tick(s,requests)
    local t=s.trade
    local scan=trade.profile_scan
    local job=trade.trade_job or (scan and scan.trade)
    if job and (not same(job,t) or (job.auto and not opt("AutoTrade.Enabled")) or opt("AutoTrade.TestMode")~=job.test) then
        if scan and scan.trade then trade.profile_scan=nil end
        trade.trade_job=nil
        chat_line("AutoTrade stopped because the trade window or settings changed")
        return
    end
    if not t or not t.partner then trade.trade_seen=nil return end
    if not same(trade.trade_seen,t) then
        if opt("AutoTrade.Enabled") and not trade.profile_scan then trade.trade_start(nil,s,requests,true) end
        trade.trade_seen=t
    end
    job=trade.trade_job
    if not job then return end
    local by_id,offered={},{}
    for _,item in ipairs(s.inventory or {}) do by_id[item.id]=item end
    for _,id in ipairs(t.offered or {}) do offered[id]=true end
    local now=s.time or 0
    local row=job.rows[job.index]
    if not row then
        if not job.test and opt("AutoTrade.AutoAccept") and not t.accepted then
            if job.finish_token and job.finish_token~=t.offer_token then
                chat_line("AutoTrade acceptance skipped: the offer changed")
            elseif #trade.actions>0 then job.finish_token=t.offer_token return
            else trade.trade_profile_accept(s,job) end
        end
        if job.test then chat_line("AutoTrade test complete")
        else trade.think_or_write(s,"autotrade.think","AutoTrade finished: "..(t.name or "trade partner")) end
        trade.trade_job=nil
        return
    end
    if job.test then
        for index=job.index,math.min(job.index+9,#job.rows) do
            local r=job.rows[index]
            chat_line("AutoTrade test: "..r.amount.." x "..r.name.." - "..r.rule)
            job.index=index+1
        end
        return
    end
    local function stop(reason) trade.trade_job=nil chat_line("AutoTrade stopped: "..reason) end
    if t.accepted then stop("offer already accepted") return end
    if job.pending then
        if offered[job.pending] then job.index=job.index+1 job.pending=nil
        elseif now>=job.deadline or (s.error or "")~="" then stop("offer was not confirmed") end
        return
    end
    local item=by_id[row.id]
    if job.split then
        local candidate
        for _,v in ipairs(s.inventory or {}) do
            if not job.split[v.id] and v.wcid==row.wcid and v.name==row.name and v.container==s.player and v.count==row.amount then
                if candidate then stop("multiple new stacks matched the split") return end
                candidate=v
            end
        end
        if candidate and item and item.count==row.count-row.amount then
            row.id,row.count=candidate.id,row.amount
            item=candidate
            job.split=nil
        elseif now>=job.deadline or (s.error or "")~="" then stop("split was not confirmed") return
        else return end
    end
    if offered[row.id] then job.index=job.index+1 return end
    if not item or item.name~=row.name or item.wcid~=row.wcid or (item.count or 1)~=row.count or not trade.trade_safe(item,s) then
        stop("item changed since scan") return
    end
    if not item.identified then
        if not job.id_due then
            quests.identify_queue=quests.identify_queue or {}
            quests.next_identify=quests.next_identify or 0
            quests.identify_queue[#quests.identify_queue+1]=row.id
            job.id_due=now+30
        elseif now>=job.id_due then stop("item appraisal timed out") end
        return
    end
    job.id_due=nil
    if s.inventory_busy or #trade.actions>0 then return end
    if row.amount<row.count then
        if (s.main_pack_slots or 0)<=0 then stop("a main-pack slot is required for splitting") return end
        job.split={}
        for id in pairs(by_id) do job.split[id]=true end
    else job.pending=row.id end
    trade.queue_inventory({action=row.amount<row.count and "trade_split" or "trade_offer",item=row.id,target=t.partner,stamp=t.stamp,
        amount=row.amount,expected_count=row.count,container=s.player,slot=0,merge=false})
    job.deadline=now+15
end
end

