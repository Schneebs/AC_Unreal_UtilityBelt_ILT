local id
local function tick(t,event,want,selected)
    return {snapshot=function()
        if event and event.type=="result" then event.id=id end
        return {time=t,player=5,character_name="Tester",server="InfiniteLeaftide",selected=selected or 42,inventory={{id=42,name="Ring",object_class=4,identified=true}},
            capabilities={gear_baseline=true,gear_check=true},events=event and {event} or {}}
    end,check=function(out,h)
        local result,reported
        for _,r in ipairs(out.requests or {}) do
            if r.service=="import" then result=r;id=r.id end
            if r.service=="notice" and string.find(r.text,"Ring (balanced): ClearUpgrade",1,true) then reported=true end
        end
        if t==6 then h.ok(reported,"delayed verdict names the original item and preset after selection changes") end
        h.ok((result and result.operation)==want,"expected gear request at "..t)
        if want=="gear_check" then h.ok(result.item==42 and result.preset=="balanced","button uses selected item and preset") end
        if want=="gear_check_result" then h.ok(result.token=="t1","poll owns its job") end
    end}
end
return {name="Selected inventory gear comparison",steps={
    tick(1,{type="click",id="ub_gear_check"},"gear_check"),
    tick(2,{type="result",ok=true,data={token="t1"}},nil,99),
    tick(3,nil,"gear_check_result",99),
    tick(4,{type="result",ok=true,data={waiting=true}},nil,99),
    tick(4.5,nil,"gear_check_result",99),
    tick(5,{type="result",ok=true,data={lines={"ClearUpgrade","Left ring gains +21"}}},nil,99),
    tick(6,{type="command",text="/ub gearbaseline check damage"},nil,99),
    tick(7,{type="command",text="/ub gearbaseline check invalid"},nil)
}}
