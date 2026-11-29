do
local info={}
ilt_commands.iteminfo=info
function info.line(prefix,name,suffix,row,scope,merchant)
    if not row or not row.id or not row.wcid or #prefix+#name>NOTICE_MAX or string.findplain(name,"\n") then chat_line(prefix..name..suffix) return end
    local text=prefix..name..suffix
    local cut=chat.prefix_end(text,math.min(#text,NOTICE_MAX))
    if string.findplain(text,"\n") or string.findplain(text,"\r") then chat_line(text) return end
    chat.queue[#chat.queue+1]={text=string.sub(text,1,cut),item_link={prefix=prefix,name=name,id=row.id,wcid=row.wcid,scope=scope,merchant=merchant}}
    if cut<#text then chat_line(string.sub(text,cut+1)) end
end
local function lookup(s,id)
    for _,where in ipairs({"inventory","contents","objects"}) do
        for _,row in ipairs(s[where] or {}) do
            if row.id==id then return row,where=="inventory" and "owned" or where=="contents" and "contents" or "world" end
        end
    end
    local row=ilt_commands.tracked_target(s, id) or (s.selected==id and s.selection)
    if row and row.id==id then return row,"world" end
end
local gearRatings={{"370","D"},{"371","DR"},{"372","C"},{"374","CD"},{"373","CR"},{"375","CDR"},{"376","HB"},{"379","V"},{"377","NR"},{"383","PKD"},{"384","PKDR"}}
local playerRatings={{"307","D"},{"308","DR"},{"314","CD"},{"316","CDR"},{"323","HB"},{"379","V"},{"381","PKD"},{"382","PKDR"}}
local function ratingText(row)
    local ints=row.int_properties or {}
    local player=row.player or row.object_class==37
    local ratings=player and playerRatings or gearRatings
    if player and (ints["307"] or 0)+(ints["308"] or 0)+(ints["314"] or 0)+(ints["316"] or 0)+(ints["323"] or 0)+(ints["379"] or 0)<=0 then return "" end
    local parts={}
    for _,rating in ipairs(ratings) do
        local v=ints[rating[1]]
        if v and v>0 then parts[#parts+1]=rating[2].." "..math.tointeger(v) end
    end
    return #parts>0 and ", ["..table.concat(parts,", ").."]" or ""
end
local function showSpell(spell,ints)
    if ints["131"]==nil then return true end
    local name=spell.Name
    for _,tier in ipairs({"Minor","Major","Epic","Legendary"}) do
        if string.contains(name,tier.." Impenetrability") then return true end
    end
    if string.contains(name,"Augmented") then return true end
    if string.contains(name," Bane") or string.contains(name,"Impen") or starts_with(name,"Brogard") then return (ints["36"] or 0)~=0 end
    local family,power=spell.Family or 0,spell.Difficulty or 0
    if (family>=152 and family<=158) or family==195 or family==325 then return power==300 or power>=400 end
    for _,suffix in ipairs({" I"," II"," III"," IV"," V"," VI"}) do
        if string.sub(name,-#suffix)==suffix then return false end
    end
    return power~=300 and not string.contains(name,"Incantation")
end
local function spellText(row)
    local ids={}
    for _,id in ipairs(row.spell_ids or {}) do ids[#ids+1]=id end
    table.sort(ids,function(a,b)return a>b end)
    local names={}
    for _,id in ipairs(ids) do
        local spell=datspelldata(id)
        if spell and spell.Name and showSpell(spell,row.int_properties or {}) then names[#names+1]=spell.Name end
    end
    return #names>0 and ", "..table.concat(names,", ") or ""
end

function info.reset()
    info.selected=nil
    info.click=nil
    info.loot=nil
    info.pending={}
end
info.reset()
function info.tick(s)
    local active=opt("ItemInfo.Enabled")
    local click=s.item_click or {}
    local loot=s.item_loot or {}
    local change=s.selected and s.selected~=0 and s.selected~=info.selected
    local triggers={}
    if active then
        if info.selected~=nil and change and opt("ItemInfo.DescribeOnSelect") then triggers[s.selected]={} end
        if info.click~=nil and click.serial and click.serial~=info.click and opt(click.button=="right" and "ItemInfo.DescribeOnRightClick" or "ItemInfo.DescribeOnLeftClick") then triggers[click.id]={} end
        if info.loot~=nil and loot.serial and loot.serial~=info.loot and opt("ItemInfo.DescribeOnLoot") then triggers[loot.id]={rule=loot.rule,wcid=loot.wcid} end
    end
    info.selected,info.click,info.loot=s.selected or 0,click.serial or 0,loot.serial or 0
    if not active then info.pending={} return end
    for id,t in pairs(triggers) do
        t.until_time=(s.time or 0)+10
        info.pending[id]=t
    end
    for id,t in pairs(info.pending) do
        local row,scope=lookup(s,id)
        if not row or (t.wcid and t.wcid~=row.wcid) or (s.time or 0)>=t.until_time then info.pending[id]=nil
        elseif row.identified then
            local suffix=spellText(row)
            if opt("ItemInfo.ShowValueAndBurden") then
                if (row.value or 0)>0 then suffix=suffix..", Value "..row.value end
                if (row.burden or 0)>0 then suffix=suffix..", BU "..row.burden end
            end
            local pet=leaftide_active(s.server) and ilt_commands.breeding.itemInfo(row,s.unix_time or 0) or ""
            suffix=suffix..(pet~="" and pet or ratingText(row))
            local inscription=(row.string_properties or {})["7"]
            if inscription and inscription~="" then suffix=suffix..", Inscription: "..inscription end
            local prefix="ItemInfo: "..(t.rule and t.rule~="" and t.rule.." - " or "")
            info.line(prefix,row.name or "Unknown",suffix,row,scope)
            info.pending[id]=nil
        elseif not t.sent and (s.time or 0)>=(quests.next_identify or 0) and #ilt_commands.actions==0 then
            t.wcid=row.wcid
            t.sent=true
            quests.next_identify=(s.time or 0)+1
            ilt_commands.queue_inventory({action="identify",target=id})
        end
    end
end
end
