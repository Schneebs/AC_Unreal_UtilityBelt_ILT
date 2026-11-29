local base="ub.roster"
local peer={instance="a",character="Alice",player=10,channels={base,"ub.tag.726564"}}
local function snap(time,events)
    return {time=time,server="A",player=40,character_name="Self",events=events or {},
        state={ub_settings={NetworkUI={Enabled=true}},ub_charstate={Networking={Tags={"other"}}}},
        client_bus={available=true,connected=true,instance="self",channels={base,"ub.tag.6F74686572"},peers={peer}}}
end
local function message(id)
    return {type="client_message",plugin="utilitybelt",channel=base,sender=id,character="Alice",player=10,data={operation="broadcast_command",command="/myquests",target_player=40,target_character="Self"}}
end
local function delayed(time)
    return snap(time,{{type="command",text="/ub bct red 1000 /myquests"}})
end
local function unsent(o,t) t.ok(not o.client_messages,"pending broadcast has not been sent") end
local offline=snap(4.5)
offline.client_bus.connected=false
local switched=snap(7)
switched.character_name="Alt"
local wrong=message("a")
wrong.data.target_character="Earlier character"
local replacement=snap(9)
replacement.client_bus={available=true,connected=true,instance="self",channels={base},peers={{instance="a",player=11,character="New",channels={base}}}}
local joining=snap(11,{{type="command",text="/ub bct red /myquests"}})
joining.client_bus={available=true,connected=true,instance="self",channels={},peers={peer}}
local solo=snap(14,{{type="command",text="/ub bc /myquests"}})
solo.client_bus=nil
local soloFiltered=snap(15,{{type="command",text="/ub bct red /myquests"}})
soloFiltered.client_bus=nil
return {name="broadcast callback integration",steps={
    {snapshot=snap(1,{{type="command",text="/ub bct red 500 /myquests"}}),check=function(o,t)
        t.ok(not o.client_messages and o.action~="command","local tag excluded and peer delayed")
    end},
    {snapshot=snap(1.49),check=function(o,t) t.ok(not o.client_messages,"early callback sends nothing") end},
    {snapshot=snap(1.5),check=function(o,t)
        local m=(o.client_messages or {})[1] or {}
        t.ok(m.to=="a" and m.channel==base and m.data.command=="/myquests","peer addressed at deadline")
    end},
    {snapshot=snap(2,{message("other")}),check=function(o,t)t.ok(o.action~="command" and not o.client_messages,"unknown peer ignored and delivery not repeated") end},
    {snapshot=snap(3,{message("a")}),check=function(o,t)t.ok(o.action=="command" and o.text=="/myquests","roster peer dispatches game action") end},
    {snapshot=delayed(4),check=unsent},
    {snapshot=offline,check=unsent},
    {snapshot=snap(5.1),check=function(o,t)t.ok(not o.client_messages,"disconnect cancels pending deliveries") end},
    {snapshot=delayed(6),check=unsent},
    {snapshot=switched,check=function(o,t)t.ok(not o.client_messages,"character change cancels pending deliveries") end},
    {snapshot=delayed(8),check=unsent},
    {snapshot=replacement,check=function(o,t)t.ok(not o.client_messages,"peer character change cancels delivery") end},
    {snapshot=snap(10,{wrong}),check=function(o,t)t.ok(o.action~="command","recipient rejects message for earlier character") end},
    {snapshot=joining,check=function(o,t)t.ok(o.client_channels and not o.client_messages,"join channel before sending") end},
    {snapshot=snap(11.1),check=function(o,t)t.ok((o.client_messages or {})[1] and o.client_messages[1].to=="a","queued command delivered after channel join") end},
    {snapshot=snap(13,{{type="command",text="/ub bc /say "..string.rep("x",510)}}),check=function(o,t)
        local reported=false
        for _,r in ipairs(o.requests or {}) do
            if r.service=="notice" and string.find(r.text,"512 bytes",1,true) then reported=true end
        end
        t.ok(reported and not o.client_messages,"oversized broadcast is reported before delivery")
    end},
    {snapshot=solo,check=function(o,t)t.ok(o.action=="command" and o.text=="/myquests" and not o.client_messages,"sender executes broadcast without a relay") end},
    {snapshot=soloFiltered,check=function(o,t)t.ok(o.action~="command" and not o.client_messages,"offline sender still respects tags") end}
}}
