local function has(out,text)
    for _,r in ipairs(out.requests or {}) do if r.text==text then return true end end
    return false
end
return {name="Retail StatusHUD diagnostics",steps={
    {snapshot={time=1,events={{type="command",text="/ub statushud test"}}},check=function(out,t)
        t.ok(has(out,"Test entry added - check StatusHUD"),"bare test adds the diagnostic entry")
    end},
    {snapshot={time=5,events={{type="command",text="/ub statushud debug"}}},check=function(out,t)
        t.ok(has(out,"Chat debug enabled"),"debug reports chat parsing option")
        t.ok(has(out,"Leaftide debug mode: disabled"),"debug reports ILT debug option")
    end}
}}