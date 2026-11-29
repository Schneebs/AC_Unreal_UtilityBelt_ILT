-- Retail AutoSalvage scans possessions against the first matching active loot rule.
-- Partial salvage bags belong to UCM's separate combine operation.
do
local salvage={serial=0}
ilt_commands.autosalvage=salvage
local materials={"Ceramic", "Porcelain", "Cloth", "Linen", "Satin", "Silk", "Velvet", "Wool", "Gem", "Agate", "Amber", "Amethyst", "Aquamarine", "Azurite", "Black Garnet", "Black Opal", "Bloodstone", "Carnelian", "Citrine", "Diamond", "Emerald", "Fire Opal", "Green Garnet", "Green Jade", "Hematite", "Imperial Topaz", "Jet", "Lapis Lazuli", "Lavender Jade", "Malachite", "Moonstone", "Onyx", "Opal", "Peridot", "Red Garnet", "Red Jade", "Rose Quartz", "Ruby", "Sapphire", "Smokey Quartz", "Sunstone", "Tiger Eye", "Tourmaline", "Turquoise", "White Jade", "White Quartz", "White Sapphire", "Yellow Garnet", "Yellow Topaz", "Zircon", "Ivory", "Leather", "Armoredillo Hide", "Gromnie Hide", "Reed Shark Hide", "Metal", "Brass", "Bronze", "Copper", "Gold", "Iron", "Pyreal", "Silver", "Steel", "Stone", "Alabaster", "Granite", "Marble", "Obsidian", "Sandstone", "Serpentine", "Wood", "Ebony", "Mahogany", "Oak", "Pine", "Teak"}
local invalid={[3]=true,[9]=true,[56]=true,[65]=true,[72]=true}
local function eligible(item,player,main)
    local m=item.material or 0
    if m<1 or m>77 or invalid[m] or item.equipped or item.retained or item.attuned
        or item.resource_available==false or item.salvage_tool_available or item.type==1073741824
        or item.object_class==39 or item.object_class==40 or item.object_class==10 or item.object_class==38
        or main and item.container~=player then return false end
    local ints,strings=item.int_properties or {},item.string_properties or {}
    return not item.gear_baseline and (ints["114"] or 0)<=1 and (ints["171"] or 0)==0
        and (ints["179"] or 0)<=1 and (strings["7"] or "")=="" and (strings["8"] or "")==""
