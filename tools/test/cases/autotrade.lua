local function stack(id,n)
    return {id=id,name="Gem",wcid=12,count=n,max_stack=100,identified=true,container=1,resource_available=true}
end
local inv={stack(20,10),stack(21,2),stack(22,7),stack(23,1),stack(24,1),stack(25,1)}
inv[3].retained=true
inv[4].attuned=true
inv[5].equipped=true
inv[6].object_class=38
local function step(time,events,items,check,stamp,offered)
    return {snapshot={time=time,player=1,inventory=items or inv,main_pack_slots=3,events=events or {},
        trade={partner=8,name="Collector",stamp=stamp or 100,offered=offered or {}}},check=check}
end
local function cmd(text) return {type="command",text="/ub "..text} end
local function loaded(serial,limit) return {type="result",id="ub_count_profile_"..serial,ok=true,
    data={loot_rules={{action="keep",name="Gem",label="gem rule",keep_up_to=limit}}}} end
local function notice(out,text)
    for _,r in ipairs(out.requests or {}) do if r.text and r.text:find(text,1,true) then return true end end
end
return {name="AutoTrade profile selection and offers",lootmatch=function(rule,item) return rule.name==item.name end,steps={
    step(1,{cmd("opt set AutoTrade.TestMode true"),cmd("autotrade Supply Run.utl")},nil,function(out,t)
        local profile
        for _,r in ipairs(out.requests or {}) do if r.operation=="autotrade" then profile=r.name end end
        t.ok(profile=="Supply Run.utl","manual command preserves spaced UTL name")
    end),
    step(2,{loaded(1,5)},nil,function(out,t) t.ok(out.action~="trade_offer","scan does not submit") end),
    step(3,nil,nil,function(out,t)
        t.ok(notice(out,"2 x Gem") and notice(out,"3 x Gem"),"smaller stack first, cumulative Keep limit excludes protected items")
        t.ok(out.action~="trade_offer" and out.action~="trade_split","test mode never mutates inventory or trade")
    end),
    step(4,nil,nil,function() end),
    step(5,{cmd("opt set AutoTrade.TestMode false"),cmd("autotrade Supply Run.utl")},nil,function() end),
    step(6,{loaded(2,-3)},nil,function() end),
    step(7,nil,nil,function(out,t)
        t.ok(out.action=="trade_split" and out.item==20 and out.amount==9 and out.target==8 and out.stamp==100,"negative Keep rule leaves three units behind")
    end),
    step(8,nil,{stack(20,1),stack(21,2),stack(29,9)},function(out,t)
        t.ok(out.action=="trade_offer" and out.item==29,"offers only confirmed new split stack")
    end),
    step(9,nil,nil,function(out,t) t.ok(out.action~="trade_offer","reopened trade invalidates pending offer") end,101),
    step(10,{cmd("opt set AutoTrade.Enabled true")},nil,function() end,102),
    step(11,nil,nil,function(out,t) t.ok(out.action~="trade_offer","new session waits for partner profile conversion") end,102)
}}
