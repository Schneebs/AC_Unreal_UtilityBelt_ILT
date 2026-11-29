local prefix="UtilityBelt.Lib.Expressions.Expression"
local leaf={["$id"]="3",["$type"]=prefix.."List",Items={["$id"]="4",["$values"]={"seed"}}}
local imported={type=prefix.."Dictionary",decoded={["$id"]="1",["$type"]=prefix.."Dictionary",Items={
    ["$id"]="2",["$type"]="Hellosam.ObservableDictionary",first=leaf,second={["$ref"]="3"},
    where={["$id"]="5",["$type"]=prefix.."Coordinates",NS=1,EW=2,Z=3}}}}
local loop={type=prefix.."List",decoded={["$id"]="1",Items={["$values"]={{["$ref"]="1"}}}}}
local id,store=nil,{}
local function step(t,cmd,reply,op,key,expected)
    return {snapshot=function()
        local ev={}
        if reply then ev[1]={type="result",id=id,ok=true,data=store,retail={example=not store.example and imported or nil,loop=loop}} end
        if cmd then ev[#ev+1]={type="command",text="/ub mexec "..cmd} end
        return {time=t,server="A",character_name="Test",state={ub_settings={}},capabilities={global_variables=true},events=ev}
    end,check=function(out,h)
        local req,msg=nil,{}
        for _,r in ipairs(out.requests or {}) do
            if r.service=="global_variables" then req=r end
            if r.service=="notice" then msg[#msg+1]=r.text end
        end
        h.ok((req and req.operation)==op,"operation at "..t)
        if req then
            id=req.id
            if req.operation=="set" then
                h.ok(req.name==key and req.value.ub_collection==1 and type(req.value.tokens)=="table","frozen collection encoded")
                store[key]=req.value
            end
        end
        if expected then h.ok(string.find(table.concat(msg," "),expected,1,true)~=nil,expected) end
    end}
end
return {name="server-global collection round trips",steps={
    step(1,nil,false,"read"),
    step(2,"listcount[dictgetitem[&example,second]]",true,nil,nil,"[Number] 1"),
    step(3,"listadd[dictgetitem[&example,first],next];listcount[dictgetitem[&example,second]]",false,"set","example","[Number] 2"),
    step(4,"&saved=dictcreate[empty,listcreate[],dict,dictcreate[],nums,listcreate[0,1]]",true,"set","saved"),
    step(5,"listcreate[dictsize[&saved],listcount[dictgetitem[&saved,empty]],dictsize[dictgetitem[&saved,dict]],listcount[dictgetitem[&saved,nums]]]",true,nil,nil,"[3, 0, 0, 2]"),
    step(6,"getgvar[loop]",false,nil,nil,"Unsupported retail value"),
    step(7,"listadd[dictgetitem[&example,second],again];listcount[dictgetitem[&example,first]]",false,"set","example","[Number] 3"),
    step(8,"&saved=stopwatchcreate[]",true,nil,nil,"Persistent variables accept"),
    step(9,"dictsize[&saved]",false,nil,nil,"[Number] 3")
}}
