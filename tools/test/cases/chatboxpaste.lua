local function step(i,expression,cap,check)
    return {snapshot={time=i,capabilities={chatbox_paste=cap},events={{type="command",text="/ub mexec "..expression}}},check=check}
end
local function notice(o,value)
    for _,r in ipairs(o.requests or {}) do if r.service=="notice" and r.text:find(value,1,true) then return true end end
end
return {name="Retail editable chat draft",steps={
    step(1,"chatboxpaste[test]",true,function(o,t)
        t.ok(o.action=="chatbox_paste" and o.text=="test" and notice(o,"1"),"accepts a string, queues local draft and returns success")
        for _,r in ipairs(o.requests or {}) do t.ok(r.service~="chat","no outgoing chat packet") end
    end),
    step(2,"chatboxpaste[test]",false,function(o,t) t.ok(o.action~="chatbox_paste" and notice(o,"0"),"no editable chat entry returns zero") end),
    step(3,"chatboxpaste[42]",true,function(o,t) t.ok(o.action~="chatbox_paste" and notice(o,"expects one string"),"rejects numeric argument") end)
}}
