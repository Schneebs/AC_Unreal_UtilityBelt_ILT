local function batch(first,last)
    local rows={}
    for i=first,last do
        rows[#rows+1]={sender_type="server",text='flag'..i..' - 1 solves (0)"Test" 10 0'}
    end
    return rows
end
local function step(time,first,last,more)
    return {snapshot={time=time,unix_time=1700000000,character_name="Large List",server="A",player=1,
            events=time==1 and {{type="command",text="/ub myquests"}} or {},chat_more=more,chat_events=batch(first,last)},
        check=function(out,t)
            local patch=out.quest_tracker
            t.ok(patch and patch.refreshing==(time<8),"refresh tracks pending batches")
            if first<=last and patch then
                local changes=patch.changes or {}
                t.ok(changes[#changes] and changes[#changes].key=="flag"..last,"last flag delivered")
                local count,ordered=0,true
                for _,row in ipairs(changes) do
                    if row.op=="row" then
                        ordered=ordered and row.key=="flag"..(first+count)
                        count=count+1
                    end
                end
                t.ok(ordered and count==last-first+1,"preserve every flag in order")
            end
        end}
end
return {name="Quest list spanning native chat batches",steps={
    step(1,1,0,false),step(2,1,128,true),step(3,129,256,true),
    step(4,257,384,true),step(5,385,512,true),step(6,513,513,false),step(8,1,0,false)
}}
