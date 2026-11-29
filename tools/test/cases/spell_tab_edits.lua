local bars={["1"]={51},["2"]={62,63},["3"]={97}}
local function step(time,event,check)
    return {snapshot={time=time,player=1,server="Test",character_name="Mage",skills={["34"]={current=99}},
        known_spells={51,52,53},inventory={{name="Gold Scarab",count=1}},ucm_spell_margins={buff=2,hunt=10},
        events=event and {type(event)=="string" and {type="command",text=event} or event} or {}},check=check or function() end}
end
local function result(n)return {type="result",ok=true,id="ub_spellbars_"..n,tabs=bars} end
local function finished(n)return {type="result",ok=true,id="ub_spellbars_"..n.."_replace"} end
local function plan(fields)
    return function(out,t)
        for _,q in ipairs(out.requests or {}) do if q.operation=="replace" then
            for k,v in pairs(fields) do t.ok(q.desired[k]==v and q.expected[k]==table.concat(bars[k],","),"tab "..k.." keeps checked source and correct ordered replacement") end
            return
        end end
        t.ok(false,"missing plan")
    end
end
local many={}
for id=100,126 do many[#many+1]=tostring(id) end
local csv=table.concat(many,",")
local function noedit(out,t)
    for _,q in ipairs(out.requests or {}) do t.ok(q.operation~="replace","defer changes until every spell is resolved") end
end
local stacked=step(25,"/ub spell list 51",function(out,t)
    for _,q in ipairs(out.requests or {}) do
        if (q.text or ""):find("Best castable version is: 52",1,true) then
            t.ok(true,"legacy scarab stack supplies both components")
            return
        end
    end
    t.ok(false,"missing higher castable spell rank")
end)
stacked.snapshot.inventory={{name="Gold Scarab",stack=2}}
return {name="SpellManager replacement and comparables",datcomparablespells=function(n)return n>=51 and n<=53 and {51,52,53} or {n} end,
datspellscarabs=function(id)return {["Gold Scarab"]=id==52 and 2 or 1} end,
datspelldata=function(n)return {Name="Spell "..n,School="War Magic",Difficulty=n==53 and 99 or 80} end,steps={
    step(1,"/ub spell import1 51,+64,0x42,6.7e1,68.0"),step(2,result(1),plan({["1"]="51,52,64"})),step(3,finished(1)),
    step(4,"/ub opt set SpellManager.IgnoreComps false"),step(5,"/ub spell import3 51"),
    step(6,result(2),plan({["3"]="97,51"})),step(7,finished(2)),
    step(8,"/ub spell save1 Saved Layout"),step(9,result(3)),step(10,"/ub spell load12 Saved Layout"),
    step(11,result(4),plan({["1"]="51",["2"]="62,63"})),step(12,finished(4)),
    step(13,"/ub spell swap12 23"),step(14,result(5),plan({["1"]="62,63",["2"]="97",["3"]="51"})),step(15,finished(5)),
    step(16,"/ub spell move12 23"),step(17,result(6),plan({["1"]="",["2"]="",["3"]="51"})),step(18,finished(6)),
    step(19,"/ub spell list 51",function(out,t)
        local found=false
        for _,q in ipairs(out.requests or {}) do if (q.text or ""):find("Best castable version is: 51",1,true) then found=true end end
        t.ok(found,"strict skill comparison and exact scarab multiplicity select rank 51")
    end),
    step(20,"/ub spell import3 "..csv),
    step(21,result(7),noedit),step(22,nil,noedit),
    step(23,nil,plan({["3"]="97,"..csv})), step(24,finished(7)),stacked,
}}
