-- Worn gear baseline: capture, preview, confirm, backup, show, cancel and the UB Manager import, all through UB's own
-- profile library. The fake profiles service answers each request on the next tick, as the client does.
local fs,last,notices,key={}, {},{},nil
local function copy(v) if type(v)~="table" then return v end local t={} for k,x in pairs(v) do t[k]=copy(x) end return t end
local function serve()
    local ev={}
    for _,r in ipairs(last) do
        local path=r.group.."/"..r.name
        if r.operation=="list" then ev[#ev+1]={type="result",id=r.id,ok=true,names={},exists=fs[path]~=nil}
        elseif r.operation=="read" then ev[#ev+1]={type="result",id=r.id,ok=fs[path]~=nil,data=copy(fs[path]),error="missing"}
        elseif r.operation=="save" then fs[path]=copy(r.data);ev[#ev+1]={type="result",id=r.id,ok=true} end
    end
    last={}
    return ev
end
local function said(needle)
    for _,n in ipairs(notices) do if string.find(n,needle,1,true) then return true end end
    return false
end
local t,steps=0,{}
-- args: cmd, off (ring taken off), fresh (ring re-appraised), unavailable (no inventory), server, dt
local function step(args,check)
    t=t+(args.dt or 1)
    local now=t
    steps[#steps+1]={snapshot=function()
        local rows={{id=10,name="Ring",object_class=4,equipped_slot=args.off and 0 or 0x40000,identified=true,appraisal_received_at=args.fresh and now or 10,
                int_properties={["58999"]=1,["58028"]=20},string_properties={["14"]="Modifiers:\n- Damage Rating +20"}},
            {id=11,name="Shirt",object_class=2,equipped_slot=2,identified=true,appraisal_received_at=10,int_properties={["218103821"]=8}},
            {id=12,name="Bow",object_class=1,equipped_slot=0x1000000}}
        if args.unavailable then rows=nil end
        local ev=serve()
        if args.cmd then ev[#ev+1]={type="command",text="/ub gearbaseline "..args.cmd} end
        return {time=now,player=50,server=args.server or "InfiniteLeaftide",character_name="Gear tester",inventory=rows,events=ev}
    end,check=function(o,h)
        for _,r in ipairs(o.requests or {}) do
            if r.service=="profiles" and (r.group=="gear_baseline" or r.group=="r_gear") then
                last[#last+1]=r
                if r.group=="gear_baseline" and string.sub(r.name,-4)~="-bak" then key=key or r.name end
            elseif r.service=="notice" then notices[#notices+1]=r.text
            elseif r.service=="import" then h.ok(false,"no client gear service: "..tostring(r.operation)) end
        end
        h.ok(o.action==nil or o.action=="identify","baseline never changes equipment")
        if check then check(o,h) end
    end}
end
local function pump(n,check,args) for i=1,n do step(args or {},i==n and check or nil) end end
local function expect(needle) return function(_,h) h.ok(said(needle),needle);notices={} end end

step({cmd="confirm"},expect("preview your worn gear first"))
step({cmd="save"},expect("Reading 2 worn pieces"))
step({off=true},expect("Worn gear changed"))
step({cmd="save"},expect("Reading 2"))
-- the shirt never re-appraises, so the capture waits out its deadline and keeps the cached appraisal
step({fresh=true,dt=13})
pump(3,function(_,h)
    h.ok(said("Gear baseline preview"),"preview shown")
    h.ok(said("(cached appraisal)"),"stale appraisal marked")
    h.ok(next(fs)==nil,"preview saves nothing")
    notices={}
end)
step({cmd="confirm"})
pump(4,function(_,h)
    local doc=fs["gear_baseline/"..tostring(key)]
    h.ok(doc and doc.revision==1 and doc.source=="native" and #doc.pieces==2,"confirm saves revision 1 without the weapon")
    h.ok(doc and doc.server=="InfiniteLeaftide" and doc.character=="Gear tester" and doc.token==nil,"saved file names its owner, not the preview token")
    h.ok(doc and doc.pieces[1].use=="Modifiers:\n- Damage Rating +20","appraisal text kept for comparison")
    h.ok(fs["gear_baseline/"..tostring(key).."-bak"]==nil,"no backup for a first save")
    h.ok(said("revision 1"),"revision reported")
    notices={}
end)
step({cmd="save"})
step({dt=13})
pump(3)
step({cmd="confirm"})
pump(5,function(_,h)
    local doc,bak=fs["gear_baseline/"..tostring(key)],fs["gear_baseline/"..tostring(key).."-bak"]
    h.ok(doc and doc.revision==2,"second confirm saves revision 2")
    h.ok(bak and bak.revision==1,"replaced baseline kept as backup")
    notices={}
end)
step({cmd="show",off=true})
pump(3,expect("still carried, not worn"),{off=true})
step({cmd="save"})
step({cmd="cancel"},expect("canceled"))
step({dt=13},function(_,h) h.ok(not said("Gear baseline preview"),"canceled capture never previews") end)
step({cmd="show",unavailable=true})
pump(3,expect("inventory unavailable"),{unavailable=true})
-- a preview made against revision 2 is refused once the file moved on
step({cmd="save"})
step({dt=13})
pump(3,function() notices={} end)
step({},function() fs["gear_baseline/"..tostring(key)].revision=7 end)
step({cmd="confirm"})
pump(3,expect("baseline changed"))
-- UB Manager import: only r_gear holds a baseline
step({},function()
    local doc=copy(fs["gear_baseline/"..tostring(key)])
    fs={}
    doc.source="retail";doc.revision=1
    for _,p in ipairs(doc.pieces) do p.retail={} end
    fs["r_gear/"..tostring(key)]=doc
end)
step({cmd="show"})
pump(4,expect("(imported appraisal)"))
step({},function() fs["gear_baseline/"..tostring(key)]={schema=1,server="Elsewhere"} end)
step({cmd="show"})
pump(3,expect("unreadable"))
step({cmd="cancel"},expect("canceled"))
step({server="Schneenanigans",cmd="save"},expect("requires InfiniteLeaftide"))
return {name="Worn gear baseline capture and drift",steps=steps}
