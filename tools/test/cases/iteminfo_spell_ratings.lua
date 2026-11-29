local spells={
    [1]={Name="Strength Other VI",Family=8,Difficulty=250},
    [2]={Name="Unflinching Blade VII",Family=152,Difficulty=300},
    [3]={Name="Unflinching Blade VI",Family=152,Difficulty=250},
    [4]={Name="Acid Bane VIII",Family=4,Difficulty=400},
    [5]={Name="Legendary Impenetrability",Family=4,Difficulty=300},
    [6]={Name="Augmented Defense I",Family=6,Difficulty=300},
    [7]={Name="Incantation of Strength Other",Family=8,Difficulty=400},
    [8]={Name="Legendary Coordination",Family=8,Difficulty=400},
}
local function step(t,props,class,required,excluded)
    local id=100+t
    return {snapshot={time=t,server="Schneenanigans",character_name="Tester",player=1,selected=id,
        state={ub_settings={ItemInfo={Enabled=true,DescribeOnSelect=true}}},
        inventory={{id=id,wcid=900,name="Appraised",identified=true,spell_ids={1,8,3,4,2,5,7,6,99},string_properties={["7"]="Maker's mark"},int_properties=props,object_class=class}}},
        check=function(o,h)
            if not required then return end
            local text="";for _,r in ipairs(o.requests or {}) do if r.item_link then text=text..r.text end end
            for _,s in ipairs(required) do h.ok(text:find(s,1,true)~=nil,"includes "..s) end
            for _,s in ipairs(excluded or {}) do h.ok(not text:find(s,1,true),"omits "..s) end
        end}
end
return {name="Retail ItemInfo appraisal spell filters and ratings",datspelldata=function(id)return spells[id] end,steps={
    step(1,{},2),
    step(2,{["131"]=0,["370"]=2,["374"]=3,["373"]=4,["377"]=5,["383"]=6},2,
        {"Legendary Coordination, Augmented Defense I, Legendary Impenetrability, Unflinching Blade VII","[D 2, CD 3, CR 4, NR 5, PKD 6]","Inscription: Maker's mark"},{"Acid Bane","Strength Other","Unflinching Blade VI,"}),
    step(3,{["131"]=1,["36"]=1},2,{"Acid Bane VIII"},{"Strength Other VI"}),
    step(4,{},2,{"Incantation of Strength Other","Acid Bane VIII","Strength Other VI","Unflinching Blade VI,"}),
    step(5,{["307"]=4,["314"]=8,["381"]=3,["370"]=55},37,{"[D 4, CD 8, PKD 3]"},{"D 55"}),
    step(6,{["381"]=3},37,{"Inscription: Maker's mark"},{"PKD 3"}),
}}
