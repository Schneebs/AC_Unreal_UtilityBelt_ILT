local id,request
local pieces={{id=10,name="Ring",object_class=4,equipped_slot=0x40000,fresh=true,identified=true,tier=13},{id=11,name="Shirt",object_class=2,equipped_slot=2,fresh=false,identified=true}}
local function step(t,args,expected,needle)
    return {snapshot=function()
        local rows={{id=10,name="Ring",object_class=4,equipped_slot=args.off and 0 or 0x40000,appraisal_received_at=args.fresh and 30 or 10},
            {id=11,name="Shirt",object_class=2,equipped_slot=2,appraisal_received_at=10},
            {id=12,name="Bow",object_class=1,equipped_slot=0x1000000}}
        local ev={}
        if args.cmd then ev[1]={type="command",text="/ub gearbaseline "..args.cmd} end
        if args.reply then ev[#ev+1]={type="result",id=id,ok=true,data=args.reply} end
        if args.unavailable then rows=nil end
        return {time=t,player=50,server=args.server or "InfiniteLeaftide",character_name="Gear tester",inventory=rows,capabilities={gear_baseline=true},events=ev}
    end,check=function(o,h)
        local text={}
        local found
        for _,r in ipairs(o.requests or {}) do
            if r.service=="import" and r.operation:sub(1,5)=="gear_" then found=r;id=r.id;request=r end
            if r.service=="notice" then text[#text+1]=r.text end
        end
        h.ok((found and found.operation)==expected,"baseline request at "..t)
        if expected=="gear_preview" then h.ok(#found.pieces==2,"weapons excluded");h.ok(found.pieces[1].before==10,"initial appraisal stamp retained") end
        if expected=="gear_confirm" then h.ok(found.token=="tok","confirm tied to preview") end
        if needle then h.ok(table.concat(text," "):find(needle,1,true)~=nil,needle) end
        h.ok(o.action==nil or o.action=="identify","baseline never changes equipment")
    end}
end
return {name="Worn gear baseline capture and drift",steps={
    step(1,{cmd="confirm"},nil,"preview"),step(2,{cmd="save"},nil,"Reading 2 worn pieces"),
    step(3,{off=true},nil,"Worn gear changed"),step(4,{cmd="save"},nil,"Reading 2"),
    step(17,{fresh=true},"gear_preview"),step(18,{reply={revision=0,token="tok",pieces=pieces}},nil,"cached appraisal"),
    step(19,{cmd="confirm"},"gear_confirm"),step(20,{reply={revision=1,pieces=pieces,saved_at="test"}},nil,"revision 1"),
    step(21,{cmd="show",off=true},"gear_show"),step(22,{off=true,reply={revision=1,pieces=pieces}},nil,"still carried, not worn"),
    step(23,{cmd="save"},nil),step(24,{cmd="cancel"},"gear_cancel"),step(25,{reply={}},nil,"canceled"),
    step(27,{cmd="show"},"gear_show"),step(29,{unavailable=true,reply={revision=1,pieces=pieces}},nil,"inventory unavailable"),
    step(31,{cmd="confirm"},nil,"preview"),step(33,{server="Schneenanigans",cmd="save"},nil,"requires InfiniteLeaftide")
}}
