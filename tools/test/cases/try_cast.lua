local wand={id=7,type=32768,wcid=3,equipped=true}
local bagwand={id=7,type=32768,wcid=3,can_wield=true,identified=true,container=1}
local function step(expr,change,check)
    local s={time=1,player=1,selected=72,selection={id=72,type=16},known_spells={4,5,6},inventory={wand},combat_mode=8,inventory_busy=false,
        cast_busy=false,ucm_weapon_selection={},ucm_spell_margins={hunt=30,buff=5},skills={["33"]={current=130}},components_required=false,
        capabilities={companion_cast=true},events={{type="command",text="/ub mexec "..expr}}}
    for k,v in pairs(change or {}) do s[k]=v end
    return {restart=true,snapshot=s,check=check}
end
local function result(o,n)
    for _,r in ipairs(o.requests or {}) do if r.service=="notice" and r.text:find("[Number] "..n,1,true) then return true end end
end
local function impossible(o,t) t.ok(result(o,2) and o.action~="cast_spell","impossible cast emits no intent") end
return {name="Retail mexec cast attempts",datspelldata=function(id)
    if id==4 or id==5 or id==6 then return {School="Life Magic",Difficulty=100,RetailTargetType=id==6 and 0 or 16,IsUntargetted=id==4 and 1 or 0,ComponentIds={1}} end
end,steps={
    step("actiontrycastbyid[4]",nil,function(o,t)t.ok(result(o,1) and o.action=="cast_spell" and o.spell==4 and o.target==1 and o.on_target==false,"self cast starts once")end),
    step("actiontrycastbyid[6]",nil,function(o,t)t.ok(o.action=="cast_spell" and not o.on_target,"untargeted cast uses native DAT resolution")end),
    step("actiontrycastbyidontarget[5,wobjectgetselection[]]",nil,function(o,t)t.ok(result(o,1) and o.action=="cast_spell" and o.target==72 and o.on_target,"targeted cast binds exact selected world object")end),
    step("actiontrycastbyid[5]",nil,impossible),step("actiontrycastbyid[9]",nil,impossible),
    step("actiontrycastbyidontarget[4,wobjectgetselection[]]",nil,impossible),
    step("actiontrycastbyidontarget[5,wobjectgetplayer[]]",nil,impossible),
    step("actiontrycastbyid[4]",{skills={["33"]={current=129}}},impossible),
    step("actiontrycastbyid[4]",{components_required=true},impossible),
    step("actiontrycastbyid[4]",{cast_busy=true},function(o,t)t.ok(result(o,0) and not o.action,"busy character defers cast")end),
    step("actiontrycastbyid[4]",{combat_mode=1,inventory={bagwand}},function(o,t)t.ok(result(o,0) and o.action=="equip_wand" and o.item==7,"preparation equips wand without casting")end)
}}
