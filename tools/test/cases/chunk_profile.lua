local function request(out)
    for _, r in ipairs(out.requests or {}) do
        if r.operation == "active_loot_rules" then return r end
    end
end
local function snapshot(time)
    return {time=time, character_name="Tester", server="InfiniteLeaftide", inventory_busy=false,
        state={ub_settings={Leaftide={AutoChunkAetheria=true,UseLootProfileForAetheriaChunking=true}}},
        inventory={{id=1,name="Lugian Aetheria Hammer"},{id=8,name="Aetheria",type=2048,identified=true,
            equipped=false,int_properties={["319"]=5},bool_properties={}}}}
end
local function start()
    return {restart=true,snapshot=snapshot(1),check=function(out,t)
        local r=request(out)
        t.ok(r and r.offset==0 and out.action~="apply_item","requests first page before hammering")
    end}
end
local function page(time,offset,revision,labels,total,check)
    return {snapshot=function(previous)
        local s=snapshot(time)
        local rules={}
        for _,label in ipairs(labels) do rules[#rules+1]={label=label} end
        s.events={{type="result",id=assert(request(previous)).id,ok=true,
            data={offset=offset,revision=revision,loot_rules=rules,total=total}}}
        return s
    end,check=check}
end
local function no_hammer(out,t)
    t.ok(out.action~="apply_item","preserves above-limit target")
end
local function next_page(out,t)
    local r=request(out)
    t.ok(r and r.offset==1 and r.revision=="A","requests continuation with the first page revision")
end
local busy_page=page(3,0,"A",{"Chunk Aetheria"},1,no_hammer)
local reply_snapshot=busy_page.snapshot
busy_page.snapshot=function(previous)
    local s=reply_snapshot(previous)
    s.inventory_busy=true
    return s
end
return {name="ILT chunk profile precedence",lootmatch=function(rule,item)
    return item.id==8 and rule.label~="No match"
end,steps={
    start(),busy_page,{snapshot=snapshot(5),check=function(out,t) t.ok(out.action=="apply_item" and out.target==8,"busy inventory preserves the rule reply for the next update") end},
    start(),busy_page,{snapshot=snapshot(32),check=no_hammer},
    start(),busy_page,{snapshot=function()
        local s=snapshot(5)
        s.appraisal_revision=2
        return s
    end,check=function(out,t)
        local r=request(out)
        t.ok(out.action~="apply_item" and r and r.offset==0,"changed appraisal requires a fresh rule lookup")
    end},
    start(),page(3,0,"A",{"Keep for trading","Chunk Aetheria"},2,no_hammer),
    start(),page(3,0,"A",{"No match"},2,next_page),
    page(5,1,"A",{"Special CHUNK AETHERIA rule"},2,function(out,t)
        t.ok(out.action=="apply_item" and out.item==1 and out.target==8,"matching second page overrides the cutoff")
    end),
    start(),page(3,0,"A",{"No match"},2,next_page),
    page(5,1,"B",{"Chunk Aetheria"},2,no_hammer),
}}
