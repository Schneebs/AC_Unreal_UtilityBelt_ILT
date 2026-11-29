do
local cache={serial=0}
ilt_commands.summons=cache
local function read(snapshot,requests,announce)
    cache.serial=cache.serial+1
    cache.pending="ub_summons_"..cache.serial
    cache.deadline=(snapshot.time or 0)+25
    cache.announce=announce
    requests[#requests+1]={service="profiles",operation="read",group="r_shared",name="summons",field="ub_lists",id=cache.pending}
end
local function index(doc)
    if type(doc)~="table" or type(doc.MonsterToDamageOrder)~="table" then return nil,0 end
    local rules,count={},0
    for monster,order in pairs(doc.MonsterToDamageOrder) do
        if type(monster)=="string" and (type(order)=="table" or type(order)=="string") then
            rules[string.lower(trim(monster))]=order
            count=count+1
        end
    end
    return rules,count
end
function cache.reset()
    cache.loaded,cache.pending,cache.overrides,cache.defaults,cache.bundled=nil,nil,nil,nil,nil
    cache.override_count,cache.default_count=0,0
end
function cache.status()
    local source=cache.bundled or not cache.defaults
    local counts=source and "bundled defaults" or tostring(cache.default_count).." imported defaults"
    chat_line("[Summons] "..counts..", "..tostring(cache.override_count).." imported monster overrides.")
end
function cache.command(mode,snapshot,requests)
    mode=string.lower(trim(mode))
    if mode=="reset" then
        cache.bundled=true
        chat_line("[Summons] Using bundled defaults for this session. Monster overrides remain active.")
    elseif mode=="reload" or mode=="status" or mode=="" then
        if mode=="reload" then cache.bundled=nil end
        if mode=="reload" or not cache.loaded then read(snapshot,requests,true) else cache.status() end
    else chat_line("Usage: /ub summonsdefaults status | reload | reset") end
end
function cache.tick(snapshot,requests)
    if cache.pending then
        for _,event in ipairs(snapshot.events or {}) do
            if event.type=="result" and event.id==cache.pending then
                cache.pending=nil
                if event.ok and type(event.data)=="table" then
                    local overrides,defaults
                    for file,doc in pairs(event.data) do
                        local name=string.lower(tostring(file))
                        if name=="monster_overrides.json" then overrides=doc
                        elseif name=="monster_autodamage_defaults.json" then defaults=doc end
                    end
                    cache.overrides,cache.override_count=index(overrides)
                    cache.defaults,cache.default_count=index(defaults)
                elseif cache.announce then chat_line("[Summons] "..tostring(event.error or "Library read failed")) end
                cache.loaded=true
                if cache.announce then cache.status() end
                return
            end
        end
        if (snapshot.time or 0)>cache.deadline then
            cache.pending=nil
            cache.loaded=true
            if cache.announce then chat_line("[Summons] Library read timed out") end
        end
    elseif not cache.loaded and opt("Pets.Enabled") and opt("Pets.CombatAutoSelectByMonster") and leaftide_active(snapshot.server) then
        read(snapshot,requests,false)
    end
end
function cache.order(name)
    local order=cache.overrides and cache.overrides[name]
    if not order and not cache.bundled and cache.defaults then order=cache.defaults[name] end
    if type(order)=="string" then order=split_words(order) end
    if type(order)=="table" and #order>0 then return order end
end
cache.reset()
end
