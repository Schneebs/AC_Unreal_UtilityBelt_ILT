local function step(time, identified, expected)
    return {snapshot={time=time, selected=20, selection={id=20,item_type=1,name="Blade",identified=identified,
        int_properties={["218103842"]=26,["44"]=1,["171"]=9},float_properties={["167772171"]=0.5,["22"]=0},inherent_spell_ids={6089}},
        events=time==1 and {{type="command",text="/ub tinkcalc"}} or {}},
        check=function(out,t)
            if not expected then t.ok(out.action=="identify" and out.target==20,"requests weapon appraisal") return end
            for _,r in ipairs(out.requests or {}) do
                if r.text=="Blade: Estimated damage 55.20, 1 granite, 0 iron" then t.ok(true,"retail damage calculation") return end
            end
            t.ok(false,"missing retail damage result")
        end}
end
return {name="retail tinkcalc",steps={step(1,false,false),step(2,true,true)}}
