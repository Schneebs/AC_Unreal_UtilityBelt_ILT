do
local ps={serial=0}
ilt_commands.packsorter=ps
local types={"NameContains","NameEquals","NameRegex","ObjectClass","VTankRule"}
local classes={}
for i,name in ipairs({"Unknown","MeleeWeapon","Armor","Clothing","Jewelry","Monster","Food","Money","Misc","MissileWeapon","Container","Gem","SpellComponent","Key","Portal","TradeNote","ManaStone","Plant","BaseCooking","BaseAlchemy","BaseFletching","CraftedCooking","CraftedAlchemy","CraftedFletching","Player","Vendor","Door","Corpse","Lifestone","HealingKit","Lockpick","WandStaffOrb","Bundle","Book","Journal","Sign","Housing","Npc","Foci","Salvage","Ust","Services","Scroll","CombatPet"}) do classes[name]=i-1 end

local function defaults(name)
    return {Name=name,PackSlots={["0"]={Name="Arrows",Rules={{MatchType=0,Pattern="Arrow"},{MatchType=0,Pattern="Quarrel"}}},
        ["1"]={Name="Salvage",Rules={{MatchType=0,Pattern="Salvage"}}}}}
end
ps.types=types
local function finish(text)
    if ps.editor and ps.job and (ps.job.verb=="edit" or ps.job.verb=="editlist" or ps.job.verb=="editsave") then ps.editor.status=text end
    ps.job=nil
    chat_line(text)
