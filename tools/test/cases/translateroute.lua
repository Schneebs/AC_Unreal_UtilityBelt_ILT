local function command(t,args,check)
    return {snapshot={time=t,player=1,character_name="Test",events={{type="command",text="/ub translateroute "..args}}},check=check}
end
local function find(out,op)
    for _,r in ipairs(out.requests or {}) do if r.operation==op then return r end end
end
return {name="Retail route translation command",steps={
    command(1,"0x7F800000 Temple Path.nav 80810000 Copy Path.nav",function(out,t)
        local r=find(out,"translate_route")
        t.ok(r and r.service=="import" and r.name=="Temple Path.nav" and r.output=="Copy Path.nav","route names with spaces")
        t.ok(r and r.from==0x7f800000 and r.to==0x80810000 and r.force==false,"landblock arguments and default overwrite behavior")
    end),
    command(2,"00000000 Home.nav 01010000 Home.nav force",function(out,t)
        local r=find(out,"translate_route")
        t.ok(r and r.name==r.output and r.from==0 and r.force==true,"explicit same-file translation")
    end),
    command(3,"xyz Home.nav 01010000 Broken.nav",function(out,t)
        t.ok(not find(out,"translate_route"),"invalid landblock produces no write request")
    end),
    {snapshot={time=4,player=1,character_name="Test",events={{type="result",id="ub_translate_1",ok=true,records=3,file="Copy Path.nav"}}},
        check=function(out,t)
            local found=false
            for _,r in ipairs(out.requests or {}) do if r.text=="Translated 3 records to Copy Path.nav" then found=true end end
            t.ok(found,"successful response reports native record count and output file")
        end}
}}
