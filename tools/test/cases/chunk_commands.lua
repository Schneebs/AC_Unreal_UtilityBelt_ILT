local function step(time,verb,needle)
    return {snapshot={time=time,inventory_busy=true,combat_mode=1,inventory={
        {id=7,name="Corrupted Blade",type=1,equipped=false,identified=true,int_properties={},
            float_properties={},bool_properties={},string_properties={["16"]="Ordinary blade."}},
        {id=8,name="Lugian Aetheria Hammer"}},
        events={{type="command",text="/ub "..verb}}},check=function(out,t)
        local found=false
        for _,r in ipairs(out.requests or {}) do if r.text and r.text:find(needle,1,true) then found=true end end
        t.ok(found,verb.." reports runtime state")
    end}
end
return {name="Retail AutoChunk diagnostics",steps={
    step(0,"clapstatus","No complete recipe found"),
    step(1,"chunkstatus","candidates before loot rules: 1"), step(3,"chunkdebug","Hammer present: true"),
    step(5,"lootprofilestatus","Chunk Corrupted"),step(7,"chunkreset","AutoChunk reset"),
    step(9,"queuestatus","candidate before loot rules"),step(11,"refreshqueues","New appraisal requests: 0"),
    {snapshot={time=13,player=1,inventory={{id=9,name="Corrupted Sword",type=1,identified=false}},
        events={{type="command",text="/ub revalidate"},{type="command",text="/ub revalidate"}}},check=function(out,t)
        t.ok(out.action=="identify" and out.target==9,"queues missing weapon appraisal")
    end},
    {snapshot={time=15,player=1},check=function(out,t)
        t.ok(out.action~="identify","repeated revalidation did not duplicate appraisal")
    end}
}}
