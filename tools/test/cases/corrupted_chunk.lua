local function weapon()
    return {id=9,name="Corrupted Blade",type=1,identified=true,equipped=false,
        int_properties={},float_properties={},bool_properties={},string_properties={["16"]="A blade."}}
end
local function snapshot(item,time)
    return {time=time,character_name="Tester",server="InfiniteLeaftide",inventory_busy=false,
        state={ub_settings={Leaftide={AutoChunkCorrupted=true}}},
        inventory={{id=1,name="Lugian Aetheria Hammer"},item}}
end
local function query(out)
    for _,r in ipairs((out or {}).requests or {}) do
        if r.operation=="active_loot_rules" then return r end
    end
end
local steps={}
local function excluded(name,change)
    local item=weapon()
    change(item)
    steps[#steps+1]={restart=true,snapshot=snapshot(item,1),check=function(out,t)
        t.ok(not query(out) and out.action~="apply_item",name)
    end}
end
excluded("equipped",function(i) i.equipped=true end)
excluded("tinkered",function(i) i.int_properties["171"]=1 end)
excluded("never chunk",function(i) i.bool_properties["9030"]=true end)
excluded("crit chance",function(i) i.float_properties["147"]=0.01 end)
excluded("crit multiplier",function(i) i.float_properties["136"]=0.01 end)
excluded("split arrows",function(i) i.int_properties["9031"]=1 end)
excluded("cleaving",function(i) i.int_properties["292"]=2 end)
excluded("zone lock",function(i) i.string_properties["16"]="Zone Locked" end)
excluded("forge",function(i) i.string_properties["16"]="Forged once." end)
excluded("hone",function(i) i.string_properties["16"]="Honed +1: Damage." end)
excluded("graded without quality",function(i) i.string_properties["16"]="Property Details:\n- Weapon Grade: A" end)
excluded("ungraded imbue",function(i) i.int_properties["179"]=1 end)
excluded("grade mentioned outside details does not exempt an imbue",function(i)
    i.int_properties["179"], i.int_properties["9060"] = 1, 80
    i.string_properties["16"]="Lore mentions Weapon Grade: A"
end)
local function classify(label,expected,graded)
    local item=weapon()
    item.wcid=64454610
    item.int_properties["292"]=2
    if graded then
        item.int_properties["179"],item.int_properties["9060"]=1,83
        item.string_properties["16"]="Weapon lore.\r\nProperty Details:\r\n- Cleaving: 2\r\n- Weapon Grade: A"
    end
    steps[#steps+1]={restart=true,snapshot=snapshot(item,1),check=function(out,t)
        t.ok(query(out)~=nil and out.action~="apply_item","Nodachi at cleave two awaits profile")
    end}
    steps[#steps+1]={snapshot=function(previous)
        local s=snapshot(item,3)
        s.events={{type="result",id=assert(query(previous)).id,ok=true,
            data={offset=0,revision="A",total=1,loot_rules={{label=label}}}}}
        return s
    end,check=function(out,t)
        t.ok((out.action=="apply_item" and out.item==1 and out.target==9)==expected,label)
    end}
end
classify("Keep - Chunk Corrupted",false)
classify("  CHUNK CORRUPTED ",true)
classify("Chunk Corrupted",true,true)
local confirmed=snapshot(weapon(),5)
confirmed.player=42
confirmed.objects={{id=55,name="River",player=true,distance=3}}
confirmed.events={{type="command",text="/ub follow River"}}
confirmed.chat_events={{sender_type="server",text="The corrupted weapon is crushed into a fine powder."}}
steps[#steps+1]={snapshot=confirmed,check=function(out,t)
    t.ok(not query(out) and out.action=="follow_player" and out.target==55,"follow executes while the hammer confirmation is consumed")
end}
steps[#steps+1]={snapshot=snapshot(weapon(),30),check=function(out,t)
    t.ok(not query(out) and out.action~="apply_item","confirmed weapon is not retried on a stale inventory row")
end}
return {name="ILT corrupted weapon safeguards",steps=steps,lootmatch=function() return true end}
