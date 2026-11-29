local function contains(controls, id)
    for _, control in ipairs(controls or {}) do
        if control.id == id or contains(control.children, id) then return true end
    end
end
local function step(time, id, check)
    return {snapshot={time=time,player=1,selected=20,selection={id=20,name="Blade",item_type=time>=6 and 32768 or time==5 and 256 or 1,identified=true,
        int_properties={["105"]=5,["218103842"]=26,["171"]=9},float_properties={["167772171"]=0.5},inherent_spell_ids={6089}},
        skills={["30"]={current=time==6 and 1500 or nil},["28"]={current=time==4 and 1300 or 535}},inventory={{id=13,type=1073741824,structure=100,material=23,workmanship=5},{id=14,type=1073741824,structure=100,material=33,workmanship=5},{id=10,type=1073741824,structure=100,material=75,workmanship=5},{id=11,type=1073741824,structure=100,material=7,workmanship=5},{id=12,type=1073741824,structure=100,material=57,workmanship=5},{id=8,type=1073741824,structure=100,material=61,workmanship=4},{id=9,type=1073741824,structure=100,material=61,workmanship=5},{type=1073741824,structure=99,material=61,workmanship=10}},
        events={{type="click",id=id}}},check=check}
end
return {name="AutoTinker panel",steps={
    step(1,"ub_t_AutoTinker",function(out,t)
        t.ok(contains(out.ui,"ub_tink_melee") and contains(out.ui,"ub_tink_missile"),"both calculators available")
        t.ok(contains(out.ui,"ub_goto_AutoTinker"),"settings accessible")
    end),
    step(2,"ub_tink_melee",function(out,t)
        for _,r in ipairs(out.requests or {}) do
            if r.text=="Blade: Estimated damage 55.20, 1 granite, 0 iron" then t.ok(true,"panel calculates selected weapon") return end
        end
        t.ok(false,"missing panel calculation")
    end),
    step(3,"ub_tink_chance",function(out,t)
        local lines = {}
        for _,r in ipairs(out.requests or {}) do lines[#lines+1]=r.text end
        local text = table.concat(lines," ")
        for _,material in ipairs({"Oak","Brass","Velvet"}) do
            t.ok(text:find(material.." workmanship",1,true),"melee chance for "..material)
        end
        for _,r in ipairs(out.requests or {}) do
            if r.text=="Blade, tinker 10: Iron workmanship 5.00, 0.66% success" then t.ok(true,"retail chance uses only full salvage bags") return end
        end
        t.ok(false,"missing success chance")
    end),
    step(4,"ub_tink_recommend",function(out,t)
        local best = false
        for _,r in ipairs(out.requests or {}) do
            if r.text == "Best damage next tink: Granite (no qualifying bag)" then best = true end
        end
        t.ok(best,"distinguishes optimal material from available iron")
        for _,r in ipairs(out.requests or {}) do
            if r.text and r.text:find("Iron bag 0x00000008 workmanship 4.00",1,true) then t.ok(true,"uses lowest qualifying workmanship") return end
        end
        t.ok(false,"missing recommended bag")
    end),
    step(5,"ub_tink_chance",function(out,t)
        local lines = {}
        for _,r in ipairs(out.requests or {}) do lines[#lines+1]=r.text end
        local text = table.concat(lines," ")
        t.ok(text:find("Oak workmanship",1,true) and text:find("Brass workmanship",1,true),"missile oak and brass")
        t.ok(not text:find("Velvet workmanship",1,true),"velvet is melee only")
    end),
    step(6,"ub_tink_recommend",function(out,t)
        local lines = {}
        for _,r in ipairs(out.requests or {}) do lines[#lines+1]=r.text end
        local text = table.concat(lines," ")
        t.ok(text:find("Opal bag",1,true) and text:find("Green Garnet bag",1,true),"caster uses magic item tinkering")
        t.ok(not text:find("Brass bag",1,true),"brass uses the lower weapon tinkering skill")
    end),
    step(7,"ub_tink_chance",function(out,t)
        local lines = {}
        for _,r in ipairs(out.requests or {}) do lines[#lines+1]=r.text end
        local text = table.concat(lines," ")
        t.ok(text:find("Brass workmanship",1,true) and not text:find("Opal workmanship",1,true),"caster brass works without magic item tinkering")
        t.ok(not text:find("Oak workmanship",1,true),"oak excluded from caster materials")
    end),
}}
