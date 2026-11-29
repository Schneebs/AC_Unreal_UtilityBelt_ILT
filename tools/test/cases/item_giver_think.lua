local function step(time,command,held,expected,owner,service)
    local event=command and {type="command",text=command}
    return {snapshot={time=time,player=1,character_name=owner or "Test Giver",server="World",
        objects={{id=3,object_class=37,name="Collector",distance=2}},
        inventory=held and {{id=8,name="Stone",count=3}} or {},events=event and {event} or {}},
        check=function(out,t)
            local messages=0
            for _,request in ipairs(out.requests or {}) do
                if (request.text or ""):sub(1,19)=="ItemGiver finished:" then
                    messages=messages+1
                    t.ok(request.text==expected,"retail completion text")
                    t.ok(request.service==(service or "chat"),"selected reporting channel")
                    if request.service=="chat" then t.ok(request.recipient=="Test Giver","sent only to original character") end
                end
            end
            t.ok(messages==(expected and 1 or 0),"exactly one completion message when expected")
        end}
end
return {name="Retail ItemGiver ThinkOrWrite",steps={
    step(1,"/ub give Stone to Collector",true),
    step(2,nil,false,"ItemGiver finished: stone to Collector. took 1s to give 1 item(s). 0",nil,"notice"),
    step(4,"/ub opt set InventoryManager.IGThink true",true),
    step(6,"/ub give Stone to Collector",true),
    step(68,nil,false),
    step(70,nil,false,"ItemGiver finished: stone to Collector. took 1m 2s to give 1 item(s). 0"),
    step(71,"/ub give Stone to Collector",true),
    step(72,"/ub give cancel",true,"ItemGiver finished: stone to Collector. took 1s to give 0 item(s). 1"),
    step(75,"/ub ig Supply to Collector",true),
    step(77,"/ub give cancel",true,"ItemGiver finished: Supply.utl to Collector. took 2s to give 0 item(s). 0"),
    step(80,"/ub ig Supply to Collector",true),
    step(81,nil,true,nil,"Other Character"),
}}
