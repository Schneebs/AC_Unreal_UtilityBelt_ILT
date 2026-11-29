local req
local retail={home={type="UtilityBelt.Lib.Expressions.ExpressionCoordinates",decoded={NS=1,EW=2,Z=0}},
    label={type="System.String",decoded="Mixed Case"},legacy={type="Old.Unsupported",value="legacy"}}
local function step(time,cmd,reply,expected,op,name,world)
    return {snapshot=function()
        local events={}
        if reply then
            events[1]={type="result",id=req.id,ok=not reply.error,error=reply.error,data=reply.data,retail=reply.retail}
        end
        if cmd then events[#events+1]={type="command",text=cmd} end
        return {time=time,server=world or "A",character_name="Test",capabilities={global_variables=true},events=events,state={ub_settings={}}}
    end,check=function(out,t)
        local found,seen=nil,false
        for _,r in ipairs(out.requests or {}) do
            if r.service=="global_variables" then found=r end
            if expected and r.service=="notice" and string.find(r.text,expected,1,true) then seen=true end
        end
        if expected then t.ok(seen,expected) end
        t.ok((found and found.operation)==op,"expected global operation "..tostring(op).." at "..time)
        if found then
            t.ok(found.name==name,"isolated variable mutation "..tostring(name))
            req=found
        end
    end}
end
return {name="server global expression variables",steps={
    step(1,"/ub mexec &zero",nil,"loading","read"),
    step(2,"/ub mexec listcreate[&label,testgvar[legacy],&zero,getgvar[missing],6 & &zero,4|&zero]",{data={zero=0},retail=retail},"[Mixed Case, 1, 0, 0, 0, 4]"),
    step(3,"/ub mexec &counter=7; touchgvar[other];getgvar[counter]",nil,"[Number] 7","set","counter"),
    step(4,nil,{error="Global variables busy"}),
    step(5,nil,nil,nil,"set","counter"),
    step(6,"/ub mexec &peer",{data={counter=7,peer=12},retail=retail},"[Number] 12","touch","other"),
    step(7,"/ub mexec &other",{data={counter=7,other=99,peer=12},retail=retail},"[Number] 99"),
    step(8,"/ub mexec getgvar[legacy]",nil,"Unsupported retail value"),
    step(9,"/ub mexec cleargvar[counter]",nil,"[Number] 1","remove","counter"),
    step(10,"/ub mexec clearallgvars[]",{data={other=99,peer=12}},"[Number] 1","clear"),
    step(11,"/ub mexec testgvar[other]",{data={}},"[Number] 0"),
    step(16,nil,nil,nil,"read"),
    step(17,"/ub mexec &peer",{data={peer=54}},"[Number] 54"),
    step(18,"/ub mexec &peer",nil,"loading","read",nil,"B"),
    step(19,"/ub mexec &peer",{data={}},"[Number] 0",nil,nil,"B"),
    step(20,"/ub listgvars",nil,"Defined global variables",nil,nil,"B"),
    step(21,"/ub mexec &counter=9",nil,nil,"set","counter","B"),
    step(22,nil,{error="Service rate limit; retry after 0.5 seconds"},nil,nil,nil,"B"),
    step(23,nil,nil,nil,"set","counter","B"),
    step(24,nil,{error="Global variables busy"},nil,nil,nil,"B"),
    step(24.75,nil,nil,nil,"read",nil,"C")
}}
