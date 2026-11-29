local steps={}
for _,case in ipairs({
    {"yes 10","yes",10},{"NO 3600","no",3600},{"yes","yes",0},{"no 0","no",0},{"stop","stop",0},
    {"yes 3601"},{"yes -2"},{"yes 2.5"},{"yes 2x"},{"yes 1 extra"},{"stop 1"},{"maybe 1"}
}) do
    local c=case
    steps[#steps+1]={snapshot={time=#steps*2+1,character_name="Dialog fixture",events={{type="command",text="/ub prepclick "..c[1]}}},
        check=function(out,t)
            local found
            for _,r in ipairs(out.requests or {}) do if r.service=="prep_confirmation" then found=r end end
            t.ok(c[2] and found and found.operation==c[2] and found.seconds==c[3] or not c[2] and not found,"PrepClick "..c[1])
        end}
end
return {name="Retail PrepClick grammar",steps=steps}
