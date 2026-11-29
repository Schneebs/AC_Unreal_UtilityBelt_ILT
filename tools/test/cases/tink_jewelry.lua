local function step(time, slot, skill, expected)
    return {snapshot={player=1,time=time,selected=20,selection={id=20,name="Ring",identified=true,item_type=8,
        int_properties={["9"]=slot,["105"]=5}},skills={["30"]={current=skill},["28"]={current=999}},
        inventory={{id=7,type=1073741824,material=10,structure=100,workmanship=5},
                   {id=8,type=1073741824,material=17,structure=100,workmanship=5}},
        events={{type="click",id="ub_tink_chance"}}},check=function(out,t)
            local lines = {}
            for _,r in ipairs(out.requests or {}) do lines[#lines+1]=r.text end
            local result=table.concat(lines," ")
            for _,label in ipairs(expected) do t.ok(result:find(label,1,true),label) end
        end}
end
return {name="Jewelry tinkering",steps={
    {snapshot={time=0,player=1,events={{type="click",id="ub_t_AutoTinker"}}},check=function(out,t) t.ok(out.ui,"panel open") end},
    step(1,65536,260,{"Agate workmanship 5.00, 50.00%","Bloodstone workmanship 5.00, 12.46%"}),
    step(2,67108864,260,{"Select a weapon"}),
    step(3,65536,nil,{"magic item tinkering skill required"})}}
