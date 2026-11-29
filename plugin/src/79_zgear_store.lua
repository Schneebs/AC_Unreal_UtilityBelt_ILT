-- Character-local history is journaled outside the plugin's 64 KiB settings envelope.
do
local gear=ilt_commands.gearbaseline
local store={}
gear.store=store
local function reset()
    store.rows,store.pending,store.loaded,store.cache,store.wanted={}, {},false,{},true
    store.request,store.retry,store.offset,store.revision,store.legacy=nil,0,0,nil,nil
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
local function unpack_row(row)
    if row.lines then row.explanation={};for _,parts in ipairs(row.lines) do row.explanation[#row.explanation+1]=table.concat(parts) end;row.lines=nil end
    return row
end
function store.view()
    local old=settings.data.gear_upgrade_log
    if not store.loaded and old then return old end
    return store.rows
end
function store.add(row,token)
    if store.supported then store.pending[#store.pending+1]={row=row,token=token} end
    store.rows[#store.rows+1]=row;if #store.rows>100 then table.remove(store.rows,1) end
end
function store.tick(s,requests)
    store.supported=(s.capabilities or {}).gear_history==true
    if not store.supported then return end
    local now=s.time or 0
    local old=settings.data.gear_upgrade_log
    if old and not store.legacy then store.legacy=math.max(1,#old-99) end
    local req=store.request
    if req then
        for _,e in ipairs(s.events or {}) do
            if e.type=="result" and e.id==req.id then
                store.request=nil
                local data=e.data or {}
                if not e.ok then store.retry=now+2;return end
                if req.kind=="read" then
                    if data.restart then store.cache,store.offset,store.revision={},0,nil
                    elseif type(data.rows)=="table" and type(data.next)=="number" and type(data.total)=="number" then
                        for _,row in ipairs(data.rows) do store.cache[#store.cache+1]=unpack_row(row) end
                        store.offset,store.revision=data.next,data.revision
                        if store.offset>=data.total then
                            store.rows,store.loaded,store.wanted=store.cache,true,false
                            for _,pending in ipairs(store.pending) do store.rows[#store.rows+1]=pending.row end
                            while #store.rows>100 do table.remove(store.rows,1) end
                            store.cache,store.offset,store.revision={},0,nil
                        end
                    end
                elseif type(data.ack)=="string" and (req.kind=="legacy" or req.token==data.ack) then
                    if req.kind=="legacy" then store.legacy=store.legacy+1
                    else table.remove(store.pending,1) end
                    store.wanted=true
                end
                break
            end
        end
        if store.request and now>=req.deadline then store.request=nil;store.retry=now+0.5 end
        if store.request then return end
    end
    if now<store.retry then return end
    if old and store.legacy>#old then
        -- The existing saved state remains the recovery source until all old rows have been acknowledged.
        settings.data.gear_upgrade_log=nil;settings.dirty=true;store.legacy=nil;old=nil
    end
    local body,kind
    if old then
        kind="legacy";body={token="legacy",legacy=true,order=store.legacy,row=pack(old[store.legacy])}
    elseif #store.pending>0 then
        local first=store.pending[1];kind="append";body={token=first.token,row=pack(first.row)}
    elseif store.wanted then
        kind="read";body={offset=store.offset,revision=store.revision}
    else return end
    store.serial=store.serial+1;body.id="ub_gear_history_"..store.serial
    body.service="import";body.operation=kind=="read" and "gear_history_read" or "gear_history_append"
    store.request={id=body.id,kind=kind,token=body.token,deadline=now+8};requests[#requests+1]=body
end
end
