local function snap(t,command,event)
    return {time=t,player=1,capabilities={equipment_profile_load=true},server="Test",character_name="Tester",events=event and {event} or command and {{type="command",text=command}} or {},
        inventory={{id=5,wcid=555,name="Later",object_class=2,slots=4,identified=true,int_properties={["109"]=50}},
        {id=2,name="First",object_class=3,slots=4,identified=t>=3,int_properties={["109"]=1},wcid=333,icon=100663315,value=5,material=7,equipped=true},
        {id=3,name="Keep N",object_class=31,slots=1,identified=true},{id=4,name="None",object_class=2,slots=0,identified=false}}}
end
local function req(o,op)
    for _,r in ipairs((o or {}).requests or {}) do if r.operation==op then return r end end
end
local function notices(o)
    local n={}
    for _,r in ipairs((o or {}).requests or {}) do if r.service=="notice" then n[#n+1]=r.text end end
    return table.concat(n,"~")
end
local function passive(o,t)
    t.ok(not o or not o.action,"preview sends no inventory action")
end
local function loadstep(t,worn,ready,event)
    local s=snap(t,nil,event)
    s.inventory[2].equipped=worn
    s.inventory[1].equipped=ready
    return s
end
return {name="Equipment profile preview and creation",lootmatch=function(rule,item,s)
    if s.time==61 then return "pending" end
    return not rule.name or rule.name==item.name
end,steps={
    {snapshot=snap(1,"/ub equip test"),check=function(o,t)t.ok(req(o,"equipment_profile").name=="Tester.utl","character profile default");passive(o,t)end},
    {snapshot=snap(2,nil,{type="result",id="ub_equipment_1",ok=true,file="default.utl",data={loot_rules={{action="keep",name="Keep N",keep_up_to=1},{action="keep"}}}}),check=passive},
    {snapshot=snap(3),check=function(o,t)local n=notices(o);local a=n:find("First <2>",1,true);local b=n:find("Later <5>",1,true)
        t.ok(n:find("default.utl",1,true) and a and b and a<b,"late appraisal, selected fallback and lore order")
        t.ok(not n:find("Keep N",1,true) and not n:find("None",1,true),"KeepUpTo and zero slots excluded");passive(o,t)end},
    {snapshot=snap(4,"/ub equip list *robe*"),check=function(o,t)t.ok(req(o,"equipment_list").name=="*robe*","list preserves filter")end},
    {snapshot=snap(5,nil,{type="result",id="ub_equipment_2",ok=true,files={{name="Robe.utl",scope="server"}}}),check=function(o,t)t.ok(notices(o):find("Robe.utl (server)",1,true),"scope displayed")end},
    {snapshot=snap(6,"/ub equip create My Robe"),check=function(o,t)local r=req(o,"equipment_create");local q=r.data.rules[1].requirements
        t.ok(r.name=="My Robe.utl" and #r.data.rules==1 and #q==5,"only currently equipped item saved")
        t.ok(q[2].body=="333\r\n218103808\r\n" and q[3].body=="19\r\n218103809\r\n","type WCID and retail icon index")
        t.ok(r.data.extras[1].body=="1\r\n\r\n0\r\n0\r\n","retail salvage combine block");passive(o,t)end},
    {snapshot=snap(7,nil,{type="result",id="ub_equipment_3",ok=true,file="My Robe.utl"}),check=function(o,t)t.ok(notices(o):find("profile created",1,true),"creation acknowledged")end},
    {snapshot=snap(8,"/ub equip load Combat"),check=function(o,t)t.ok(req(o,"equipment_profile").name=="Combat.utl","load uses scoped profile")end},
    {snapshot=loadstep(9,true,false,{type="result",id="ub_equipment_4",ok=true,file="Combat.utl",data={loot_rules={{name="Later",action="keep"}}}}),
     check=function(o,t)t.ok(o.action=="profile_unequip" and o.item==2 and o.wcid==333,"put away nonmatches first")end},
    {snapshot=loadstep(9.2,true,false),check=function(o,t)t.ok(not o or not o.action,"no duplicate before confirmation timeout")end},
    {snapshot=loadstep(10,false,false),check=function(o,t)t.ok(not o or not o.action,"server stow state advances only")end},
    {snapshot=loadstep(11,false,false),check=function(o,t)t.ok(o.action=="profile_equip" and o.item==5 and o.wcid==555,"equip correct item")end},
    {snapshot=loadstep(12,false,true,{type="command",text="/ub opt set EquipmentManager.Think true"}),check=function(o,t)t.ok(not o or not o.action,"server wield receipt consumed")end},
    {snapshot=loadstep(13,false,true),check=function(o,t)local found=false
        for _,r in ipairs(o.requests or {}) do
            if r.service=="chat" and r.recipient=="Tester" and r.text=="Equipment Manager: Finished equipping items in 5s" then found=true end
        end
        t.ok(found,"verified worn set sends timed completion to the requesting character")end},
    {snapshot=snap(14,"/ub equip test missing"),check=passive},
    {snapshot=function()local s=snap(15,nil,{type="result",id="ub_equipment_5",ok=true,data={loot_rules={{action="keep"}}}});s.inventory[2].identified=false;return s end,check=passive},
    {snapshot=function()local s=snap(46);s.inventory[2].identified=false;return s end,check=function(o,t)t.ok(notices(o):find("timed out waiting",1,true),"unresolved appraisal never reports complete");passive(o,t)end},
    {snapshot=snap(50,"/ub equip load Combat"),check=function(o,t)t.ok(req(o,"equipment_profile")~=nil,"repeat load") end},
    {snapshot=loadstep(51,true,false,{type="result",id="ub_equipment_6",ok=true,file="Combat.utl",data={loot_rules={{name="Later",action="keep"}}}}),check=function(o,t)t.ok(o.action=="profile_unequip","stow requested") end},
    {snapshot=loadstep(52,false,false),check=passive},
    {snapshot=loadstep(53,false,false),check=function(o,t)t.ok(o.action=="profile_equip","equip requested") end},
    {snapshot=loadstep(54,false,true),check=passive},
    {snapshot=function()
        local s=loadstep(55,true,true)
        s.inventory[#s.inventory+1]={id=99,wcid=999,name="New ring",equipped=true}
        return s
    end,check=function(o,t)
        t.ok(notices(o):find("2 unmatched",1,true),"both a re-equipped item and a newly worn item prevent success")
        passive(o,t)
    end},
    {snapshot=snap(60,"/ub equip load Combat"),check=passive},
    {snapshot=loadstep(61,true,false,{type="result",id="ub_equipment_7",ok=true,file="Combat.utl",data={loot_rules={{name="Later",action="keep"}}}}),check=passive},
    {snapshot=function() local s=snap(62);s.inventory=nil;return s end,check=function(o,t)
        t.ok(notices(o):find("complete inventory snapshot",1,true),"interrupted scan reports missing inventory before planning changes")
        passive(o,t)
    end},
}}
