local message=string.rep("é",2050)
local burst={}
for i=1,66 do
    burst[i]={serial=i,chat_type=3,text=i==65 and ("line\r\nbreak") or i==66 and message or "hello"}
end
local settings={ub_settings={ChatLogger={SaveToFile=true,Rules={{Types={3},MessageFilter=""}}}}}
local function snapshot(t,chat,events)
    return {time=t,unix_time=t,character_name="Reawakener",server="Schneenanigans",state=settings,
        capabilities={chat_file_log=true},events=events or {},chat_events=chat or {}}
end
local function batch(out)
    for _,r in ipairs(out.requests or {}) do if r.operation=="append_chat" then return r end end
end
local first
return {name="Chat Log file batches",steps={
    {snapshot=snapshot(1,burst),check=function(out,t)
        first=batch(out)
        t.ok(first and #first.lines==64,"one native batch holds 64 short messages")
    end},
    {snapshot=function() return snapshot(2,nil,{{type="result",id=first.id,ok=true}}) end,check=function(out,t)
        local rest=batch(out)
        t.ok(rest and #rest.lines==2 and string.find(rest.lines[1],"line break",1,true),"remainder follows acknowledgement with embedded newline folded")
        t.ok(rest and #rest.lines[2]<=4096 and utf8.len(rest.lines[2])~=nil,"maximum-length disk line preserves UTF-8")
    end}
}}
