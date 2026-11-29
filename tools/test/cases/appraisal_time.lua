local function step(identified, expected)
    return {restart=true,snapshot={time=1,unix_time=1700000100,selected=24,
        selection={id=24,identified=identified,assessment_age=10.5},
        events={{type="command",text="/ub propertydump"},{type="command",text="/ub mexec wobjectlastidtime[wobjectgetselection[]]"}}},
        check=function(out,t)
            local dump, expr = false,false
            for _,r in ipairs(out.requests or {}) do
                if r.service=="notice" then
                    dump=dump or r.text:find("LastIdTime = "..expected,1,true)
                    expr=expr or (not r.text:find("LastIdTime =",1,true) and r.text:find(tostring(expected),1,true))
                end
            end
            t.ok(dump,"property dump includes appraisal time")
            t.ok(expr,"expression returns appraisal time")
        end}
end
return {name="retail last appraisal time",steps={step(true,1700000090),step(false,0)}}
