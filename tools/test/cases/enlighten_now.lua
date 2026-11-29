local function step(time,cmd,x,cell,level,send,notice)
    return {snapshot={time=time,server="InfiniteLeaftide",position={cell=cell,x=x,y=2,z=3},
        char_ints={["390"]=level},events=cmd and {{type="command",text="/ub enlighten "..cmd}} or {}},
        check=function(out,t)
            local sent,found=false,false
            for _,r in ipairs(out.requests or {}) do
                if r.service=="chat" and r.text=="@enl" then sent=true end
                if notice and r.text and r.text:find(notice,1,true) then found=true end
            end
            t.ok(sent==send,"enlighten send at "..time)
            if notice then t.ok(found,notice) end
        end}
end
return {name="Manual enlightenment attempts",steps={
    step(1,"now",1,256,4,false,"must be outside"),
    step(2,"now",1,1,4,false),step(3,nil,2,1,4,false,"must be stationary"),
    step(4,"now",2,1,4,false),step(6,nil,2,1,4,false),step(8,nil,2,1,4,true),step(9,nil,2,1,5,false,"confirmed at level 5"),
    step(10,"test",2,1,5,false),step(11,"now",2,1,5,false),step(13,nil,2,1,5,false,"would request enlightenment")
}}
