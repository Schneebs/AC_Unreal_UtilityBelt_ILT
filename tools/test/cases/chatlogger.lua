local function control(list,id)
    for _,c in ipairs(list or {}) do
        if c.id==id then return c end
        local child=control(c.children,id)
        if child then return child end
    end
end
local function disk(out)
    for _,r in ipairs(out.requests or {}) do if r.operation=="append_chat" then return r end end
end
local function event(id,value)
    return {id=id,value=value,type=value==nil and "click" or "change"}
end
local state={ub_settings={ChatLogger={SaveToFile=true,Rules={{Types={"Tell"},MessageFilter="wanted"}}}}}
local time=0
local function snap(events,chat,supported)
    time=time+1
    return {character_name="Reawakener",server="Schneenanigans",state=state,time=time,unix_time=3600+time,events=events or {},
        capabilities={chat_file_log=supported~=false},chat_events=chat or {}}
end
local function regex(text,pattern)
    if pattern=="(" then return nil end
    return string.find(text,pattern,1,true)~=nil
end
local request
return {name="Retail Chat Log",tryregextest=regex,steps={
    {snapshot=snap({event("ub_t_ChatLog")},{{serial=1,chat_type=4,text="wanted answer"},{serial=2,chat_type=3,text="ignored"},
        {serial=3,chat_type=2,text="wanted speech"},{serial=4,chat_type=3,text="wanted tell"}}),check=function(out,t)
        t.ok(control(out.ui,"ub_log_msg_1").text=="Tell  wanted tell","newest matching message first")
        t.ok(control(out.ui,"ub_log_msg_2").text=="OutgoingTell  wanted answer" and not control(out.ui,"ub_log_msg_3"),"parent tell rule includes outgoing and excludes speech")
        local found={}
        for _,r in ipairs(out.chat_subscriptions or {}) do found[r.id]=true end
        t.ok(found.bank and found.ub_log_3 and found.ub_log_4,"native subscription preserves required tools and includes both tell channels")
        request=disk(out)
        t.ok(request and #request.lines==2 and request.lines[1]=="1970-01-01T01:00:01.0000000Z|TELL|wanted answer","formatted disk batch in receipt order")
    end},
    {snapshot=function() return snap({{type="result",id=request.id,ok=false,error="unavailable"},event("ub_log_search","answer")},{{serial=4,chat_type=3,text="wanted tell"}}) end,
        check=function(out,t)
        t.ok(control(out.ui,"ub_log_msg_1").text=="OutgoingTell  wanted answer" and not control(out.ui,"ub_log_msg_2"),"display search filters without erasing history")
        t.ok(control(out.ui,"ub_log_retry") and not disk(out),"failed batch retained for explicit retry")
    end},
    {snapshot=function() return snap({event("ub_log_retry"),event("ub_log_search","")}) end,check=function(out,t)
        request=disk(out)
        t.ok(request and #request.lines==2,"retry writes original batch exactly once")
        t.ok(not control(out.ui,"ub_log_msg_3"),"replayed serial skipped")
    end},
    {snapshot=function() return snap({{type="result",id=request.id,ok=true},event("ub_log_type_6",true),event("ub_log_pattern","("),event("ub_log_save")}) end,check=function(out,t)
        t.ok(control(out.ui,"ub_log_status").text=="Enter a valid regular expression." and not disk(out),"invalid expression leaves rules unchanged")
    end},
    {snapshot=function() return snap({event("ub_log_pattern",""),event("ub_log_save")},{{serial=5,chat_type=21,text="Strike!"}},false) end,check=function(out,t)
        t.ok(out.state.ub_settings.ChatLogger.Rules[2].Types[1]==6,"editor persists retail rule shape")
        t.ok(control(out.ui,"ub_log_msg_1").text=="CombatEnemy  Strike!" and not disk(out),"old host keeps filtered session history")
    end},
    {snapshot=function() return snap({event("ub_log_edit_2"),event("ub_log_pattern","new"),event("ub_log_save"),event("ub_log_clear")}) end,check=function(out,t)
        t.ok(out.state.ub_settings.ChatLogger.Rules[2].MessageFilter=="new" and control(out.ui,"ub_log_empty"),"editing and clearing visible history")
    end},
    {snapshot=function() return snap({event("ub_log_remove_2"),event("ub_log_remove_1")}) end,check=function(out,t)
        local bank,extra=false,false
        for _,r in ipairs(out.chat_subscriptions or {}) do bank=bank or r.id=="bank" extra=extra or r.id=="ub_log_3" end
        t.ok(bank and not extra,"removing the last rule restores the manifest inbox")
    end}
}}
