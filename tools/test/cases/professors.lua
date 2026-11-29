local function snap(t,command,events,chat,dialogs)
    return {time=t,player=1,server="Test",character_name="Test Character",
        objects={{id=44,name="Professor of Void Magic",object_class=37},{id=55,name="Professor of Life Magic",object_class=37}},
        events=events or (command and {{type="command",text=command}}) or {},chat_events=chat or {},enlightenment_dialogs=dialogs or {}}
end
local function find(out,op)
    for _,r in ipairs((out or {}).requests or {}) do if r.operation=="professor_"..op then return r end end
end
return {name="Professor lessons through the command queue",steps={
    {snapshot=snap(1,"/ub professor void 7"),check=function(out,t)local r=find(out,"tell");t.ok(r and r.target==44 and r.school=="Void" and r.level=="7","first lesson targets NPC GUID")end},
    {snapshot=snap(2,"/ub professor life 4"),check=function(out,t)t.ok(not find(out,"tell"),"second lesson waits")end},
    {snapshot=snap(3,nil,{{type="result",id="ub_prof_1_tell",ok=true}},{{sender_type="npc",sender="Other",text="I'm afraid you're lacking in funds.",chat_type=3}},
         {{type=7,context=77,prompt="Unrelated question"}}),check=function(out,t)t.ok(not find(out,"confirm"),"unrelated reply and dialog ignored")end},
    {snapshot=snap(4,nil,nil,nil,{{type=7,context=88,prompt="I can teach you Void Magic"}}),check=function(out,t)local r=find(out,"confirm");t.ok(r and r.context==88 and r.transaction==1,"teaching prompt is bound to active lesson")end},
    {snapshot=snap(5,nil,{{type="result",id="ub_prof_1_confirm",ok=true}},{{sender_type="server",text="You hand over 100 pyreals.",chat_type=0}}),check=function(out,t)local r=find(out,"tell");t.ok(r and r.target==55,"payment advances queue")end},
    {snapshot=snap(6,"/ub professor cancel"),check=function(out,t)t.ok(find(out,"cancel")~=nil,"cancel revokes native transaction")end},
    {snapshot=snap(30),check=function(out,t)t.ok(not find(out,"tell"),"canceled queue stays stopped")end}
}}
