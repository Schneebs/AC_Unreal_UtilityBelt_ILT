-- Parity with UB's C# GearCheck: every expected block below is what UtilityBeltGearCheck (UB Manager --gear-check)
-- printed for the same baseline and item. The candidate's text comes in as string_properties 14/16, as the stock
-- inventory snapshot sends it; the baseline is a saved gear_baseline profile file read through a fake profiles service.
local NL=string.char(10)
local BASE={{id=101,name="Left Ring",object_class=4,equipped_slot=262144,identified=true,int_properties={["218103822"]=786432,["58999"]=1,["58028"]=20,["58019"]=40,["58048"]=10,["158"]=13,["159"]=9007,["160"]=50},use="Modifiers:\n- Damage Rating +20\n- Max Health +40\n- Life on Hit +10",description="",spell_ids={}},{id=102,name="Right Ring",object_class=4,equipped_slot=524288,identified=true,int_properties={["218103822"]=786432,["58999"]=1,["58028"]=10,["58050"]=15},use="Modifiers:\n- Damage Rating +10\n- Damage Resist +15",description="",spell_ids={}},{id=103,name="Old Necklace",object_class=4,equipped_slot=32768,identified=true,int_properties={["218103822"]=32768,["370"]=5},use="Paragon level 3",description="",spell_ids={1234}},{id=104,name="Set Chest",object_class=2,equipped_slot=512,identified=true,int_properties={["218103822"]=512,["218103821"]=1024,["58999"]=1,["58019"]=30,["58042"]=1,["265"]=14},use="Modifiers:\n- Max Health +30\n- Battle Mending",description="",spell_ids={}},{id=105,name="Bracers",object_class=2,equipped_slot=8192,identified=true,int_properties={["218103822"]=8192,["218103821"]=8192,["58999"]=1,["58046"]=5,["58028"]=6},use="Modifiers:\n- Regeneration +5\n- Damage Rating +6",description="",spell_ids={}},{id=106,name="Shirt",object_class=3,equipped_slot=24,identified=true,int_properties={["218103822"]=24,["218103821"]=24,["58999"]=1,["58050"]=10},use="Modifiers:\n- Damage Resist +10",description="",spell_ids={}}}
local CASES={
    {name="ring_upgrade",preset="balanced",item={id=201,name="Better Ring",object_class=4,equipped_slot=0,identified=true,int_properties={["218103822"]=786432,["58999"]=1,["58028"]=30,["58019"]=40,["58048"]=12},spell_ids={},string_properties={["14"]="Modifiers:\n- Damage Rating +30\n- Max Health +40\n- Life on Hit +12"}},
        lines={"ClearUpgrade","ClearUpgrade: replaces Left Ring (left ring); gains Damage Rating +10, Life on Hit +2","Sidegrade: replaces Right Ring (right ring); gains Max Health +40, Damage Rating +20, Life on Hit +12; loses Damage Resist -15"}},
    {name="ring_upgrade_survival",preset="survival",item={id=201,name="Better Ring",object_class=4,equipped_slot=0,identified=true,int_properties={["218103822"]=786432,["58999"]=1,["58028"]=30,["58019"]=40,["58048"]=12},spell_ids={},string_properties={["14"]="Modifiers:\n- Damage Rating +30\n- Max Health +40\n- Life on Hit +12"}},
        lines={"ClearUpgrade","ClearUpgrade: replaces Left Ring (left ring); gains Damage Rating +10, Life on Hit +2","Sidegrade: replaces Right Ring (right ring); gains Max Health +40, Damage Rating +20, Life on Hit +12; loses Damage Resist -15"}},
    {name="ring_text",preset="balanced",item={id=202,name="Text Ring",object_class=4,equipped_slot=0,identified=true,int_properties={["218103822"]=786432},spell_ids={},string_properties={["14"]="Modifiers:\n- Damage Rating +25 [10-30] (+3 tinkered)\n- Crit Chance\n- Max Health +5 [10-40]\n- Mystery Line +4"}},
        lines={"InsufficientData: cannot read Crit Chance, Max Health","unknown line: Mystery Line +4","no readable value for Crit Chance","Max Health is below its band; treated as unknown"}},
    {name="ring_text_ok",preset="balanced",item={id=203,name="Text Ring 2",object_class=4,equipped_slot=0,identified=true,int_properties={["218103822"]=786432},spell_ids={},string_properties={["14"]="Modifiers:\n- Damage Rating +25 [10-30] (+3 tinkered)\n- Cheat Death\n- Gear Grade: A\n- Properties: 2 of 4",["16"]="An old ring.\nModifiers:\n- Max Health +99"}},
        lines={"Sidegrade","Sidegrade: replaces Left Ring (left ring); gains Damage Rating +8, Cheat Death +1; loses Max Health -40, Life on Hit -10","Sidegrade: replaces Right Ring (right ring); gains Damage Rating +18, Cheat Death +1; loses Damage Resist -15"}},
    {name="ring_locked",preset="balanced",item={id=204,name="Locked Ring",object_class=4,equipped_slot=0,identified=true,int_properties={["218103822"]=786432},spell_ids={},string_properties={["14"]="Modifiers:\n- Zone Locked\n- Damage Rating +0"}},
        lines={"InsufficientData: zone lock hides the rolls and the server sent no numbers"}},
    {name="chest",preset="balanced",item={id=205,name="New Chest",object_class=2,equipped_slot=0,identified=true,int_properties={["218103822"]=512,["218103821"]=1024,["58999"]=1,["58019"]=50,["58042"]=1},spell_ids={},string_properties={["14"]="Modifiers:\n- Max Health +50\n- Battle Mending"}},
        lines={"ClearUpgrade: replaces Set Chest; gains Max Health +20"}},
    {name="chest_damage",preset="damage",item={id=205,name="New Chest",object_class=2,equipped_slot=0,identified=true,int_properties={["218103822"]=512,["218103821"]=1024,["58999"]=1,["58019"]=50,["58042"]=1},spell_ids={},string_properties={["14"]="Modifiers:\n- Max Health +50\n- Battle Mending"}},
        lines={"MinorUpgrade: replaces Set Chest; gains Max Health +20"}},
    {name="necklace",preset="balanced",item={id=206,name="New Necklace",object_class=4,equipped_slot=0,identified=true,int_properties={["218103822"]=32768,["58999"]=1,["58028"]=8},spell_ids={},string_properties={["14"]="Modifiers:\n- Damage Rating +8"}},
        lines={"Equal: replaces Old Necklace (necklace); spells lost spell 1234"}},
    {name="gate_unknown",preset="balanced",item={id=207,name="Void Ring",object_class=4,equipped_slot=0,identified=true,int_properties={["218103822"]=786432,["58999"]=1,["58028"]=40},spell_ids={},string_properties={["14"]="Modifiers:\n- Damage Rating +40",["16"]="Wield requires: 1,200 Void Augmentations\r\n"}},
        lines={"InsufficientData: cannot tell whether requirement 9010 (1200) is met"}},
    {name="gate_proven",preset="balanced",item={id=208,name="Creature Ring",object_class=4,equipped_slot=0,identified=true,int_properties={["218103822"]=786432,["58999"]=1,["58028"]=40,["58052"]=4},spell_ids={},string_properties={["14"]="Modifiers:\n- Damage Rating +40\n- Crit Resist +4",["16"]="Wield requires: 40 Creature Augmentations"}},
        lines={"Sidegrade","Downgrade: replaces Left Ring (left ring); gains Damage Rating +20; loses Max Health -40, Life on Hit -10","Sidegrade: replaces Right Ring (right ring); gains Damage Rating +30; loses Damage Resist -15"}},
    {name="unappraised",preset="balanced",item={id=209,name="Mystery",object_class=4,equipped_slot=0,identified=false,int_properties={["218103822"]=786432},spell_ids={},string_properties={}},
        lines={"InsufficientData: not appraised"}},
    {name="shield",preset="balanced",item={id=210,name="Shield",object_class=2,equipped_slot=0,identified=true,int_properties={["218103822"]=2097152,["218103821"]=512,["58999"]=1,["58019"]=10},spell_ids={},string_properties={}},
        lines={"NotManaged: not a managed category"}},
    {name="trinket",preset="balanced",item={id=211,name="Trinket",object_class=4,equipped_slot=0,identified=true,int_properties={["218103822"]=67108864,["58999"]=1,["58047"]=5},spell_ids={},string_properties={["14"]="Modifiers:\n- Max Health Pct +5"}},
        lines={"ClearUpgrade: fills trinket; gains Max Health Pct +5"}},
    {name="underclothes",preset="balanced",item={id=212,name="Shirt 2",object_class=3,equipped_slot=0,identified=true,int_properties={["218103822"]=24,["218103821"]=24,["58999"]=1,["58050"]=5},spell_ids={},string_properties={["14"]="Modifiers:\n- Damage Resist +5"}},
        lines={"Equal: replaces Shirt; within tolerance Damage Resist -5"}},
    {name="mismatch",preset="balanced",item={id=213,name="Odd Ring",object_class=4,equipped_slot=0,identified=true,int_properties={["218103822"]=786432,["58999"]=1,["58028"]=30},spell_ids={},string_properties={["14"]="Modifiers:\n- Damage Rating +25\n- Crit Chance +3"}},
        lines={"Sidegrade","Downgrade: replaces Left Ring (left ring); gains Damage Rating +10; loses Max Health -40, Life on Hit -10","Sidegrade: replaces Right Ring (right ring); gains Damage Rating +20; loses Damage Resist -15","Damage Rating: text 25, numeric 30; numeric used","text lists Crit Chance but the numeric block does not; treated as absent"}},
    {name="malformed",preset="balanced",item={id=214,name="Bad Ring",object_class=4,equipped_slot=0,identified=true,int_properties={["218103822"]=786432,["58999"]=1,["58019"]=-1,["58028"]=5},spell_ids={},string_properties={}},
        lines={"InsufficientData: cannot read Max Health","malformed numeric value for Max Health"}},
    -- not from the C# tool: a value that is not a number is unknown rather than zero
    {name="unreadable",preset="balanced",item={id=216,name="Garbled Ring",object_class=4,equipped_slot=0,identified=true,int_properties={["218103822"]=786432,["58999"]=1,["58019"]="bad",["58028"]=5},spell_ids={},string_properties={}},
        lines={"InsufficientData: cannot read Max Health","unreadable numeric value for Max Health"}},
    {name="bracers",preset="balanced",item={id=215,name="New Bracers",object_class=2,equipped_slot=0,identified=true,int_properties={["218103822"]=8192,["218103821"]=8192,["58999"]=1,["58046"]=7,["58028"]=2},spell_ids={},string_properties={["14"]="Modifiers:\n- Regeneration +7\n- Damage Rating +2"}},
        lines={"Sidegrade: replaces Bracers; gains Regeneration +2; loses Damage Rating -4"}},
    {name="marker_only",preset="balanced",item={id=216,name="Marker",object_class=4,equipped_slot=0,identified=true,int_properties={["218103822"]=786432,["58999"]=1},spell_ids={},string_properties={}},
        lines={"InsufficientData: tier 11+ marker with no lines in either source"}},
    {name="retail_ring",preset="balanced",item={id=217,name="Retail Ring",object_class=4,equipped_slot=0,identified=true,int_properties={["218103822"]=786432,["370"]=9,["379"]=12},spell_ids={55},string_properties={}},
        lines={"Sidegrade","Downgrade: replaces Left Ring (left ring); loses Max Health -28, Damage Rating -11, Life on Hit -10","Sidegrade: replaces Right Ring (right ring); gains Max Health +12; loses Damage Resist -15; within tolerance Damage Rating -1"}}
}
local fs={gear_baseline={schema=1,server="InfiniteLeaftide",character="Tester",revision=3,source="native",saved_at="test",pieces=BASE}}
local function copy(v) if type(v)~="table" then return v end local t={} for k,x in pairs(v) do t[k]=copy(x) end return t end
local last={}
local function serve()
    local ev={}
    for _,r in ipairs(last) do
        if r.service=="profiles" then
            local path=r.group..(string.sub(r.name,-4)=="-bak" and "-bak" or "")
            if r.operation=="list" then ev[#ev+1]={type="result",id=r.id,ok=true,names={},exists=fs[path]~=nil}
            elseif r.operation=="read" then ev[#ev+1]={type="result",id=r.id,ok=fs[path]~=nil,data=copy(fs[path]),error="missing"}
            elseif r.operation=="save" then fs[path]=copy(r.data);ev[#ev+1]={type="result",id=r.id,ok=true} end
        end
    end
    last={}
    return ev
end
local function find(rows,id)
    for _,c in ipairs(rows or {}) do if c.id==id then return c end local v=find(c.children,id) if v then return v end end
end
local state={ub_settings={},ub_data={}}
local ui -- the plugin sends its UI only when it changes
local steps={}
local t=0
local function step(item,events,check)
    t=t+1
    local now=t
    steps[#steps+1]={snapshot=function()
        local ev=serve()
        for _,e in ipairs(events or {}) do ev[#ev+1]=e end
        return {time=now,player=5,character_name="Tester",server="InfiniteLeaftide",selected=item and item.id,
            inventory={item},state=state,events=ev}
    end,check=function(out,h)
        if out.state then state=out.state end
        if out.ui then ui=out.ui end
        for _,r in ipairs(out.requests or {}) do last[#last+1]=r end
        h.ok(out.action==nil or out.action=="identify","a gear check never changes equipment")
        if check then check(out,h) end
    end}
end
step(nil,{{type="click",id="ub_grp_ILT"},{type="click",id="ub_i_Gear"}})
for n,c in ipairs(CASES) do
    step(c.item,{{type="command",text="/ub gearbaseline check "..c.preset}})
    if n==1 then step(c.item) step(c.item) end
    if c.item.identified==false then t=t+16 end
    step(c.item,nil,function(out,h)
        local got={}
        for i=1,#c.lines+3 do local row=find(ui,"ub_gear_result_"..i) if row then got[#got+1]=row.text end end
        h.ok(table.concat(got,NL)==table.concat(c.lines,NL),c.name..": matches GearCheck"..NL.."  want "..table.concat(c.lines," | ")..NL.."  got  "..table.concat(got," | "))
    end)
end
return {name="Gear comparison matches the C# GearCheck",steps=steps}
