local function cmd(v) return {type="command",text="/ub "..v} end
local function reply(n,r) r.type,r.id,r.ok="result","ub_packsort_"..n,true return r end
local function message(out,text)
    for _,r in ipairs(out.requests or {}) do if r.text and r.text:find(text,1,true) then return true end end
end
local function step(n,events,loc,check)
    local items={{id=80,object_class=38,container=1},{id=81,object_class=10,container=1},{id=82,object_class=10,container=1},
        {id=42,name="Arrow",wcid=90,container=loc or 1,object_class=8},{id=43,name="Arrow",wcid=90,container=1,object_class=8},
        {id=45,name="Armor",wcid=10,container=1,object_class=2},{id=46,name="Ignore",wcid=91,container=82,object_class=2}}
    return {snapshot={time=n,player=1,inventory=items,packs={{id=80,free=9},{id=81,free=1},{id=82,free=4}},events=events or {}},check=check}
end
local profile={Name="Combat",PackSlots={["0"]={Rules={{MatchType=0,Pattern="ARR"}}},["1"]={Rules={{MatchType="NameEquals",Pattern="Arrow"},{MatchType="ObjectClass",Pattern="Armor"}}}}}
local function nop() end
return {name="Retail PackSorter commands and confirmation",lootmatch=function(rule,item) return rule.name==item.name end,steps={
    step(1,{cmd("packsortpreview Combat")},nil,nop),
    step(2,{reply(1,{names={},exists=false})},nil,nop),
    step(3,{reply(2,{exists=true})},nil,nop),
    step(4,{reply(3,{data={ub_lists={["Combat.json"]=profile}}})},nil,function(o,t)
        t.ok(message(o,"Arrow -> pack 0") and message(o,"Armor -> pack 1"),"rule ordering, case and class")
        t.ok(message(o,"preview: 2") and o.action~="move_item","full first-match pack does not fall through; preview never moves")
    end),
    step(5,{cmd("opt set PackSorter.AutoCramAfterSort false"),cmd("packsort")},nil,nop),
    step(6,{reply(4,{exists=true})},nil,nop),
    step(7,{reply(5,{data=profile})},nil,nop),
    step(8,nil,nil,function(o,t) t.ok(o.action=="move_item" and o.item==42 and o.container==81 and o.merge==false,"skips focus and moves first item to exact bag") end),
    step(9,nil,nil,function(o,t) t.ok(o.action~="move_item","no second move until exact confirmation") end),
    step(10,nil,82,function(o,t) t.ok(o.action~="move_item","wrong container does not acknowledge move") end),
    step(11,nil,81,nop),
    step(12,nil,81,function(o,t) t.ok(o.action=="move_item" and o.item==45 and o.container==82,"correct item and destination release next move") end),
    step(30,nil,81,function(o,t) t.ok(message(o,"not confirmed") and o.action~="move_item","timeout ends run") end),
    step(31,{cmd("packsortlist")},nil,nop),
    step(32,{reply(6,{names={"localfile"}})},nil,nop),
    step(33,{reply(7,{exists=true})},nil,nop),
    step(34,{reply(8,{data={ub_lists={["Combat.json"]=profile}}})},nil,function(o,t) t.ok(message(o,"localfile") and message(o,"Combat (active)"),"list merges local and imported profiles") end),
    step(35,{cmd("packsortpreview Magic")},nil,nop),
    step(36,{reply(9,{exists=true})},nil,nop),
    step(37,{reply(10,{data={PackSlots={["1"]={Rules={{MatchType=4,Pattern="chosen"}}}}}})},nil,function(o,t)
        local found=false
        for _,r in ipairs(o.requests or {}) do if r.operation=="active_loot_rules" then found=true end end
        t.ok(found,"VTank sorter requests the active loot profile")
    end),
    step(38,{reply(11,{data={offset=0,total=2,revision="r",loot_rules={{name="Arrow",label="not chosen"}}}})},nil,nop),
    step(39,{reply(12,{data={offset=1,total=2,revision="r",loot_rules={{name="Armor",label="chosen"}}}})},nil,nop),
    step(40,nil,nil,function(o,t) t.ok(message(o,"Armor -> pack 1") and message(o,"preview: 1") and o.action~="move_item","VTankRule uses exact first matching rule label across pages") end)
}}
