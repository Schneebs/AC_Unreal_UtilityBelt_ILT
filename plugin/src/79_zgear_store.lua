-- Character-local upgrade history, kept outside the plugin's 64 KiB settings envelope in UB's own profile library
-- (gear_history/<server-character key>, profiles permission). The file holds the last 100 decisions and the last 512
-- tokens, so a decision sent twice is stored once. Rows logged before the file loads wait in memory and are merged in.
do
local gear=ilt_commands.gearbaseline
local store={}
gear.store=store
local GROUP="gear_history"
local function reset()
    -- Rows the outgoing character logged since its last save go out in one last save under its own key (sent on the next
    -- tick, since a reset has no request list); its old settings log, if any, waits for its next login.
    if store.key and store.doc and store.pending and (#store.pending>0 or store.dirty) and store.parting_save then store.parting_save() end
    store.rows,store.pending,store.loaded,store.wanted,store.doc={}, {},false,false,nil
    store.request,store.retry,store.dirty,store.key,store.broken,store.migrated=nil,0,false,nil,nil,nil
    store.serial=store.serial or 0
end
store.reset=reset
reset()
local function pack(row)
    local result={}
    for _,k in ipairs({"id","name","outcome","actual","amount","rule","protected","native_keep","verdict","message","category"}) do result[k]=row[k] end
    if row.explanation then
        result.lines={}
        for _,line in ipairs(row.explanation) do
            local parts={}
            while #line>3000 do local cut=chat.prefix_end(line,3000);parts[#parts+1]=string.sub(line,1,cut);line=string.sub(line,cut+1) end
            parts[#parts+1]=line;result.lines[#result.lines+1]=parts
        end
    end
    return result
end
store.pack=pack
local function unpack_row(row)
    local out={}
    for k,v in pairs(row) do out[k]=v end
    if type(out.lines)=="table" then
        out.explanation={}
        for _,parts in ipairs(out.lines) do out.explanation[#out.explanation+1]=table.concat(parts) end
        out.lines=nil
    end
    return out
end
-- Identical historical events differ only by their original position, so it is part of a legacy row's token.
local function legacy_token(order,row)
    local text=tostring(order).."|"..tostring(row.id)
    for _,k in ipairs({"name","actual","rule","outcome","message"}) do
        local v=type(row[k])=="string" and row[k] or ""
        text=text.."|"..#v..":"..v
    end
    return "legacy-"..settings.profile_file_key(text)
end
function store.view()
    local old=settings.data.gear_upgrade_log
    if not store.loaded and old then return old end
    return store.rows
end
function store.add(row,token)
    store.serial=store.serial+1
    -- without a client token, the time keeps the token unique across sessions as well as within one
    store.pending[#store.pending+1]={row=row,token=token or string.format("row-%s-%d-%d",tostring(row.id),math.floor((game.now or 0)*1000),store.serial)}
    -- the file keeps 100 rows, so more than that waiting (history unreadable this session) would only be trimmed
    if #store.pending>100 then table.remove(store.pending,1) end
    store.rows[#store.rows+1]=row;if #store.rows>100 then table.remove(store.rows,1) end
end
-- Adds one packed row to the document unless its token is already there (seen holds the document's tokens). True when
-- it was new. Sorting and trimming wait for finish(), so a 100-row migration stays inside one tick's budget.
local function append(doc,seen,packed,token,legacy,order)
    if seen[token] then return false end
    seen[token]=true
    packed.token,packed.legacy,packed.order=token,legacy,legacy and order or doc.revision+1
    doc.rows[#doc.rows+1]=packed
    doc.tokens[#doc.tokens+1]=token
    doc.revision=doc.revision+1
    return true
end
local function finish(doc)
    -- legacy rows first, each group in its own order
    table.sort(doc.rows,function(a,b)
        if (a.legacy==true)~=(b.legacy==true) then return a.legacy==true end
        return (tonumber(a.order) or 0)<(tonumber(b.order) or 0)
    end)
    local function trim(list,limit)
        local extra=#list-limit
        if extra<=0 then return end
        for i=1,limit do list[i]=list[i+extra] end
        for i=#list,limit+1,-1 do list[i]=nil end
    end
    trim(doc.rows,100)
    trim(doc.tokens,512)
end
local function send(requests,op,data,now)
    store.serial=store.serial+1
    local id="ub_gear_history_"..store.serial
    requests[#requests+1]={id=id,service="profiles",operation=op,group=GROUP,name=store.key,data=data}
    store.request={id=id,op=op,deadline=now+8}
end
local function merge()
    local doc=store.doc
    local seen={}
    for _,t in ipairs(doc.tokens) do seen[t]=true end
    for _,r in ipairs(doc.rows) do if r.token then seen[r.token]=true end end
    local old=settings.data.gear_upgrade_log
    if old and not store.migrated then
        -- the last 100 old rows, in their old order; the settings copy stays until a file holding them is saved
        for i=math.max(1,#old-99),#old do append(doc,seen,pack(old[i]),legacy_token(i,old[i]),true,i) end
        store.migrated,store.dirty=true,true
    end
    for _,p in ipairs(store.pending) do
        if append(doc,seen,pack(p.row),p.token,false) then store.dirty=true end
    end
    finish(doc)
    store.pending={}
    store.rows={}
    for _,row in ipairs(doc.rows) do store.rows[#store.rows+1]=unpack_row(row) end
    store.loaded,store.wanted=true,false
end
function store.parting_save()
    store.migrated=true;merge()
    store.parting={key=store.key,doc=store.doc}
end
function store.tick(s,requests)
    local now=s.time or 0
    if not s.server or not s.character_name then return end
    local key=settings.profile_file_key(s.server.."-"..s.character_name)
    if store.key~=key then
        -- rows logged before the character was known belong to it
        local carry=store.key==nil and store.pending or nil
        reset();store.key=key
        if carry then store.pending=carry end
    end
    if store.parting then
        store.serial=store.serial+1
        requests[#requests+1]={id="ub_gear_history_"..store.serial,service="profiles",operation="save",group=GROUP,name=store.parting.key,data=store.parting.doc}
        store.parting=nil
    end
    if store.broken then return end
    local req=store.request
    if req then
        for _,e in ipairs(s.events or {}) do
            if e.type=="result" and e.id==req.id then
                store.request=nil
                if not e.ok then
                    -- an unreadable file stays as it is: nothing here overwrites it
                    -- a failed read may be a passing lock: try again later, and never save without the file's rows
                    if req.op=="read" then store.retry=now+30 return end
                    if req.op=="save" then store.dirty=true end
                    store.retry=now+2
                    return
                end
                if req.op=="list" then
                    if e.exists then send(requests,"read",nil,now) return end
                    store.doc={schema=1,revision=0,rows={},tokens={}};merge()
                elseif req.op=="read" then
                    local d=e.data
                    local ok=type(d)=="table" and type(d.rows)=="table" and type(d.tokens)=="table" and #d.rows<=100
                    if ok then
                        for _,r in ipairs(d.rows) do
                            if type(r)~="table" or (r.token~=nil and type(r.token)~="string") or (r.lines~=nil and type(r.lines)~="table") then ok=false break end
                            for _,parts in ipairs(type(r.lines)=="table" and r.lines or {}) do
                                if type(parts)~="table" then ok=false break end
                                for _,part in ipairs(parts) do if type(part)~="string" then ok=false break end end
                            end
                            if not ok then break end
                        end
                        for _,t in ipairs(ok and d.tokens or {}) do if type(t)~="string" then ok=false break end end
                    end
                    if not ok then
                        store.broken="Gear history is unreadable; original file retained" return
                    end
                    store.doc={schema=1,revision=tonumber(d.revision) or 0,rows=d.rows,tokens=d.tokens};merge()
                elseif req.op=="save" and req.migrating and settings.data.gear_upgrade_log then
                    settings.data.gear_upgrade_log=nil;settings.dirty=true
                end
                break
            end
        end
        if store.request and now>=req.deadline then
            if req.op=="save" then store.dirty=true end
            store.request=nil;store.retry=now+0.5
        end
        if store.request then return end
    end
    if now<store.retry then return end
    if not store.doc then
        if store.wanted or #store.pending>0 or settings.data.gear_upgrade_log then send(requests,"list",nil,now) end
        return
    end
    if #store.pending>0 then merge() end
    if store.dirty then
        store.dirty=false
        local migrating=store.migrated and settings.data.gear_upgrade_log~=nil
        send(requests,"save",store.doc,now);store.request.migrating=migrating
        -- at most one save every two seconds; rows logged meanwhile go in the next one
        store.retry=now+2
    end
end
end
