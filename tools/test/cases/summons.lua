local inventory={{id=30,wcid=600,name="Fire Essence",int_properties={}},
    {id=32,wcid=601,name="Ice Essence",int_properties={}}}
local snapshot={player=1,server="InfiniteLeaftide",character_name="Summoner",health=100,level=200,inventory_busy=false,
    capabilities={pet_owner_id=true},inventory=inventory}
local function step(time,events,name,check)
    local s={};for k,v in pairs(snapshot) do s[k]=v end
    s.time=time;s.events=events;s.objects={};s.selected=time==4 and 30 or time==5 and 32 or 0
    if name then s.capabilities={} s.objects={{id=60,name=name,distance=2,monster=true}} end
    return {snapshot=s,check=check or function() end}
end
local function click(id)return {{type="click",id=id}} end
local function command(op)return {{type="command",text="/ub summonsdefaults "..op}} end
local readid
local function notice(out,t)
    for _,r in ipairs(out.requests or {}) do
        if r.group=="r_shared" and r.name=="summons" and r.operation=="read" and r.field=="ub_lists" then readid=r.id end
    end
    t.ok(readid~=nil,"summons defaults asks the manager library for its JSON lists")
end
local function exact(id)return function(out,t)t.ok(out.action=="use_item" and out.item==id,"uses essence "..id)end end
local lists={["monster_overrides.json"]={MonsterToDamageOrder={[" Custom Fiend "]={"Cold","Fire"}}},
    ["monster_autodamage_defaults.json"]={MonsterToDamageOrder={["Custom Fiend"]="Fire Cold",["Second Fiend"]="Cold Fire"}}}
return {name="Imported summons rules select combat essences",steps={
    step(1,click("ub_grp_ILT")),step(2,click("ub_i_Pets")),step(3,click("ub_pet_Combat")),
    step(4,click("ub_pet_add")),step(5,click("ub_pet_add")),
    step(8,command("reload"),nil,notice),
    step(10,{{type="result",id="ub_summons_1",ok=true,data=lists},{type="result",id="ub_summons_2",ok=true,data=lists}}),
    step(12,click("ub_pet_use"),"Custom Fiend",exact(32)),
    step(14,click("ub_pet_use"),"Second Fiend",exact(32)),
    step(16,command("reset")),
    step(18,click("ub_pet_use"),"Second Fiend",exact(30)),
    step(20,click("ub_pet_use"),"Custom Fiend",exact(32))
}}
