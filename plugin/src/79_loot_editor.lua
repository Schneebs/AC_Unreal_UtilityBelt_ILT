do
-- Retail Leaftide LootProps.All, in property ID order.
local properties={
    {9031,"Split Arrow Count","int_properties"},
    {9060,"Weapon Grade","int_properties"},
    {9061,"Weapon Tier","int_properties"},
    {50109,"Gear Tier","int_properties"},
    {51100,"Rare","int_properties"},
    {51101,"Rare Found In Tier","int_properties"},
    {58019,"Max Health","int_properties"},
    {58025,"Armor Level","int_properties"},
    {58028,"Damage Rating","int_properties"},
    {58029,"Crit Damage Rating","int_properties"},
    {58031,"Healing Boost","int_properties"},
    {58032,"Spell Duration","int_properties"},
    {58033,"Crit Chance","int_properties"},
    {58041,"Fortify Vitals","int_properties"},
    {58042,"Battle Mending","int_properties"},
    {58043,"All Attributes","int_properties"},
    {58044,"Pct HP Damage","int_properties"},
    {58045,"Cheat Death","int_properties"},
    {58046,"Regeneration","int_properties"},
    {58047,"Max Health Pct","int_properties"},
    {58048,"Life on Hit","int_properties"},
    {58049,"Reinforced","int_properties"},
    {58050,"Damage Resist","int_properties"},
    {58051,"Crit Damage Resist","int_properties"},
    {58052,"Crit Resist","int_properties"},
    {58053,"Nether Resist","int_properties"},
    {58054,"Cast on Strike","int_properties"},
    {58111,"Biting Strike","float_properties"},
    {58112,"Armor Rend","float_properties"},
    {58113,"Rend Power","float_properties"},
    {58114,"Slayer","float_properties"},
    {58115,"Shield Cleave","float_properties"},
    {58116,"Crushing Blow","float_properties"},
    {58117,"Proc Arc Damage","float_properties"},
    {58118,"Proc Ring Damage","float_properties"},
    {58119,"Spell Armor Rend","float_properties"},
    {58519,"Max Health Grade","int_properties"},
    {58525,"Armor Level Grade","int_properties"},
    {58528,"Damage Rating Grade","int_properties"},
    {58529,"Crit Damage Rating Grade","int_properties"},
    {58531,"Healing Boost Grade","int_properties"},
    {58532,"Spell Duration Grade","int_properties"},
    {58533,"Crit Chance Grade","int_properties"},
    {58541,"Fortify Vitals Grade","int_properties"},
    {58543,"All Attributes Grade","int_properties"},
    {58544,"Pct HP Damage Grade","int_properties"},
    {58546,"Regeneration Grade","int_properties"},
    {58547,"Max Health Pct Grade","int_properties"},
    {58548,"Life on Hit Grade","int_properties"},
    {58550,"Damage Resist Grade","int_properties"},
    {58551,"Crit Damage Resist Grade","int_properties"},
    {58552,"Crit Resist Grade","int_properties"},
    {58553,"Nether Resist Grade","int_properties"},
    {58554,"Cast on Strike Grade","int_properties"},
    {58611,"Biting Strike Grade","int_properties"},
    {58612,"Armor Rend Grade","int_properties"},
    {58613,"Rend Power Grade","int_properties"},
    {58614,"Slayer Grade","int_properties"},
    {58615,"Shield Cleave Grade","int_properties"},
    {58616,"Crushing Blow Grade","int_properties"},
    {58617,"Proc Arc Damage Grade","int_properties"},
    {58618,"Proc Ring Damage Grade","int_properties"},
    {58619,"Spell Armor Rend Grade","int_properties"},
    {58900,"Gear Grade","int_properties"},
    {58901,"Properties Used","int_properties"},
    {58902,"Properties Limit","int_properties"},
    {58903,"All Creatures Slayer","int_properties"},
    {58999,"Loot Props Version","int_properties"},
}
function ilt_commands.loot_editor(args,s,requests)
    if not leaftide_active(s.server) then chat_line("Loot Editor requires Infinite Leaftide (or ForceLeaftideFeatures).") return end
    local verb=string.lower(trim(args))
    if verb=="" or verb=="show" or verb=="build" or verb=="status" then
        requests[#requests+1]={id="ub_loot_editor",service="window",operation=verb=="status" and "loot_editor_status" or "loot_editor_open"}
    elseif verb=="restore" then chat_line("Open and load the profile you want in the Loot Editor.")
    elseif verb=="props" then
        local id=s.selected
        if not id or id==0 then chat_line("Select an item first.") return end
        local row=s.selection
        if not row or row.id~=id then row=ilt_commands.tracked_target(s, id) end
        if not row then
            for _,field in ipairs({"inventory","contents","objects"}) do
                for _,entry in ipairs(s[field] or {}) do if entry.id==id then row=entry break end end
                if row then break end
            end
        end
        if not row or not row.identified then chat_line("Appraise the selected item first.") return end
        local lines={}
        for _,property in ipairs(properties) do
            local value=(row[property[3]] or {})[tostring(property[1])]
            if type(value)=="number" then
                if property[3]=="float_properties" then value=math.floor(value*10000+0.5)/10000 end
                lines[#lines+1]=property[2].." ("..property[1]..") = "..tostring(value)
            end
        end
        if #lines==0 then chat_line((row.name or "Item")..": no loot properties sent.")
        else table.insert(lines,1,(row.name or "Item")..":");chat_lines_packed(lines,"; ") end
    else chat_line("Usage: /ub loot [show|build|restore|status|props]") end
end
function ilt_commands.loot_editor_results(s)
    for _,e in ipairs(s.events or {}) do
        if e.type=="result" and e.id=="ub_loot_editor" then
            if not e.ok then chat_line(e.error or "Loot Editor unavailable")
            elseif e.profile then chat_line("Loot Editor: "..e.profile.." | "..(e.open and "open" or "closed")) end
        end
    end
end
end
