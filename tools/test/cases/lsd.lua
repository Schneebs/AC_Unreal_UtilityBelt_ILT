local function command(time,text)
    return {time=time,player=17,character_name="Fixture",events={{type="command",text=text}}}
end
local function get(out,service)
    for _,r in ipairs(out.requests or {}) do if r.service==service then return r end end
    return {}
end
return {name="Lifestoned landblock cache commands",steps={
    {snapshot=command(1,"/ub lsdlb 0007010A"),check=function(out,t)
        local r=get(out,"landblock_spawns")
        t.ok(r.operation=="ensure","request explicit landcell")
        t.ok(r.landblock==0x0007010A,"hex cell carries pending landblock mask")
        t.ok(r.root=="https://lifestoned.org/","retail server default")
        t.ok(r.ttl==15552000,"retail six-month cache")
    end},
    {snapshot=command(3,"/ub lsdlb +0000001"),check=function(out,t)
        t.ok(not get(out,"landblock_spawns").service,"reject sign in eight-digit hex argument")
    end},
    {snapshot=command(5,"/ub lsdclearcache"),check=function(out,t)
        t.ok(get(out,"landblock_spawns").operation=="clear","clear only spawn cache")
    end},
    {snapshot=command(7,"/ub lsdclearcache everything"),check=function(out,t)
        t.ok(not get(out,"landblock_spawns").service,"reject unexpected broad clear argument")
    end}
}}
