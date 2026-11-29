local opts={ub_settings={ItemInfo={Enabled=true,DescribeOnSelect=true,DescribeOnRightClick=true,DescribeOnLeftClick=false,DescribeOnLoot=true,ShowValueAndBurden=true}}}
local function step(t,selected,click,loot,check)
    return {snapshot={time=t,player=100,server="W",character_name="T",selected=selected,item_click=click,item_loot=loot,state=opts,
        inventory={{id=7,name="Fiancé Ring",wcid=88,identified=true,value=91,burden=4}},check=nil},check=check}
end
local function has(o,prefix)
    for _,r in ipairs((o or {}).requests or {}) do
        if r.item_link then return r.item_link.id==7 and r.item_link.wcid==88 and r.item_link.scope=="owned" and r.item_link.prefix==prefix and r.text==prefix.."Fiancé Ring, Value 91, BU 4" end
    end
    return false
end
local tracked=step(7,2147483650.0,nil,nil,function(out,t)
    for _,r in ipairs(out.requests or {}) do
        if r.item_link and r.item_link.scope=="world" and r.item_link.id==2147483650 then
            t.ok(true,"native numeric ID resolves tracked world item")
            return
        end
    end
    t.ok(false,"missing tracked world item link")
end)
tracked.snapshot.tracked_targets={["2147483650"]={id=2147483650.0,name="Tracked Ring",wcid=88,identified=true}}
return {name="Retail ItemInfo typed-item events",steps={
    step(1,0,nil,nil,function(o,t)t.ok(not has(o,"ItemInfo: "),"initial snapshot is silent")end),
    step(2,7,nil,nil,function(o,t)t.ok(has(o,"ItemInfo: "),"owned selection renders typed link and optional values")end),
    step(3,7,{serial=1,id=7,button="left"},nil,function(o,t)t.ok(not has(o,"ItemInfo: "),"disabled left clicks ignored")end),
    step(4,7,{serial=2,id=7,button="right"},nil,function(o,t)t.ok(has(o,"ItemInfo: "),"explicit right click of already selected item")end),
    step(5,7,nil,{serial=1,id=7,wcid=88,rule="Jewelry"},function(o,t)t.ok(has(o,"ItemInfo: Jewelry - "),"exact confirmed loot identity supplies rule")end),
    step(6,7,nil,{serial=2,id=7,wcid=99,rule="Wrong"},function(o,t)t.ok(not has(o,"ItemInfo: Wrong - "),"stale GUID with different WCID is ignored")end),
    tracked
}}
