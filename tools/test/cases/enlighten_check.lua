local function setting(time,action,expected)
    return {snapshot={time=time,server="InfiniteLeaftide",events={{type="command",text="/ub enlighten "..action}}},
        check=function(out,t)
            local found=false
            for _,r in ipairs(out.requests or {}) do if r.text==expected then found=true end end
            t.ok(found,action.." updates the enlightenment setting")
        end}
end

return {name="Retail enlightenment material check",steps={
    {snapshot={time=1,server="InfiniteLeaftide",char_ints={["390"]=5},events={{type="command",text="/ub enlighten status"}}},check=function(out,t)
        local found=false
        for _,r in ipairs(out.requests or {}) do if r.service=="inventory_counts" then found=true end end
        t.ok(found,"requests live material counts")
    end},
    {snapshot={time=2,server="InfiniteLeaftide",events={{type="result",id="ub_enl_check_1",ok=true,data={["Enlightenment Token"]=1}}}},check=function(out,t)
        local found=false
        for _,r in ipairs(out.requests or {}) do if r.text=="Material requirements met" then found=true end end
        t.ok(found,"one token meets level six requirements")
    end},
    setting(3,"enable","Auto-enlighten setting enabled"),
    setting(4,"toggle","Auto-enlighten setting disabled"),
    setting(5,"disable","Auto-enlighten setting disabled"),
    setting(6,"test","Enlightenment test mode enabled"),
    setting(7,"test","Enlightenment test mode disabled"),
    setting(8,"reset","Enlightenment check reset"),
    {snapshot={time=9,server="InfiniteLeaftide",char_ints={["390"]=7},events={{type="command",text="/ub enlighten check"}}},check=function() end},
    {snapshot={time=10,server="InfiniteLeaftide",events={{type="result",id="ub_enl_check_2",ok=true,
        data={["Enlightenment Token"]=1,["Enlightened Coin"]=69,["Weakly Enlightened Coin"]=10}}}},check=function(out,t)
        local messages={}
        for _,r in ipairs(out.requests or {}) do messages[r.text or ""]=true end
        t.ok(messages["Missing: 2 enlightenment token(s)"],"current holdings determine the token shortage")
        t.ok(messages["59 Enlightened Coins can be converted into 2 token(s)"],"excludes weak coins and rounds down")
    end}
}}
