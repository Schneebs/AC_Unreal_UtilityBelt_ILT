local function step(time,counts,query,expected,truncated)
    local inventory={}
    for id,count in ipairs(counts) do inventory[id]={id=id,name="Ancient Pyreal",count=count} end
    return {snapshot={time=time,character_name="Test",server="InfiniteLeaftide",inventory_revision=time,inventory_truncated=truncated,
        state={ub_settings={StatusHUD={Enabled=true}}},inventory=inventory,
        events=query and {{type="command",text="/ub statushud "..(query==true and "status" or query)}} or {}},check=function(out,t)
        if expected then
            for _,r in ipairs(out.requests or {}) do if r.text==expected then t.ok(true,"counts only settled gains") return end end
            t.ok(false,"missing expected inventory gain total")
        end
    end}
end
local chat_receipt=step(39,{165})
chat_receipt.snapshot.inventory_revision=nil
chat_receipt.snapshot.chat_events={{serial=1,sender_type="server",sender="",text="You found Ancient Pyreal."}}
return {name="StatusHUD settled stack acquisitions",steps={
    step(1,{50}),step(2,{25}),step(2.5,{25,25}),step(4,{25,25}),
    step(6,{25,35}),step(8,{25,35}),step(12,{25,35},true,"Session value: 3.70 coins"),
    step(13,{80}),step(14,{20},nil,nil,true),step(16,{100}),step(18,{100}),
    step(20,{100},true,"Session value: 3.70 coins"),
    step(22,{110}),step(23,{110},"stop"),step(25,{120}),step(27,{150},"start"),
    step(29,{150}),step(31,{150},true,"Session value: 3.70 coins"),
    step(33,{160}),step(35,{160}),step(37,{160},true,"Session value: 7.40 coins"),
    chat_receipt,step(41,{165}),step(43,{165}),step(45,{165},true,"Session value: 7.77 coins")
}}