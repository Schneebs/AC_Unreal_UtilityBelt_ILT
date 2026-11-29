local function step(time,level,event,count,send)
    return {snapshot={time=time,server="InfiniteLeaftide",position={cell=1,x=1,y=2,z=3},level=level,
        char_ints={["390"]=5},events=event and {event} or {}},check=function(out,t)
        local requested,sent=false,false
        for _,r in ipairs(out.requests or {}) do
            if r.service=="inventory_counts" then requested=true end
            if r.service=="chat" and r.text=="@enl" then sent=true end
        end
        t.ok(requested==count and sent==send,"automatic check and attempt at "..time)
    end}
end
local function reply(id)
    return {type="result",id="ub_enl_check_"..id,ok=true,data={["Enlightenment Token"]=1}}
end
return {name="Automatic enlightenment schedule",steps={
    step(1,279,{type="command",text="/ub enlighten enable"},false,false),
    step(31,279,nil,false,false),step(61,280,nil,true,false),
    step(62,280,reply(1),false,false),step(64,280,{type="command",text="/ub enlighten disable"},false,false),
    step(65,280,{type="command",text="/ub enlighten enable"},false,false),
    step(95,280,nil,true,false),step(96,280,reply(2),false,false),step(98,280,nil,false,false),
    step(100,280,nil,false,true),step(102,280,nil,false,false)
}}
