-- One file per character prevents simultaneous players on the same world replacing each other's rosters.
do
local b=ilt_commands.breeding
local numbers={"id","tier","bond","kills","total","potency","charges","refill","ready","incense"}
local function pack(rows)
    local out={}
    for _,r in ipairs(rows) do
        if not r.known then return end
        local v={}
        for _,k in ipairs(numbers) do v[#v+1]=r[k] end
        v[#v+1]=(r.gender=="Male" and 1 or 0)+(r.juvenile and 2 or 0)+(r.neutered and 4 or 0)+(r.cannot and 8 or 0)
        for _,n in ipairs(r.ratings) do v[#v+1]=n end
        for _,n in ipairs(r.muts) do v[#v+1]=n end
        out[#out+1]={r.name,table.concat(v," ")}
    end
    return out
end
local function decode(row,owner)
    if type(row)~="table" or type(row[1])~="string" or type(row[2])~="string" then return end
    local v=split_words(row[2])
    if #v~=22 then return end
    for i=1,22 do v[i]=tonumber(v[i]) if not v[i] then return end end
    local flags=math.tointeger(v[11])
    if not flags or not math.tointeger(v[1]) then return end
    local r={name=row[1],owner=owner,gender=(flags&1)~=0 and "Male" or "Female",juvenile=(flags&2)~=0,
        neutered=(flags&4)~=0,cannot=(flags&8)~=0,known=true,ratings={},muts={},sum=0,capped=0}
    for i,k in ipairs(numbers) do r[k]=v[i] end
    for i=1,6 do r.ratings[i]=v[11+i] r.sum=r.sum+r.ratings[i] if r.ratings[i]>=20 then r.capped=r.capped+1 end end
    for i=1,5 do r.muts[i]=v[17+i] end
    return r
end
local function send(job,op,file,data,now,requests)
    job.seq=job.seq+1
    job.id="ub_breed_library_"..job.seq
    job.op,job.file,job.sent=op,file,now
    requests[#requests+1]={id=job.id,service="profiles",operation=op,group=job.group,name=file,data=data}
end
function b.share(s,now,requests,visible,scanned)
    if not s.character_name or not s.server or not s.inventory then return end
    if not visible and not b.catalog then return end
    if not b.catalog then
        b.catalog={group=settings.profile_file_key("Breeding-"..s.server),own=settings.profile_file_key(s.character_name),
            seq=0,files={},refresh=true,due=0}
    end
    local j=b.catalog
    if b.requestCatalog then b.requestCatalog=nil j.refresh=true j.due=0 end
    if j.id then
        local reply
        for _,e in ipairs(s.events or {}) do if e.type=="result" and e.id==j.id then reply=e break end end
        if not reply and now-j.sent<30 then return end
        j.id=nil
        if not reply or not reply.ok then
            j.error="Breeding roster sync: "..tostring(reply and reply.error or "profile request timed out")
            if j.op=="list" then j.refresh=true end
            -- The next catalog refresh retries failed reads after other characters have loaded.
            j.due=now+10
            j.check=0
            return
        end
        j.error=nil
        if j.op=="list" then
            j.files={}
            local present={}
            for _,f in ipairs(reply.names or {}) do
                if f~=j.own then j.files[#j.files+1]=f present[f]=true end
            end
            for f in pairs(b.remote) do if not present[f] then b.remote[f]=nil end end
        elseif j.op=="read" then
            local d=reply.data
            if type(d)=="table" and d.world==s.server and type(d.owner)=="string" and settings.profile_file_key(d.owner)==j.file then
                local pets={}
                for _,row in ipairs(d.pets or {}) do local r=decode(row,d.owner) if r then pets[#pets+1]=r end end
                b.remote[j.file]=pets
            end
        elseif j.op=="save" then j.saved=j.saving j.saving=nil end
    end
    if not visible or now<j.due then return end
    if j.refresh then j.refresh=false send(j,"list",j.own,nil,now,requests) return end
    if #j.files>0 then send(j,"read",table.remove(j.files,1),nil,now,requests) return end
    if scanned and now>=(j.check or 0) then
        j.check=now+10
        local packed=pack(b.localRows(s))
        if packed and not deep_equal(packed,j.saved) then
            j.saving=packed
            send(j,"save",j.own,{owner=s.character_name,world=s.server,pets=packed},now,requests)
        end
    end
end
end
