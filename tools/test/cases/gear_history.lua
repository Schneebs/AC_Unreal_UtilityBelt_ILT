local log={}
for i=1,108 do log[i]={id=i,name="Ring "..i,outcome="would keep",category="Ring",rule="Tier",message="Item "..i,explanation={"ClearUpgrade","Left ring gains +"..i}} end
local state={ub_settings={},ub_data={gear_upgrade_log=log}}
local function find(rows,id)
    for _,c in ipairs(rows or {}) do if c.id==id then return c end;local v=find(c.children,id);if v then return v end end
end
local function step(t,ids,check)
    local events={}
    for _,id in ipairs(ids) do events[#events+1]={type="click",id=id} end
    return {snapshot=function()return {time=t,server="InfiniteLeaftide",character_name="Tester",player=4,inventory={},state=state,events=events}end,
        check=function(out,h) if out.state then state=out.state end;if check then check(out,h) end end}
end
local function seek(o,id) return find(o.ui,id) end
local steps={
    step(1,{"ub_grp_ILT","ub_i_Gear"}),
    step(2,{"ub_gh_open"},function(o,h) h.ok(seek(o,"ub_gh_item_1").text:find("Ring 108",1,true),"newest first");h.ok(seek(o,"ub_gh_pageinfo").text=="Page 1 of 10","only 100 recent rows");end),
    step(3,{"ub_gh_item_1"},function(o,h) h.ok(seek(o,"ub_gh_detail_2").text=="Left ring gains +108","shows selected slot explanation") end),
    step(4,{"ub_gh_preset_2","ub_gh_mode_Ring"},function(o,h) h.ok(state.ub_settings.GearBrowser.UpgradePreset==1 and state.ub_settings.GearBrowser.UpgradeModeRing==0,"native retail preset and category values");end),
    step(5,{"ub_gh_next"},function(o,h) h.ok(seek(o,"ub_gh_item_11").text:find("Ring 98",1,true),"second page preserves newest-first ordering");end),
    step(6,{"ub_gh_back"},function(o,h) h.ok(seek(o,"ub_gear_check")~=nil,"back returns to check selected item") end)
}
return {name="Gear upgrade history and priorities",steps=steps}
