local options={ub_settings={Assessor={ScanInventory=true,ScanContainers=true}}}
local rows={{id=1,object_class=7,identified=false},{id=2,object_class=2,identified=false},{id=3,object_class=18,identified=false}}
local function step(time,container,contents,err,wanted,inv)
    return {snapshot={time=time,player=100,server="world",character_name="tester",state=options,
        inventory=inv or rows,container=container,contents=contents,error=err},check=function(out,t)
        t.ok((out.action=="identify" and out.target or nil)==wanted,"background scan at "..time)
    end}
end
local open={{id=9,container=44,object_class=2,identified=false},{id=10,container=44,object_class=13,identified=false}}
return {name="Retail background assessor",steps={
    step(0,0,{},nil,nil,{}),
    step(1,44,open,nil,9),
    step(1.5,44,open,"Identify rate limit (one per second)",nil),
    step(2,44,open,nil,9),
    step(3,0,{},nil,2),
    step(4,0,{},nil,3),
    step(5,0,{},nil,nil),
    step(6,44,{{id=9,container=44,object_class=2,identified=true}},nil,nil),
    step(7,45,open,nil,nil)
}}
