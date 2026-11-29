local function find(controls, id)
    for _, c in ipairs(controls or {}) do
        if c.id == id then return c end
        local child = find(c.children,id)
        if child then return child end
    end
end
local function step(time, value, color, expected)
    return {snapshot={time=time,player=1,events={{type="command",text="/ub mexec statushudcolored[Phase,"..value..","..color.."]"}}},
        check=function(out,t)
            local row=find(out.ui,"ub_meta_status_1")
            t.ok(row and row.text=="Phase: "..value and row.color==expected,"status text and RGB color")
            t.ok(not find(out.ui,"ub_meta_status_2"),"updating a key keeps one row")
        end}
end
return {name="Colored meta status entries",steps={
    step(1,"Starting","16711680","#FF0000"),
    step(2,"Ready","255","#0000FF")
}}
