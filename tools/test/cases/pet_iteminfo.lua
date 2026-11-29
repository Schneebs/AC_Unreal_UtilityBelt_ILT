local function snapshot(t,sex,variant,expect)
    local row={id=100+t,name="Ember Essence",wcid=12,identified=true,icon_underlay=sex=="Male" and 0x06001b2f or 0x06001b2d,
        int_properties={["370"]=20,["372"]=18,["374"]=20,["9053"]=100,["9075"]=4,["9057"]=2,["9056"]=8},
        float_properties={["9058"]=.125},pet_breeding_text="Sex: "..sex.."\nGrowth: Adult\n* Damage: +10 [1]\n* Damage Resist: +10 [1]\n* Crit Rating: +5 [1]\n* Vitality: +50 HP [1]"}
    for k,v in pairs(variant or {}) do row[k]=v end
    return {snapshot={time=t,unix_time=100000,player=1,server="InfiniteLeaftide",character_name="Tester",selected=row.id,inventory={row},
        state={ub_settings={ItemInfo={Enabled=true,DescribeOnSelect=true}}}},check=function(o,h)
            if not expect then return end
            local combined=""
            for _,r in ipairs(o.requests or {}) do if r.service=="notice" then combined=combined..(r.text or "") end end
            for _,text in ipairs(expect) do h.ok(combined:find(text,1,true)~=nil,"report includes "..text) end
            h.ok(o.action~="use_item","appraisal report does not activate essence")
        end}
end
return {name="Retail pet essence ItemInfo appraisal",steps={
    snapshot(1,"Male"),
    snapshot(2,"Male",nil,{"[D 20+10, DR +10, C 18+5, CD 20+8, CR +8, CDR +6, HP +50]","Approx DPS: 1252.8","Male, Bond 100, 4 mutations, Potency 8, Incense +12.5%, Ready (2/10 charges)"}),
    snapshot(3,"Female",{float_properties={["9056"]=110799}},{"Resting 2h59m"}),
    snapshot(4,"Female",{pet_breeding_text="Sex: Female\nGrowth: Whelp 2/5 - 215 to Adult",int_properties={["9077"]=85}},{"Whelp 2/5 (85/300 kills)"}),
    snapshot(5,"Male",{float_properties={["9057"]=13600},int_properties={["9053"]=101,["9057"]=0}},{"Ready (10/10 charges)"}),
    snapshot(6,"Male",{float_properties={["9057"]=13601},int_properties={["9053"]=101,["9057"]=0}},{"Charges refill in 1m"}),
    snapshot(7,"Male",{int_properties={["9053"]=100,["9057"]=-1}},{"Ready (10/10 charges)"})
}}
