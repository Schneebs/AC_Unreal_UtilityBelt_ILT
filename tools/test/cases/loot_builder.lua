local function step(time,verb,server,expected,service,row)
    return {snapshot={time=time,server=server,character_name="Fixture",player=1,selected=99,
        inventory=row and {row} or {},events={{type="command",text="/ub loot "..verb}}},check=function(out,t)
        for _,request in ipairs(out.requests or {}) do
            if request.service==service and (request.operation==expected or (request.text or ""):find(expected,1,true)) then t.ok(true,"command result");return end
        end
        t.ok(false,"expected "..expected)
    end}
end
local il="InfiniteLeaftide"
return {name="Retail LootBuilder entry points",steps={
    step(1,"show","Elsewhere","Loot Editor requires","notice"),
    step(2,"build",il,"loot_editor_open","window"),
    step(3,"status",il,"loot_editor_status","window"),
    step(4,"props",il,"Appraise the selected item first","notice",{id=99,name="Blade"}),
    step(5,"props",il,"Slayer (58114) = 1.2346","notice",{id=99,name="Blade",identified=true,float_properties={["58114"]=1.23456}}),
    step(6,"props",il,"Max Health (58019) = 0","notice",{id=99,name="Plate",identified=true,int_properties={["58019"]=0}}),
    step(7,"restore",il,"Open and load the profile","notice"),
}}
