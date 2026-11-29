local function expression(time,text,op,index)
    return {snapshot={time=time,character_name="Reawakener",character_names={"First","Reawakener","Third"},
        events={{type="command",text="/ub mexec "..text}}},check=function(out,t)
        for _,r in ipairs(out.requests or {}) do
            if r.id=="ub_login_expr" then
                t.ok(r.operation==op and r.name==index,"expression requests expected next login")
                return
            end
        end
        t.ok(false,"missing expression result")
    end}
end
return {name="Retail account roster",steps={
    {snapshot={time=1,events={{type="command",text="/ub login list"}}},check=function(out,t)
        for _,r in ipairs(out.requests or {}) do
            if r.service=="login_roster" and r.operation=="list" then t.ok(true,"requests active roster") return end
        end
        t.ok(false,"roster request missing")
    end},
    {snapshot={time=2,character_name="Reawakener",events={{type="result",id="ub_login_roster",ok=true,
        characters={{name="Zed",index=0,id=2},{name="Reawakener",index=1,id=4294967295}}}}},check=function(out,t)
        local lines={}
        for _,r in ipairs(out.requests or {}) do if r.service=="notice" then lines[#lines+1]=r.text end end
        local text=table.concat(lines," ")
        t.ok(text:find("0 | **Reawakener** | 4294967295 | 1",1,true)~=nil,"alphabetic index and unsigned ID for active character")
    end},
    {snapshot={time=5,character_name="Reawakener",events={}},check=function(out,t)
        for _,r in ipairs(out.requests or {}) do if r.text=="1 | Zed | 2 | 0" then t.ok(true,"retains original server index") return end end
        t.ok(false,"missing queued roster row")
    end},
    {snapshot={time=7,character_name="Reawakener",events={{type="command",text="/ub login nextrl -1"}}},check=function(out,t)
        for _,r in ipairs(out.requests or {}) do
            if r.service=="login_roster" and r.operation=="next" then
                t.ok(r.relative and r.loop and r.name=="-1","negative looping offset retained")
                return
            end
        end
        t.ok(false,"next login request missing")
    end},
    {snapshot={time=9,character_name="Reawakener",events={{type="command",text="/ub login clear"}}},check=function(out,t)
        for _,r in ipairs(out.requests or {}) do
            if r.service=="login_roster" and r.operation=="clear" then t.ok(true,"clear only removes next login") return end
        end
        t.ok(false,"clear request missing")
    end},
    expression(12,"setnextlogin[`-2`]","next","2"),
    expression(14,"setnextlogin[`first`]","next","0"),
    expression(16,"setnextlogin[`missing`]","clear"),
    expression(18,"clearnextlogin[]","clear"),
    expression(20,"setnextlogin[`1.5`]","clear"),
    expression(22,"setnextlogin[`2147483648`]","clear"),
    expression(24,"setnextlogin[`18446744073709551616`]","clear"),
    {snapshot={time=26,character_name="Reawakener",character_names={"Reawakener","Third"},
        events={{type="command",text="/ub login next Third"},{type="command",text="/ub mexec clearnextlogin[]"}}},
     check=function(out,t)
        local count=0
        for _,r in ipairs(out.requests or {}) do
            if r.service=="login_roster" then
                count=count+1
                t.ok(r.operation=="clear","later clear supersedes earlier selection")
            end
        end
        t.ok(count==1,"one final roster operation per update")
     end}
}}