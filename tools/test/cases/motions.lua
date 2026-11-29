local function step(t,w,a,expr,result,mask)
 return {snapshot={time=t,player=1,retail_motion={wanted=w,active=a},events={{type="command",text="/ub mexec "..expr}}},check=function(o,ctx)
   local seen=false
   for _,req in ipairs(o.requests or {}) do if req.text and req.text:find("[Number] "..result,1,true) then seen=true end end
   ctx.ok(seen,expr.." returns "..result)
   ctx.ok(o.retail_motion==mask,expr.." changes only requested motion")
 end}
end
return {name="Retail wanted and actual player motions",steps={
 step(1,0,1,"getmotion[Forward]",-1), step(3,0,0,"getmotion[Forward]",0),
 step(5,1,0,"getmotion[Forward]",1),step(7,1,1,"getmotion[Forward]",2),
 step(9,1,1,"setmotion[TurnRight,-1]",1,5),step(11,5,5,"setmotion[Forward,0]",1,4),
 step(13,4,4,"setmotion[Walk,1]",1,68),step(15,68,68,"clearmotion[]",1,0),
 step(17,0,0,"setmotion[Teleport,1]",0),step(19,0,0,"getmotion[bad]",0)
}}
