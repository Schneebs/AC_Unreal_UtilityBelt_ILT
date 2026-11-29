local function gem(id, level)
    return {id=id, name="Coalesced Aetheria", type=2048, identified=true, equipped=false,
            int_properties={["319"]=level}, bool_properties={}}
end
local protected, tinkered, equipped = gem(2,2), gem(3,2), gem(4,2)
protected.bool_properties["9030"] = true
tinkered.int_properties["171"] = 1
equipped.equipped = true

local function step(time, busy, candidate, expected)
    local inventory = {{id=1,name="Lugian Aetheria Hammer"}, protected, tinkered, equipped, gem(5,4)}
    inventory[#inventory+1] = candidate
    return {
        snapshot = {time=time, server="InfiniteLeaftide", character_name="Tester", inventory_busy=busy,
            state={ub_settings={Leaftide={AutoChunkAetheria=true}}}, inventory=inventory},
        check = function(out,t)
            if expected then
                t.ok(out.action=="apply_item" and out.item==1 and out.target==expected, "hammer current target "..expected)
            else
                t.ok(not out or out.action~="apply_item", "no hammer at time "..time)
            end
        end,
    }
end
return {name="ILT Aetheria chunking", steps={
    step(1,false,nil), step(3,true,gem(6,3)), step(5,false,gem(6,3),6),
    step(10,false,gem(6,3)), step(12,false,gem(7,1),7),
    step(23,false,gem(7,1),7), step(34,false,gem(7,1),7), step(45,false,gem(7,1),7),
    step(56,false,gem(7,1)), step(57,false,gem(7,1)), step(58,false,gem(7,1),7), step(67,false,gem(7,1)), step(69,false,gem(8,1),8),
}}
