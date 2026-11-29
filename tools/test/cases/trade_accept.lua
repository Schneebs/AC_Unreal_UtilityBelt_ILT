local function cmd(s) return {type="command",text="/ub "..s} end
local function ack(id,v) return {type="result",id=id,ok=true,matched=v} end
local function list(out,op) for _,r in ipairs(out.requests or {}) do if r.service=="trade_allowlist" and r.operation==op then return r end end end
local function quiet(out,t) t.ok(out.action~="trade_accept","no automatic acceptance") end
local function step(time,events,token,partnerAccepted,test)
    return {snapshot={time=time,player=1,character_name="Trader",server="Test",inventory={},capabilities={trade_accept=true},events=events or {},
        trade={partner=88,stamp=100,name="Collector",offered={},offer_token=token,partner_accepted=partnerAccepted}},check=test}
end
local function confirmed(time,expected)
    local sample=step(time,nil,"legacy",true,function(out,t)
        local count=0
        for _,r in ipairs(out.requests or {}) do
            if r.text=="Trade accepted: Collector" then count=count+1 end
        end
        t.ok(count==expected,"confirmed partner acceptance is reported once")
    end)
    sample.snapshot.trade.accepted=true
    return sample
end
return {name="Retail trade acceptance",tryregextest=function(name,pattern) return pattern=="(?i)^Collector$" and name=="Collector" end,steps={
    step(1,nil,"before",false,quiet),
    step(2,{cmd("opt set Plugin.Debug true")},"first",true,function(out,t)
        local diagnostic=false
        for _,r in ipairs(out.requests or {}) do
            if r.text=="Checking Collector against the AutoTrade allow-list." then diagnostic=true end
        end
        t.ok(diagnostic,"Debug reports the partner being checked")
        local r=list(out,"match")
        t.ok(r and r.stamp==100 and r.target==88 and r.offer_token=="first","lookup is bound to partner, stamp and both offers")
        quiet(out,t)
    end),
    step(3,{ack("ub_trade_list_1",true)},"changed",true,function(out,t)
        t.ok(list(out,"match") and out.action~="trade_accept","old approval discarded when offer changes")
    end),
    step(4,{ack("ub_trade_list_2",true)},"changed",true,function(out,t)
        t.ok(out.action=="trade_accept" and out.mode=="partner" and out.offer_token=="changed" and out.target==88,"matching current partner triggers one guarded acceptance")
    end),
    step(5,nil,"changed",true,quiet),
    step(6,{cmd("opt set AutoTrade.TestMode true")},"preview",true,function(out,t)
        t.ok(not list(out,"match") and out.action~="trade_accept","test mode suppresses partner acceptance")
    end),
    step(7,{cmd("autotrade autoaccept adds ^Collector$")},"preview",true,function(out,t)
        local r=list(out,"add")
        t.ok(r and r.scope=="server" and r.pattern=="^Collector$","server-specific management retains regex")
    end),
    step(8,{ack("ub_trade_list_3",false),cmd("autotrade autoaccept list")},"preview",true,function(out,t)
        local r=list(out,"list")
        t.ok(r and r.scope=="all","list merges all scopes")
    end),
    step(9,{cmd("opt set AutoTrade.AutoAccept true"),cmd("autotrade Manual.utl")},"preview",true,quiet),
    step(10,{{type="result",id="ub_count_profile_1",ok=true,data={loot_rules={}}}},"preview",true,quiet),
    step(11,nil,"preview",true,quiet),
    step(12,{cmd("opt set AutoTrade.TestMode false"),cmd("opt set AutoTrade.Think true"),cmd("autotrade Manual.utl")},"profile",false,quiet),
    step(13,{{type="result",id="ub_count_profile_2",ok=true,data={loot_rules={}}}},"profile",false,quiet),
    step(14,nil,"profile",false,function(out,t)
        local report=false
        for _,r in ipairs(out.requests or {}) do
            if r.service=="chat" and r.recipient=="Trader" and r.text=="AutoTrade finished: Collector" then report=true end
        end
        t.ok(report,"profile completion uses the retail self-tell")
        t.ok(out.action=="trade_accept" and out.mode=="profile" and out.offer_token=="profile" and out.stamp==100,"explicit post-profile option accepts after completion")
    end),
    step(15,{cmd("opt set AutoTrade.AutoAcceptChars add ^Collector$")},"before",false,function(out,t)
        quiet(out,t)
    end),
    step(16,nil,"legacy",true,function(out,t)
        t.ok(out.action=="trade_accept" and out.mode=="partner","legacy per-character patterns remain effective")
    end),
    confirmed(17,1),confirmed(18,0)
}}
