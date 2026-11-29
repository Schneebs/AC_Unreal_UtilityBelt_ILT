local case = {name="Weapon damage tinkering plan",steps={
    {snapshot={time=0,player=1,events={{type="click",id="ub_t_AutoTinker"}}},check=function(out,t) t.ok(out.ui,"open panel") end},
    {snapshot={time=1,player=1,selection={id=20,item_type=256,identified=true,int_properties={["105"]=5,["171"]=7}},
        skills={["28"]={current=1500}},inventory={
            {id=9,type=1073741824,material=74,structure=100,workmanship=8},
            {id=8,type=1073741824,material=74,structure=100,workmanship=4}},
        events={{type="click",id="ub_tink_plan"}}},check=function(out,t)
            local lines={}
            for _,r in ipairs(out.requests or {}) do lines[#lines+1]=r.text end
            local text=table.concat(lines," ")
            t.ok(text:find("Tinker 8: Mahogany bag 0x00000008",1,true),"lowest qualifying bag first")
            t.ok(text:find("Tinker 9: Mahogany bag 0x00000009",1,true),"reserve distinct second bag")
            t.ok(text:find("Plan stops at tinker 10",1,true),"report first unfillable attempt")
        end}}}

case.steps[#case.steps+1]={snapshot={time=1.5,player=1,
    inventory={{id=20,name="Bow"},{id=8,name="First Bag"},{id=9,name="Second Bag"}},
    events={{type="command",text="/ub getjob"}}},check=function(out,t)
        t.ok(out.action~="apply_item","inspection does not apply a bag")
    end}
local function apply_step(time, expected)
    return {snapshot={time=time,player=1,selection={id=20,item_type=256,identified=true,int_properties={["105"]=5,["171"]=7}},
        skills={["28"]={current=1500}},inventory={{id=20},{id=8,type=1073741824,material=74,structure=100,workmanship=4}},
        events={{type="click",id="ub_tink_apply_14_8_8"}}},check=function(out,t)
            if expected then t.ok(out.action=="apply_item" and out.item==8 and out.target==20,"dispatch previewed attempt")
            else t.ok(out.action~="apply_item","ignore repeated click") end
        end}
end
case.steps[#case.steps+1]={snapshot={time=1.75,player=1,selection={id=8},inventory={{id=20}},
    events={{type="click",id="ub_tink_row_ub_tink_apply_14_9_9"}}},check=function(out,t)
        local lines={}
        for _,r in ipairs(out.requests or {}) do
            if r.service=="notice" then lines[#lines+1]=r.text end
        end
        t.ok(table.concat(lines,"|"):find("Target item: Bow|salvage: First Bag 8|salvage: Second Bag 9",1,true),"getjob reports reserved bags in order")
        t.ok(out.action=="select" and out.target==20,"second plan row selects the original item")
    end}
