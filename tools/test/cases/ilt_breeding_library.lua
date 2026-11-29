local function essence(id,male,mut)
    local ints={["9053"]=100,["9075"]=mut and 1 or 0}
    for _,k in ipairs({"370","371","372","374","373","375"}) do ints[k]=20 end
    return {id=id,wcid=48956,name=(male and "Male" or "Female").." Essence",identified=true,
        icon_underlay=male and 0x1b2f or 0x1b2d,int_properties=ints,
        pet_breeding_text=(male and "Sex: Male" or "Sex: Female").."\nGrowth: Adult"..(mut and "\n* Damage: +10 [1 mutation]" or "")}
end
local male=essence(1,true,true)
local female=essence(2,false)
local primary={male}
local secondary={female}
local request,file,stored,group
local function clock(t,name,id,response,check)
    return {snapshot=function()
        local events={}
        if response then events[1]=response() end
        if id then events[#events+1]={type="click",id=id} end
        return {time=t,unix_time=t+1000,health=100,player=99,server="InfiniteLeaftide",character_name=name,
            state={ub_settings={}},selected=name=="First" and 1 or 2,events=events,inventory_busy=false,capabilities={pet_owner_id=true},
            inventory=name=="First" and primary or secondary,objects={}}
    end,check=check}
end
local function find(ui,id)
    for _,c in ipairs(ui or {}) do if c.id==id then return c end local child=find(c.children,id) if child then return child end end
end
local function capture(op)
    return function(out,t)
        request=nil
        for _,r in ipairs(out.requests or {}) do if r.service=="profiles" and r.operation==op then request=r break end end
        t.ok(request and request.operation==op,"shared library "..op)
    end
end
local function answered(data,names) return {type="result",id=request.id,ok=true,data=data,names=names} end
local function no(out,t) t.ok(out.action~="use_item","no activation") end
return {name="ILT cross-character breeding roster",steps={
    clock(1,"First","ub_grp_ILT",nil,no),clock(4,"First","ub_i_Pets",nil,no),
    clock(7,"First","ub_pet_Breeding",nil,capture("list")),
    clock(10,"First",nil,function() return answered(nil,{}) end,function(out,t)
        capture("save")(out,t)
        stored,file,group=request.data,request.name,request.group
        t.ok(stored.owner=="First" and #stored.pets==1,"one compact per-character save")
    end),
    clock(13,"First",nil,function() return answered() end,no),
    clock(16,"Second","ub_grp_ILT",nil,no),clock(19,"Second","ub_i_Pets",nil,no),
    clock(22,"Second","ub_pet_Breeding",nil,capture("list")),
    clock(25,"Second",nil,function() return answered(nil,{file}) end,function(out,t)
        capture("read")(out,t)
        t.ok(request.group==group and request.name==file,"reads original character on same world")
    end),
    clock(28,"Second",nil,function() return answered(stored) end,function(out,t)
        capture("save")(out,t)
        t.ok(request.name~=file and request.data.owner=="Second","separate files protect first roster")
        local pair=find(out.ui,"ub_pet_b_pair")
        t.ok(pair and pair.text:find("First / Male Essence",1,true) and pair.text:find("41.47%",1,true),"mutated remote stud contributes to pair odds")
    end),
    clock(31,"Second","ub_pet_b_pick_1",function() return answered() end,function(out,t)
        local use=find(out.ui,"ub_pet_b_summon")
        t.ok(use and use.enabled==false and out.action~="select","remote row has no inventory action")
    end),
    clock(34,"Second","ub_pet_b_summon",nil,no),
    clock(37,"Second","ub_pet_b_filter_ThisChar",nil,function(out,t)
        t.ok(not find(out.ui,"ub_pet_b_pick_1") and find(out.ui,"ub_pet_b_pick_2"),"ThisChar restricts the displayed roster")
    end)
}}
