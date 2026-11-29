-- Retail partner lists are distinct from the post-profile AutoAccept switch.
do
local trade=ilt_commands
local serial=0
local function request(op,scope,pattern,requests)
    serial=serial+1
    local id="ub_trade_list_"..serial
    requests[#requests+1]={id=id,service="trade_allowlist",operation=op,scope=scope,pattern=pattern}
    return id
end
function trade.trade_command(text,s,requests)
    local args=split_words(text,2)
    if string.lower(args[1] or "")~="autoaccept" then
        if text=="" and s.trade then text=s.trade.name..".utl" end
        trade.trade_start(text,s,requests,false)
        return
    end
    if not (s.capabilities or {}).trade_accept then chat_line("Trade allow-lists require an updated client") return end
    local words=split_words(args[2] or "",2)
    local verb=string.lower(words[1] or "list")
    local suffix=string.sub(verb,-1)
    local scope=suffix=="g" and "global" or suffix=="s" and "server" or "character"
    if scope~="character" then verb=string.sub(verb,1,-2) end
    local pattern=words[2] or ""
    if verb~="list" and ((verb~="add" and verb~="remove") or pattern=="" or #pattern>256) then
        chat_line("Usage: /ub autotrade autoaccept add[g/s], remove[g/s] <pattern>, or list")
        return
    end
    if verb=="list" and scope=="character" then scope="all" end
    if verb=="add" and (not tryregextest or tryregextest("","(?i)"..pattern)==nil) then chat_line("Invalid AutoTrade regex") return end
    if verb~="list" then trade.accept_check=nil end
    local id=request(verb,scope,pattern,requests)
    trade.accept_edits=trade.accept_edits or {}
    trade.accept_edits[id]={op=verb,scope=scope}
end
local function legacy_match(name)
    if tryregextest then
        for _,pattern in ipairs(opt("AutoTrade.AutoAcceptChars") or {}) do
            if type(pattern)=="string" and pattern~="" and tryregextest(name,"(?i)"..pattern)==true then return true end
        end
    end
    return false
end
local function accept(s,mode)
    local t=s.trade
    if not (s.capabilities or {}).trade_accept or opt("AutoTrade.TestMode") or not t or t.accepted or not t.offer_token
        or (mode=="partner" and not t.partner_accepted) or #trade.actions>0 then return false end
    trade.queue_inventory({action="trade_accept",mode=mode,target=t.partner,stamp=t.stamp,offer_token=t.offer_token})
    trade.accept_sent={partner=t.partner,stamp=t.stamp,token=t.offer_token,mode=mode}
    return true
end
function trade.trade_profile_accept(s,job)
    if job.test or not opt("AutoTrade.AutoAccept") or not (s.capabilities or {}).trade_accept then return false end
    local expected={}
    for id in pairs(job.initial_offer) do expected[id]=true end
    for _,row in ipairs(job.rows) do expected[row.id]=true end
    for _,id in ipairs(s.trade.offered or {}) do
        if not expected[id] then chat_line("AutoTrade acceptance skipped: the offer changed") return false end
        expected[id]=nil
    end
    if next(expected) then chat_line("AutoTrade acceptance skipped: a planned item left the offer") return false end
    return accept(s,"profile")
end
function trade.trade_accept_tick(s,requests)
    local t=s.trade
    local sent=trade.accept_sent
    if t and t.accepted and sent and sent.mode=="partner" and not sent.reported
        and t.partner==sent.partner and t.stamp==sent.stamp and t.offer_token==sent.token then
        sent.reported=true
        trade.think_or_write(s,"autotrade.think","Trade accepted: "..(t.name or "trade partner"))
    end
    local active=t and t.offer_token and (s.capabilities or {}).trade_accept and t.partner_accepted and not t.accepted and not opt("AutoTrade.TestMode")
    local pending=trade.accept_check
    if not active or (pending and (pending.partner~=t.partner or pending.stamp~=t.stamp or pending.token~=t.offer_token)) then
        trade.accept_check=nil
        pending=nil
    end
    for _,e in ipairs(s.events or {}) do
        local edit=trade.accept_edits and trade.accept_edits[e.id]
        if e.type=="result" and edit then
            trade.accept_edits[e.id]=nil
            if not e.ok then chat_line("AutoTrade allow-list: "..(e.error or "request failed"))
            elseif edit.op=="list" then
                local seen={}
                local result={}
                for _,pattern in ipairs(e.patterns or {}) do seen[pattern]=true result[#result+1]=pattern end
                if edit.scope=="all" then
                    for _,pattern in ipairs(opt("AutoTrade.AutoAcceptChars") or {}) do
                        if not seen[pattern] then result[#result+1]=pattern seen[pattern]=true end
                    end
                end
                chat_line("AutoTrade "..edit.scope.." allow-list: "..(#result>0 and table.concat(result,", ") or "(empty)"))
            else chat_line("AutoTrade "..edit.scope.." allow-list updated") end
        elseif e.type=="result" and pending and e.id==pending.id then
            pending.matched=e.ok and e.matched==true
        end
    end
    if not active then
        if not t or not t.partner_accepted then
            -- A post-profile acceptance also suppresses a duplicate partner acceptance
            -- until the server reports a different offer or registration.
            if not t or (trade.accept_sent and trade.accept_sent.token~=t.offer_token) then trade.accept_sent=nil end
        end
        return
    end
    if sent and sent.partner==t.partner and sent.stamp==t.stamp and sent.token==t.offer_token then return end
    if trade.trade_job or (trade.profile_scan and trade.profile_scan.trade) then return end
    for _,edit in pairs(trade.accept_edits or {}) do if edit.op~="list" then return end end
    if not pending then
        pending={partner=t.partner,stamp=t.stamp,token=t.offer_token}
        trade.accept_check=pending
        if opt("Plugin.Debug") and opt("Plugin.DebugMessageDisplay.Enabled") then
            chat_line("Checking "..(t.name or "trade partner").." against the AutoTrade allow-list.")
        end
        if legacy_match(t.name) then pending.legacy=true
        else
            pending.id=request("match","all",nil,requests)
            local r=requests[#requests]
            r.target,r.stamp,r.offer_token=t.partner,t.stamp,t.offer_token
        end
    end
    if pending.matched or (pending.legacy and legacy_match(t.name)) then accept(s,"partner") end
end
end

