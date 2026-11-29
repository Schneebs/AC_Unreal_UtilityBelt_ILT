local function step(time, location, free, expected, target)
    return {snapshot={time=time,player=1,packs={{id=10,free=free},{id=11,free=2}},
        inventory={{id=10,container=1},{id=11,container=1},{id=4,container=1,equipped=true},
            {id=2,container=location},{id=3,container=1}},events=time==1 and {{type="command",text="/ub autocram"}} or {}},
        check=function(out,t)
            if expected then t.ok(out.action=="move_item" and out.item==expected and out.container==target, "chooses eligible item and first available pack")
            else t.ok(out.action~="move_item","waits for destination confirmation") end
        end}
end
return {name="retail autocram",steps={step(1,1,1,2,10),step(2,1,0),step(3,10,0,3,11)}}
