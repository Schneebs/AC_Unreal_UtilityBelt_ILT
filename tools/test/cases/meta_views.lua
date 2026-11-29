local views={{name="Chest",title="Select Chest",visible=true,controls={{name="Buff",type="button",text="Select Chest",visible=true},{name="Status",type="label",visible=true}}},
    {name="Hidden",visible=false,controls={}}}
local function step(t,expr,wanted,operation,value)
    return {snapshot={time=t,server="A",character_name="Test",state={ub_settings={}},ucm_meta_views=views,
        events={{type="command",text="/ub mexec "..expr}}},check=function(out,h)
        local found,req=false,nil
        for _,r in ipairs(out.requests or {}) do
            if r.service=="notice" and string.find(r.text,wanted,1,true) then found=true end
            if r.service=="meta_view_control" then req=r end
        end
        h.ok(found,wanted)
        h.ok((req and req.operation)==operation,"validated edit operation")
        if req then h.ok(req.value==value and req.view=="Chest" and req.control=="Buff","exact view/control and value") end
    end}
end
return {name="native meta-view expressions",steps={
    step(1,"listcreate[uiviewexists[Chest],uiviewvisible[Chest],uiviewexists[Hidden],uiviewvisible[Hidden],uiviewexists[UtilityBelt],uiviewvisible[Missing]]","[1, 1, 1, 0, 0, 0]"),
    step(2,"setvar[btn,uigetcontrol[Chest,Buff]];uisetlabel[$btn,Go]","[Number] 1","label","Go"),
    step(3,"uisetvisible[$btn,0]","[Number] 1","visible",false),
    step(4,"uisetlabel[uigetcontrol[Chest,Status],Go]","[Number] 0"),
    step(5,"uigetcontrol[Chest,Missing]","[Number] 0"),
    step(6,"uigetcontrol[Chest,Buff]","[UIControl] Chest::Buff")
}}
