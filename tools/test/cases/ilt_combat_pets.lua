local inventory={{id=30,wcid=600,name="Fire Essence",int_properties={["369"]=150}},
    {id=31,wcid=601,name="Ice Essence",int_properties={["369"]=40}},
    {id=32,wcid=601,name="Ice Essence",int_properties={["369"]=40}}}
local distant={id=10,name="Distant",monster=true,distance=65}
local nearest={id=11,name="Frost Fiend",monster=true,distance=10}
local selected={id=12,name="Fire Fiend",monster=true,distance=20}
local own={id=44,name="Own pet",pet=true,pet_owner_id=1,distance=22}
local profile={combat_pet_overrides={[" Fire Fiend "]={" cold ","FIRE"},["frost fiend"]={"Fire","Cold"}}}
local function step(time,click,extras,check)
    local s={time=time,player=1,server="InfiniteLeaftide",character_name="Summoner",
        health=100,level=200,inventory_busy=false,capabilities={pet_owner_id=true},objects={},inventory=inventory,
        events=click and {{type="click",id=click}} or {}}
    for k,v in pairs(extras or {}) do s[k]=v end
    return {snapshot=s,profile=profile,check=check}
end
local function no(out,t) t.ok(out.action~="use_item","no activation") end
local function exact(id)
    return function(out,t) t.ok(out.action=="use_item" and out.item==id,"activates exact inventory essence "..id) end
end
return {name="ILT combat essence roster and ownership",steps={
    step(1,"ub_grp_ILT",nil,no),step(2,"ub_i_Pets",nil,no),step(3,"ub_pet_Combat",nil,no),
    step(4,"ub_pet_add",{selected=30},function(out,t)
        t.ok(out.state.ub_settings.Pets.CombatPets[1]=="600@0000001E:Fire Essence:Fire","stores retail fire essence identity")
    end),
    step(5,"ub_pet_add",{selected=32},function(out,t)
        t.ok(out.state.ub_settings.Pets.CombatPets[2]=="601@00000020:Ice Essence:Cold","infers cold and persists exact essence")
    end),
    step(6,"ub_pet_auto",{objects={distant}},no),
    step(10,nil,{objects={nearest,selected},selected=12},exact(32)),
    step(11,nil,{objects={own,nearest}},no),
    step(50,nil,{objects={own,nearest}},no),
    step(50.5,"ub_pet_use",{objects={{id=44,pet=true,pet_owner_id=1,distance=75},nearest}},no),
    step(51,"ub_pet_use",{objects={own,nearest},selected=11},exact(32)),
    step(52,nil,{objects={own,nearest},chat_events={{sender_type="server",text="Your pet was in combat recently; you cannot recall it for about 3 more seconds."}}},no),
    step(54,nil,{objects={own,nearest}},no),
    step(56,nil,{objects={own,nearest}},exact(32)),
    step(57,nil,{objects={nearest}},no),
    step(85,nil,{objects={nearest}},no),
    step(88,nil,{objects={nearest},level=80},exact(32)),
    step(89,nil,{objects={nearest},chat_events={{sender_type="server",text="The essence does not have enough charges."}}},no),
    step(121,nil,{objects={nearest}},no),
    step(150,nil,{objects={nearest}},exact(30)),
    step(151,nil,{objects_truncated=true,objects={nearest}},no),
    step(190,nil,{objects={nearest,{id=99,pet=true,pet_owner_id=1,distance=10}}},no),
    step(191,"ub_pet_use",{capabilities={},objects={},level=5},no),
    step(192,"ub_pet_use",{capabilities={},objects={},level=200},exact(32)),
    step(193,"ub_pet_use",{capabilities={},objects={{id=60,name="Adult Reedshark",distance=1,monster=true}}},exact(32)),
    step(194,"ub_pet_use",{capabilities={},objects={{id=60,name="Unknown species",distance=1,monster=true}}},exact(30)),
    step(195,"ub_pet_use",{capabilities={},inventory={{id=32,wcid=601,name="Ice Essence",identified=false}}},function(out,t)
        t.ok(out.action=="identify" and out.target==32,"requests appraisal before manual use")
    end),
    step(196,nil,{capabilities={},inventory={{id=32,wcid=601,name="Ice Essence",identified=true,int_properties={["368"]=51,["367"]=100}}},skills={["51"]={training=2,current=200}}},no),
    step(197,"ub_pet_use",{capabilities={},inventory={{id=32,wcid=601,name="Ice Essence",identified=false}}},no),
    step(198,nil,{capabilities={},inventory={{id=32,wcid=601,name="Ice Essence",identified=true,int_properties={["368"]=51,["367"]=100}}},skills={["51"]={training=3,current=101}}},exact(32))
}}
