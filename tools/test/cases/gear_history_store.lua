local old={}
for i=1,100 do old[i]={id=i,name="Legacy ring "..i,explanation={string.rep("X",5000),string.rep("A",120),string.rep("B",120),string.rep("C",120)}} end
local state={ub_settings={},ub_data={gear_upgrade_log=old,user_note="keep this"}}
local last,expected= nil,1
local steps={}
local function step(time,ack)
    return {snapshot=function()
        local ev={}
        if ack and last then ev[1]={type="result",id=last.id,ok=true,data=last.operation=="gear_history_read" and {rows={},next=0,total=0,revision=100} or {ack="legacy-saved"}} end
        return {time=time,player=1,character_name="Tester",server="InfiniteLeaftide",inventory={},state=state,capabilities={gear_history=true},events=ev}
    end,check=function(o,h)
        if o.state then state=o.state end
        local found
        for _,r in ipairs(o.requests or {}) do if r.operation=="gear_history_append" or r.operation=="gear_history_read" then found=r end end
        if found and found.row then
            h.ok(found.order==expected and found.row.id==expected,"correct legacy ordinal "..expected)
            h.ok(#found.row.lines[1]==2 and #found.row.lines[1][1]<=3000 and table.concat(found.row.lines[1])==old[expected].explanation[1],"long original explanation round trips")
            h.ok(state.ub_data.gear_upgrade_log~=nil,"old store retained before final receipt")
            last=found
        elseif found then last=found end
        h.ok(state.ub_data.user_note=="keep this","unrelated data preserved")
        if time==112 then h.ok(state.ub_data.gear_upgrade_log==nil,"old store retired after confirmed complete migration") end
    end}
end
steps[#steps+1]=step(1,false);steps[#steps+1]=step(10,false);steps[#steps+1]=step(11,false)
for i=1,100 do
    local base=step(11+i,true);local original=base.snapshot
    base.snapshot=function() expected=i+1;return original() end;steps[#steps+1]=base
end
steps[#steps+1]=step(112,true)
return {name="Gear history survives dropped acknowledgments and generic state size",steps=steps}
