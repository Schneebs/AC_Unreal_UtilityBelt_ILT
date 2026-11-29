local function step(n,value)
  return {snapshot={time=n*2,player=1,inventory_busy_state=value,events={{type="command",text="/ub mexec getbusystate[]"}}},check=function(o,t)
    for _,r in ipairs(o.requests or {}) do if r.text and r.text:find("[Number] "..value,1,true) then t.ok(true,"busy "..value) return end end
    t.ok(false,"missing busy state "..value)
  end}
end
return {name="Retail inventory busy-state expressions",steps={step(1,0),step(2,1),step(3,2),step(4,4),step(5,5),step(6,6),step(7,7)}}
