local function step(time, inventory, command, target, notice, err)
    local events=command and {{type="command",text="/ub clearbugged"}} or {}
    return {snapshot={time=time,server="test",character_name="Test",player=100,
        state={ub_settings={Assessor={ScanInventory=false,ScanContainers=false}}},
        inventory=inventory,events=events,error=err},check=function(out,test)
        test.ok((out.action=="identify" and out.target or nil)==target,"appraisal target at "..time)
        if notice then
            local found=false
            for _,request in ipairs(out.requests or {}) do
                if request.service=="notice" and string.find(request.text,notice,1,true) then found=true end
            end
            test.ok(found,notice)
        end
    end}
end
local cached={id=4,identified=true,object_class=7,appraisal_received_at=1}
local fresh={id=4,identified=true,object_class=7,appraisal_received_at=12}
local missing={id=5,identified=false}
local inventory={cached,cached,missing,{id=6}}
return {name="ClearBugged fresh inventory appraisal receipts",steps={
    step(10,inventory,true,4,"identifying 3 inventory items"),
    step(10.5,inventory,false,nil,nil,"Identify rate limit (one per second)"),
    step(11,inventory,false,4),
    step(12,{fresh,missing},false,5),
    step(13,{fresh,missing},false,nil),
    step(28,{fresh,missing},false,nil,"1 confirmed, 2 unconfirmed")
}}
