local function step(time,cmd,name,expect,server,airborne)
    return {snapshot={time=time,server=server or "InfiniteLeaftide",character_name="Tester",player=1,airborne=airborne,inventory_busy=false,
        inventory={{id=55,name="Ancient Rune of Dispel"}},character_enchantments=name and {{id=900,name=name}} or {},
        events=cmd and {{type="command",text="/ub "..cmd}} or {}},check=function(out,t)
        t.ok((out.action=="use_item" and out.item==55)==expect,"rune decision at "..time)
    end}
end
return {name="Leaftide Dispel Tool",steps={
    step(1,"dispel now","Weakness Other",false,"Other"),
    step(2,"opt set DispelTool.Enabled true","Weakness Other",false),
    step(3,"dispel enable","Invulnerability Other",false),
    step(4,nil,"Hunter Weakness Other",false),step(5,nil,"Hunter Weakness Other",true),
    step(7,nil,"Hunter Weakness Other",false),step(8,nil,"Hunter Weakness Other",false),
    step(9,nil,"Hunter Weakness Other",true),step(11,nil,"Hunter Weakness Other",false),
    step(13,nil,"Hunter Weakness Other",true),step(15,nil,"Hunter Weakness Other",false),
    step(16,nil,"Hunter Weakness Other",false),step(17,"dispel disable",nil,false),
    step(18,"dispel now",nil,true),step(20,nil,nil,false),
    step(21,"dispel exclude add Stone Ward","Stone Ward",false),
    step(22,"dispel include add Stone Ward","Stone Ward",false),
    step(23,"dispel enable","Stone Ward",false),step(29,nil,"Stone Ward",true),
    step(31,nil,nil,false),step(32,"dispel include clear","Stone Ward",false),
    step(40,nil,"Stone Ward",false),
    step(42,"opt set DispelTool.InstantDispel true","Weakness Other",false,nil,true),
    step(44,nil,"Weakness Other",false,nil,true),step(45,nil,"Weakness Other",true,nil,false),
    step(47,nil,"Weakness Other",false,nil,true),step(50,nil,"Weakness Other",false,nil,true),
    step(51,nil,"Weakness Other",true,nil,false),
}}
