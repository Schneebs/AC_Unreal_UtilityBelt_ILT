local function click(id) return {type="click",id=id} end
local function change(id,v) return {type="change",id=id,value=v} end
local function bow(splits,tinks)
    return {id=22,name="Bow",type=256,workmanship=4,identified=true,int_properties={["9031"]=splits,["171"]=tinks}}
end
local function bag(id,m,w,count) return {id=id,type=1073741824,material=m,structure=count or 100,workmanship=w} end
local function ring(id,name,silver,equipped)
    return {id=id,name=name,type=8,identified=true,equipped=equipped,int_properties={["105"]=5,["374"]=silver}}
end
local function find(list,id)
    for _,c in ipairs(list or {}) do
        if c.id==id then return c end
        local hit=find(c.children,id)
        if hit then return hit end
    end
end
local function step(time,inventory,events,check)
    return {snapshot={server="InfiniteLeaftide",player=1,inventory=inventory,events=events,time=time,inventory_busy=false},check=check}
end
local split={bow(1,9),bag(91,46,8),bag(92,46,3),bag(93,46,1,99)}
local rings={ring(31,"Topaz Ring",0),ring(32,"Goggles",0),ring(33,"Worn Ring",0,true),bag(41,59,4),bag(42,63,4)}
return {name="Leaftide Split and Jewelry",steps={
    step(1,split,{click("ub_grp_ILT"),click("ub_i_Split"),click("ub_ltimb_scan")},function(out,t)
        local label=find(out.ui,"ub_ltimb_name22")
        t.ok(label and label.text:find("1 split",1,true),"split target capped by remaining tink slots")
        t.ok(out.action~="apply_item","scan only previews targets")
    end),
    step(2,split,{click("ub_ltimb_start")},function(out,t)
        t.ok(out.action=="apply_item" and out.item==92 and out.target==22,"uses lowest workmanship full white quartz bag")
    end),
    step(3,split,{},function(out,t) t.ok(out.action~="apply_item","pending apply is not duplicated") end),
    step(4,{bow(1,9),bag(91,46,8)}, {},function(out,t)
        t.ok(out.action=="identify" and out.target==22,"consumed bag triggers fresh target appraisal")
    end),
    step(10,{bow(2,10),bag(91,46,8)}, {},function(out,t)
        t.ok(find(out.ui,"ub_ltimb_status").text:find("1 application confirmed",1,true),"confirmed full target finishes")
    end),
    step(11,rings,{click("ub_i_Jewelry"),change("ub_opt_Leaftide.JewelryCopperSelected",true),change("ub_opt_Leaftide.JewelrySilverSelected",true),click("ub_ltimb_scan")},function(out,t)
        t.ok(find(out.ui,"ub_ltimb_name31") and not find(out.ui,"ub_ltimb_name32") and not find(out.ui,"ub_ltimb_name33"),"trinkets and worn jewelry excluded while topaz qualifies")
    end),
    step(12,rings,{click("ub_ltimb_start")},function(out,t)
        t.ok(out.action=="apply_item" and out.item==42 and out.target==31,"jewelry run starts with silver before copper")
    end),
    step(13,{ring(31,"Topaz Ring",2),bag(41,59,4)}, {},function(out,t)
        t.ok(out.action=="apply_item" and out.item==41 and out.target==31,"confirmed rating advances to copper")
    end),
    step(14,rings,{click("ub_ltimb_stop")},function(out,t)
        t.ok(out.action~="apply_item" and find(out.ui,"ub_ltimb_status").text:find("Stopped",1,true),"stop cancels subsequent jobs")
    end)
}}

