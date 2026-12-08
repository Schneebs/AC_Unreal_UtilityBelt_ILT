-- The old history log in generic settings moves into UB's gear_history profile file. The settings copy is dropped only
-- after a save that holds it succeeds; a lost save is retried, and an unreadable file is never overwritten.
local function copy(v) if type(v)~="table" then return v end local t={} for k,x in pairs(v) do t[k]=copy(x) end return t end
local old={}
for i=1,120 do old[i]={id=i,name="Legacy ring "..i,outcome="would keep",explanation={string.rep("X",5000),string.rep("A",120)}} end
local state={ub_settings={},ub_data={gear_upgrade_log=copy(old),user_note="keep this"}}
local fs,last,saves,drop={}, {},0,1
local function serve()
    local ev={}
    for _,r in ipairs(last) do
        local path=r.group.."/"..r.name
        if r.operation=="list" then ev[#ev+1]={type="result",id=r.id,ok=true,names={},exists=fs[path]~=nil}
        elseif r.operation=="read" then ev[#ev+1]={type="result",id=r.id,ok=true,data=copy(fs[path])}
        elseif r.operation=="save" then
            saves=saves+1
            -- the first save reply is lost on the way back
            if drop>0 then drop=drop-1 else fs[path]=copy(r.data);ev[#ev+1]={type="result",id=r.id,ok=true} end
        end
    end
    last={}
    return ev
end
local t,steps=0,{}
local function step(args,check)
    t=t+(args.dt or 1)
    local now=t
    steps[#steps+1]={snapshot=function()
        if args.before then args.before() end
        return {time=now,player=1,character_name=args.character or "Tester",server="InfiniteLeaftide",inventory={},state=state,events=serve()}
    end,check=function(o,h)
        if o.state then state=o.state end
        for _,r in ipairs(o.requests or {}) do
            if r.service=="profiles" and r.group=="gear_history" then last[#last+1]=r end
        end
        h.ok(state.ub_data.user_note=="keep this","unrelated data preserved")
        if check then check(o,h) end
    end}
end
local function file() for path,doc in pairs(fs) do if string.sub(path,1,13)=="gear_history/" then return doc end end end
step({})
step({})
step({},function(_,h)
    h.ok(saves==1,"migration saved once")
    h.ok(state.ub_data.gear_upgrade_log~=nil,"old log kept while the save is unconfirmed")
end)
step({dt=9})
step({})
step({},function(_,h)
    local doc=file()
    h.ok(saves==2,"lost save retried after its deadline")
    h.ok(doc and #doc.rows==100,"the last 100 legacy rows migrated")
    h.ok(doc and doc.rows[1].name=="Legacy ring 21" and doc.rows[100].name=="Legacy ring 120","legacy rows keep their order")
    local parts=doc and doc.rows[1].lines[1]
    h.ok(parts and #parts==2 and #parts[1]<=3000 and table.concat(parts)==old[21].explanation[1],"long explanation split and rebuilt exactly")
    h.ok(state.ub_data.gear_upgrade_log==nil,"old log retired after the confirmed save")
end)
step({dt=5},function(_,h) h.ok(saves==2,"nothing more to save") end)
-- another character whose history file is unreadable: the file is left alone and the old log stays
local bad
step({character="Broken",before=function()
    state.ub_data.gear_upgrade_log=copy(old)
end})
step({character="Broken",before=function()
    for _,r in ipairs(last) do if r.operation=="list" then bad=r.group.."/"..r.name;fs[bad]={rows="corrupt"} end end
end})
step({character="Broken"})
step({character="Broken",dt=10})
step({character="Broken"},function(_,h)
    h.ok(saves==2,"unreadable history never overwritten")
    h.ok(bad and fs[bad].rows=="corrupt","original file untouched")
    h.ok(state.ub_data.gear_upgrade_log~=nil,"old log kept when the file can't be read")
end)
return {name="Gear history migrates out of generic state and survives lost saves",steps=steps}
