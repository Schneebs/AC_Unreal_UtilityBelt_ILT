-- A decision logged just before a character switch is saved under the character that logged it, and a history read
-- that fails once (a passing file lock) is retried instead of turning history off for the session.
local function copy(v) if type(v)~="table" then return v end local t={} for k,x in pairs(v) do t[k]=copy(x) end return t end
local fs,last,fail_reads,fail_saves={}, {},0,0
local function serve()
    local ev={}
    for _,r in ipairs(last) do
        local path=r.group.."/"..r.name
        if r.operation=="list" and string.find(path,"-Charlie-",1,true) and not fs[path] then
            -- Charlie already has a history file, and its first read fails
            fs[path]={schema=1,revision=1,rows={{token="c0",id=1,name="Old",outcome="would keep"}},tokens={"c0"}};fail_reads=1
        end
        if r.operation=="list" then ev[#ev+1]={type="result",id=r.id,ok=true,names={},exists=fs[path]~=nil}
        elseif r.operation=="read" then
            if fail_reads>0 then fail_reads=fail_reads-1;ev[#ev+1]={type="result",id=r.id,ok=false,error="locked"}
            else ev[#ev+1]={type="result",id=r.id,ok=true,data=copy(fs[path])} end
        elseif r.operation=="save" then
            if fail_saves>0 then fail_saves=fail_saves-1;ev[#ev+1]={type="result",id=r.id,ok=false,error="disk full"}
            else fs[path]=copy(r.data);ev[#ev+1]={type="result",id=r.id,ok=true} end
        end
    end
    last={}
    return ev
end
local t,steps,state=0,{},{ub_settings={},ub_data={}}
local function step(character,event,check,dt)
    t=t+(dt or 1)
    local now=t
    steps[#steps+1]={snapshot=function()
        local ev=serve()
        if event then ev[#ev+1]=event end
        return {time=now,player=1,server="InfiniteLeaftide",character_name=character,inventory={},state=state,events=ev}
    end,check=function(o,h)
        if o.state then state=o.state end
        for _,r in ipairs(o.requests or {}) do
            if r.service=="profiles" and r.group=="gear_history" then last[#last+1]=r end
        end
        if check then check(o,h) end
    end}
end
local function obs(token) return {type="gear_observation",id=9,category="Ring",name="Fallen ring",action="keep",rule="",protected=false,amount=1,token=token} end
local function rows_of(character)
    for path,doc in pairs(fs) do
        if string.find(path,"InfiniteLeaftide-"..character.."-",1,true) then return doc.rows end
    end
    return {}
end
local function has(character,token) for _,r in ipairs(rows_of(character)) do if r.token==token then return true end end return false end
step("Alpha",{type="command",text="/ub gearupgrade on"})
step("Alpha",{type="command",text="/ub gearupgrade mode ring off"})
step("Alpha",obs("a1"))
for _=1,5 do step("Alpha") end
step("Alpha",nil,function(_,h) h.ok(has("Alpha","a1"),"first decision saved for Alpha") end)
-- logged one tick before the switch, inside the two-second save throttle
step("Alpha",obs("a2"),nil,0.1)
step("Bravo",nil,nil,0.1)
for _=1,4 do step("Bravo") end
step("Bravo",nil,function(_,h)
    h.ok(has("Alpha","a2"),"decision logged just before the switch saved under Alpha")
    h.ok(not has("Bravo","a2"),"and not under Bravo")
end)
step("Charlie",obs("c1"))
step("Charlie",nil,function(_,h) h.ok(not has("Charlie","c1"),"nothing saved while the file could not be read") end)
for _=1,6 do step("Charlie",nil,nil,10) end
for _=1,4 do step("Charlie") end
step("Charlie",nil,function(_,h)
    h.ok(has("Charlie","c0"),"existing rows kept after the retried read")
    h.ok(has("Charlie","c1"),"decision logged during the failed read saved after the retry")
end)
-- Delta logs a decision and switches away before its history file has even been looked up, and the first save of
-- the departing rows fails: they still end up in Delta's file, beside the rows already there.
step("Delta")
step("Delta",obs("d1"),function() fail_saves=1 end)
step("Echo",nil,nil,0.1)
for _=1,12 do step("Echo") end
step("Echo",nil,function(_,h)
    h.ok(has("Delta","d1"),"decision logged before Delta's file loaded saved under Delta after a failed save")
    h.ok(not has("Echo","d1"),"and not under Echo")
end)
-- Foxtrot's departing save keeps failing and the player comes back: the active store takes the rows over, and the
-- old departing document is never written over what the active store saves.
step("Foxtrot")
step("Foxtrot",obs("f1"),function() fail_saves=3 end)
step("Golf",nil,nil,0.1)
for _=1,4 do step("Golf") end
step("Foxtrot",obs("f2"))
for _=1,12 do step("Foxtrot") end
step("Foxtrot",nil,function(_,h)
    h.ok(has("Foxtrot","f1") and has("Foxtrot","f2"),"rows from before and after the return both saved under Foxtrot")
end)
for _=1,6 do step("Foxtrot",nil,nil,5) end
step("Foxtrot",nil,function(_,h)
    h.ok(has("Foxtrot","f2"),"no late departing save overwrote the newer row")
end)
return {name="Gear history keeps rows across a character switch and retries a failed read",steps=steps}
