do
local ps=ilt_commands.packsorter
function ps.reset_editor()
    ps.editor={slot="0",index=0,kind=ps.types[1],pattern="",name="",target="",status="",names={},page=1}
    ps.was_visible=nil
end
ps.reset_editor()
local function slot(ed)
    return ed.profile and ed.profile.PackSlots[ed.slot]
end
local function clear_rule(ed)
    ed.index,ed.kind,ed.pattern=0,ps.types[1],""
end
function ps.opened(name,profile)
    local ed=ps.editor
    ed.name,ed.target,ed.profile=name,name,deep_copy(profile)
    ed.profile.Name=name
    local slots={}
    for n,v in pairs(ed.profile.PackSlots) do slots[tostring(n)]=v end
    ed.profile.PackSlots=slots
    ed.saved,ed.dirty,ed.page=deep_copy(ed.profile),false,1
    ed.status="Loaded "..name
    clear_rule(ed)
end
function ps.ensure_editor(s,out)
    local ed=ps.editor
    if not ed.started and not ps.job then
        ed.started=true
        ps.command("edit",opt("PackSorter.ActiveProfile"),s,out)
    end
end
local function select_rule(ed,i)
    local r=slot(ed).Rules[i]
    ed.index,ed.pattern=i,r.Pattern
    ed.kind=type(r.MatchType)=="number" and ps.types[r.MatchType+1] or r.MatchType
    ed.page=math.floor((i-1)/5)+1
end
function ps.event(e,s,out)
    local ed=ps.editor
    if ps.job or not starts_with(e.id or "","ub_ps_") then return end
    local id=e.id
    if e.type=="change" then
        if id=="ub_ps_name" or id=="ub_ps_files" then ed.target=e.value
        elseif id=="ub_ps_slot" then ed.slot=e.value ed.page=1 clear_rule(ed)
        elseif id=="ub_ps_kind" then ed.kind=e.value
        elseif id=="ub_ps_pattern" then ed.pattern=e.value
        elseif id=="ub_ps_label" and ed.profile then
            local row=slot(ed) or {Rules={}}
            ed.profile.PackSlots[ed.slot]=row
            row.Name=e.value
            ed.dirty=true
        end
        return
    end
    if e.type~="click" then return end
    if id=="ub_ps_list" then ps.command("editlist","",s,out) return end
    if id=="ub_ps_open" then
        if ed.dirty then ed.status="Save or discard current edits before opening a profile" return end
        ps.command("edit",ed.target,s,out) return
    end
    if not ed.profile then return end
    if id=="ub_ps_discard" then ps.opened(ed.name,ed.saved) ed.status="Edits discarded" return end
    if id=="ub_ps_save" then ps.save_editor(s,out) return end
    if id=="ub_ps_preview" or id=="ub_ps_sort" then
        if ed.dirty then ed.status="Save the profile before sorting or previewing" return end
        ps.command(id=="ub_ps_sort" and "packsort" or "packsortpreview",ed.name,s,out) return
    end
    local row=slot(ed)
    local rules=row and row.Rules or {}
    if id=="ub_ps_newrule" then clear_rule(ed)
    elseif id=="ub_ps_previous" then ed.page=math.max(1,ed.page-1)
    elseif id=="ub_ps_next" then ed.page=ed.page+1
    elseif id=="ub_ps_apply" then
        if ed.pattern=="" then ed.status="Enter a rule pattern" return end
        if ed.kind=="NameRegex" and (not tryregextest or tryregextest("","(?i)"..ed.pattern)==nil) then ed.status="Invalid rule regex" return end
        local kind
        for i,v in ipairs(ps.types) do if v==ed.kind then kind=i-1 end end
        if not kind then return end
        if not row then row={Name="",Rules=rules} ed.profile.PackSlots[ed.slot]=row end
        local i=ed.index>0 and ed.index or #rules+1
        rules[i]={MatchType=kind,Pattern=ed.pattern}
        ed.dirty=true
        select_rule(ed,i)
    elseif id=="ub_ps_remove" and ed.index>0 then
        table.remove(rules,ed.index)
        clear_rule(ed)
        ed.dirty=true
    elseif (id=="ub_ps_up" or id=="ub_ps_down") and ed.index>0 then
        local i=ed.index+(id=="ub_ps_up" and -1 or 1)
        if rules[i] then rules[i],rules[ed.index]=rules[ed.index],rules[i] select_rule(ed,i) ed.dirty=true end
    else
        for i in ipairs(rules) do if id=="ub_ps_rule_"..i then select_rule(ed,i) return end end
    end
end
function ps.page(s)
    local ed=ps.editor
    local fields={{id="ub_ps_name",type="input",text="Profile name",value=ed.target},
        w_row("ub_ps_profile_buttons",{w_button("ub_ps_open","Open or create"),w_button("ub_ps_list","List profiles")})}
    if #ed.names>0 then fields[#fields+1]={id="ub_ps_files",type="select",text="Available profiles",value=ed.target,options=ed.names} end
    fields[#fields+1]=w_text("ub_ps_status",ps.job and "Working…" or (ed.status..(ed.dirty and " • Unsaved changes" or "")))
    if not ed.profile then return fields end
    local row=slot(ed)
    fields[#fields+1]={id="ub_ps_slot",type="select",text="Side pack slot",value=ed.slot,options={"0","1","2","3","4","5","6","7"}}
    local inventory={}
    for _,item in ipairs(s.inventory or {}) do inventory[item.id]=item end
    local side=0
    for _,bag in ipairs(s.packs or {}) do
        local item=inventory[bag.id]
        if item and item.object_class~=38 then
            if tostring(side)==ed.slot then
                fields[#fields+1]=w_text("ub_ps_bag",(item.name or "Side pack").." ("..tostring(bag.free or 0).." free)")
                break
            end
            side=side+1
        end
    end
    fields[#fields+1]={id="ub_ps_label",type="input",text="Slot name",value=row and row.Name or ""}
    local rules=row and row.Rules or {}
    local first,last,pages
    first,last,pages,ed.page=w_page_bounds(#rules,ed.page,5)
    for i=first,last do
        local r=rules[i]
        local kind=type(r.MatchType)=="number" and ps.types[r.MatchType+1] or r.MatchType
        fields[#fields+1]=w_button("ub_ps_rule_"..i,(ed.index==i and "> " or "")..i..". "..tostring(kind)..": "..r.Pattern)
    end
    if pages>1 then fields[#fields+1]=w_row("ub_ps_paging",{w_button("ub_ps_previous","Previous"),w_label("ub_ps_position",ed.page.."/"..pages),w_button("ub_ps_next","Next")}) end
    fields[#fields+1]={id="ub_ps_kind",type="select",text="Rule type",value=ed.kind,options=ps.types}
    fields[#fields+1]={id="ub_ps_pattern",type="input",text="Pattern",value=ed.pattern}
    fields[#fields+1]=w_row("ub_ps_edit",{w_button("ub_ps_apply",ed.index>0 and "Update" or "Add"),w_button("ub_ps_newrule","New rule"),
        w_button("ub_ps_up","Move up"),w_button("ub_ps_down","Move down"),w_button("ub_ps_remove","Remove")})
    fields[#fields+1]=w_setting_check("PackSorter.AutoCramAfterSort","AutoCram after sorting")
    fields[#fields+1]=w_row("ub_ps_actions",{w_button("ub_ps_save","Save profile"),w_button("ub_ps_discard","Discard edits"),
        w_button("ub_ps_preview","Preview"),w_button("ub_ps_sort","Sort")})
    return fields
end
end
