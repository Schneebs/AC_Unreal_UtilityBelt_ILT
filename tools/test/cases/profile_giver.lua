local objects={{id=20,name="Town Collector",object_class=37,distance=3}}
local inventory={{id=50,name="Stone",count=6,max_stack=100},{id=51,name="Gem",count=9,max_stack=100}}
local function step(time,event,check)
    return {snapshot={time=time,player=1,objects=objects,inventory=inventory,events=event and {event} or {}},check=check}
end
return {name="Retail profile ItemGiver",lootmatch=function(rule,item) return item.name==rule.name end,steps={
    step(1,{type="command",text="/ub opt set InventoryManager.TreatStackAsSingleItem false"},function() end),
    step(2,{type="command",text="/ub igp Supply Run to collector"},function(out,t)
        local name
        for _,r in ipairs(out.requests or {}) do if r.service=="import" and r.operation=="convert" and r.source=="itemgiver" then name=r.name end end
        t.ok(name=="Supply Run.utl","imports named profile with default extension")
    end),
    step(3,{type="result",ok=true,id="ub_count_profile_1",data={loot_rules={
        {name="Stone",action="skip"},{name="Stone",action="keep"},{name="Gem",action="keep",keep_up_to=-3}}}},function(out,t)
        t.ok(out.action~="give_amount","scan finishes before transfer")
    end),
    step(4,nil,function(out,t)
        t.ok(out.action=="give_amount" and out.target==20 and out.item==51 and out.amount==6,"skips first-rule rejection and reserves three gems")
    end)
}}