end
local function request(j,s,requests)
    salvage.serial=salvage.serial+1
    j.id="ub_salvage_"..salvage.serial
    j.deadline=(s.time or 0)+30
    requests[#requests+1]={id=j.id,service="import",operation="active_loot_rules",offset=j.offset,revision=j.revision}
end
local function review(rest,s)
    local plan=salvage.plan
    if not plan then chat_line("Run /ub autosalvage for a fresh preview.") return end
    if s.inventory_revision~=plan.inventory or s.appraisal_revision~=plan.appraisal then
        chat_line("Inventory has changed. Run /ub autosalvage to refresh the preview.") return
    end
    local words=split_words(rest)
    local grouped=words[1]=="groups"
    local list=grouped and plan.groups or plan.rows
    local pages=math.max(1,math.ceil(#list/6))
    local page=tonumber(words[2]) or 1
    if page%1~=0 or page<1 or page>pages then chat_line("Choose a preview page from 1 to "..pages..".") return end
    chat_line("AutoSalvage "..words[1].." "..page.."/"..pages)
    for i=(page-1)*6+1,math.min(page*6,#list) do
        local r=list[i]
        local summary=materials[r.material]..", workmanship "..tostring(r.work)
        if grouped then chat_line(summary.." — "..r.count.." items")
        else chat_line(string.format("%s [%08X] — %s, %s",r.name,r.id,summary,r.rule)) end
    end
end
function salvage.debug(s)
    local total,main,eligibleCount=0,0,0
    local mainOnly=opt("AutoSalvage.OnlyFromMainPack")
    for _,item in ipairs(s.inventory or {}) do
        total=total+1
        if item.container==s.player then main=main+1 end
        if eligible(item,s.player,mainOnly) then eligibleCount=eligibleCount+1 end
    end
    chat_line(string.format("AutoSalvage inventory contains %d items, %d in the main pack and %d candidates before loot rules. Main pack only is %s.",
        total,main,eligibleCount,tostring(mainOnly)))
end
-- An explicit preview requests only possible salvage candidates, independently
-- of the Assessor's background inventory option. Shared sends satisfy both jobs.
function salvage.appraisal_target(s,now,recent)
    local job=salvage.job
    if not job or not job.waiting or s.is_portaling then return end
    for _,item in ipairs(s.inventory or {}) do
        local row=job.waiting[item.id]
        if row and not item.identified then
            if recent[item.id] and now-recent[item.id]<15 then row.sent=recent[item.id]
            elseif not row.sent then return item.id end
        end
    end
end
function salvage.appraisal_sent(id,stamp)
    local job=salvage.job
    if job and job.waiting and job.waiting[id] then job.waiting[id].sent=stamp end
end
function salvage.command(rest,s,requests)
    local words=split_words(rest)
    if words[1]=="list" or words[1]=="groups" then review(rest,s) return end
    if rest=="force" then chat_line("The companion can preview salvage. UCM handles item consumption.") return end
    if rest~="" then chat_line("Usage: /ub autosalvage [list [page]|groups [page]]") return end
    if salvage.job then chat_line("AutoSalvage is already running.") return end
    if (s.container or 0)~=0 then chat_line("Close the open container before starting AutoSalvage.") return end
    if not s.inventory then chat_line("Inventory unavailable") return end
    local j={offset=0,rules={},index=1,rule=1,state={},rows={},unknown=0,main=opt("AutoSalvage.OnlyFromMainPack")}
    salvage.job,salvage.plan=j,nil
    request(j,s,requests)
end
function salvage.tick(s,requests)
    local j=salvage.job
    if not j then return end
    local function stop(message) salvage.job=nil chat_line(message) end
    if j.id then
        local reply
        for _,e in ipairs(s.events or {}) do if e.type=="result" and e.id==j.id then reply=e break end end
        if not reply then
            if (s.time or 0)>=j.deadline then stop("Active loot profile request timed out.") end
            return
        end
        local d=reply.data
        if not reply.ok or not d or type(d.loot_rules)~="table" or d.offset~=j.offset or type(d.revision)~="string"
            or type(d.total)~="number" or d.total>8192 or j.revision and j.revision~=d.revision
            or j.offset+#d.loot_rules>d.total or #d.loot_rules==0 and j.offset<d.total then
            stop("AutoSalvage could not read a complete active loot profile. "..tostring(reply.error or "")) return
        end
        for _,rule in ipairs(d.loot_rules) do j.rules[#j.rules+1]=rule end
        j.offset,j.revision,j.id=j.offset+#d.loot_rules,d.revision,nil
        if j.offset<d.total then request(j,s,requests) return end
        j.waiting={}
        j.assess_until=(s.time or 0)+math.min(1200,30+#(s.inventory or {}))
        for _,item in ipairs(s.inventory or {}) do
            if #j.rules>0 and item.id and item.id~=0 and not item.identified and eligible(item,s.player,j.main)
                and ilt_commands.assessor_class_allowed(item.object_class) then
                j.waiting[item.id]={receipt=item.appraisal_received_at or 0}
            end
        end
        j.inventory=s.inventory_revision
    end
    if j.waiting then
        if not s.inventory or s.inventory_revision~=j.inventory then stop("Inventory changed during the preview. Run /ub autosalvage again.") return end
        local now=s.time or 0
        for _,item in ipairs(s.inventory) do
            local row=j.waiting[item.id]
            if row and (item.identified or (item.appraisal_received_at or 0)>row.receipt or row.sent and now-row.sent>=15) then
                j.waiting[item.id]=nil
            end
        end
        if next(j.waiting) and now<j.assess_until then return end
        j.waiting=nil
        j.appraisal=s.appraisal_revision
    end
    if not s.inventory or s.inventory_revision~=j.inventory or s.appraisal_revision~=j.appraisal then
        stop("Inventory changed during the preview. Run /ub autosalvage again.") return
    end
    while j.index<=#s.inventory and workavailable() do
        local item=s.inventory[j.index]
        local rule=j.rules[j.rule]
        if rule and eligible(item,s.player,j.main) then
            if not item.identified then j.unknown=j.unknown+1
            else
                local matched=false
                if rule.enabled~=false then matched=lootmatch(rule,item,s,j.state) end
                if matched=="pending" then return end
                if matched==nil then j.unknown=j.unknown+1
                elseif not matched then
                    j.rule,j.state=j.rule+1,{}
                    goto next_rule
                elseif rule.action=="salvage" then
                    local work=item.workmanship or (item.int_properties or {})["105"]
                    if type(work)=="number" and work>0 then
                        j.rows[#j.rows+1]={id=item.id,name=item.name,material=item.material,work=work,rule=rule.label or ("Rule "..j.rule)}
                    else j.unknown=j.unknown+1 end
                end
            end
        end
        j.index,j.rule,j.state=j.index+1,1,{}
        ::next_rule::
    end
    if j.index<=#s.inventory then return end
    table.sort(j.rows,function(a,b)
        if a.material~=b.material then return a.material<b.material end
        if a.work~=b.work then return a.work<b.work end
        return a.id<b.id
    end)
    local groups={}
    for _,r in ipairs(j.rows) do
        local last=groups[#groups]
        if last and last.material==r.material and last.work==r.work then last.count=last.count+1
        else groups[#groups+1]={material=r.material,work=r.work,count=1} end
    end
    salvage.plan={rows=j.rows,groups=groups,inventory=j.inventory,appraisal=j.appraisal}
    stop(string.format("AutoSalvage preview found %d items in %d material/workmanship groups. %d need appraisal or rule data. Use /ub autosalvage list or groups.",#j.rows,#groups,j.unknown)
        ..(ilt_commands.inventory_truncated(s) and " Inventory snapshot limit reached." or ""))
    if opt("AutoSalvage.Think") and s.character_name and s.character_name~="" then
        game.sends[#game.sends+1]={recipient=s.character_name,text="AutoSalvage: complete."}
    end
end
end
