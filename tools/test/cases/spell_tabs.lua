local function step(time,command,result,expected)
    local event=command and {type="command",text="/ub spell "..command} or result
    return {snapshot={time=time,server="Fixture",character_name="Tester",player=1,events={event}},check=function(out,t)
        for _,req in ipairs(out.requests or {}) do
            if req.service=="spell_tabs" and expected=="read" and req.operation=="read" then t.ok(true,"requested actual bars") return end
            if req.service=="spell_tabs" and expected=="clear" and req.operation=="clear" and req.expected["1"]=="19,20" and req.expected["4"]=="" and not req.expected["2"] then t.ok(true,"checked previous exact contents of only selected tabs") return end
            if req.service=="notice" and (req.text or ""):find(expected,1,true) then t.ok(true,"expected notice") return end
        end
        t.ok(false,"missing "..expected)
    end}
end
local function reply(n,tabs)return {type="result",ok=true,id="ub_spellbars_"..n,tabs=tabs} end
return {name="Retail SpellManager favorite bars",steps={
    step(1,"export22",nil,"read"),step(2,nil,reply(1,{["2"]={98.0,2.0,67.0}}),"SpellTab 2: 2:98,2,67;"),
    step(3,"save1 War Spells",nil,"read"),step(4,nil,reply(2,{["1"]={89}}),"1:89;"),
    step(5,"save2 War Spells",nil,"read"),step(6,nil,reply(3,{["2"]={5,7}}),"1:89;2:5,7;"),
    step(7,"save1 War Spells",nil,"read"),step(8,nil,reply(4,{["1"]={}}),"1:;2:5,7;"),
    step(9,"export9",nil,"Usage:"),
    step(10,"clear14",nil,"read"),step(11,nil,reply(5,{["1"]={19.0,20.0},["4"]={}}),"clear"),
    step(12,nil,{type="result",ok=false,id="ub_spellbars_5_clear",error="Spell tab changed"},"Spell tab changed"),
}}
