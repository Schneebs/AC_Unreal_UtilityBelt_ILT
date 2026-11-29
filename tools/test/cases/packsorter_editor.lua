local function click(id) return {type="click",id=id} end
local function change(id,v) return {type="change",id=id,value=v} end
local function reply(n,v) v.type,v.id="result","ub_packsort_"..n if v.ok==nil then v.ok=true end return v end
local function request(out,op)
    for _,r in ipairs(out.requests or {}) do if r.service=="profiles" and r.operation==op and r.group=="packsorter" then return r end end
end
local function find(node,id)
    if type(node)~="table" then return end
    if node.id==id then return node end
    for _,v in pairs(node) do if type(v)=="table" then local found=find(v,id) if found then return found end end end
end
local seq=0
local function step(events,check)
    seq=seq+1
    return {snapshot={time=seq,player=1,events=events,inventory={},packs={}},check=check or function() end}
end
local saved
local orig={Name="default",PackSlots={["0"]={Name="arrows",Rules={{MatchType=0,Pattern="Arrow"}}}}}
return {name="PackSorter profile editor",steps={
    step({click("ub_t_PackSorter")},function(o,t) t.ok(request(o,"list")~=nil,"opening tab loads active profile") end),
    step({reply(1,{exists=true})}),
    step({reply(2,{data=orig})},function(o,t) t.ok(find(o.ui,"ub_ps_pattern")~=nil,"editor displays editable rule controls") end),
    step({change("ub_ps_name","Custom"),click("ub_ps_open")}),
    step({reply(3,{exists=false})}),
    step({reply(4,{exists=false})},function(o,t) t.ok(not request(o,"save"),"new profile remains a draft until save") end),
    step({change("ub_ps_slot","2"),change("ub_ps_label","Craft"),change("ub_ps_kind","NameEquals"),change("ub_ps_pattern","Oak"),click("ub_ps_apply"),
        click("ub_ps_newrule"),change("ub_ps_pattern","Pine"),click("ub_ps_apply"),click("ub_ps_up"),change("ub_ps_pattern","Birch"),click("ub_ps_apply"),
        click("ub_ps_save")},function(o,t)
        local r=request(o,"save")
        saved=r and r.data
        local row=saved and saved.PackSlots["2"]
        t.ok(r and r.name=="Custom" and row and row.Name=="Craft","named save preserves slot label")
        t.ok(row and row.Rules[1].Pattern=="Birch" and row.Rules[2].Pattern=="Oak" and row.Rules[2].MatchType==1,"add, move and update preserve priority and enum")
    end),
    step({reply(5,{ok=false,error="disk full"})},function(o,t) t.ok(find(o.ui,"ub_ps_status").text:find("Unsaved",1,true),"failed save retains edits") end),
    step({click("ub_ps_save")},function(o,t) t.ok(request(o,"save").data.PackSlots["2"].Rules[1].Pattern=="Birch","retry submits same draft") end),
    step({reply(6,{})}),
    step({click("ub_ps_open")}),
    step({reply(7,{exists=true})}),
    {snapshot=function() return {time=13,player=1,events={reply(8,{data=saved})}} end,check=function(o,t)
        t.ok(find(o.ui,"ub_ps_rule_1").text:find("Birch",1,true) and find(o.ui,"ub_ps_rule_2").text:find("Oak",1,true),"saved rule order survives disk reload")
    end},
    step({click("ub_ps_rule_1"),click("ub_ps_remove"),click("ub_ps_open")},function(o,t)
        t.ok(not request(o,"list") and find(o.ui,"ub_ps_status").text:find("discard",1,true),"unsaved removal blocks profile switch")
    end),
    step({click("ub_ps_discard")},function(o,t) t.ok(find(o.ui,"ub_ps_rule_1").text:find("Birch",1,true),"discard restores saved profile") end)
}}
