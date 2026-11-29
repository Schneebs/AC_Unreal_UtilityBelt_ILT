do
local sm={serial=0}
ilt_commands.spell_manager=sm
local function spell_csv(ids)
    -- The host supplies JSON numbers as Lua floats; retail saves decimal integers.
    local parts={}
    for i,id in ipairs(ids) do parts[i]=string.format("%d",id) end
    return table.concat(parts,",")
end
local function selected_tabs(suffix)
    local out,seen={},{}
    if suffix=="" then suffix="12345678" end
    if #suffix>8 then return end
    for i=1,#suffix do
        local n=tonumber(string.sub(suffix,i,i))
        if not n or n<1 or n>8 then return end
        if not seen[n] then seen[n]=true;out[#out+1]=n end
    end
    return out
end
local function saved_records(text)
    local records={}
    local pos=1
    while pos<=#text do
        local end_at=string.findplain(string.sub(text,pos),";")
        if not end_at then break end
        local part=string.sub(text,pos,pos+end_at-2)
        local idx=tonumber(string.sub(part,1,1))
        if idx and idx>=1 and idx<=8 and string.sub(part,2,2)==":" then records[idx]=part..";" end
        pos=pos+end_at
    end
    return records
end
local function context(s)
    local known={}
    for _,n in ipairs(s.known_spells or {}) do known[n]=true end
    local inventory={}
    for _,item in ipairs(s.inventory or {}) do
        local name=string.lower(item.name or "")
        inventory[name]=(inventory[name] or 0)+math.max(1,item.count or item.stack or 1)
    end
    local char=s.char_ints or {}
    local bonus=(char["326"]==1 and 5 or 0)+(char["302"]==1 and 10 or 0)
    return {known=known,inventory=inventory,bonus=bonus,best={}}
end
local function candidates(id,s,ctx,listing)
    local known,inventory,bonus=ctx.known,ctx.inventory,ctx.bonus
    local modifier=opt("SpellManager.DifficultyModifier") or 0
    local rows,best={},nil
    for _,n in ipairs(datcomparablespells(id)) do
        local data=datspelldata(n)
        if data then
            local skill=(s.skills or {})[quests.cast_school[data.School]]
            local effective=skill and (skill.current or 0)+bonus
            local power=data.Difficulty or 0
            local needed=datspellscarabs and datspellscarabs(n)
            local comps=needed~=nil
            for name,count in pairs(needed or {}) do if (inventory[string.lower(name)] or 0)<count then comps=false end end
            if listing then
                local margin=s.ucm_spell_margins or {}
            local flags=(effective and power+modifier<effective and "S" or "s")..(comps and "C" or "c")
                ..(effective and margin.buff and effective>=power+margin.buff and "B" or "b")
                ..(effective and margin.hunt and effective>=power+margin.hunt and "H" or "h")..(known[n] and "K" or "k")
                rows[#rows+1]=string.format("%d - %s - %s",n,flags,data.Name)
            end
            if known[n] and effective and power+(opt("SpellManager.IgnoreSkill") and 0 or modifier)<effective
                and (comps or opt("SpellManager.IgnoreComps")) then best=n end
        end
    end
    return rows,best
end
local function decimal_spell_id(text)
    text=trim(text or "")
    if string.sub(text,1,1)=="+" then text=string.sub(text,2) end
    if text=="" then return end
    for i=1,#text do
        local char=string.byte(text,i)
        if char<48 or char>57 then return end
    end
    local id=tonumber(text)
    if id and id>=1 and id<=2147483647 then return id end
end
local function from_csv(text)
    local ids={}
    for _,token in ipairs(split_commas(text)) do
        local n=decimal_spell_id(token)
        if n then ids[#ids+1]=n end
    end
    return ids
end
local function replace_plan(job,bars,profiles,s)
    local expected,desired,working={},{},{}
    local cache=job.ranks or {}
    local function append(out,ids)
        local seen={}
        for _,n in ipairs(out) do seen[n]=true end
        for _,n in ipairs(ids) do
            local use=n
            if opt("SpellManager.LoadBest") then
                use=cache[n] or n
            end
            if not seen[use] then seen[use]=true;out[#out+1]=use end
        end
        return out
    end
    local function touch(tab)
        if not working[tab] then
            local values=bars[tostring(tab)]
            if type(values)~="table" then return end
            expected[tostring(tab)]=spell_csv(values)
            working[tab]={}
            for _,id in ipairs(values) do working[tab][#working[tab]+1]=id end
        end
        return working[tab]
    end
    if not datcomparablespells and opt("SpellManager.LoadBest") then return nil,"Comparable spell data unavailable" end
    local records=saved_records(profiles[job.name] or "")
    if job.action=="load" and profiles[job.name]==nil then return nil,"No saved tab named "..job.name end
    local destinations
    if job.action=="swap" or job.action=="move" then
        destinations=selected_tabs(job.name)
        if not destinations then return nil,"Specify destination spell tabs 1–8" end
    end
    for i,tab in ipairs(job.tabs) do
        if destinations and not destinations[i] then break end
        local prior=touch(tab)
        if not prior then return nil,"Incomplete spell tab response" end
        if job.action=="import" then append(prior,from_csv(job.name))
        elseif job.action=="load" then
            local record=records[tab]
            if record and #record>3 then working[tab]=append({},from_csv(string.sub(record,3,-2)))
            elseif not opt("SpellManager.IgnoreMissingTabs") then working[tab]={} end
        else
            local dest=destinations[i]
            local old=touch(dest)
            if not old then return nil,"Incomplete spell tab response" end
            if tab~=dest then
                working[dest]=append({},prior)
                working[tab]=job.action=="swap" and append({},old) or {}
            end
        end
    end
    for tab,ids in pairs(working) do desired[tostring(tab)]=spell_csv(ids) end
    return expected,desired
end

local function plan_and_submit(job,s,requests)
    if opt("SpellManager.LoadBest") and datcomparablespells then
        if not job.ranks then
            job.ranks,job.todo={},{}
            local seen={}
            local function collect(ids)
                for _,n in ipairs(ids or {}) do if not seen[n] then seen[n]=true;job.todo[#job.todo+1]=n end end
            end
            if job.action=="import" then collect(from_csv(job.name))
            elseif job.action=="load" then
                local records=saved_records(job.profiles[job.name] or "")
                for _,tab in ipairs(job.tabs) do collect(from_csv(string.sub(records[tab] or "",3,-2))) end
            else
                for _,tabs in ipairs({job.tabs,selected_tabs(job.name) or {}}) do
                    for _,tab in ipairs(tabs) do collect(job.bars[tostring(tab)]) end
                end
            end
            job.cursor,job.context=1,context(s)
        end
        local work=0
        while job.cursor<=#job.todo and work<12 and workavailable() do
            local id=job.todo[job.cursor]
            local _,best=candidates(id,s,job.context)
            job.ranks[id]=best or id
            job.cursor,work=job.cursor+1,work+1
        end
        if job.cursor<=#job.todo then return end
    end
    local expected,desired=replace_plan(job,job.bars,job.profiles,s)
    job.bars,job.context,job.profiles,job.todo,job.ranks=nil,nil,nil,nil,nil
    if not expected then sm.pending=nil;chat_line(desired) return end
    job.submitted=true
    job.id=job.id.."_replace"
    job.deadline=(s.time or 0)+10
    requests[#requests+1]={service="spell_tabs",operation="replace",id=job.id,expected=expected,desired=desired}
end
function sm.command(text,s,requests)
    local words=split_words(trim(text),2)
    local token=string.lower(words[1] or "")
    local action
    for _,verb in ipairs({"export","save","clear","load","import","swap","move","list"}) do
        if starts_with(token,verb) then action=verb break end
    end
    local tabs=action and selected_tabs(string.sub(token,#action+1))
    if not tabs then chat_line("Usage: /ub spell export|save|clear|load|import|move|swap[tabs] or list <spell ID>") return end
    if action=="list" then
        local n=decimal_spell_id(words[2])
        if not n or words[3] then chat_line("/ub spell list <spellID>") return end
        if not datcomparablespells then chat_line("Comparable spell data unavailable") return end
        local rows,best=candidates(n,s,context(s),true)
        chat_line("Similar to "..n.." ("..#rows.."):")
        chat_lines_packed(rows," | ")
        chat_line(best and ("Best castable version is: "..best.." - "..datspelldata(best).Name) or "No castable version.")
        return
    end
    if sm.pending then chat_line("A spell tab request is pending") return end
    sm.serial=sm.serial+1
    local job={id="ub_spellbars_"..sm.serial,tabs=tabs,action=action,name=words[2] or "Default",
        player=s.player,server=s.server,owner=s.character_name,deadline=(s.time or 0)+10}
    sm.pending=job
    requests[#requests+1]={service="spell_tabs",operation="read",id=job.id}
end
function sm.tick(s,requests)
    local job=sm.pending
    if not job then return end
    if job.player~=s.player or job.server~=s.server or job.owner~=s.character_name then sm.pending=nil return end
    if job.bars then plan_and_submit(job,s,requests) return end
    for _,e in ipairs(s.events or {}) do
        if e.type=="result" and e.id==job.id then
            sm.pending=nil
            if job.submitted then
                chat_line(e.ok and (job.action=="clear" and "Spell tabs cleared" or "Spell tabs updated") or (e.error or "Spell tab changes were refused"))
                return
            end
            if not e.ok or type(e.tabs)~="table" then chat_line(e.error or "Spell tabs unavailable") return end
            local profiles=opt("SpellManager.Tabs") or {}
            if job.action=="load" or job.action=="import" or job.action=="swap" or job.action=="move" then
                job.bars,job.profiles=e.tabs,profiles
                sm.pending=job
                plan_and_submit(job,s,requests)
                return
            end
            local records=saved_records(profiles[job.name] or "")
            for _,tab in ipairs(job.tabs) do
                local ids=e.tabs[tostring(tab)]
                if type(ids)~="table" then chat_line("Incomplete spell tab response") return end
                records[tab]=tab..":"..spell_csv(ids)..";"
                if job.action=="export" then chat_line("SpellTab "..tab..": "..records[tab]) end
            end
            if job.action=="clear" then
                local expected={}
                for _,tab in ipairs(job.tabs) do expected[tostring(tab)]=spell_csv(e.tabs[tostring(tab)]) end
                job.id=job.id.."_clear"
                job.submitted=true
                sm.pending=job
                requests[#requests+1]={service="spell_tabs",operation="clear",id=job.id,expected=expected}
            elseif job.action=="save" then
                local ordered={}
                for tab=1,8 do if records[tab] then ordered[#ordered+1]=records[tab] end end
                local next_profiles={}
                for name,value in pairs(profiles) do next_profiles[name]=value end
                next_profiles[job.name]=table.concat(ordered)
                opt_set("SpellManager.Tabs",next_profiles)
                chat_line("Saved spell tabs to "..job.name..": "..next_profiles[job.name])
            end
            return
        end
    end
    if (s.time or 0)>=job.deadline then sm.pending=nil;chat_line("Spell tab request timed out") end
end
end
