do
local d={}
ilt_commands.dispel=d
local function option(name) return opt("DispelTool."..name) end
local function set(name,value) opt_set("DispelTool."..name,value) end
local categories={"Vulnerability","Imperil","Weakness","Slowness","Bane"}
local beneficial={"invulnerability","invulnerable","protection","ward","armor","blessing","strength","coordination","endurance","quickness","focus","willpower","regeneration","mana renewal","stamina renewal","health renewal","arcanum","cantrap","enhancement","augmentation","weave of","shroud of","mantle of","cloak of","veil of","society","fellowship","loyalty","devotion"}
local specific={"belly of lead","gelidite's gift","inferno's gift","senescence","archer's gift","swordsman's gift","leaden feet","heart of ice","burning soul","withering"}
local function has(name,entries)
    for _,entry in ipairs(entries or {}) do
        local text=string.lower(trim(entry))
        if text~="" and string.contains(name,text) then return true end
    end
    return false
end
local function harmful(effect)
    local name=string.lower(effect.name or "")
    if effect.cooldown then return false end
    if has(name,option("DispelInclusions")) then return true end
    if has(name,beneficial) or has(name,option("DispelExclusions")) then return false end
    for _,category in ipairs(categories) do
        if string.contains(name,string.lower(category)) and not option("Dispel"..category) then return false end
    end
    local data=effect.id and datspelldata and datspelldata(effect.id)
    if data then return data.IsOffensive==1 or data.IsDebuff==1 end
    for _,known in ipairs(specific) do if name==known then return option("DispelILSpecific") end end
    local words=" "..name.." "
    for _,pattern in ipairs({"vulnerability","imperil","weakness","slowness","bane","exhaustion","mana burn","fester","curse of","blight of","burden of"}) do
        local pos=string.findplain(words,pattern)
        if pos then
            local function word(index)
                local c=string.byte(words,index) or 0
                return c>=97 and c<=122 or c>=48 and c<=57 or c==95
            end
            if not word(pos-1) and not word(pos+#pattern) then return true end
        end
    end
    return false
end
local function debuffs(s)
    local list={}
    for _,effect in ipairs(s.character_enchantments or {}) do
        if harmful(effect) then list[#list+1]=effect.name or tostring(effect.id) end
    end
    return list
end
function d.reset() d.last,d.verify,d.retry,d.first,d.attempt,d.status=nil,nil,nil,nil,0,"Ready" end
d.reset()
local function use(s,manual,count)
    if s.inventory_busy or #ilt_commands.actions>0 then return false end
    for _,item in ipairs(s.inventory or {}) do
        local name=string.lower(item.name or "")
        if item.id and has(name,{"rune"}) and has(name,{"dispel"}) and not item.equipped then
            ilt_commands.queue_inventory({action="use_item",item=item.id})
            d.attempt=(d.attempt or 0)+1
            d.last=s.time or 0
            d.verify={at=d.last+2,count=count,manual=manual}
            d.retry=nil
            d.status="Rune used; checking enchantments"
            if manual then chat_line("Manual dispel targeting "..count.." debuff(s)") end
            return true
        end
    end
    d.status="No Rune of Dispel found"
    if manual then chat_line(d.status) end
    return false
end
function d.tick(s)
    if not leaftide_active(s.server) or not s.character_enchantments then return end
    for _,e in ipairs(s.events or {}) do
        if e.type=="change" and (e.id=="ub_dispel_cooldown" or e.id=="ub_dispel_delay") then
            local n=tonumber(e.value)
            if n and n>=0 and n<=2147483647 and n==math.floor(n) then
                set(e.id=="ub_dispel_cooldown" and "DispelCooldownSeconds" or "ReactionDelayMs",n)
            end
        end
    end
    local auto=option("Enabled") and option("AutoDispelEnabled")
    if not auto and not d.verify then d.retry,d.first,d.attempt=nil,nil,0 return end
    local now=s.time or 0
    local count=#debuffs(s)
    if d.verify then
        local v=d.verify
        if now<v.at then return end
        d.verify=nil
        if count==0 or count<v.count then d.status="Dispel successful";d.attempt=0
        elseif auto and not v.manual and d.attempt<3 then d.retry=now+1.5
        else d.status="Debuffs remain";d.attempt=0 end
        return
    end
    if not auto or count==0 then d.retry,d.first,d.attempt=nil,nil,0 return end
    if option("AvoidDispelInAir") and s.airborne then return end
    if d.retry then
        if now>=d.retry then use(s,false,count) end
        return
    end
    d.first=d.first or now
    if now-d.first<(option("InstantDispel") and 0 or math.max(0,option("ReactionDelayMs"))/1000) then return end
    if not d.last or now-d.last>=math.max(0,option("DispelCooldownSeconds")) then use(s,false,count) end
end
function d.command(verb,args,s)
    if not leaftide_active(s.server) then chat_line("Dispel requires InfiniteLeaftide or ForceLeaftideFeatures") return end
    local words=split_words(args,3)
    local cmd=string.lower(words[1] or "")
    if verb=="dispeltool" and cmd=="all" then
        local total,bad=0,0
        chat_line("=== All Enchantments ===")
        for _,effect in ipairs(s.character_enchantments or {}) do
            local data=effect.id and datspelldata and datspelldata(effect.id)
            local flagged
            if data then flagged=data.IsOffensive==1 or data.IsDebuff==1 else flagged=harmful(effect) end
            total=total+1
            if flagged then bad=bad+1 end
            local line=(effect.name or "Unknown").." (ID: "..tostring(effect.id)..") - "..(flagged and "HARMFUL" or "BENEFICIAL")
            if string.contains(string.lower(effect.name or ""),"weakness") then line=">>> "..line.." <<<" end
            chat_line(line)
        end
        chat_line(string.format("Total: %d beneficial, %d harmful, %d total",total-bad,bad,total))
    elseif cmd=="now" then use(s,true,#debuffs(s))
    elseif cmd=="status" then chat_line(d.status.." | Debuffs: "..table.concat(debuffs(s),", "))
    elseif cmd=="toggle" or cmd=="enable" or cmd=="disable" then
        set("AutoDispelEnabled",cmd=="enable" or cmd=="toggle" and not option("AutoDispelEnabled"))
        chat_line("Auto-dispel "..(option("AutoDispelEnabled") and "enabled" or "disabled"))
    elseif cmd=="include" or cmd=="exclude" then
        local key=cmd=="include" and "DispelInclusions" or "DispelExclusions"
        local action=string.lower(words[2] or "")
        local entries={}
        for _,entry in ipairs(option(key) or {}) do entries[#entries+1]=entry end
        if action=="list" then chat_line(key..": "..table.concat(entries,", ")) return end
        if action=="clear" then entries={}
        elseif (action=="add" or action=="remove") and words[3] and words[3]~="" then
            local found
            for i,entry in ipairs(entries) do if entry==words[3] then found=i break end end
            if action=="add" and not found then entries[#entries+1]=words[3] end
            if action=="remove" and found then table.remove(entries,found) end
        else chat_line("Use "..cmd.." add, remove, list or clear") return end
        set(key,entries)
        chat_line(key..": "..table.concat(entries,", "))
    else chat_line("/ub dispel now | status | enable | disable | toggle | include/exclude add, remove, list, clear") end
end
function d.page(s)
    local rows={w_setting_check("DispelTool.Enabled","Enable Dispel Tool"),w_setting_check("DispelTool.AutoDispelEnabled","Automatically use Rune of Dispel"),
        w_button("ub_dispel_now","Dispel now"),w_text("ub_dispel_status",d.status),w_text("ub_dispel_effects","Harmful enchantments: "..table.concat(debuffs(s),", "))}
    for _,category in ipairs(categories) do rows[#rows+1]=w_setting_check("DispelTool.Dispel"..category,category) end
    rows[#rows+1]={id="ub_dispel_cooldown",type="input",text="Cooldown (seconds)",value=tostring(option("DispelCooldownSeconds"))}
    rows[#rows+1]={id="ub_dispel_delay",type="input",text="Reaction delay (ms)",value=tostring(option("ReactionDelayMs"))}
    rows[#rows+1]=w_setting_check("DispelTool.InstantDispel","React immediately")
    rows[#rows+1]=w_setting_check("DispelTool.DispelILSpecific","Detect Leaftide-specific debuffs")
    return rows
end
end
