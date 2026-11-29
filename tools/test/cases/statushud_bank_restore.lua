local function find_row(node,id)
    if type(node)~="table" then return end
    if node.id==id then return node end
    for _,child in pairs(node) do
        local row=find_row(child,id)
        if row then return row end
    end
end
local function sample(time,chat)
    return {time=time,unix_time=1000+time,character_name="A",server="Infinite Leaftide",
        inventory={},state={ub_settings={StatusHUD={Enabled=true,AutoResetOnLogin=false,ShowLumPerHour=true}},
        ub_data={tracking={session={server="Infinite Leaftide",character="A",elapsed=50,at=1000,
            baselines={Luminance={value=100,offset=0}}}}}},
        events={{type="click",id="ub_grp_ILT"},{type="click",id="ub_i_Tracking"}},chat_events=chat or {}}
end
return {name="Restored StatusHUD bank rate",steps={
    {snapshot=sample(10),check=function(out,t)
        t.ok(find_row(out.ui,"ub_track_elapsed")~=nil,"restored tracking page opens before bank reply")
        t.ok(find_row(out.ui,"ub_track_rate_Luminance")==nil,"rate waits for current balance")
    end},
    {snapshot=sample(20,{{serial=1,sender_type="server",sender="",text="[BANK] Luminance: 170"}}),check=function(out,t)
        local row=find_row(out.ui,"ub_track_rate_Luminance")
        t.ok(row and row.text=="Luminance per hour: 3600","fresh balance uses retained baseline")
    end}
}}
