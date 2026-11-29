local inventory={{id=30,wcid=77,name="Healing Buddy: Jade"},{id=31,wcid=77,name="Healing Buddy: Jade"}}
local own={{id=200,pet=true,pet_owner_id=1,dead=false}}
local other={{id=300,pet=true,pet_owner_id=7,dead=false}}
local function step(now,event,extra,check)
    local s={time=now,character_name="Pet tester",player=1,server="InfiniteLeaftide",inventory=inventory,selected=31,
        inventory_busy=false,capabilities={pet_owner_id=true},objects={},health=160,max_health=200,stamina=20,max_stamina=100}
    if event then s.events={{id=event,type="click"}} end
    for key,value in pairs(extra or {}) do s[key]=value end
    return {snapshot=s,check=check}
end
local function quiet(out,t) t.ok(out.action~="use_item","no pet item used") end
local function used(out,t) t.ok(out.action=="use_item" and out.item==31,"uses exact registered item") end
local function state(out,t)
    local pets=out.state.ub_settings.Pets
    t.ok(pets.HealingPets[1]=="77@0000001F:Healing Buddy: Jade" and #pets.HealingPets==1,"upgrades legacy roster by WCID and full name")
    t.ok(pets.PetType=="healingbuddy" and pets.ActiveHealingPetIndex==0,"keeps legacy settings and zero-based index")
end
return {name="ILT pet roster and owner-aware automation",steps={
    step(1,"ub_grp_ILT",{state={ub_settings={Pets={HealingPets={"77:Healing Buddy: Jade"},ActiveHealingPetIndex=0}}}},quiet),
    step(2,"ub_i_Pets",nil,function(out,t) t.ok(out.ui~=nil,"opens Pets panel") end),
    step(3,"ub_pet_add",nil,state),
    step(4,"ub_pet_use",nil,used),
    step(5,"ub_pet_auto",nil,quiet),
    step(10,nil,nil,quiet),
    step(11,nil,{health=159,capabilities={}},quiet),
    step(12,nil,{health=159,objects_truncated=true},quiet),
    step(13,nil,{health=159,objects=own},quiet),
    step(14,nil,{health=80},quiet),
    step(15,nil,{health=159,objects=other},used),
    step(16,nil,{objects=own,chat_events={{sender_type="server",text="Jade casts Heal Other VI and restores 40 points of your health."}}},quiet),
    step(17,nil,{objects=own},used),
    step(18,nil,{objects=own},quiet),
    step(19,nil,{health=159},quiet),
    step(50,nil,{health=159,objects={{id=9,pet=true}}},quiet),
    step(51,"ub_pet_Cosmetic",nil,quiet),
    step(52,"ub_pet_add",nil,quiet),
    step(53,"ub_pet_auto",nil,function(out,t)
        used(out,t)
        t.ok(out.state.ub_settings.Pets.CosmeticKeepOut and not out.state.ub_settings.Pets.HealingEnabled,"enabling cosmetic mode disables healing")
    end),
    step(54,nil,{objects=own},quiet),
    step(130,nil,{objects=own},quiet),
    step(131,"ub_pet_remove",nil,function(out,t)
        quiet(out,t)
        t.ok(not out.state.ub_settings.Pets.CosmeticPets,"removing active pet persists an empty roster")
    end),
    step(132,"ub_pet_Stamina",nil,quiet),
    step(133,"ub_pet_add",nil,quiet),
    step(134,"ub_pet_auto",{stamina=80},quiet),
    step(135,nil,{stamina=79,inventory_busy=true},quiet),
    step(136,nil,{stamina=79},used),
    step(137,nil,{objects=own,chat_events={{sender_type="player",text="Jade casts and restores 20 points of your stamina."}}},quiet),
    step(138,nil,{objects=own},quiet),
    step(166,nil,{objects=own},used),
    step(175,nil,{character_name="Older profile",state={ub_settings={Pets={Enabled=true,HealingEnabled=true,PetType="healingbuddy"}}},
        health=120},function(out,t) t.ok(out.action=="use_item" and out.item==30,"older profile finds the healing buddy by name") end)
}}
