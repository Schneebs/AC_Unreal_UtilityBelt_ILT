local function step(time,available,command,expected)
    return {snapshot={time=time,server="InfiniteLeaftide",position={cell=1,x=1,y=1,z=1},
        xp_training={available=available},char_ints={["390"]=4},
        events=command and {{type="command",text="/ub enlighten "..command}} or {}},
        check=function(out,t)
            local sent
            for _,r in ipairs(out.requests or {}) do if r.service=="chat" then sent=r.text end end
            if time==9 then
                t.ok(out.action=="command" and out.text=="/acueucm jump 361 false 10 standing","10 ms jump after spending")
            end
            t.ok(sent==expected,"enlightenment preparation at "..time)
        end}
end
return {name="Pre-enlightenment XP spending",steps={
    step(1,100,"now"),step(3,100,nil,"@attr sta 1"),step(5,100,nil,"@attr hea 1"),
    step(7,50,nil,"@attr sta 1"),step(9,0,nil),step(10,0,nil),step(11,0,nil,"@enl"),step(12,0,nil)
}}
