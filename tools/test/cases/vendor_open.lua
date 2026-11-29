local function step(time, command, vendor, expected)
    return {snapshot={time=time,character_name="Buyer",vendor=vendor,objects={{id=1,name="Mage",object_class=37,distance=1},
        {id=16,name="Trader",object_class=25,distance=1},{id=10,name="Merchant",object_class=25,distance=2},
        {id=4294967290,name="Artisan",object_class=25,distance=2},{id=2,name="Mage North",object_class=25,distance=7},{id=3,name="Mage South",object_class=25,distance=3}},
        events=command and {{type="command",text="/ub vendor "..command}} or {}},
        check=function(out,t)
            if expected then t.ok(out.action=="use_item" and out.item==expected,"opens requested vendor")
            else t.ok(out.action~="use_item","does not issue another vendor interaction") end
        end}
end
local failure=step(40,nil,0)
failure.snapshot.objects={}
failure.snapshot.events={{type="command",text="/ub opt set AutoVendor.Think true"}}
failure.check=function(out,t)
    for _,r in ipairs(out.requests or {}) do
        if r.service=="chat" and r.recipient=="Buyer" and r.text=="AutoVendor failed to open vendor" then
            t.ok(true,"failed vendor open reports to current character")
            return
        end
    end
    t.ok(false,"missing vendor failure self-tell")
end
return {name="retail vendor opening",steps={step(1,"openp mage",0,3),step(3,nil,0),step(6,nil,0,3),
    step(8,nil,3),step(15,nil,0),step(16,"open Mage North",0,2),step(17,"opencancel",0),step(25,nil,0),step(26,"open 10",0,10),step(27,"open 0x10",0,16),step(28,"open 4294967290",0,4294967290),failure}}
