local function step(time,value,text)
    local s={time=time,player=1,is_casting=value,events={{type="command",text="/ub mexec iscasting[]"}}}
    return {snapshot=s,check=function(out,t)
        for _,r in ipairs(out.requests or {}) do
            if r.service=="notice" and r.text:find(text,1,true) then t.ok(true,"casting state "..time) return end
        end
        t.ok(false,"Expected "..text)
    end}
end
return {name="Retail player casting expression",steps={step(1,true,"[Number] 1"),step(4,false,"[Number] 0"),step(7,nil,"Player casting state unavailable")}}
