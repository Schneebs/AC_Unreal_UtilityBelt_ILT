-- Same-server presence uses subscription metadata on the local client bus.
do
local n={}
ilt_commands.network=n
local base,prefix="ub.roster","ub.tag."
local function encode(tag)
    if type(tag)~="string" or #tag==0 or #tag>28 then return end
    local parts={prefix}
    for i=1,#tag do
        local byte=string.byte(tag,i)
        if byte<32 or byte==127 then return end
        parts[#parts+1]=string.format("%02X",byte)
    end
    return table.concat(parts)
end
local function decode(channel)
    if type(channel)~="string" or not starts_with(channel,prefix) then return end
    local text=string.sub(channel,#prefix+1)
    if #text==0 or #text%2~=0 or #text>56 then return end
    local parts={}
    for i=1,#text,2 do
        local byte=tonumber(string.sub(text,i,i+1),16)
        if not byte or byte<32 or byte==127 then return end
        parts[#parts+1]=string.char(byte)
    end
    local tag=table.concat(parts)
    if encode(tag)==channel then return tag end
end
local function presence()
    local channels,seen,skipped={base},{},0
    for _,tag in ipairs(opt("Networking.Tags") or {}) do
        if not seen[tag] then
            seen[tag]=true
            local value=encode(tag)
            if value and #channels<8 then channels[#channels+1]=value else skipped=skipped+1 end
        end
    end
    return channels,skipped
end
function n.publish(s,out)
    local bus=s.client_bus
    if not bus or not bus.available then return end
    local desired=opt("NetworkUI.Enabled") and s.character_name and s.character_name~="" and presence() or {}
    local actual=bus.channels or {}
    if #desired==#actual then
        local members={}
        for _,v in ipairs(actual) do members[v]=true end
        local same=true
        for _,v in ipairs(desired) do if not members[v] then same=false end end
        if same then return end
    end
    out.client_channels=desired
end
local function filters(text)
    local wanted={}
    local i=1
    while i<=#text do
        local c=string.sub(text,i,i)
        if c==" " or c=="," then i=i+1
        else
            local quoted=c=='"'
            if quoted then i=i+1 end
            local start=i
            while i<=#text do
                c=string.sub(text,i,i)
                if quoted and c=='"' or not quoted and (c==" " or c==",") then break end
                i=i+1
            end
            if i==start or quoted and i>#text then return end
            wanted[string.sub(text,start,i-1)]=true
            if quoted then
                i=i+1
                c=string.sub(text,i,i)
                if c~="" and c~="," and c~=" " then return end
            end
        end
    end
    return wanted
end
local function roster(s,wanted)
    local bus=s.client_bus
    if not opt("NetworkUI.Enabled") then return {},"Enable Network UI to join the local roster." end
    if not bus or not bus.available then return {},"Local client presence is unavailable." end
    if not bus.connected then return {},bus.error and bus.error~="" and bus.error or "Connecting to the local client roster." end
    local rows={}
    for _,peer in ipairs(bus.peers or {}) do
        local visible,match,tags=false,not next(wanted),{}
        for _,channel in ipairs(peer.channels or {}) do
            if channel==base then visible=true else
                local tag=decode(channel)
                if tag then tags[#tags+1]=tag match=match or wanted[tag] end
            end
        end
        if visible and match and peer.instance~=bus.instance and type(peer.character)=="string" then
            table.sort(tags)
            rows[#rows+1]={instance=peer.instance,name=peer.character,id=peer.player or 0,tags=tags}
        end
    end
    table.sort(rows,function(a,b) return a.name<b.name or a.name==b.name and a.id<b.id end)
    return rows,#rows==0 and "No net clients to show." or nil
end
local function parse_broadcast(text, tagged)
    local i, length = 1, #text
    local function spaces()
        while string.sub(text,i,i) == " " do i=i+1 end
    end
    spaces()
    local tags = {}
    if tagged then
        while true do
            local quoted = string.sub(text,i,i) == '"'
            if quoted then i=i+1 end
            local first=i
            while i<=length do
                local c=string.sub(text,i,i)
                if quoted and c=='"' or not quoted and (c==" " or c=="," or c=='"') then break end
                i=i+1
            end
            if first==i or quoted and i>length then return nil end
            tags[string.sub(text,first,i-1)] = true
            if quoted then i=i+1 end
            local separator=string.sub(text,i,i)
            if separator==" " then break end
            if separator~="," then return nil end
            i=i+1
        end
        spaces()
    end
    local first=i
    while i<=length do
        local c=string.byte(text,i)
        if c<48 or c>57 then break end
        i=i+1
    end
    local delay=0
    if i>first and (i>length or string.sub(text,i,i)==" ") then
        delay=tonumber(string.sub(text,first,i-1))
        if not delay or delay>2147483647 then return nil end
        spaces()
    else
        i=first
    end
    if i>length then return nil end
    return {tags=tags,delay_ms=delay,command=string.sub(text,i)}
end
local function plan_broadcast(request, tagged, local_tags, peers)
    local function included(tags)
        if not tagged then return true end
        for _,tag in ipairs(tags or {}) do
            if request.tags[tag] then return true end
        end
        return false
    end
    local recipients,seen={},{}
    for _,peer in ipairs(peers or {}) do
        if peer.instance and not seen[peer.instance] and included(peer.tags) then
            seen[peer.instance]=true
            recipients[#recipients+1]=peer
        end
    end
    table.sort(recipients,function(a,b)
        if a.name~=b.name then return a.name<b.name end
        return a.instance<b.instance
    end)
    local deliveries={}
    for index,peer in ipairs(recipients) do
        deliveries[index]={to=peer.instance,player=peer.id,character=peer.name,delay_ms=index*request.delay_ms,command=request.command}
    end
    return included(local_tags),deliveries
end
local function drain(queue, sent, now, messages, peers)
    while sent[1] and now-sent[1]>=1 do table.remove(sent,1) end
    while #messages<8 and #sent<20 and queue[1] and queue[1].due<=now do
        local row=table.remove(queue,1)
        for _,peer in ipairs(peers or {}) do
            if peer.instance==row.to and peer.player==row.player and peer.character==row.character then
                messages[#messages+1]={channel=base,to=row.to,data={operation="broadcast_command",command=row.command,
                    target_player=row.player,target_character=row.character}}
                sent[#sent+1]=now
                break
            end
        end
    end
end
local queued,sent={},{}
function n.reset_broadcasts()
    queued,sent={},{}
end
local function valid_command(text)
    return type(text)=="string" and #text>0 and #text<=512 and not string.findplain(text,"\n") and not string.findplain(text,"\r")
end
function n.broadcast(text,tagged,s,requests)
    local request=parse_broadcast(text,tagged)
    if not request then chat_line("Invalid broadcast arguments") return end
    if not valid_command(request.command) then chat_line("Broadcast requires one command line of up to 512 bytes") return end
    local bus=s.client_bus
    local connected=bus and bus.connected and opt("NetworkUI.Enabled")
    local peers=connected and roster(s,{}) or {}
    if not connected then chat_line("Remote clients unavailable; evaluating this character only") end
    local own,deliveries=plan_broadcast(request,tagged,opt("Networking.Tags"),peers)
    for _,delivery in ipairs(deliveries) do
        delivery.due=(s.time or 0)+delivery.delay_ms/1000
        local at=#queued+1
        while at>1 and queued[at-1].due>delivery.due do at=at-1 end
        table.insert(queued,at,delivery)
    end
    if own then n.run_broadcast(request.command,s,requests) end
end
function n.run_broadcast(text,s,requests)
    if not valid_command(text) then return end
    local parts=split_words(trim(text),2)
    local verb=string.lower(parts[1] or "")
    local args=parts[2] or ""
    if verb=="/ub" then
        local sub=string.lower(split_words(args,2)[1] or "")
        if sub=="bc" or sub=="bct" then chat_line("Nested broadcasts are unavailable") return end
        ub_command(args,requests,s)
    elseif verb=="/say" and args~="" and string.sub(args,1,1)~="@" and string.sub(args,1,1)~="/" then
        game_send(args)
    elseif verb=="/acueucm" or verb=="/acueitems" or verb=="/myquests" then
        ilt_commands.actions[#ilt_commands.actions+1]={action="command",text=text}
    else
        chat_line("Unsupported broadcast command: "..verb)
    end
end
function n.receive(e,s,requests)
    local bus=s.client_bus
    if not opt("NetworkUI.Enabled") or not bus or not bus.connected or e.plugin~="utilitybelt" or e.channel~=base or type(e.data)~="table" or e.data.operation~="broadcast_command" then return end
    if e.data.target_player~=s.player or e.data.target_character~=s.character_name then return end
    for _,peer in ipairs(bus.peers or {}) do
        if peer.instance==e.sender and peer.player==e.player and peer.character==e.character then
            for _,channel in ipairs(peer.channels or {}) do
                if channel==base then n.run_broadcast(e.data.command,s,requests) return end
            end
        end
    end
end
function n.send_due(s,out)
    local messages={}
    if s.client_bus and s.client_bus.connected and opt("NetworkUI.Enabled") then
        local joined=false
        for _,channel in ipairs(s.client_bus.channels or {}) do
            if channel==base then joined=true break end
        end
        if not joined then return end
        drain(queued,sent,s.time or 0,messages,s.client_bus.peers)
        if #messages>0 then out.client_messages=messages end
    else n.reset_broadcasts() end
end
local function label(r)
    return string.format("%s [%08X]",r.name,r.id)..(#r.tags>0 and "  "..table.concat(r.tags,", ") or "")
end
function n.command(rest,s)
    local wanted=filters(rest)
    if not wanted then chat_line('Usage: /ub netclients [tag,"tag with spaces"]') return end
    local rows,status=roster(s,wanted)
    if status then chat_line(status) else for _,r in ipairs(rows) do chat_line(label(r)) end end
end
function n.page(s,out)
    if not opt("NetworkUI.Enabled") then return end
    local tag=opt("NetworkUI.SelectedTag") or "All"
    local rows,status=roster(s,tag=="All" and {} or {[tag]=true})
    out[#out+1]=w_text("ub_net_heading","Local network clients"..(tag=="All" and "" or " • "..tag))
    if status then out[#out+1]=w_text("ub_net_status",status) end
    for i,r in ipairs(rows) do out[#out+1]=w_text("ub_net_peer_"..i,label(r)) end
    local _,skipped=presence()
    if skipped>0 then out[#out+1]=w_text("ub_net_limits",skipped.." tags omitted. The roster supports seven tags of up to 28 bytes each.") end
end
end
