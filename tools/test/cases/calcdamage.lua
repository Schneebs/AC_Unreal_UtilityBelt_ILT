local function step(imbue, expected)
    return {restart=true,snapshot={time=2,selected=21,selection={id=21,item_type=256,name="Bow",identified=true,
        int_properties={["218103842"]=40,["204"]=4,["179"]=imbue,["171"]=8},float_properties={["167772174"]=1.5},
        inherent_spell_ids={2598,3688}},events={{type="command",text="/ub calcdamage"}}},
        check=function(out,t)
            for _,r in ipairs(out.requests or {}) do
                if r.text=="Calculated (after tinks): "..expected then t.ok(true,"retail missile damage") return end
            end
            t.ok(false,"incorrect missile damage")
        end}
end
return {name="retail missile damage",steps={step(0,"24.84"),step(1,"26.68")}}
