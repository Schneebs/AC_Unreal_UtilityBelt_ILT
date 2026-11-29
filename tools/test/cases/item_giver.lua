local function step(time,command,count,expected)
    return {snapshot={time=time, player=1, objects={{id=3,object_class=37,name="Collector",distance=5}},
        inventory={{id=5,name="Gold Coin",count=count},{id=6,name="Gold Coin",count=4}},
        events=command and {{type="command",text=command}} or {}},check=function(out,t)
        if expected then
            t.ok(out.action=="give_amount" and out.item==5 and out.target==3 and out.amount==expected,"explicit give quantity")
        else t.ok(out.action~="give_amount","no extra transfer") end
    end}
end
local busy=step(8,"/ub give 12 Gold Coin to Collector",10)
busy.snapshot.inventory_busy=true
local next_stack=step(11,nil,10)
table.remove(next_stack.snapshot.inventory,1)
next_stack.check=function(out,t)
    t.ok(out.action=="give_amount" and out.item==6 and out.amount==2,"give only remaining units from next stack")
end
local unavailable=step(9.25,nil,10)
unavailable.snapshot.inventory=nil
local truncated=step(9.5,nil,10)
truncated.snapshot.inventory={}
for id=100,1123 do
    truncated.snapshot.inventory[#truncated.snapshot.inventory+1]={id=id,name="Other"}
end
local first_confirmed=step(10,nil,10)
first_confirmed.snapshot.inventory=truncated.snapshot.inventory
first_confirmed.snapshot.inventory_truncated=false
local finished=step(12,nil,10)
finished.snapshot.inventory={{id=6,name="Gold Coin",count=2}}
finished.check=function(out,t)
    local found=false
    for _,request in ipairs(out.requests or {}) do
        if request.text and request.text:find("12 unit(s) confirmed in 2 transfer(s) to Collector",1,true) then found=true end
    end
    t.ok(found,"reports total confirmed units and recipient")
end
local rejected=step(15,nil,10)
rejected.snapshot.inventory_failure_serial=2
rejected.snapshot.inventory_failure_item=5
rejected.check=function(out,t)
    local found=false
    for _,r in ipairs(out.requests or {}) do
        if r.text and r.text:find("server rejected the transfer",1,true) then found=true end
    end
    t.ok(found and out.action~="give_amount","correlated failure promptly stops the job")
end
local unrelated=step(14,nil,10)
unrelated.snapshot.inventory_failure_serial=1
unrelated.snapshot.inventory_failure_item=6
return {name="Retail ItemGiver",steps={
    step(1,"/ub givepP 1 coin to coll",10,10),step(2,nil,10),step(3,"/ub give stop",10),
    step(4,"/ub opt set InventoryManager.TreatStackAsSingleItem false",10),
    step(5,"/ub give 3 Gold Coin to Collector",10,3),step(6,nil,7),step(7,nil,7),
    busy,step(9,nil,10,10),unavailable,truncated,first_confirmed,next_stack,finished,step(13,"/ub give 2 Gold Coin to Collector",10,2),unrelated,rejected
}}
