local function step(time, count, slots, command, expected, pack_count, busy, offered)
    return {
        snapshot={time=time, player=1, selected=command and 12 or 13, main_pack_slots=slots, main_pack_item_count=pack_count, inventory_busy=busy,
            trade=offered and {partner=2,offered=offered}, inventory={{id=12,count=count}}, events=command and {{type="command",text="/ub unstack"}} or {}},
        check=function(out,t)
            t.ok((out.action=="split_stack")==expected, "split decision at tick "..time)
            if expected then t.ok(out.item==12 and out.amount==1 and out.container==1 and out.merge==false, "splits original stack into main pack") end
        end,
    }
end
return {name="retail unstack", steps={step(1,4,2,true,true),step(2,3,2,false,false),
    step(3,3,1,false,true),step(4,2,0,false,false),step(5,2,2,false,false),
    step(6,4,2147483647,true,false,20,true),step(7,4,2147483647,false,true,20,false),
    step(8,3,2147483647,false,false,20,false),step(9,3,2147483647,false,true,21,false),
    step(10,2,3,false,false,22,false,{12}),step(11,3,3,false,false,22,false),
    step(12,3,3,true,false,22,false,{12}),step(13,3,3,false,false,22,false),
    step(14,3,3,true,true,22,false,{13})}}
