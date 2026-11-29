local inv = {
    {id=20,type=1,name="Blade",identified=true,damage_type=16,int_properties={["105"]=5}},
    {id=21,type=256,name="Bow",identified=true,damage_type=16,int_properties={["105"]=5}},
    {id=22,type=32768,identified=false},
    {id=23,type=1,identified=true,damage_type=16,int_properties={["105"]=5,["179"]=1}},
    {id=8,type=1073741824,wcid=21069,material=35,structure=100,workmanship=5}}
local function step(time,events,check)
    return {snapshot={time=time,player=1,skills={["28"]={current=900}},inventory=inv,events=events},check=check}
end
local function match(name, summary)
    return function(out,t)
        local lines={}
        for _,r in ipairs(out.requests or {}) do lines[#lines+1]=r.text end
        local text=table.concat(lines," ")
        t.ok(text:find(name,1,true),"eligible class receives bag")
        t.ok(text:find(summary,1,true),"each bag assigned once")
    end
end
local case = {name="Bulk imbue preview",steps={
    step(1,{{type="click",id="ub_t_AutoTinker"}},function(out,t) t.ok(out.ui,"panel open") end),
    step(2,{{type="click",id="ub_tink_bulk"}},match("Blade (","1 matched, 1 need appraisal")),
    step(3,{{type="command",text="/ub opt set AutoTinker.ExcludeMeleeWeapons true"}},function(out,t) t.ok(out,"set exclusion") end),
    step(4,{{type="click",id="ub_tink_bulk"}},match("Bow (","1 matched, 1 need appraisal"))}}

local initial = case.steps[2].check
case.steps[2].check=function(out,t)
    initial(out,t)
    t.ok(out.action=="identify" and out.target==22,"request outstanding appraisal")
end
local refreshed=step(5,{},match("Bow (","1 matched, 0 need appraisal"))
refreshed.snapshot.inventory={inv[1],inv[2],{id=22,type=32768,identified=true,int_properties={["105"]=5}},inv[4],inv[5]}
case.steps[#case.steps+1]=refreshed
local custom=step(6,{{type="click",id="ub_tink_bulk_damage"},{type="click",id="ub_tink_bulk_material"},{type="click",id="ub_tink_bulk"}},
    match("Wand (0x00000016): Aquamarine","1 matched, 0 need appraisal"))
custom.snapshot.inventory={inv[1],inv[2],{id=22,name="Wand",type=32768,identified=true,damage_type=0,int_properties={["105"]=5}},
    {id=9,type=1073741824,wcid=21037,material=13,structure=100,workmanship=5}}
case.steps[#case.steps+1]=custom
local ordered=step(7,{{type="click",id="ub_tink_bulk"}},match("First (0x00000019): Aquamarine bag 0x00000009","2 matched, 0 need appraisal"))
ordered.snapshot.inventory={
    {id=26,type=256,name="Second",identified=true,damage_type=0,int_properties={["105"]=5}},
    {id=10,type=1073741824,wcid=21037,material=13,structure=100,workmanship=5},
    {id=25,type=256,name="First",identified=true,damage_type=0,int_properties={["105"]=5}},
    custom.snapshot.inventory[4]}
case.steps[#case.steps+1]=ordered
local function ui_text(controls,id)
    for _,c in ipairs(controls or {}) do
        if c.id==id then return c.text end
        local text=ui_text(c.children,id)
        if text then return text end
    end
end
local many={}
for i=1,6 do
    many[#many+1]={id=100+i,type=256,name="Bow "..i,identified=true,damage_type=0,int_properties={["105"]=5}}
    many[#many+1]={id=200+i,type=1073741824,wcid=21037,material=13,structure=100,workmanship=5}
end
local first=step(8,{{type="click",id="ub_tink_bulk"}},function(out,t)
    t.ok(ui_text(out.ui,"ub_bulk_match_101"):find("Tink 1 | Bow 1 | Aquamarine (5.00)",1,true),"panel includes retail row fields")
    t.ok(not ui_text(out.ui,"ub_bulk_match_106"),"first page limited to five matches")
end)
first.snapshot.inventory=many
case.steps[#case.steps+1]=first
local next_page=step(9,{{type="click",id="ub_bulk_next"}},function(out,t)
    t.ok(ui_text(out.ui,"ub_bulk_match_106"):find("Bow 6",1,true),"second page shows remaining match")
end)
next_page.snapshot.inventory=many
case.steps[#case.steps+1]=next_page
local select_row=step(10,{{type="click",id="ub_bulk_match_106"}},function(out,t)
    t.ok(out.action=="select" and out.target==106,"select the weapon shown on page two")
end)
select_row.snapshot.inventory=many
case.steps[#case.steps+1]=select_row
local stale=step(11,{{type="click",id="ub_bulk_match_106"}},function(out,t)
    t.ok(out.action~="select","ignore click after target leaves inventory")
end)
case.steps[#case.steps+1]=stale
local explicit=step(12,{{type="click",id="ub_tink_bulk_damage"},{type="click",id="ub_tink_bulk"}},
    match("Mixed (0x0000001E): Aquamarine bag 0x00000009, 16.67%","1 matched, 0 need appraisal"))
explicit.snapshot.skills={["28"]={current=260}}
explicit.snapshot.inventory={{id=30,type=256,name="Mixed",identified=true,damage_type=3,
    int_properties={["105"]=5,["45"]=1,["218103841"]=3}},custom.snapshot.inventory[4]}
case.steps[#case.steps+1]=explicit
return case
