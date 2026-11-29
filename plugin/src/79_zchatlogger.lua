-- Retail ChatLogger rules and session history. The native inbox delivers only the
-- categories needed by active rules, alongside the other tools' manifest subscriptions.
do
local names={[0]="Broadcast",[2]="Speech",[3]="Tell",[4]="OutgoingTell",[5]="System",[6]="Combat",[7]="Magic",
    [8]="Channel",[9]="ChannelSend",[10]="Social",[11]="SocialSend",[12]="Emote",[13]="Advancement",[14]="Abuse",
    [15]="Help",[16]="Appraisal",[17]="Spellcasting",[18]="Allegiance",[19]="Fellowship",[20]="WorldBroadcast",
    [21]="CombatEnemy",[22]="CombatSelf",[23]="Recall",[24]="Craft",[25]="Salvaging",[27]="General",[28]="Trade",
    [29]="LFG",[30]="Roleplay",[31]="AdminTell",[32]="Olthoi",[33]="Society",[34]="ILTBanking"}
local parent={[4]=3,[9]=8,[11]=10,[21]=6,[22]=6}
local log={}
settings.chatlog=log
function log.reset()
    log.rows,log.selected,log.pattern,log.search,log.page,log.rule_page={},{},"","",1,1
    log.editing,log.status,log.subscription_key=nil,"",""
    log.last_serial,log.disk,log.disk_bytes,log.disk_seq,log.skipped,log.displayed=0,{},0,0,0,{}
    log.pending,log.disk_error,log.disk_supported=nil,nil,false
end
log.reset()

local function rules()
    return opt("ChatLogger.Rules") or {}
end

local function type_ids(rule)
    local ids={}
    if type(rule)~="table" or type(rule.Types)~="table" then return ids end
    for _,v in ipairs(rule.Types) do
        local id=tonumber(v)
        if not id and type(v)=="string" then
            for n,name in pairs(names) do if string.lower(name)==string.lower(v) then id=n break end end
        end
        if id and names[id] then ids[id]=true end
    end
    return ids
end

local function matches(text,pattern)
    return pattern=="" or (tryregextest and tryregextest(text,pattern)==true)
end

-- Stamped from the checked-in manifest by build-plugin.ps1.
local base={ -- CHATLOGGER_MANIFEST_RULES
}

local function short_text(text,limit)
    return string.sub(text,1,chat.prefix_end(text,limit))
end

