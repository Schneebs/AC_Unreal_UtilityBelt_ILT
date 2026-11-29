local function step(time, click, identified, id, check)
    return {snapshot={time=time, player=1, selected=id,
        selection={id=id,name="Ring",item_type=8,identified=identified,int_properties={["9"]=65536,["105"]=5}},
        skills={["30"]={current=900}},inventory={{id=7,type=1073741824,structure=100,material=10,workmanship=5}},
        events=click and {{type="click",id=click}} or {}},check=check}
end
local function requested(out,t) t.ok(out.action=="identify" and out.target==20,"requests appraisal") end
local function quiet(out,t)
    for _,r in ipairs(out.requests or {}) do t.ok(not r.text,"no stale result") end
    t.ok(out.action~="identify","no duplicate appraisal")
end
return {name="AutoTinker deferred panel actions",steps={
    step(1,"ub_t_AutoTinker",false,20,function(out,t) t.ok(out.ui,"panel open") end),
    step(2,"ub_tink_chance",false,20,requested),
    step(3,"ub_tink_recommend",false,20,quiet),
    step(4,nil,true,20,function(out,t)
        for _,r in ipairs(out.requests or {}) do
            if r.text and r.text:find("Agate bag 0x00000007",1,true) then t.ok(true,"latest action resumed") return end
        end
        t.ok(false,"missing deferred recommendation")
    end),
    step(8,"ub_tink_recommend",false,20,requested),
    step(9,nil,true,21,quiet)}}
