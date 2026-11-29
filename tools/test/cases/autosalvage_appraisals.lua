local request
local function step(t,params,check)
    return {snapshot=function()
        local events={}
        if params.cmd then events[1]={type="command",text="/ub autosalvage"..params.cmd} end
        if params.reply then events[#events+1]={type="result",id=request,ok=true,data={revision="one",offset=0,total=1,loot_rules={{action="salvage",label="Recycle"}}}} end
        local items={}
        for id=1,3 do
            items[id]={id=id,container=id==3 and 99 or 100,name="Item "..id,material=61,workmanship=8,identified=params.identified and id==1 or id==2}
        end
        return {server="Test",player=100,character_name="Salvager",time=t,inventory=items,inventory_revision=params.rev or 1,appraisal_revision=params.identified and 2 or 1,
            events=events,error=params.err,container=params.container or 0,state={ub_settings={AutoSalvage={OnlyFromMainPack=true,Think=true},Assessor={ScanInventory=false}}}}
    end,check=function(o,h)
        local text={}
        for _,r in ipairs(o.requests or {}) do
            if r.operation=="active_loot_rules" then request=r.id end
            if r.service=="notice" then text[#text+1]=r.text end
        end
        h.ok(o.action~="salvage","no item consumption")
        check(o,h,table.concat(text," "))
    end}
end
local function text_has(needle) return function(o,h,text) h.ok(text:find(needle,1,true)~=nil,needle) end end
local function identify(o,h) h.ok(o.action=="identify" and o.target==1,"only missing main-pack candidate requested") end
local function quiet(o,h) h.ok(o.action~="identify","no duplicate identify") end
return {name="AutoSalvage candidate appraisals",lootmatch=function() return true end,steps={
    step(1,{cmd="",container=900},text_has("Close the open container")),
    step(2,{cmd=""},quiet),step(3,{reply=true},identify),
    step(3.2,{err="Identify rate limit"},quiet),step(4,{cmd=""},function(o,h,text) identify(o,h);text_has("already running")(o,h,text) end),
    step(5,{},quiet),step(6,{identified=true},function(o,h,text)
        text_has("2 items in 1 material/workmanship groups. 0 need appraisal")(o,h,text)
        local sent=false
        for _,r in ipairs(o.requests or {}) do
            if r.service=="chat" and r.operation=="send" and r.recipient=="Salvager" and r.text=="AutoSalvage: complete." then sent=true end
        end
        h.ok(sent,"Think emits exact private retail completion")
    end),
    step(7,{identified=true,cmd=" list"},text_has("00000001")),
    step(8,{cmd=""},quiet),step(9,{reply=true,rev=2},quiet),
    step(10,{rev=3},text_has("Inventory changed during the preview")),
    step(30,{cmd=""},quiet),step(31,{reply=true},identify),
    step(48,{},text_has("1 items in 1 material/workmanship groups. 1 need appraisal")),
}}


