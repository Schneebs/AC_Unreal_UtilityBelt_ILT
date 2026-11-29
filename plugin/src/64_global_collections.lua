-- Json.NET preserves shared references in retail expression collections. The live
-- store uses a flat token array so deep collections fit the host JSON depth limit.
do
local codec={}
ilt_commands.global_collections=codec
local prefix="UtilityBelt.Lib.Expressions.Expression"
function codec.encode(root)
    local seen,active,tokens={}, {}, {}
    local function add(v)
        if #tokens>=2048 then return false end
        tokens[#tokens+1]=v
        return true
    end
    local function visit(v,depth)
        if depth>24 then return false end
        if type(v)=="number" then return v-v==0 and add(v) end
        if type(v)=="string" then return #v<=4095 and add("s"..v) end
        if type(v)~="table" or active[v] then return false end
        if seen[v] then return add("r"..seen[v]) end
        seen[v]=#tokens+1
        active[v]=true
        if type(v.items)=="table" then
            if not add("l"..#v.items) then return false end
            for _,item in ipairs(v.items) do if not visit(item,depth+1) then return false end end
        elseif type(v.keys)=="table" and type(v.entries)=="table" then
            if not add("d"..#v.keys) then return false end
            for _,k in ipairs(v.keys) do
                if type(k)~="string" or #k>4096 or not add(k) or not visit(v.entries[k],depth+1) then return false end
            end
        elseif v.ns~=nil then
            if not add("c") then return false end
            for _,k in ipairs({"ns","ew","z"}) do
                local n=v[k]
                if type(n)~="number" or n-n~=0 or not add(n) then return false end
            end
        else return false end
        active[v]=nil
        return true
    end
    if visit(root,0) then return {ub_collection=1,tokens=tokens} end
end
function codec.decode(wire)
    if type(wire)~="table" or wire.ub_collection~=1 or type(wire.tokens)~="table" or #wire.tokens>2048 then return end
    local tokens,done,pos=wire.tokens,{},1
    local function take(depth)
        if depth>24 then return end
        local start=pos
        local t=tokens[pos]
        pos=pos+1
        if type(t)=="number" then if t-t==0 then return t end return end
        if type(t)~="string" then return end
        local op,arg=string.sub(t,1,1),string.sub(t,2)
        if op=="s" then return arg end
        local n=tonumber(arg)
        if op=="r" then return done[n] end
        local v
        if op=="c" and arg=="" then
            v={ns=tokens[pos],ew=tokens[pos+1],z=tokens[pos+2]}
            if type(v.ns)~="number" or type(v.ew)~="number" or type(v.z)~="number" then return end
            pos=pos+3
        elseif (op=="l" or op=="d") and n and n>=0 and n%1==0 and n<=2048 then
            v=op=="l" and {items={}} or {keys={},entries={}}
            for i=1,n do
                local key
                if op=="d" then
                    key=tokens[pos] pos=pos+1
                    if type(key)~="string" or v.entries[key]~=nil then return end
                end
                local value=take(depth+1)
                if value==nil then return end
                if key then v.keys[i],v.entries[key]=key,value else v.items[i]=value end
            end
        else return end
        done[start]=v
        return v
    end
    local v=take(0)
    if pos==#tokens+1 then return v end
end
function codec.retail(root,kind)
    local refs,active,count={},{},0
    local records={}
    local indexed=0
    local function index(v,depth)
        indexed=indexed+1
        if indexed>8192 or depth>52 then return false end
        if type(v)~="table" then return true end
        if v["$id"] then
            if records[v["$id"]] then return false end
            records[v["$id"]]=v
        end
        for _,child in pairs(v) do if not index(child,depth+1) then return false end end
        return true
    end
    if not index(root,0) then return end
    local function visit(v,typ,depth)
        count=count+1
        if count>2048 or depth>24 then return end
        if type(v)=="number" or type(v)=="string" then return v end
        if type(v)~="table" then return end
        if v["$ref"] then
            local target=records[v["$ref"]]
            if not target or active[target] then return end
            return refs[v["$ref"]] or visit(target,nil,depth+1)
        end
        if v["$id"] and refs[v["$id"]] then return refs[v["$id"]] end
        typ=typ or v["$type"]
        local obj
        if typ==prefix.."Coordinates" then
            if type(v.NS)~="number" or type(v.EW)~="number" or type(v.Z)~="number" then return end
            obj={ns=v.NS,ew=v.EW,z=v.Z}
        elseif typ==prefix.."List" or typ==prefix.."Dictionary" then
            local it=v.Items
            if type(it)~="table" or active[v] then return end
            active[v]=true
            if typ==prefix.."List" then
                obj={items={}}
                local items=it["$values"] or it
                if type(items)~="table" then return end
                for i,item in ipairs(items) do
                    local value=visit(item,nil,depth+1)
                    if value==nil then return end
                    obj.items[i]=value
                end
            else
                obj={keys={},entries={}}
                for key,item in pairs(it) do
                    if key~="$id" and key~="$type" then
                        if type(key)~="string" then return end
                        local value=visit(item,nil,depth+1)
                        if value==nil then return end
                        obj.keys[#obj.keys+1],obj.entries[key]=key,value
                    end
                end
                table.sort(obj.keys)
            end
            active[v]=nil
        else return end
        if v["$id"] then refs[v["$id"]]=obj end
        return obj
    end
    return visit(root,kind,0)
end
end
