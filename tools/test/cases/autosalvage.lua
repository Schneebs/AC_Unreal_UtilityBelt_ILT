local function item(id,props)
    local value={id=id,wcid=id,name="Item "..id,container=100,material=61,workmanship=8,identified=true}
    for k,v in pairs(props or {}) do value[k]=v end
    return value
end
local inv={item(8),item(7),item(5,{workmanship=0}),item(6,{retained=true}),item(4,{type=1073741824}),
    item(3,{string_properties={["8"]="engraved"}}),item(2,{container=99}),item(1,{workmanship=7}),item(9,{material=3})}
local id
local function step(t,cmd,reply,expect,offset)
    return {snapshot=function()
        local ev={}
        if cmd then ev[#ev+1]={type="command",text="/ub "..cmd} end
        if reply then ev[#ev+1]={type="result",id=id,ok=true,data=reply} end
        return {time=t,character_name="Test",server="Test",player=100,state={ub_settings={AutoSalvage={OnlyFromMainPack=true}}},
            inventory=inv,inventory_revision=1,appraisal_revision=1,events=ev}
    end,check=function(out,h)
        local text,req={},nil
        for _,r in ipairs(out.requests or {}) do
            if r.operation=="active_loot_rules" then req=r end
            if r.service=="notice" then text[#text+1]=r.text end
        end
        h.ok(not out.intent or not out.intent.item,"preview emits no inventory action")
        if expect then h.ok(string.find(table.concat(text," "),expect,1,true)~=nil,expect) end
        h.ok((req and req.offset)==offset,"active rules offset")
        if req then id=req.id end
    end}
end
local first={offset=0,total=3,revision="a",loot_rules={{action="keep",id=8},{action="salvage",enabled=false}}}
local second={offset=2,total=3,revision="a",loot_rules={{action="salvage",label="Recycle"}}}
return {name="retail AutoSalvage preview",lootmatch=function(rule,i) return not rule.id or rule.id==i.id end,steps={
    step(1,"autosalvage",nil,nil,0),step(2,nil,first,nil,2),step(3,nil,second,"2 items in 2 material/workmanship groups. 1 need appraisal"),
    step(4,"autosalvage list",nil,"00000001"),step(5,"autosalvage groups",nil,"workmanship 8"),
    step(6,"autosalvage force",nil,"UCM handles item consumption"),step(7,"autosalvagereload",nil,nil,0),
    step(8,nil,first,nil,2),step(9,nil,{offset=2,total=3,revision="changed",loot_rules={{action="salvage"}}},"complete active loot profile"),
    step(10,"autosalvagedebug",nil,"9 items, 8 in the main pack")
}}
