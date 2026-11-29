local id,history,stored
local function tick(t,e,want,outcome)
    return {snapshot=function()
        if e and e.type=="result" then e.id=id end
        local ev=e and {e} or {}
        if history then ev[#ev+1]={type="result",id=history.id,ok=true,data=history.operation=="gear_history_read" and {rows={},next=0,total=0,revision=0} or {ack=history.token}};history=nil end
        return {time=t,player=1,server="InfiniteLeaftide",character_name="Tester",inventory={},capabilities={gear_check=true,gear_baseline=true,gear_history=true},events=ev}
    end,check=function(o,h)
        local sent
        for _,r in ipairs(o.requests or {}) do if r.operation=="gear_history_read" or r.operation=="gear_history_append" then history=r;if r.row then stored=r.row end elseif r.service=="import" then sent=r;id=r.id end end
        h.ok((sent and sent.operation)==want,"dry run request at "..t)
        if want=="gear_check" then h.ok(sent.item==9 and sent.observation=="corpse_token","uses observed item even after transfer") end
        if outcome then
            h.ok(not (o.state and o.state.ub_data and o.state.ub_data.gear_upgrade_log),"decision stays outside generic state")
        end
        if t==7 then h.ok(stored and stored.outcome=="unchanged" and stored.category=="Ring" and stored.lines[1][1]=="Downgrade: poor rating","protected ring persists exact scorer explanation") end
        if t==9 then h.ok(stored and stored.outcome=="would reject","off category records hypothetical rejection") end
        h.ok(o.action==nil,"dry run never emits a loot or item action")
    end}
end
local function obs(protected)
    return {type="gear_observation",id=9,category="Ring",name="Fallen ring",action="keep",rule="Quest exception",protected=protected,amount=1,token="corpse_token"}
end
return {name="Opt-in gear loot observer",steps={
    tick(1,obs(false)),tick(2,{type="command",text="/ub gearupgrade on"}),
    tick(3,obs(true),"gear_check"),tick(4,{type="result",ok=true,data={token="r"}}),
    tick(5,nil,"gear_check_result"),tick(6,{type="result",ok=true,data={lines={"Downgrade: poor rating"}}},nil,"unchanged"),
    tick(7,{type="command",text="/ub gearupgrade mode ring off"}),
    tick(8,obs(false),nil,"would reject"),
    tick(9,{type="command",text="/ub gearupgrade off"}),tick(10,obs(false))
}}
