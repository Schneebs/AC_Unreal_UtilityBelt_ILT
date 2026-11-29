-- Server-global expressions. The host serializes individual mutations across game clients.
do
local g={values={}}
ilt_commands.gvars=g
local server,enabled,ready,pending,queue,nextRead,sequence=nil,false,false,nil,{},0,0
local unknown,watched={},{}
local codec=ilt_commands.global_collections
local function apply(change)
    local name=change.name
    if change.operation=="clear" then g.values={} unknown={}
    elseif change.operation=="remove" then g.values[name]=nil unknown[name]=nil
    elseif change.operation=="touch" then
        if g.values[name]==nil and not unknown[name] then g.values[name]=0 end
    else
        local value=change.value
        if type(value)=="table" and value.ub_collection then value=codec.decode(value) end
        g.values[name]=value unknown[name]=nil
    end
end
function g.available()
    if ready then return true end
    chat_line(enabled and "Global variables are loading for this server." or "This client does not provide server global variables.")
    return false
end
function g.change(operation,name,value)
    if not g.available() then return false end
    if name and (#name==0 or #name>128) then chat_line("Global variable names must be 1 to 128 bytes.") return false end
    if #queue>=64 then chat_line("Global variable updates are pending. Try again after they sync.") return false end
    local collection=type(value)=="table" and (value.items or value.entries)
    local original=value
    if collection then
        value=codec.encode(value)
        if not value then chat_line("Global collection exceeds supported limits or contains an unsupported value.") return false end
    end
    local change={service="global_variables",operation=operation,name=name,value=value}
    queue[#queue+1]=change
    apply(change)
    if operation=="clear" then watched={}
    elseif collection then g.values[name]=original watched[name]=value.tokens
    elseif operation~="touch" then watched[name]=nil end
    return true
end
local function read_result(reply)
    g.values,unknown={},{}
    for name,row in pairs(reply.retail or {}) do
        if type(row)=="table" then
            local value=row.decoded
            local kind=row.type
            if kind=="System.Double" or kind=="System.Int32" or kind=="System.Int64" or kind=="System.Single" then
                value=tonumber(value or row.value)
            elseif kind=="UtilityBelt.Lib.Expressions.ExpressionCoordinates" and type(value)=="table" then
                value={ns=value.NS,ew=value.EW,z=value.Z}
                if type(value.ns)~="number" or type(value.ew)~="number" or type(value.z)~="number" then value=nil end
            elseif kind=="UtilityBelt.Lib.Expressions.ExpressionList" or kind=="UtilityBelt.Lib.Expressions.ExpressionDictionary" then
                value=codec.retail(value,kind)
            elseif kind~="System.String" or type(value)~="string" then value=nil end
            if value~=nil then g.values[name]=value else unknown[name]=true end
        end
    end
    for name,value in pairs(reply.data or {}) do
        if type(value)=="table" and value.ub_collection then value=codec.decode(value) end
        g.values[name]=value unknown[name]=value==nil or nil
    end
    watched={}
    for _,change in ipairs(queue) do apply(change) end
end
function g.defined(name) return g.values[name]~=nil or unknown[name]==true end
function g.unsupported() return unknown end
function g.unreadable(name)
    if not unknown[name] then
        local value=g.values[name]
        if type(value)=="table" and (value.items or value.entries) and not watched[name] then
            local wire=codec.encode(value)
            if wire then watched[name]=wire.tokens end
        end
        return false
    end
    chat_line("Unsupported retail value for global variable "..name..".")
    return true
end
function g.save_edits()
    for name,previous in pairs(watched) do
        local value=g.values[name]
        local wire=codec.encode(value)
        if not wire then
            g.values[name]=codec.decode({ub_collection=1,tokens=previous})
            chat_line("Unsupported global collection edit was discarded.")
        else
            local changed=#previous~=#wire.tokens
            if not changed then
                for i,v in ipairs(previous) do if wire.tokens[i]~=v then changed=true break end end
            end
            if changed then g.change("set",name,value) end
        end
        watched[name]=nil
    end
end
function g.tick(s,requests)
    local now=s.time or 0
    if s.server~=server then
        server=s.server
        watched={}
        g.retry=nil
        g.values,unknown,queue,pending,ready,nextRead={},{},{},nil,false,0
    end
    enabled=(s.capabilities or {}).global_variables==true and type(server)=="string" and server~=""
    if not enabled then ready=false return end
    if pending then
        local reply
        for _,e in ipairs(s.events or {}) do if e.type=="result" and e.id==pending.id then reply=e break end end
        if not reply and now-pending.sent<15 then return end
        local last=pending
        local op=last.operation
        pending=nil
        if reply and not reply.ok and (reply.error=="Global variables busy" or reply.error=="Service rate limit; retry after 0.5 seconds") then
            if op~="read" then table.insert(queue,1,last.request) end
            g.retry=now+1
            return
        end
        if not reply or not reply.ok then
            if op~="read" then
                chat_line("Global variable update could not be confirmed. Reloading server values.")
                ready=false
            end
            nextRead=now+2
            return
        else
            read_result(reply)
            ready=true
            nextRead=now+5
        end
    end
    g.flush(now,requests)
end
function g.flush(now,requests)
    if not enabled or pending or (g.retry and now<g.retry) then return end
    local req
    if ready and #queue>0 then req=table.remove(queue,1)
    elseif now>=nextRead then req={service="global_variables",operation="read"} end
    if req then
        sequence=sequence+1
        req.id="ub_gvar_"..sequence
        pending={id=req.id,sent=now,operation=req.operation,request=req}
        requests[#requests+1]=req
    end
end
end