case.steps[#case.steps+1]=apply_step(2,true)
case.steps[#case.steps+1]=apply_step(3,false)
case.steps[#case.steps+1]={snapshot={time=4,player=1,selection={id=20,item_type=256,identified=true,int_properties={["105"]=5,["171"]=7}},
    inventory={{id=20}},events={}},check=function(out,t)
        t.ok(out.action=="identify" and out.target==20,"refresh stale appraisal after bag disappears")
    end}
case.steps[#case.steps+1]={snapshot={time=5,player=1,selection={id=20,name="Bow",item_type=256,identified=true,int_properties={["105"]=5,["171"]=8}},
    skills={["28"]={current=1500}},inventory={{id=20},{id=9,type=1073741824,material=74,structure=100,workmanship=8}},
    events={}},check=function(out,t)
        local lines={}
        for _,r in ipairs(out.requests or {}) do lines[#lines+1]=r.text end
        local text=table.concat(lines," ")
        t.ok(text:find("Appraisal confirms tinker 8 on Bow",1,true),"confirm updated count")
        t.ok(text:find("Tinker 9: Mahogany bag 0x00000009",1,true),"refresh next attempt")
        t.ok(out.action~="apply_item","next bag awaits player click")
    end}
local all=apply_step(7,true)
all.snapshot.events[1].id="ub_tink_apply_14_8_8_all"
local plan=apply_step(6,false)
plan.snapshot.events[1].id="ub_tink_plan"
plan.snapshot.inventory[3]={id=9,type=1073741824,material=74,structure=100,workmanship=8}
case.steps[#case.steps+1]=plan
case.steps[#case.steps+1]=all
local confirmed=apply_step(8,false)
confirmed.snapshot.events={}
confirmed.snapshot.selection.int_properties["171"]=8
confirmed.snapshot.inventory[2]=plan.snapshot.inventory[3]
confirmed.check=function(out,t) t.ok(out.action=="apply_item" and out.item==9 and out.target==20,"run only the previewed second step after confirmation") end
case.steps[#case.steps+1]=confirmed
for _,step in ipairs(case.steps) do step.snapshot.character_name="Reawakener" end
local function failure(time, player, present, confirmed)
    return {snapshot={time=time,character_name="Reawakener",player=1,inventory=present and {{id=20}} or {},
        chat_events=player and {{sender_type="server",text=player.." fails to apply the Mahogany Salvage (workmanship 8.00) to the Bow. The target is destroyed."}} or {}},
        check=function(out,t)
            local text=""
            for _,r in ipairs(out.requests or {}) do text=text.." "..(r.text or "") end
            t.ok((text:find("Tinker 9 failed. The weapon was destroyed.",1,true) ~= nil)==confirmed,"correlate destruction with own broadcast and inventory")
            t.ok(out.action~="apply_item","no follow-up on destruction")
        end}
end
case.steps[#case.steps+1]=failure(9,"Another crafter",false,false)
case.steps[#case.steps+1]=failure(10,"Reawakener",true,false)
case.steps[#case.steps+1]=failure(11,nil,false,true)
local explicit={snapshot={time=12,character_name="Reawakener",player=1,
    selection={id=40,item_type=1,identified=true,int_properties={["105"]=5,["171"]=9}},
    skills={["28"]={current=1500}},inventory={{id=41,type=1073741824,material=61,structure=100,workmanship=4}},
    events={{type="click",id="ub_tink_plan_material"},{type="click",id="ub_tink_plan"}}},check=function(out,t)
        for _,r in ipairs(out.requests or {}) do
            if r.text and r.text:find("Tinker 10: Iron bag 0x00000029",1,true) then t.ok(true,"explicit iron plan without damage profile") return end
        end
        t.ok(false,"missing explicit material plan")
    end}
case.steps[#case.steps+1]=explicit
local function caster(time, cycle, expected)
    local events={}
    if cycle then events[1]={type="click",id="ub_tink_plan_material"} end
    events[#events+1]={type="click",id="ub_tink_plan"}
    return {snapshot={time=time,character_name="Reawakener",player=1,selection={id=70,name="Staff",item_type=32768,
        identified=true,int_properties={["105"]=5,["171"]=9}},skills={["28"]={current=100},["30"]={current=1500}},
        inventory={{id=10,type=1073741824,material=23,structure=100,workmanship=5},
        {id=11,type=1073741824,material=33,structure=100,workmanship=5},
        {id=12,type=1073741824,material=57,structure=100,workmanship=5}},events=events},check=function(out,t)
            for _,r in ipairs(out.requests or {}) do
                if r.text and r.text:find(expected,1,true) then t.ok(true,expected) return end
            end
            t.ok(false,expected)
        end}
end
case.steps[#case.steps+1]=caster(13,false,"Green Garnet bag 0x0000000A")
case.steps[#case.steps+1]=caster(14,true,"Opal bag 0x0000000B")
case.steps[#case.steps+1]=caster(15,true,"no unused Brass bag exceeds")
local function armor_step(time,resist,cycle,expected)
    local events={}
    if cycle then events[1]={type="click",id="ub_tink_plan_material"} end
    events[#events+1]={type="click",id="ub_tink_plan"}
    return {snapshot={time=time,character_name="Reawakener",player=1,
        selection={id=22,name="Boots",item_type=4,identified=true,int_properties={["9"]=256,["28"]=40,["36"]=resist,["105"]=5,["171"]=9}},
        skills={["29"]={current=1500}},inventory={{id=15,type=1073741824,material=64,structure=100,workmanship=5},
        {id=16,type=1073741824,material=58,structure=100,workmanship=5}},events=events},check=function(out,t)
            for _,r in ipairs(out.requests or {}) do if r.text and r.text:find(expected,1,true) then t.ok(true,expected) return end end
            t.ok(false,expected)
        end}
end
case.steps[#case.steps+1]=armor_step(16,0,false,"Tinker 10: Steel bag 0x0000000F")
case.steps[#case.steps+1]=armor_step(17,9999,false,"Steel requires enchantable armor")
case.steps[#case.steps+1]=armor_step(18,9999,true,"Tinker 10: Bronze bag 0x00000010")
local function activation_step(time,cycle,requirement,skill,expected)
    local step=armor_step(time,0,cycle,expected)
    local snap=step.snapshot
    local ints=snap.selection.int_properties
    ints["171"],ints["176"],ints["115"]=3,requirement,150
    snap.skills["18"]={current=skill}
    snap.inventory={{id=17,type=1073741824,material=59,structure=100,workmanship=5},
        {id=18,type=1073741824,material=59,structure=100,workmanship=6},
        {id=19,type=1073741824,material=63,structure=100,workmanship=5}}
    local original=step.check
    step.check=function(out,t)
        original(out,t)
        for _,r in ipairs(out.requests or {}) do
            t.ok(not (r.text or ""):find("Tinker 5:",1,true),"activation conversion planned once")
        end
    end
    return step
end
case.steps[#case.steps+1]=activation_step(19,true,7,1500,"Tinker 4: Copper bag 0x00000011")
case.steps[#case.steps+1]=activation_step(20,false,6,1500,"Copper requires a Missile Defense")
case.steps[#case.steps+1]=activation_step(21,true,6,20,"no unused Silver bag exceeds")
case.steps[#case.steps+1]=activation_step(22,false,6,1500,"Tinker 4: Silver bag 0x00000013")
local function jewelry_step(time,effect,expected)
    return {snapshot={time=time,character_name="Reawakener",player=1,selection={id=50,name="Ring",item_type=8,
        identified=true,int_properties={["9"]=65536,["105"]=5,["179"]=effect}},skills={["30"]={current=1500}},
        inventory={{id=30,type=1073741824,material=10,structure=100,workmanship=5},
        {id=31,type=1073741824,material=10,structure=100,workmanship=6}},events={{type="click",id="ub_tink_plan"}}},
        check=function(out,t)
            local lines={}
            for _,r in ipairs(out.requests or {}) do lines[#lines+1]=r.text end
            local text=table.concat(lines," ")
            t.ok(text:find(expected,1,true),expected)
            t.ok(not text:find("Tinker 2:",1,true),"one jewelry spellbook application")
        end}
end
case.steps[#case.steps+1]=jewelry_step(23,0,"Tinker 1: Agate bag 0x0000001E")
case.steps[#case.steps+1]=jewelry_step(24,8192,"Selected jewelry already has an imbue")
return case
