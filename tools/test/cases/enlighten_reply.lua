local function step(time,cmd,sender,text,expected)
    return {snapshot={time=time,server="InfiniteLeaftide",position={cell=1,x=1,y=2,z=3},char_ints={["390"]=4},
        events=cmd and {{type="command",text="/ub enlighten now"}} or {},
        chat_events=text and {{sender_type=sender,text=text}} or {}},check=function(out,t)
        local found=false
        for _,r in ipairs(out.requests or {}) do
            if r.text and (r.text:find("Server confirmed enlightenment",1,true) or r.text:find("Enlightenment stopped:",1,true)) then found=r.text end
        end
        t.ok(found==(expected or false),"server outcome at "..time)
    end}
end
return {name="Enlightenment server replies",steps={
    step(1,true),step(3),step(5),step(6,false,"player","You have been enlightened"),
    step(7,false,"server","You must be outside","Enlightenment stopped: You must be outside"),
    step(8,true),step(10),step(12),step(13,false,"server","Enlightenment successful!","Server confirmed enlightenment")
}}
