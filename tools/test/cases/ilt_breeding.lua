local function pet(id,male,kills)
    local ints={["9053"]=100,["9077"]=kills or 0}
    for _,key in ipairs({"370","371","372","374","373","375"}) do ints[key]=20 end
    return {id=id,name=(male and "Amber" or "Jade").." Essence (250)",wcid=99000+id,identified=true,
        icon_underlay=male and 0x06001b2f or 0x06001b2d,int_properties=ints,
        bool_properties={["50054"]=kills~=nil},pet_breeding_text="Sex: "..(male and "Male" or "Female").."\nGrowth: "..(kills and "Newborn 1/5 - 300 to Adult" or "Adult")}
end
local stud,dam,young,older=pet(10,true),pet(11,false),pet(12,true,40),pet(13,false,285)
local hollow=pet(14,false) hollow.icon_underlay=0
local pets={stud,dam,young,older,hollow}
local state={ub_settings={Pets={Enabled=true,ActivePetType="Healing",HealingEnabled=true}}}
local function fixture(time,id,extras,check)
    return {snapshot=function()
        local s={time=time,unix_time=1000+time,state=state,server="InfiniteLeaftide",character_name="Test",health=200,max_health=200,level=250,
            events=id and {{type="click",id=id}} or {},inventory_busy=false,capabilities={pet_owner_id=true},player=1,selected=10,
            objects={},inventory=pets}
        for k,v in pairs(extras or {}) do s[k]=v end
        return s
    end,check=function(out,t) state=out.state or state check(out,t) end}
end
local function control(tree,id)
    for _,c in ipairs(tree or {}) do
        if c.id==id then return c end
        local child=control(c.children,id)
        if child then return child end
    end
end
local function quiet(out,t) t.ok(out.action~="use_item","does not activate essence") end
local function used(id)
    return function(out,t) t.ok(out.action=="use_item" and out.item==id,"exact juvenile "..id.." activated") end
end
return {name="ILT breeding roster and juvenile raising",steps={
    fixture(1,"ub_grp_ILT",nil,quiet),fixture(2,"ub_i_Pets",nil,quiet),
    fixture(3,"ub_pet_Breeding",nil,function(out,t)
        local pair=control(out.ui,"ub_pet_b_pair")
        t.ok(pair and pair.text:find("92.15% perfect clean",1,true),"perfect clean pair includes both independent new mutation chances")
        t.ok(control(out.ui,"ub_pet_b_pick_14")==nil,"hollow essence excluded")
        t.ok(control(out.ui,"ub_pet_b_pick_10").text:find("Bond 100",1,true),"shows breeding ratings and bond")
    end),
    fixture(4,"ub_pet_b_filter_Ready",nil,function(out,t)
        t.ok(not control(out.ui,"ub_pet_b_pick_12") and control(out.ui,"ub_pet_b_pick_10"),"ready-only hides juveniles")
    end),
    fixture(5,"ub_pet_b_all",nil,function(out,t)
        used(13)(out,t)
        local c=state.ub_charstate.Pets
        t.ok(c.RaisingPetObjectId==13 and c.RaisingQueue=="0000000C","raise all selects most mature first and persists remaining queue")
        t.ok(c.RaisingSavedPetType=="Healing" and state.ub_settings.Pets.CombatEnabled,"remembers prior mode")
    end),
    fixture(6,nil,{objects={{id=60,pet=true,pet_owner_id=1}}},quiet),
    fixture(7,nil,{objects={{id=60,pet=true,pet_owner_id=1}},inventory={stud,dam,young,pet(13,false),hollow}},function(out,t)
        used(13)(out,t)
        t.ok(state.ub_charstate.Pets.RaisingPetObjectId==12,"adult appraisal advances queue and stows previous pet")
    end),
    fixture(8,nil,{inventory={stud,dam,young,pet(13,false),hollow}},quiet),
    fixture(9,nil,{inventory={stud,dam,young,pet(13,false),hollow}},used(12)),
    fixture(10,nil,{objects={{id=61,pet=true,pet_owner_id=1}},inventory={stud,dam,young,pet(13,false),hollow}},quiet),
    fixture(11,nil,{objects={{id=61,pet=true,pet_owner_id=1}},inventory={stud,dam,pet(12,true),pet(13,false)}},function(out,t)
        quiet(out,t)
        t.ok((not state.ub_charstate.Pets or not state.ub_charstate.Pets.RaisingPetObjectId) and state.ub_settings.Pets.ActivePetType=="Healing","finishing restores the original mode")
    end),
    fixture(13,"ub_pet_b_all",{capabilities={}},quiet)
}}