end
local function request(j,s,out,stage,group,op,name,data)
    ps.serial=ps.serial+1
    j.stage,j.id,j.deadline=stage,"ub_packsort_"..ps.serial,(s.time or 0)+15
    out[#out+1]={service="profiles",operation=op,group=group,name=name,id=j.id,data=data}
end
function ps.command(verb,arg,s,out)
    if ps.job or ilt_commands.cram or ilt_commands.unstack then chat_line("Inventory job already running") return end
    local name=arg~="" and arg or opt("PackSorter.ActiveProfile")
    if (arg~="" and verb~="packsort" and verb~="packsortpreview" and verb~="edit") or not name or #name>64 or name=="" then chat_line("Invalid PackSorter profile name") return end
    for i=1,#name do
        local c=string.byte(name,i)
        if not (c>=48 and c<=57 or c>=65 and c<=90 or c>=97 and c<=122 or c==95) then chat_line("Invalid PackSorter profile name") return end
    end
    local j={name=name,verb=verb,player=s.player,world=s.world_name}
    ps.job=j
    request(j,s,out,"local_list","packsorter","list",name)
end
local function collect(profile)
    if type(profile)~="table" or type(profile.PackSlots)~="table" then return nil end
    local rows={}
    for key,slot in pairs(profile.PackSlots) do
        local n=tonumber(key)
        if not n or n<0 or n>7 or n~=math.floor(n) or type(slot)~="table" or type(slot.Rules)~="table" then return nil end
        for _,rule in ipairs(slot.Rules) do
            if type(rule)~="table" or type(rule.Pattern)~="string" then return nil end
            local kind=type(rule.MatchType)=="number" and types[rule.MatchType+1] or rule.MatchType
            rows[#rows+1]={slot=n,seq=#rows+1,kind=kind,pattern=rule.Pattern,label=slot.Name or ""}
        end
    end
    table.sort(rows,function(a,b) return a.slot<b.slot or a.slot==b.slot and a.seq<b.seq end)
    return rows
end
local function match(item,r,j)
    local n,p=string.lower(item.name or ""),r.pattern
    if r.kind=="NameContains" then return p=="" or string.contains(n,string.lower(p)) end
    if r.kind=="NameEquals" then return n==string.lower(p) end
    if r.kind=="NameRegex" then
        if not tryregextest then return nil end
        return tryregextest(item.name or "","(?i)"..p)==true
    end
    if r.kind=="ObjectClass" then return item.object_class==(classes[p] or tonumber(p)) end
    if r.kind=="VTankRule" then
        local label=j.labels and j.labels[item.id]
        if label==nil then return nil end
        return label==p
    end
    return false
end
local function inventory(s)
    local byid,bags,free={},{},{}
    for _,item in ipairs(s.inventory or {}) do byid[item.id]=item end
    for _,bag in ipairs(s.packs or {}) do
        local item=byid[bag.id]
        if not item then return nil end
        if item.object_class~=38 then bags[#bags+1]=bag.id free[bag.id]=bag.free or 0 end
    end
    return byid,bags,free
end
local function plan(j,s)
    if not s.player or not s.inventory or not s.packs or (s.trade and s.trade.partner) then finish("PackSorter needs a current inventory and a closed trade window") return end
    local byid,bags,free=inventory(s)
    if not byid then finish("Side pack information is incomplete") return end
    if #bags==0 then finish("No side packs found") return end
    j.moves,j.index,j.moved,j.unknown={},1,0,0
    for _,item in ipairs(s.inventory) do
        if item.container==s.player and not item.equipped and item.object_class~=38 and item.object_class~=10 and item.type~=512 and not free[item.id] then
            for _,r in ipairs(j.rules) do
                local matched=match(item,r,j)
                if matched==nil then j.unknown=j.unknown+1 break end
                if matched then
                    local dest=bags[r.slot+1]
                    if dest and free[dest]>0 then
                        j.moves[#j.moves+1]={id=item.id,bag=dest,slot=r.slot,wcid=item.wcid,name=item.name or ""}
                        free[dest]=free[dest]-1
                    end
                    break
                end
            end
        end
    end
    if j.unknown>0 then chat_line("PackSorter skipped "..j.unknown.." item(s) requiring unavailable rule evaluation") end
    if j.verb=="packsortpreview" then
        for _,row in ipairs(j.moves) do chat_line(row.name.." -> pack "..row.slot) end
        finish("PackSorter preview: "..#j.moves.." item(s)") return
    end
    if #j.moves==0 then finish("No items to sort") return end
    j.stage="move"
end
local function loot_page(j,s,out)
    ps.serial=ps.serial+1
    j.stage,j.id,j.deadline="loot","ub_packsort_"..ps.serial,(s.time or 0)+30
    out[#out+1]={id=j.id,service="import",operation="active_loot_rules",offset=#j.loot,revision=j.revision}
end
local function classify(j,s)
    if j.inventory~=s.inventory_revision or j.appraisal~=s.appraisal_revision then finish("PackSorter stopped: inventory changed during classification") return end
    local steps=0
    while steps<30 and workavailable() do
        local item=(s.inventory or {})[j.item]
        if not item then plan(j,s) return end
        local rule=j.loot[j.rule]
        if item.container~=s.player or item.equipped or not rule then
            j.labels[item.id]=false
        elseif rule.enabled~=false then
            local result=lootmatch(rule,item,s,j.state)
            if result=="pending" then return end
            if result==true then j.labels[item.id]=rule.label
            elseif result==false then
                j.rule,j.state=j.rule+1,{}
                goto next_rule
            end
        else
            j.rule,j.state=j.rule+1,{}
            goto next_rule
        end
        j.item,j.rule,j.state=j.item+1,1,{}
        ::next_rule::
        steps=steps+1
    end
end
local function loaded(j,profile,s,out)
    j.rules=collect(profile)
    if not j.rules then finish("Invalid PackSorter profile: "..j.name) return end
    if j.verb=="edit" then
        ps.opened(j.name,profile)
        ps.job=nil
        return
    end
    settings_put(settings.by_name["packsorter.activeprofile"],j.name)
    if j.verb=="packsortreload" then finish("Reloaded profile: "..j.name)
    elseif j.verb=="packsortshow" then
        chat_line("PackSorter Profile: "..j.name)
        for _,r in ipairs(j.rules) do chat_line("Pack Slot "..r.slot.." "..r.label..": "..tostring(r.kind).." = "..r.pattern) end
        finish(#j.rules.." sorting rule(s)")
    else
        for _,r in ipairs(j.rules) do
            if r.kind=="VTankRule" then
                j.loot,j.labels,j.item,j.rule,j.state={},{},1,1,{}
                j.inventory,j.appraisal=s.inventory_revision,s.appraisal_revision
                loot_page(j,s,out)
                return
            end
        end
        plan(j,s)
    end
end
local function imported(j,lists,s,out)
    local found
    for file,profile in pairs(lists) do
        if type(file)=="string" and string.lower(string.sub(file,-5))==".json" and not string.contains(file,"/") then
            local name=string.sub(file,1,-6)
            j.names[name]=true
            if string.lower(name)==string.lower(j.name) then found=profile end
        end
    end
    if j.verb=="packsortlist" or j.verb=="editlist" then
        local names={}
        for n in pairs(j.names) do names[#names+1]=n end
        table.sort(names)
        if j.verb=="editlist" then ps.editor.names=names ps.editor.status="Profiles refreshed" ps.job=nil return end
        for _,n in ipairs(names) do chat_line(n..(n==j.name and " (active)" or "")) end
        finish(#names.." PackSorter profile(s)") return
    end
    if found then loaded(j,found,s,out) return end
    if j.verb=="edit" then loaded(j,defaults(j.name),s,out) ps.editor.dirty=true ps.editor.status="New profile; save to keep it" return end
    j.generated=defaults(j.name)
    request(j,s,out,"save","packsorter","save",j.name,j.generated)
end
local function profile_step(j,s,out,e)
    if j.stage=="loot" then
        local d=e.data
        if not e.ok or type(d)~="table" or type(d.loot_rules)~="table" or d.offset~=#j.loot
            or type(d.total)~="number" or type(d.revision)~="string" or (j.revision and d.revision~=j.revision)
            or d.total>4096 or d.total<#j.loot+#d.loot_rules or (#d.loot_rules==0 and d.total>#j.loot) then
            finish("PackSorter could not read current VTank rules") return
        end
        for _,r in ipairs(d.loot_rules) do j.loot[#j.loot+1]=r end
        j.revision=d.revision
        if #j.loot<d.total then loot_page(j,s,out) else j.stage="classify" end
        return
    end
    if not e.ok then finish("PackSorter profile service: "..(e.error or "read failed")) return end
    if j.verb=="editsave" then
        settings_put(settings.by_name["packsorter.activeprofile"],j.name)
        ps.editor.dirty=false
        ps.editor.saved=deep_copy(ps.editor.profile)
        local exists=false
        for _,name in ipairs(ps.editor.names) do if name==j.name then exists=true end end
        if not exists then table.insert(ps.editor.names,j.name) table.sort(ps.editor.names) end
        finish("Saved PackSorter profile: "..j.name)
        return
    end
    if j.stage=="local_list" then
        j.names={}
        for _,n in ipairs(e.names or {}) do j.names[n]=true end
        if j.verb~="packsortlist" and j.verb~="editlist" and (e.exists or j.names[j.name]) then request(j,s,out,"read","packsorter","read",j.name)
        else request(j,s,out,"import_list","r_shared","list","packsorter") end
    elseif j.stage=="import_list" then
        local exists=e.exists
        if exists==nil then for _,n in ipairs(e.names or {}) do if n=="packsorter" then exists=true end end end
        if exists then request(j,s,out,"import_read","r_shared","read","packsorter") else imported(j,{},s,out) end
    elseif j.stage=="import_read" then
        if type(e.data)~="table" or type(e.data.ub_lists)~="table" then finish("Invalid imported PackSorter library") return end
        imported(j,e.data.ub_lists,s,out)
    else loaded(j,j.generated or e.data,s,out) end
end
function ps.save_editor(s,out)
    local ed=ps.editor
    if ps.job or not ed.profile then return end
    local j={name=ed.name,verb="editsave",player=s.player,world=s.world_name}
    ps.job=j
    request(j,s,out,"save","packsorter","save",ed.name,deep_copy(ed.profile))
end
function ps.tick(s,out)
    local j=ps.job
    if not j then return end
    if j.player~=s.player or j.world~=s.world_name then finish("PackSorter stopped: character changed") return end
    if j.stage=="classify" then classify(j,s) return end
    if j.stage~="move" then
        for _,e in ipairs(s.events or {}) do if e.type=="result" and e.id==j.id then profile_step(j,s,out,e) return end end
        if (s.time or 0)>=j.deadline then finish("PackSorter profile request timed out") end
        return
    end
    local byid,bags,free=inventory(s)
    if not byid or (s.trade and s.trade.partner) then finish("PackSorter stopped: inventory changed") return end
    local row=j.moves[j.index]
    local item=row and byid[row.id]
    if j.wait then
        if item and item.container==row.bag and item.wcid==row.wcid then
            j.wait,j.index,j.moved=nil,j.index+1,j.moved+1
        elseif (s.time or 0)>=j.wait or (s.error or "")~="" then finish("PackSorter stopped: move was not confirmed") end
        return
    end
    if not row then
        local msg="PackSorter complete: "..j.moved.." item(s) moved"
        ps.job=nil
        if j.moved>0 and opt("PackSorter.AutoCramAfterSort") and j.unknown==0 then
            local ids={}
            for _,v in ipairs(s.inventory or {}) do
                if v.container==s.player and not v.equipped and v.type~=512 and v.object_class~=38 and v.object_class~=10 and not free[v.id] then ids[#ids+1]=v.id end
            end
            if #ids>0 then ilt_commands.cram={ids=ids,index=1} end
        end
        if opt("PackSorter.ThinkOnComplete") and s.character_name then game_send("/tell "..s.character_name..", "..msg) else chat_line(msg) end
        return
    end
    if s.inventory_busy or #ilt_commands.actions>0 then return end
    if not item or item.equipped or item.container~=s.player or item.wcid~=row.wcid or bags[row.slot+1]~=row.bag then finish("PackSorter stopped: planned item or pack changed") return end
    if free[row.bag]<=0 then j.index=j.index+1 return end
    j.wait=(s.time or 0)+15
    ilt_commands.queue_inventory({action="move_item",item=row.id,container=row.bag,slot=0,merge=false})
end
end
