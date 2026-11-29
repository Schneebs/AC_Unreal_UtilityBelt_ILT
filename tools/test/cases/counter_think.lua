local function snapshot(time,command)
    return {time=time,character_name="Test Character",player=17,objects={{id=20,player=true,distance=4}},
        events=command and {{type="command",text=command}} or {},inventory={}}
end
local function delivered(out, t, expected)
    for _,r in ipairs(out.requests or {}) do
        if r.service=="chat" and r.text==expected then
            t.ok(r.recipient=="Test Character" and r.operation=="send","result is a private tell to this character")
            return
        end
    end
    t.ok(false,"expected retail result: "..expected)
end
return {name="Counter results for retail meta listeners",steps={
    {snapshot=snapshot(1,"/ub count player 20 debug think"),check=function(out,t)
        delivered(out,t,"Counter: Player Count: 1")
        local displayed=false
        for _,r in ipairs(out.requests or {}) do if r.service=="notice" and r.text=="Player Count: 1" then displayed=true end end
        t.ok(displayed,"player also sees the existing local count")
    end},
    {snapshot=snapshot(3,"/ub count profile My Loot.UTL think debug"),check=function(out,t)
        local imported=false
        for _,r in ipairs(out.requests or {}) do if r.service=="import" and r.name=="My Loot.UTL" then imported=true end end
        t.ok(imported,"profile filename with spaces excludes both options")
    end},
    {snapshot=function()local s=snapshot(5);s.events={{type="result",id="ub_count_profile_1",ok=true,data={loot_rules={}}}};return s end,
     check=function(out,t)delivered(out,t,"Counter: Item Count: My Loot.UTL - 0")end},
    {snapshot=snapshot(7),check=function(out,t)delivered(out,t,"Counter: Total Item Count: 0")end},
}}
