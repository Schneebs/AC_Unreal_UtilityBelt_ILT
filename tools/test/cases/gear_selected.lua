-- Comparing the selected inventory item against the saved baseline, entirely in the plugin.
local function copy(v) if type(v)~="table" then return v end local t={} for k,x in pairs(v) do t[k]=copy(x) end return t end
local RINGS={{id=101,name="Left Ring",object_class=4,equipped_slot=262144,identified=true,int_properties={["218103822"]=786432,["58999"]=1,["58028"]=20,["58019"]=40,["58048"]=10},use="Modifiers:\n- Damage Rating +20\n- Max Health +40\n- Life on Hit +10",description="",spell_ids={}},
    {id=102,name="Right Ring",object_class=4,equipped_slot=524288,identified=true,int_properties={["218103822"]=786432,["58999"]=1,["58028"]=10,["58050"]=15},use="Modifiers:\n- Damage Rating +10\n- Damage Resist +15",description="",spell_ids={}}}
local fs={["gear_baseline/Tester"]={schema=1,server="InfiniteLeaftide",character="Tester",revision=1,source="native",pieces=RINGS}}
local BETTER={id=42,name="Ring",object_class=4,equipped_slot=0,identified=true,int_properties={["218103822"]=786432,["58999"]=1,["58028"]=30,["58019"]=40,["58048"]=12},spell_ids={},string_properties={["14"]="Modifiers:\n- Damage Rating +30\n- Max Health +40\n- Life on Hit +12"}}
local last,notices,names={}, {},{}
local function serve()
    local ev={}
    for _,r in ipairs(last) do
        local path=r.group.."/"..(names[r.name] or r.name)
        if r.operation=="list" then ev[#ev+1]={type="result",id=r.id,ok=true,names={},exists=fs[path]~=nil}
        elseif r.operation=="read" then ev[#ev+1]={type="result",id=r.id,ok=fs[path]~=nil,data=copy(fs[path]),error="missing"} end
    end
    last={}
    return ev
end
local function said(needle)
    for _,n in ipairs(notices) do if string.find(n,needle,1,true) then return true end end
    return false
end
local t,steps,identify=0,{},0
-- args: event, selected, inventory, character
local function step(args,check)
    t=t+(args.dt or 1)
    local now=t
    steps[#steps+1]={snapshot=function()
        local ev=serve()
        if args.event then ev[#ev+1]=args.event end
        return {time=now,player=5,character_name=args.character or "Tester",server="InfiniteLeaftide",selected=args.selected or 42,
            inventory=args.inventory or {copy(BETTER)},events=ev}
    end,check=function(o,h)
        for _,r in ipairs(o.requests or {}) do
            if r.service=="profiles" and (r.group=="gear_baseline" or r.group=="r_gear") then
                -- map the plugin's file key for this character onto the fixture's name
                names[r.name]=names[r.name] or (args.character or "Tester")
                last[#last+1]=r
                h.ok(r.operation~="save","a comparison never writes the baseline")
            elseif r.service=="notice" then notices[#notices+1]=r.text
            elseif r.service=="import" then h.ok(false,"no client gear service: "..tostring(r.operation)) end
        end
        if o.action=="identify" then identify=identify+1 end
        h.ok(o.action==nil or o.action=="identify","a comparison never changes equipment")
        if check then check(o,h) end
    end}
end
local function expect(needle) return function(_,h) h.ok(said(needle),needle);notices={} end end
step({event={type="click",id="ub_grp_ILT"}})
step({event={type="click",id="ub_i_Gear"}})
step({event={type="click",id="ub_gear_check"}},expect("Checking Ring (balanced)"))
-- the selection moves on while the baseline loads; the verdict still names the item that was checked
step({selected=99})
step({selected=99})
step({selected=99},function(o,h)
    h.ok(said("Ring (balanced): ClearUpgrade"),"delayed verdict names the original item and preset")
    notices={}
end)
-- the loaded baseline is kept, so a second check answers on the same tick
step({event={type="command",text="/ub gearbaseline check damage"}},function(o,h)
    h.ok(said("Ring (damage): "),"cached baseline answers at once")
    notices={}
end)
step({event={type="command",text="/ub gearbaseline check invalid"}},expect("Choose balanced, damage or survival"))
step({selected=99,event={type="command",text="/ub gearbaseline check"}},expect("Select an item"))
-- an unappraised candidate is identified first, then checked when the appraisal lands (or after 15 s)
local raw=copy(BETTER);raw.identified=false;raw.int_properties=nil;raw.string_properties=nil
step({inventory={raw},event={type="command",text="/ub gearbaseline check"}},expect("Checking Ring"))
step({inventory={raw}},function(_,h) h.ok(identify>=1,"unappraised item queued for identify") end)
step({},expect("Ring (balanced): ClearUpgrade"))
-- a character with no baseline is told to save or import one
step({character="Other",event={type="command",text="/ub gearbaseline check"}})
step({character="Other"})
step({character="Other"})
step({character="Other"},expect("Save or import a gear baseline first"))
return {name="Selected inventory gear comparison",steps=steps}
