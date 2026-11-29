return {name="Bank trace observations",steps={
    {snapshot={time=1,character_name="Tester",server="InfiniteLeaftide",chat_events={
        {sender_type="server",text="[BANK] Pyreals: 123"},
        {sender_type="player",text="[BANK] Unknown"}}},check=function() end},
    {snapshot={time=2,character_name="Tester",server="InfiniteLeaftide",events={{type="command",text="/ub banktrace"}}},
        check=function(out,t)
            local balance,unknown=false,false
            for _,r in ipairs(out.requests or {}) do
                local line=r.text or ""
                balance=balance or line:find("parser=balance refresh=false prefixOffset=0",1,true)
                unknown=unknown or line:find("parser=unrecognized",1,true)
            end
            t.ok(balance,"reports server balance observation")
            t.ok(not unknown,"ignores player-authored bank messages")
        end}
}}
