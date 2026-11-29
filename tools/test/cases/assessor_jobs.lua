local function step(t,inv,command,expected,rate)
    local ev=command and {{type="command",text="/ub testassessor"}} or {}
    return {snapshot={time=t,server="test",character_name="Test",player=100,inventory=inv,events=ev,
        error=rate and "Identify rate limit (one per second)" or nil,state={ub_settings={}}},
        check=function(out,test)
            local text={}
            for _,r in ipairs(out.requests or {}) do if r.service=="notice" then text[#text+1]=r.text end end
            test.ok(out.action~="identify","no appraisal dispatched")
            for _,v in ipairs(expected or {}) do test.ok(string.find(table.concat(text," "),v,1,true)~=nil,v) end
        end}
end
local a={id=1,container=100,identified=true,object_class=2}
local b={id=2,container=100,identified=false,object_class=2}
local c={id=3,container=99,identified=false,object_class=2}
local d={id=4,container=100,identified=false,object_class=7}
return {name="overlapping passive Assessor jobs",steps={
    step(1,{a,b,b,c,d},true,{"Observing 3 inventory and 2 main-pack","00000001 identified"}),
    step(2,{a,b,c,d},true,{"already running"},true),
    step(3,{a,c,d},false,{"00000002 left inventory","(Job#2) main-pack observation complete"}),
    step(4,{a,c,d},false),
    step(121,{a,c,d},false,{"00000003 unconfirmed","(Job#1) inventory observation complete"}),
    step(123,{},true,{"Observing 0 inventory","(Job#1) inventory observation complete"})
}}
