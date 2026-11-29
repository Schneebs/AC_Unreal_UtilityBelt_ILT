do
local gear=ilt_commands.gearbaseline
local modes={"Existing rules","Off","Upgrades only"}
local presets={"Balanced","Damage","Survival"}
local categories={"Bracelet","Ring","Trinket","Necklace","Armor","Underclothes"}
local page,opened,selected,visible=1,false,nil,{}
function gear.history_reset() page,opened,selected,visible=1,false,nil,{} end
function gear.history_event(e,s)
    if e.type~="click" then return end
    if e.id=="ub_gh_open" then gear.store.wanted=true;opened=true;page=1;selected=nil
    elseif e.id=="ub_gh_back" then opened=false;selected=nil
    elseif opened and gear.upgrade then
        page=w_pager_event(e,"ub_gh",page)
        if visible[e.id] then selected=visible[e.id] end
        for i,label in ipairs(presets) do
            if e.id=="ub_gh_preset_"..i then gear.upgrade("preset "..string.lower(label),s) end
        end
        for _,category in ipairs(categories) do
            if e.id=="ub_gh_mode_"..category then
                local current=opt("GearBrowser.UpgradeMode"..category) or 2
                gear.upgrade("mode "..string.lower(category).." "..({"existing","off","upgrade"})[(current+1)%3+1],s)
            end
        end
    end
end
function gear.history_page()
    if not opened or not gear.upgrade then return nil end
    local rows={w_row("ub_gh_header",{w_button("ub_gh_back","Back to gear"),w_button("ub_gear_observe",opt("GearBrowser.UpgradeDryRun") and "Stop observing" or "Observe loot decisions")})}
    local buttons={}
    for i,label in ipairs(presets) do buttons[#buttons+1]=w_button("ub_gh_preset_"..i,label,{bold=opt("GearBrowser.UpgradePreset")==i-1}) end
    rows[#rows+1]=w_row("ub_gh_presets",buttons)
    for i=1,#categories,2 do
        buttons={}
        for j=i,i+1 do local cat=categories[j];buttons[#buttons+1]=w_button("ub_gh_mode_"..cat,cat.." · "..modes[(opt("GearBrowser.UpgradeMode"..cat) or 2)+1]) end
        rows[#rows+1]=w_row("ub_gh_modes_"..i,buttons)
    end
    local records=gear.store.view()
    local first,last,pages
    first,last,pages,page=w_page_bounds(math.min(100,#records),page,10)
    visible={}
    if #records==0 then rows[#rows+1]=w_text("ub_gh_empty","No observed gear decisions yet.") end
    for rank=first,last do
        local row=records[#records-rank+1];local id="ub_gh_item_"..rank
        visible[id]=row
        rows[#rows+1]=w_button(id,(row.outcome or "Unknown").." · "..(row.name or "Item").." · "..(row.category or "").." · "..(row.rule or ""),{bold=selected==row})
    end
    if pages>1 then rows[#rows+1]=w_pager("ub_gh",page,pages) end
    if selected then
        rows[#rows+1]=w_text("ub_gh_selected",selected.message or selected.name or "")
        for i,line in ipairs(selected.explanation or {}) do rows[#rows+1]=w_text("ub_gh_detail_"..i,line) end
    end
    return rows
end
end
