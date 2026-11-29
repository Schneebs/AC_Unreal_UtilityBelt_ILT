local function step(time, slot, resist, expected, activation, item_skill)
    local item = {id=20,name="Boots",item_type=4,identified=true,
        int_properties={["105"]=5,["9"]=slot,["28"]=40,["36"]=resist,["176"]=activation,["115"]=150}}
    return {snapshot={time=time,player=1,selected=20,selection=item,
        skills={["18"]={current=item_skill},["29"]={current=900}},inventory={
            {id=10,type=1073741824,structure=100,material=59,workmanship=4},
            {id=11,type=1073741824,structure=100,material=63,workmanship=4},
            {id=8,type=1073741824,structure=100,material=64,workmanship=4},
            {id=9,type=1073741824,structure=100,material=58,workmanship=4}},
        events={{type="click",id="ub_tink_recommend"}}},check=function(out,t)
        local lines = {}
        for _,r in ipairs(out.requests or {}) do lines[#lines+1]=r.text end
        local text = table.concat(lines," ")
        for label, wanted in pairs(expected) do
            t.ok((text:find(label,1,true) ~= nil) == wanted, label)
        end
    end}
end
return {name="Armor tinkering salvage",steps={
    {snapshot={time=0,player=1,events={{type="click",id="ub_t_AutoTinker"}}},check=function(out,t) t.ok(out.ui ~= nil,"open panel") end},
    step(1,256,0,{["Steel bag"]=true,["Bronze bag"]=true}),
    step(2,256,9999,{["Steel bag"]=false,["Bronze bag"]=true}),
    step(3,257,0,{["Select a weapon"]=true,["Bronze bag"]=false}),
    step(4,256,0,{["Copper bag"]=true,["Silver bag"]=false},7,900),
    step(5,256,0,{["Silver bag"]=true,["Copper bag"]=false},6,900),
    step(6,256,0,{["Copper bag"]=false,["Bronze bag"]=true},7,20)}}
