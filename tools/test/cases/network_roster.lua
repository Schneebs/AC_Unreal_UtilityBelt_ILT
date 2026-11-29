local base,tag="ub.roster","ub.tag.526564205465616D"
local bus={available=true,connected=true,instance="here",channels={base,tag},peers={
    {instance="a",character="Alice",player=10,channels={base,tag}},
    {instance="b",character="Bob",player=20,channels={base}},
    {instance="other",character="Unrelated",player=30,channels={"different"}},
    {instance="here",character="Self",player=40,channels={base,tag}}}}
local function step(time,enabled,busState,cmd,expected,excluded,channels)
    return {restart=true,snapshot={time=time,server="A",character_name="Self",events={{type="command",text="/ub netclients "..cmd}},
        state={ub_settings={NetworkUI={Enabled=enabled}},ub_charstate={Networking={Tags={"Red Team"}}}},
        client_bus=busState},check=function(o,t)
        local msgs={}
        for _,r in ipairs(o.requests or {}) do if r.service=="notice" then msgs[#msgs+1]=r.text end end
        local text=table.concat(msgs," ")
        t.ok(string.find(text,expected,1,true)~=nil,expected)
        if excluded then t.ok(not string.find(text,excluded,1,true),"filtered "..excluded) end
        t.ok(not o.client_messages,"does not dispatch messages")
        if channels then t.ok(o.client_channels and table.concat(o.client_channels,",")==channels,"publishes only expected subscriptions")
        else t.ok(o.client_channels==nil,"unchanged subscriptions omitted") end
    end}
end
return {name="local network roster",steps={
    step(1,false,bus,"","Enable Network UI","Alice",""),
    step(2,true,{available=true,connected=false,channels={}},"","Connecting",nil,base..","..tag),
    step(3,true,bus,'"Red Team",Other',"Alice","Bob"),
    step(4,true,bus,'"red team"',"No net clients","Alice"),
    step(5,true,bus,"","Bob","Unrelated"),
    step(6,true,nil,"","unavailable","Self"),
    step(7,true,bus,'"Unfinished',"Usage","Alice")
}}