local function disk_line(s,e,id,text)
    local age=math.max(0,(s.time or 0)-(e.time or s.time or 0))
    local timestamp=(s.unix_time or 0)+(((s.clock_parts or {}).utc or {}).fraction or 0)/10000000-age
    local whole=math.floor(timestamp)
    local date=format_utc(whole)
    local name=({[20]="World Broadcast",[31]="Admin Tell"})[id] or names[id]
    local prefix=string.sub(date,1,10).."T"..string.sub(date,12)..string.format(":%02d.%07dZ|%s|",whole%60,
        math.floor((timestamp-whole)*10000000),string.upper(name))
    local start=1
    local parts={}
    while true do
        local cr=string.findplain(text,"\r",start)
        local lf=string.findplain(text,"\n",start)
        local i=cr and lf and math.min(cr,lf) or cr or lf
        if not i then parts[#parts+1]=string.sub(text,start) break end
        parts[#parts+1]=string.sub(text,start,i-1).." "
        start=i+1
        if cr==i and lf==start then start=start+1 end
    end
    return prefix..short_text(table.concat(parts),4096-#prefix)
end

local function flush_disk(s,requests)
    for _,e in ipairs(s.events or {}) do
        if e.type=="result" and log.pending and e.id==log.pending.id then
            if e.ok then
                local rest={}
                for i=log.pending.count+1,#log.disk do rest[#rest+1]=log.disk[i] end
                log.disk,log.disk_bytes=rest,log.disk_bytes-log.pending.bytes
            else
                log.disk_error="Chat file write failed: "..tostring(e.error or "unknown error")
            end
            log.pending=nil
        end
    end
    if #log.disk==0 or log.pending or log.disk_error or not log.disk_supported then return end
    local lines,bytes={},0
    for _,line in ipairs(log.disk) do
        if #lines==64 or bytes+#line>16384 then break end
        lines[#lines+1]=line
        bytes=bytes+#line
    end
    log.disk_seq=log.disk_seq+1
    local id="ub_chatlog_"..log.disk_seq
    requests[#requests+1]={id=id,service="log",operation="append_chat",lines=lines}
    log.pending={id=id,count=#lines,bytes=bytes}
end

function log.tick(s,out,requests)
    log.disk_supported=(s.capabilities or {}).chat_file_log==true
    local by_type={}
    for _,rule in ipairs(rules()) do
        for id in pairs(type_ids(rule)) do
            by_type[id]=by_type[id] or {}
            by_type[id][#by_type[id]+1]=tostring(rule.MessageFilter or "")
        end
    end
    local types={}
    for id=0,32 do
        -- The Unreal client uses 32 for Society. Retail reserves 32 for Olthoi.
        local retail=id==32 and 33 or id
        if by_type[parent[retail] or retail] then types[#types+1]=id end
    end
    local key=table.concat(types,",")
    if key~=log.subscription_key then
        local subs=deep_copy(base)
        if #subs+#types<=32 then
            for _,id in ipairs(types) do subs[#subs+1]={id="ub_log_"..id,chat_type=id} end
        else
            subs={} -- Every sender category together already covers the manifest rules.
            for _,sender in ipairs({"server","player","vendor","npc","unknown"}) do
                subs[#subs+1]={id="ub_log_"..sender,sender_type=sender}
            end
        end
        out.chat_subscriptions=subs
        log.subscription_key=key
    end
    for _,e in ipairs(s.chat_events or {}) do
        local serial=e.serial or 0
        if serial==0 or serial>log.last_serial then
            log.last_serial=math.max(serial,log.last_serial)
            local id=e.chat_type or e.color
            if id==32 then id=33 end
            local text=trim(tostring(e.text or e.raw_text or ""))
            for _,pattern in ipairs(by_type[parent[id] or id] or {}) do
                if matches(text,pattern) then
                    local clock=(s.clock_parts or {})["local"]
                    local tm=""
                    if clock then
                        local seconds=(clock.hour*3600+clock.minute*60+clock.second-math.floor(math.max(0,(s.time or 0)-(e.time or s.time or 0))))%86400
                        tm=string.format("%02d:%02d ",seconds//3600,seconds%3600//60)
                    end
                    if #log.rows>=200 then table.remove(log.rows,1) end
                    log.rows[#log.rows+1]={text=text,heading=tm..names[id]}
                    if log.disk_supported and opt("ChatLogger.SaveToFile") then
                        local line=disk_line(s,e,parent[id] or id,text)
                        if #log.disk<2048 and log.disk_bytes+#line<=262144 then
                            log.disk[#log.disk+1]=line
                            log.disk_bytes=log.disk_bytes+#line
                        else
                            log.skipped=log.skipped+1
                        end
                    end
                    break
                end
            end
        end
    end
    flush_disk(s,requests)
end

local function reset_editor()
    log.selected,log.pattern,log.editing={}, "", nil
end

function log.events(s)
    for _,e in ipairs(s.events or {}) do
        local id=e.id or ""
        if e.type=="change" then
            if id=="ub_log_search" then log.search,log.page=tostring(e.value or ""),1
            elseif id=="ub_log_pattern" then log.pattern=tostring(e.value or "")
            elseif starts_with(id,"ub_log_type_") then
                local n=tonumber(string.sub(id,13))
                if n and names[n] then log.selected[n]=e.value==true or nil end
            end
        elseif e.type=="click" and starts_with(id,"ub_log_") then
            local list=rules()
            if id=="ub_log_save" then
                if not next(log.selected) then log.status="Select at least one chat type."
                elseif log.pattern~="" and (not tryregextest or tryregextest("",log.pattern)==nil) then log.status="Enter a valid regular expression."
                else
                    local types={}
                    for n=0,34 do if log.selected[n] then types[#types+1]=n end end
                    local updated=deep_copy(list)
                    updated[log.editing or (#updated+1)]={Types=types,MessageFilter=log.pattern}
                    settings_put(settings.by_name["chatlogger.rules"],updated)
                    log.status=""
                    reset_editor()
                end
            elseif starts_with(id,"ub_log_msg_") then
                local row=(log.displayed or {})[tonumber(string.sub(id,12))]
                if row then chat_line(row.heading.."  "..row.text) end
            elseif id=="ub_log_retry" then log.disk_error=nil
            elseif id=="ub_log_cancel" then reset_editor()
            elseif id=="ub_log_clear" then log.rows,log.page={},1
            elseif id=="ub_log_history_prev" then log.page=math.max(1,log.page-1)
            elseif id=="ub_log_history_next" then log.page=log.page+1
            elseif id=="ub_log_rules_prev" then log.rule_page=math.max(1,log.rule_page-1)
            elseif id=="ub_log_rules_next" then log.rule_page=log.rule_page+1
            elseif starts_with(id,"ub_log_edit_") then
                local n=tonumber(string.sub(id,13))
                if n and type(list[n])=="table" then
                    log.editing,log.pattern,log.selected=n,tostring(list[n].MessageFilter or ""),type_ids(list[n])
                end
            elseif starts_with(id,"ub_log_remove_") then
                local n=tonumber(string.sub(id,15))
                if n and list[n] then
                    local updated=deep_copy(list)
                    table.remove(updated,n)
                    settings_put(settings.by_name["chatlogger.rules"],updated)
                    reset_editor()
                end
            end
        end
    end
end

function log.page_controls()
    local visible={}
    for i=#log.rows,1,-1 do
        if matches(log.rows[i].text,log.search) then visible[#visible+1]=log.rows[i] end
    end
    local first,last,pages,page=w_page_bounds(#visible,log.page,8)
    log.page=page
    log.displayed={}
    local history={{id="ub_log_search",type="input",text="Filter messages (regex)",value=log.search},w_button("ub_log_clear","Clear history")}
    if #visible==0 then history[#history+1]=w_text("ub_log_empty","No matching messages.") end
    for i=first,last do
        local row=visible[i]
        log.displayed[i]=row
        history[#history+1]=w_button("ub_log_msg_"..i,row.heading.."  "..short_text(row.text,400),{tooltip="Print the full message in chat"})
    end
    if pages>1 then history[#history+1]=w_pager("ub_log_history",page,pages) end
    local editor={{id="ub_log_pattern",type="input",text="Message regex",value=log.pattern}}
    local row={}
    for i=0,34 do
        if names[i] and not parent[i] then
            row[#row+1]={type="checkbox",id="ub_log_type_"..i,text=names[i],value=log.selected[i]==true}
            if #row==3 or i==34 then editor[#editor+1]=w_row("ub_log_types_"..i,row) row={} end
        end
    end
    editor[#editor+1]=w_row("ub_log_edit_actions",{w_button("ub_log_save",log.editing and "Save changes" or "Add rule"),
        log.editing and w_button("ub_log_cancel","Cancel")})
    if log.status~="" then editor[#editor+1]=w_text("ub_log_status",log.status) end
    local list=rules()
    first,last,pages,log.rule_page=w_page_bounds(#list,log.rule_page,5)
    for i=first,last do
        local desc={}
        local ids=type_ids(list[i])
        for n=0,34 do if ids[n] then desc[#desc+1]=names[n] end end
        local pattern=type(list[i])=="table" and list[i].MessageFilter or ""
        editor[#editor+1]=w_row("ub_log_rule_"..i,{w_label("ub_log_desc_"..i,table.concat(desc,", ").."  "..tostring(pattern or "")),
            w_button("ub_log_edit_"..i,"Edit"),w_button("ub_log_remove_"..i,"Remove")})
    end
    if pages>1 then editor[#editor+1]=w_pager("ub_log_rules",log.rule_page,pages) end
    if log.disk_supported then
        editor[#editor+1]=w_setting_check("ChatLogger.SaveToFile","Save matching messages to chat.txt")
    elseif opt("ChatLogger.SaveToFile") then
        editor[#editor+1]=w_text("ub_log_file","File logging requires a newer client. Messages are available in session history.")
    end
    if log.disk_error then
        editor[#editor+1]=w_text("ub_log_error",log.disk_error)
        editor[#editor+1]=w_button("ub_log_retry","Retry file write")
    end
    if log.skipped>0 then editor[#editor+1]=w_text("ub_log_skipped",log.skipped.." messages exceeded the file write backlog.") end
    return {w_section("ub_log_history","Chat history",history),w_section("ub_log_editor","Capture rules",editor)}
end
end
