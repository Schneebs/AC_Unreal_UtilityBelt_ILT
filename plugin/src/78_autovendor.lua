-- Merchant-bound retail profile preview. The native stock reader pages the open merchant.
do
local av = {}
ilt_commands.autovendor = av
local serial = 0
local function stop(message)
    av.job = nil
    if message then chat_line("AutoVendor: "..message) end
end
local function request(job, requests, operation, now)
    serial = serial + 1
    job.request = "ub_vendor_"..serial
    job.deadline = now + 45
    requests[#requests+1] = {id=job.request,service="import",operation=operation,
        name=job.name,vendor=job.vendor,offset=#job.stock}
end
local function list(page)
    local plan = av.plan
    if not plan then chat_line("AutoVendor has no completed shopping list") return end
    local pages = math.max(1,math.ceil(#plan.rows/8))
    page = math.max(1,math.min(pages,math.floor(page or 1)))
    chat_line("AutoVendor preview: "..plan.file.." at "..plan.merchant.." ("..#plan.rows.." rows, page "..page.."/"..pages..", "..plan.unknown.." unresolved)")
    for i=(page-1)*8+1,math.min(page*8,#plan.rows) do
        local row=plan.rows[i]
        ilt_commands.iteminfo.line(row.kind.." "..row.amount.." x ",row.name," - "..row.rule,row,row.kind=="Buy" and "vendor" or "owned",plan.vendor)
    end
    if page<pages then chat_line("/ub autovendor list "..(page+1)) end
end
function av.command(rest,s,requests)
    local info=s.vendor_info or {}
    local word=string.lower(rest)
    if word=="status" then
        if av.job then chat_line("AutoVendor scanning "..av.job.name) else list(1) end
        return
    end
    local parts=split_words(word,2)
    if parts[1]=="list" then list(tonumber(parts[2])) return end
    if word=="cancel" or word=="quit" or word=="stop" then av.seen=info.id stop("stopped") return end
    if not info.id or info.id==0 or not info.name then stop("open a merchant on a compatible client first") return end
    local name=rest=="" and info.name..".utl" or rest
    if string.lower(string.sub(name,-4))~=".utl" then chat_line("Usage: /ub autovendor [profile.utl]") return end
    av.seen=info.id
    av.plan=nil
    av.job={vendor=info.id,merchant=info.name,name=name,stock={},seen={},rows={},unknown=0,index=1,rule=1,state={}}
    request(av.job,requests,"autovendor",s.time or 0)
end
local function safe(item,s)
    local ints=item.int_properties or {}
    return item.can_sell==true and item.identified and (item.value or 0)>0 and not item.equipped and not item.retained
        and not item.attuned and item.type~=512 and item.object_class~=38 and item.object_class~=10
        and (item.icon_underlay or 0)%65536~=23308 and ((item.string_properties or {})["7"] or "")==""
        and (ints["171"] or 0)<=1 and (ints["179"] or 0)<=1
        and (not opt("AutoVendor.OnlyFromMainPack") or item.container==s.player)
end
local function record(job,item,rule,buying)
    local key=string.lower(item.name or "")
    if buying and (rule.action or "keep")=="keep" then
        local amount="unlimited"
        if rule.keep_up_to then
            if item.type==512 then
                if job.buying_container then return end
                key=":containers"
            end
            amount=math.max(0,rule.keep_up_to-(job.owned[key] or 0))
            if amount==0 then return end
            if item.type==512 then job.buying_container=true end
            -- Retail evaluates each merchant template against the current inventory.
        end
        job.rows[#job.rows+1]={kind="Buy",id=item.id,wcid=item.wcid,amount=amount,name=item.name,rule=rule.label or "Keep",price=item.price or 0,note=item.trade_note}
    elseif not buying and rule.action=="sell" then
        job.rows[#job.rows+1]={kind="Sell",id=item.id,wcid=item.wcid,amount=math.max(1,item.count or 1),name=item.name,rule=rule.label or "Sell",price=item.value or 0,note=item.trade_note}
    end
end
function av.tick(s,requests)
    local info=s.vendor_info or {}
    if av.job and av.job.vendor~=info.id then stop("merchant closed or changed") end
    if av.seen~=info.id then
        av.seen=info.id
        if info.name and info.id~=0 then
            if opt("AutoVendor.ShowMerchantInfo") then chat_line(info.name.." - merchant buys at "..(info.buy_rate or 0).."x and sells at "..(info.sell_rate or 0).."x") end
            if opt("AutoVendor.Enabled") then av.command("",s,requests) end
        end
    end
    local j=av.job
    if not j then return end
    if j.request then
        local reply
        for _,e in ipairs(s.events or {}) do if e.type=="result" and e.id==j.request then reply=e break end end
        if not reply then if (s.time or 0)>=j.deadline then stop("merchant request timed out") end return end
        j.request=nil
        if not reply.ok or not reply.data or (reply.issues or {})[1] then stop((reply.issues or {})[1] or reply.error or "merchant request failed") return end
        local data=reply.data
        if not j.rules then
            if type(data.loot_rules)~="table" then stop("profile contains no readable rules") return end
            j.file,j.rules=reply.file or j.name,data.loot_rules
            if opt("AutoVendor.EnableBuying") then request(j,requests,"vendor_stock_page",s.time or 0) return end
        else
            if data.vendor~=j.vendor or data.offset~=#j.stock or type(data.stock)~="table" or type(data.total)~="number"
                or (j.total and j.total~=data.total) then stop("merchant stock changed") return end
            j.total=data.total
            for _,item in ipairs(data.stock) do
                if not item.id or j.seen[item.id] then stop("merchant stock changed") return end
                j.seen[item.id]=true
                j.stock[#j.stock+1]=item
            end
            if #j.stock<j.total then
                if #data.stock==0 then stop("merchant stock page was empty") return end
                request(j,requests,"vendor_stock_page",s.time or 0) return
            end
        end
    end
    if not j.owned then
        if not s.inventory or ilt_commands.inventory_truncated(s) then stop("a complete inventory snapshot is required") return end
        j.owned,j.inventory={},{}
        for _,item in ipairs(s.inventory) do
            local key=string.lower(item.name or "")
            j.owned[key]=(j.owned[key] or 0)+math.max(1,item.count or 1)
            if item.type==512 then j.owned[":containers"]=(j.owned[":containers"] or 0)+1 end
            if opt("AutoVendor.EnableSelling") and item.can_sell then
                if safe(item,s) then j.inventory[#j.inventory+1]=item elseif not item.identified then j.unknown=j.unknown+1 end
            end
        end
    end
    while j.index<=#j.stock+#j.inventory and workavailable() do
        local buying=j.index<=#j.stock
        local item=buying and j.stock[j.index] or j.inventory[j.index-#j.stock]
        local rule=j.rules[j.rule]
        local matched=false
        if rule and rule.enabled~=false then matched=lootmatch(rule,item,s,j.state) end
        if matched=="pending" then return end
        if rule and matched==false then j.rule=j.rule+1 j.state={}
        else
            if matched==nil then j.unknown=j.unknown+1 elseif matched then record(j,item,rule,buying) end
            j.index,j.rule,j.state=j.index+1,1,{}
        end
    end
    if j.index<=#j.stock+#j.inventory then return end
    table.sort(j.rows,function(a,b)
        if a.kind~=b.kind then return a.kind=="Buy" end
        if (a.note==true)~=(b.note==true) then return b.note==true end
        if a.price~=b.price then return a.price<b.price end
        return a.name<b.name
    end)
    av.plan=j
    av.job=nil
    list(1)
    if not opt("AutoVendor.TestMode") then chat_line("AutoVendor shopping list ready for manual checkout") end
end
end
