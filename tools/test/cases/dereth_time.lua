local function step(time,ticks,command,expected)
    local events=command and {{type="command",text="/ub opt set DerethTime."..command}} or {}
    return {snapshot={time=time,player=1,portal_year_ticks=ticks,events=events},check=function(out,t)
        t.ok(out.hud_text==expected,"Dereth HUD at "..time..": "..tostring(expected))
    end}
end
return {name="DerethTime game-clock HUD",steps={
    step(1,210,nil,"Day (31m until night)"),
    step(2,210.1,nil,nil),
    step(3,210+4*476.25-1,nil,"Day (0m until night)"),
    step(4,210+4*476.25,nil,"Night (63m until day)"),
    step(5,210+12*476.25,nil,"Day (63m until night)"),
    step(6,210,"ShowLabel false","Day"),
    step(7,210,"Enabled false",""),
    step(8,210,"Enabled true","Day"),
    step(9,nil,nil,"")
}}
