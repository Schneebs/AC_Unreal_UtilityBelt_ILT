local function step(time, augmented, imbued, expected)
    return {snapshot={time=time,player=1,selected=20,selection={id=20,name="Wand",item_type=32768,identified=true,
        int_properties={["105"]=5,["179"]=imbued,["45"]=time==7 and 16 or 0}},skills={["30"]={current=time==6 and 600 or 260}},char_ints={["236"]=augmented},
        inventory={{id=8,type=1073741824,wcid=21040,structure=100,material=16,workmanship=5},
        {id=12,type=1073741824,wcid=21040,structure=100,material=16,workmanship=time==6 and 4 or 3},
        {id=9,type=1073741824,wcid=21079,structure=100,material=41,workmanship=5},
        {id=10,type=1073741824,wcid=time==2 and 30096 or 36621,structure=100,material=16,workmanship=10}},
        events={{type="click",id="ub_tink_imbue"}}},check=function(out,t)
            local lines = {}
            for _,r in ipairs(out.requests or {}) do lines[#lines+1]=r.text end
            local text=table.concat(lines," ")
            t.ok(text:find(expected,1,true),expected)
            local guaranteed=text:find("Foolproof Black Opal bag 0x0000000A, 100.00%",1,true)
            t.ok((guaranteed ~= nil) == (imbued == 0),"standard and rare foolproof results respect existing imbues")
            t.ok(not text:find("Sunstone",1,true),"caster excludes sunstone")
        end}
end
local function defense(time,al)
    return {snapshot={time=time,player=1,selected=21,selection={id=21,name="Robe",item_type=4,identified=true,
        int_properties={["105"]=5,["9"]=257,["28"]=al}},skills={["29"]={current=260}},
        inventory={{id=8,type=1073741824,wcid=21066,structure=100,material=34,workmanship=5},
        {id=9,type=1073741824,wcid=36636,structure=100,material=50}},
        events={{type="click",id="ub_tink_imbue"}}},check=function(out,t)
            local lines={}
            for _,r in ipairs(out.requests or {}) do lines[#lines+1]=r.text end
            local text=table.concat(lines," ")
            t.ok((text:find("Peridot workmanship 5.00, 16.67%",1,true) ~= nil) == (al>0),"armor skill and armor level")
            t.ok((text:find("Foolproof Zircon bag 0x00000009, 100.00%",1,true) ~= nil) == (al>0),"defensive foolproof recipe")
        end}
end
return {name="Weapon and defensive imbue chances",steps={
    {snapshot={time=0,player=1,events={{type="click",id="ub_t_AutoTinker"}}},check=function(out,t) t.ok(out.ui,"panel open") end},
    step(1,0,0,"Black Opal workmanship 5.00, 16.67%"),
    step(2,1,0,"Black Opal workmanship 5.00, 21.67%"),
    step(3,1,1,"Selected item already has an imbue"),defense(4,40),defense(5,0),
    step(6,0,0,"Damage-type imbue: Black Opal bag 0x0000000C"),
    step(7,0,0,"Damage-type imbue: Red Garnet (no full bag at or above 30% success)")}}
