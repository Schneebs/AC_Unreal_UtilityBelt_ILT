do
local p={waiting={},serial=0}
ilt_commands.professor=p
local schools={creature="Creature",item="Item",life="Life",war="War",void="Void"}
function p.cancel()
    p.waiting={}
    p.current=nil
end
function p.enqueue(school,level,id)
    if not schools[school] or type(level)~="string" or (#level>0 and (#level~=1 or not string.findplain("0123456789",level))) or not id or id==0 then return false end
    p.serial=p.serial+1
    p.waiting[#p.waiting+1]={id=id,name="Professor of "..schools[school].." Magic",level=level,serial=p.serial}
    return true
end
function p.advance(now,timeout)
    local job=p.current
    if job and now-job.started>timeout then
        p.current=nil
        return nil,"Professor command timed out"
    end
    if not job then
        job=table.remove(p.waiting,1)
        if not job then return end
        p.current=job
        job.started=now
    end
    if job.sent and now-job.sent<=15 then return end
    job.sent=now
    return job
end
function p.reply(sender,text,color)
    local j=p.current
    if not j or not j.sent then return false end
    local prefix=j.name..' tells you, "'
    if string.sub(text,1,#prefix)==prefix then sender=j.name text=string.sub(text,#prefix+1) end
    if color==3 and sender==j.name and (string.findplain(text,"I'm afraid you're lacking in funds.")==1 or string.findplain(text,"I'm afraid you are not skilled enough")==1) then
        p.current=nil
        return true
    end
    if color==0 and j.confirmed and string.findplain(text,"You hand over ")==1 then
        p.current=nil
        return true
    end
    return false
end
end
do
local p=ilt_commands.professor
local function request(j,op)
    return {id="ub_prof_"..j.serial.."_"..op,service="chat",operation="professor_"..op,school=string.sub(j.name,14,-7),level=j.level,target=j.id,transaction=j.serial}
end
function p.command(rest,snapshot,requests)
    local input=trim(rest or "")
    if input=="cancel" then
        if p.current then requests[#requests+1]=request(p.current,"cancel") end
        p.purge(requests)
        p.cancel()
        chat_line("Finished")
        return
    end
    local school=input
    local level=string.sub(input,-1)
    if #level==1 and string.findplain("0123456789",level) then school=trim(string.sub(input,1,-2)) else level="" end
    local name="Professor of "..string.upper(string.sub(school,1,1))..string.sub(school,2).." Magic"
    for _,o in ipairs(snapshot.objects or {}) do
        if o.name==name and o.object_class==37 and p.enqueue(school,level,o.id) then return end
    end
    chat_line("Unable to find nearby "..name)
end
function p.tick(s,now,requests)
    local j=p.current
    if j then
        for _,e in ipairs(s.events or {}) do
            if e.type=="result" and e.id==request(j,"tell").id then j.delivered=e.ok==true end
            if e.type=="result" and e.id==request(j,"confirm").id then
                j.confirming=nil
                j.confirmed=e.ok==true
            end
        end
        if j.delivered then
            for _,e in ipairs(s.chat_events or {}) do
                local text=e.raw_text or e.text or ""
                if (e.sender_type=="npc" or e.sender_type=="server") and p.reply(e.sender,text,e.chat_type) then break end
            end
        end
        if p.current and j.delivered and not j.confirmed and not j.confirming then
            for _,dialog in ipairs(s.enlightenment_dialogs or {}) do
                if dialog.type==7 and string.findplain(dialog.prompt or "","I can teach you")==1 then
                    local r=request(j,"confirm")
                    r.context=dialog.context
                    requests[#requests+1]=r
                    j.confirming=true
                    return
                end
            end
        end
    end
    local job,err=p.advance(now,tonumber(opt("Spells.Timeout")) or 600)
    if err then chat_line(err) end
    if job and not job.confirmed then requests[#requests+1]=request(job,"tell") end
end
end
