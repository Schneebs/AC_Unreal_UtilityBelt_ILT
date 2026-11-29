local function login(time,character,reset,expected)
    return {snapshot={time=time,unix_time=1000+time,character_name=character,server="World",
        state={ub_settings={StatusHUD={AutoResetOnLogin=reset}},ub_data={tracking={session={server="World",character="A",
            counts={["ancient pyreal"]=100},elapsed=50,at=990}}}},events={{type="command",text="/ub statushud status"}}},
        check=function(out,t)
            for _,r in ipairs(out.requests or {}) do
                if r.text==expected then t.ok(true,"restores only the selected character's retained session") return end
            end
            t.ok(false,"missing expected session total")
        end}
end
return {name="StatusHUD login reset preference",steps={
    login(10,"A",false,"Session value: 37.00 coins"),login(15,"B",false,"Session value: 0.00 coins"),
    login(20,"A",true,"Session value: 0.00 coins")
}}