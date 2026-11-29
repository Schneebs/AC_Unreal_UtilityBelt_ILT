return {name="retail property dump coordinates",steps={{
    snapshot={time=1,selected=7,selection={id=7,name="Blade",identified=true,active_spell_ids={1,2}},
        objects={{id=7,position={cell=0x80800001,x=0,y=0,z=120}}},
        events={{type="command",text="/ub propertydump"}}},
    check=function(out,t)
        local messages={}
        for _, r in ipairs(out.requests or {}) do if r.service=="notice" then messages[#messages+1]=r.text end end
        local text=table.concat(messages," ")
        t.ok(text:find("Name = Blade",1,true),"retains selected name")
        t.ok(text:find("ActiveSpellCount = 2",1,true),"counts active appraisal spells")
        t.ok(text:find("Coordinates = 0.45N, 0.45E, 0.50Z",1,true),"formats world coordinates")
        t.ok(text:find("RawCoordinates = 80800001",1,true),"keeps the original cell")
    end,
}}}
