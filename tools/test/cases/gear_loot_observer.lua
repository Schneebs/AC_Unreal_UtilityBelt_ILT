-- Opt-in loot observer: each gear_observation carries the looted item, the plugin compares it in Lua and records the
-- decision in UB's gear_history profile file. It only reports; it never loots, drops or equips anything.
local function copy(v) if type(v)~="table" then return v end local t={} for k,x in pairs(v) do t[k]=copy(x) end return t end
local RINGS={{id=101,name="Left Ring",object_class=4,equipped_slot=262144,identified=true,int_properties={["218103822"]=786432,["58999"]=1,["58028"]=20,["58019"]=40,["58048"]=10},use="",description="",spell_ids={}},
    {id=102,name="Right Ring",object_class=4,equipped_slot=524288,identified=true,int_properties={["218103822"]=786432,["58999"]=1,["58028"]=10,["58050"]=15},use="",description="",spell_ids={}}}
local WORSE={id=9,name="Fallen ring",object_class=4,equipped_slot=0,identified=true,int_properties={["218103822"]=786432,["58999"]=1,["58028"]=5},spell_ids={}}
local fs,last,history={baseline={schema=1,server="InfiniteLeaftide",character="Tester",revision=1,source="native",pieces=RINGS}},{},nil
local function serve()
    local ev={}
    for _,r in ipairs(last) do
        local path=r.group=="gear_history" and "history" or r.group=="gear_baseline" and "baseline" or "none"
        if r.operation=="list" then ev[#ev+1]={type="result",id=r.id,ok=true,names={},exists=fs[path]~=nil}
        elseif r.operation=="read" then ev[#ev+1]={type="result",id=r.id,ok=fs[path]~=nil,data=copy(fs[path]),error="missing"}
        elseif r.operation=="save" then fs[path]=copy(r.data);ev[#ev+1]={type="result",id=r.id,ok=true} end
    end
    last={}
    return ev
end
local t,steps,state=0,{},{ub_settings={},ub_data={}}
local function step(event,check)
    t=t+1
    local now=t
    steps[#steps+1]={snapshot=function()
        local ev=serve()
        if event then ev[#ev+1]=event end
        return {time=now,player=1,server="InfiniteLeaftide",character_name="Tester",inventory={},state=state,events=ev}
    end,check=function(o,h)
        if o.state then state=o.state end
        for _,r in ipairs(o.requests or {}) do
            if r.service=="profiles" and (r.group=="gear_baseline" or r.group=="r_gear" or r.group=="gear_history") then last[#last+1]=r
            elseif r.service=="import" then h.ok(false,"no client gear service: "..tostring(r.operation)) end
        end
        h.ok(o.action==nil,"dry run never emits a loot or item action")
        h.ok(not (state.ub_data and state.ub_data.gear_upgrade_log),"decisions stay outside generic state")
        if check then check(o,h) end
    end}
end
local function pump(n,check) for i=1,n do step(nil,i==n and check or nil) end end
-- the item travels with the observation, so a transfer before the check doesn't matter (inventory is empty here)
local function obs(protected,token,with_item)
    return {type="gear_observation",id=9,category="Ring",name="Fallen ring",action="keep",rule="Quest exception",protected=protected,amount=1,
        token=token,item=with_item~=false and copy(WORSE) or nil}
end
local function rows() return fs.history and fs.history.rows or {} end
step(obs(false,"t0"))
pump(3,function(_,h) h.ok(#rows()==0,"nothing recorded while the dry run is off") end)
step({type="command",text="/ub gearupgrade on"})
step(obs(true,"t1"))
pump(6,function(_,h)
    local r=rows()[1]
    h.ok(#rows()==1,"one decision recorded")
    h.ok(r and r.outcome=="unchanged" and r.category=="Ring" and r.protected==true,"protected rule leaves the loot decision unchanged")
    h.ok(r and r.verdict=="Downgrade" and type(r.lines)=="table" and string.sub(r.lines[1][1],1,9)=="Downgrade","exact comparison explanation kept")
    h.ok(r and r.token=="t1","observation token dedupes the row")
end)
-- the same observation sent again is stored once
step(obs(true,"t1"))
pump(5,function(_,h) h.ok(#rows()==1,"repeated observation token stored once") end)
step({type="command",text="/ub gearupgrade mode ring off"})
step(obs(false,"t2"))
pump(4,function(_,h) local r=rows()[2] h.ok(r and r.outcome=="would reject" and r.verdict==nil,"off category records a hypothetical rejection without comparing") end)
step({type="command",text="/ub gearupgrade mode ring upgrade"})
step(obs(false,"t3",false))
pump(4,function(_,h) local r=rows()[3] h.ok(r and r.outcome=="insufficient data","an observation without its item is insufficient data") end)
step(obs(false,"t4"))
pump(4,function(_,h) local r=rows()[4] h.ok(r and r.outcome=="would reject" and r.verdict=="Downgrade","a worse ring would be rejected") end)
step({type="command",text="/ub gearupgrade off"})
step(obs(false,"t5"))
pump(4,function(_,h) h.ok(#rows()==4,"nothing recorded after the dry run is turned off") end)
return {name="Opt-in gear loot observer",steps=steps}
