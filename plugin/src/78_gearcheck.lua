-- Gear comparison, ported from UB's GearCheck C# (GearComparison, GearPiece, LootProps; owner 2026-12-06: the client
-- no longer runs UtilityBeltGearCheck.exe). Compares a candidate piece with a saved set of worn gear: what the whole
-- outfit gains and loses if the candidate replaces what it overlaps. No total score, because a score would hide the
-- tradeoffs. Pure: no requests and no game state. A stat that cannot be known is listed as unknown, never read as zero.
-- The sandbox has no string patterns, so the text readers below scan characters by hand.
-- The body is a function so its locals do not count against main.lua's 200-local limit.
;(function()
local gc={}
ilt_commands.gearcheck=gc

local VERDICTS={"NotManaged","InsufficientData","CannotUse","Downgrade","Equal","Sidegrade","MinorUpgrade","NeedsReview","ClearUpgrade"}
local V={}
for i,name in ipairs(VERDICTS) do V[name]=i-1 end
gc.verdicts=VERDICTS
local IGNORED,MINOR,SECONDARY,IMPORTANT=0,1,2,3

-- LootProps gear modifiers (server ZoneModifiers catalog keys), in catalog order. false = no grade (an on/off special).
local MODS={{19,"Max Health"},{25,"Armor Level"},{28,"Damage Rating"},{29,"Crit Damage Rating"},{31,"Healing Boost"},
    {32,"Spell Duration"},{33,"Crit Chance"},{41,"Fortify Vitals"},{42,"Battle Mending",false},{43,"All Attributes"},
    {44,"Pct HP Damage"},{45,"Cheat Death",false},{46,"Regeneration"},{47,"Max Health Pct"},{48,"Life on Hit"},
    {49,"Reinforced",false},{50,"Damage Resist"},{51,"Crit Damage Resist"},{52,"Crit Resist"},{53,"Nether Resist"},
    {54,"Cast on Strike"}}
local MOD_BY_KEY,BY_LENGTH={},{}
for i,m in ipairs(MODS) do
    m.key,m.name,m.graded,m.value_id,m.index=m[1],m[2],m[3]~=false,58000+m[1],i
    MOD_BY_KEY[m.key]=m;BY_LENGTH[i]=m
end
-- Longest first, so "Max Health Pct" is not read as "Max Health" with a value of "Pct".
table.sort(BY_LENGTH,function(a,b) if #a.name~=#b.name then return #a.name>#b.name end return a.index<b.index end)

local VERSION,PROPS_USED,PROPS_LIMIT,GEAR_TIER=58999,58901,58902,50109
local COVERAGE,EQUIPABLE,EQUIPPED,SET_PROP=218103821,218103822,10,265
local INT64_STAT=13
-- Retail ratings use the same units as the lines that stamp these properties on tier 11+ gear.
local RETAIL={{370,28},{371,50},{372,33},{373,52},{374,29},{375,51},{376,31},{377,53},{379,19}}
local GATE_PROPS={{158,159,160},{270,271,272},{273,274,275},{276,277,278}}
-- server PropertyInt64 LumAug*Count
local AUG_KEYS={creature=9007,item=9008,life=9009,void=9010,war=9011}
local MAX_WINS={[41]=true,[42]=true,[44]=true,[45]=true,[46]=true}
local LIFE_ON_HIT,LIFE_ON_HIT_CAP=48,25
local LEFT_WRIST,RIGHT_WRIST,LEFT_FINGER,RIGHT_FINGER=0x10000,0x20000,0x40000,0x80000

-- unchecked((int)Convert.ToInt64(value))
local function int32(value)
    if type(value)=="boolean" then return value and 1 or 0 end
    local n=tonumber(value)
    if not n then return 0 end
    n=math.tointeger(n) or math.tointeger(math.floor(n+0.5))
    if not n then return 0 end
    n=n&0xffffffff
    if n>=0x80000000 then n=n-0x100000000 end
    return n
end
gc.int32=int32

local function strip(s)
    local i,j=1,#s
    while i<=j do local c=string.byte(s,i) if c==32 or (c>=9 and c<=13) then i=i+1 else break end end
    while j>=i do local c=string.byte(s,j) if c==32 or (c>=9 and c<=13) then j=j-1 else break end end
    return string.sub(s,i,j)
end
local function starts(s,prefix) return string.sub(s,1,#prefix)==prefix end
local function lines_of(text)
    local out,at={},1
    while true do
        local i=string.findplain(text,"\n",at)
        if not i then out[#out+1]=string.sub(text,at) return out end
        out[#out+1]=string.sub(text,at,i-1);at=i+1
    end
end
local function digits(s,i)
    local j=i
    while j<=#s do local c=string.byte(s,j) if c<48 or c>57 then break end j=j+1 end
    if j==i then return nil,i end
    return math.tointeger(tonumber(string.sub(s,i,j-1))) or tonumber(string.sub(s,i,j-1)),j
end
-- \[(\d+)-(\d+)\], leftmost
local function band_of(s)
    local at=1
    while true do
        local i=string.findplain(s,"[",at)
        if not i then return nil end
        local a,j=digits(s,i+1)
        if a and string.sub(s,j,j)=="-" then
            local b,k=digits(s,j+1)
            if b and string.sub(s,k,k)=="]" then return {a,b} end
        end
        at=i+1
    end
end
-- \(([+-]\d+) tinkered\), leftmost
local function tinkered_of(s)
    local at=1
    while true do
        local i=string.findplain(s,"(",at)
        if not i then return nil end
        local sign=string.sub(s,i+1,i+1)
        if sign=="+" or sign=="-" then
            local n,j=digits(s,i+2)
            if n and string.sub(s,j,j+9)==" tinkered)" then return sign=="-" and -n or n end
        end
        at=i+1
    end
end
local function bullets_of(text)
    local out={}
    if type(text)~="string" or text=="" then return out end
    local section=false
    for _,raw in ipairs(lines_of(text)) do
        local line=strip(raw)
        if not section then section=line=="Modifiers:"
        else
            if not starts(line,"- ") then break end
            out[#out+1]=string.sub(line,3)
        end
    end
    return out
end

gc.bullets=bullets_of

local function category_of(object_class,slots,coverage)
    if object_class==4 then
        if slots&0x30000==0x30000 then return "Bracelet" end
        if slots&0xC0000==0xC0000 then return "Ring" end
        if slots&0x4000000~=0 then return "Trinket" end
        if slots&0x8000~=0 then return "Necklace" end
        return "None"
    end
    if object_class~=2 and object_class~=3 then return "None" end
    if slots&0x8000000~=0 then return "Cloak" end
    if object_class==2 and slots&0x200000~=0 then return "Shield" end
    if coverage==0 then return "None" end
    -- the under layer: upper legs, lower legs, chest, abdomen, upper arms, lower arms
    return object_class==3 and coverage&~0x7E==0 and "Underclothes" or "Armor"
end
gc.category_of=category_of

local function add_unknown(piece,key)
    if not piece.unknown_set[key] then piece.unknown_set[key]=true;piece.unknown[#piece.unknown+1]=key end
end

-- A real T13 ring's properties carry two of its three gates; the third is only in the description. A gate named here
-- that the table doesn't know keeps key 0, which nothing proves, so the comparison says it can't tell.
local function read_text_gates(piece,description)
    if type(description)~="string" or description=="" then return end
    local head="Wield requires: "
    for _,line in ipairs(lines_of(description)) do
        if starts(line,head) then
            local i=#head+1;local j=i
            while j<=#line do local c=string.byte(line,j) if (c>=48 and c<=57) or c==44 then j=j+1 else break end end
            if j>i and string.sub(line,j,j)==" " then
                local k=j+1;local w=k
                while w<=#line do
                    local c=string.byte(line,w)
                    if (c>=48 and c<=57) or (c>=65 and c<=90) or (c>=97 and c<=122) or c==95 then w=w+1 else break end
                end
                if w>k and string.sub(line,w,w+13)==" Augmentations" and strip(string.sub(line,w+14))=="" then
                    local text,plain=string.sub(line,i,j-1),{}
                    for n=1,#text do local ch=string.sub(text,n,n) if ch~="," then plain[#plain+1]=ch end end
                    local value=math.tointeger(tonumber(table.concat(plain)))
                    if value then
                        local key=AUG_KEYS[string.lower(string.sub(line,k,w-1))] or 0
                        local seen=false
                        if key~=0 then for _,g in ipairs(piece.gates) do if g.type==INT64_STAT and g.key==key then seen=true end end end
                        if not seen then piece.gates[#piece.gates+1]={type=INT64_STAT,key=key,value=value} end
                    end
                end
            end
        end
    end
end

local function parse_lines(bullets,piece)
    local lines={}
    for _,bullet in ipairs(bullets) do
        if not (starts(bullet,"Zone Locked") or starts(bullet,"Gear Grade:") or starts(bullet,"Properties:") or starts(bullet,"Tainted:")) then
            local line
            for _,m in ipairs(BY_LENGTH) do
                if bullet==m.name or starts(bullet,m.name.." ") then line=m break end
            end
            if not line then
                -- a T11+ cloak prints its proc here; the rest are lines this build does not know
                if piece.category~="Cloak" then piece.warnings[#piece.warnings+1]="unknown line: "..bullet end
            else
                local result={line=line,off=string.contains(bullet,"(off here)"),band=band_of(bullet)}
                local rest=strip(string.sub(bullet,#line.name+1))
                local value=digits(rest,string.sub(rest,1,1)=="+" and 2 or 1)
                if value then
                    local tink=tinkered_of(bullet)
                    if tink then value=value+tink end
                    result.value=value
                end
                lines[#lines+1]=result
            end
        end
    end
    return lines
end

local function read_numeric(piece,ints,lines,zone_locked)
    for _,m in ipairs(MODS) do
        local value=ints[m.value_id]
        if value and value~=0 then
            if value<0 then add_unknown(piece,m.key);piece.warnings[#piece.warnings+1]="malformed numeric value for "..m.name
            else piece.stats[m.key]=value end
        end
    end
    for _,line in ipairs(lines) do
        local number=piece.stats[line.line.key]
        if not number then
            piece.warnings[#piece.warnings+1]="text lists "..line.line.name.." but the numeric block does not; treated as absent"
        elseif not zone_locked and not line.off and line.value and line.value~=number then
            -- under a zone lock the text prints +0, so it can't disagree with anything
            piece.warnings[#piece.warnings+1]=line.line.name..": text "..line.value..", numeric "..number.."; numeric used"
        end
    end
end

local function read_text(piece,lines,zone_locked)
    if zone_locked then piece.incomplete="zone lock hides the rolls and the server sent no numbers" end
    for _,line in ipairs(lines) do
        local key=line.line.key
        local flag=not line.line.graded   -- an on/off special prints no number
        if zone_locked or line.off then add_unknown(piece,key)
        elseif not line.value and flag then piece.stats[key]=1
        elseif not line.value then add_unknown(piece,key);piece.warnings[#piece.warnings+1]="no readable value for "..line.line.name
        elseif line.band and line.value<line.band[1] then
            add_unknown(piece,key);piece.warnings[#piece.warnings+1]=line.line.name.." is below its band; treated as unknown"
        else piece.stats[key]=line.value end
    end
end

-- Reads one item row (the client's item JSON: int_properties with string keys, plus use/description text, which the
-- stock snapshot carries as string_properties 14 and 16). The loot properties, when the server sends them, are the
-- truth: they give the unlocked values and a line they leave out is absent, whatever older text says. The one
-- exception is a piece with the version marker and no lines at all, the server's sign of a text-only block.
function gc.read(row)
    if type(row)~="table" or type(row.int_properties)~="table" then return nil,"Missing appraisal integers." end
    local ints,unreadable={}, {}
    for k,v in pairs(row.int_properties) do
        local key=math.tointeger(tonumber(k))
        if key then
            ints[key]=int32(v)
            -- a value that is not a number is unknown, not zero
            if type(v)~="boolean" and tonumber(v)==nil then unreadable[key]=true end
        end
    end
    if row.equipped_slot~=nil then ints[EQUIPPED]=int32(row.equipped_slot) end
    local function I(key) return ints[key] or 0 end
    local strings=type(row.string_properties)=="table" and row.string_properties or {}
    local use=type(row.use)=="string" and row.use or strings["14"]
    local description=type(row.description)=="string" and row.description or strings["16"]
    local piece={id=int32(row.id),name=type(row.name)=="string" and row.name or "",object_class=int32(row.object_class),
        equipable=I(EQUIPABLE),equipped=I(EQUIPPED),coverage=I(COVERAGE),tier=I(GEAR_TIER),set_id=I(SET_PROP),
        used=-1,limit=-1,stats={},unknown={},unknown_set={},spells={},gates={},warnings={}}
    piece.category=category_of(piece.object_class,piece.equipable,piece.coverage)
    if not (row.identified==true or row.identified==1) then
        piece.format,piece.incomplete="Unappraised","not appraised"
        return piece
    end
    for _,id in ipairs(type(row.spell_ids)=="table" and row.spell_ids or {}) do piece.spells[#piece.spells+1]=int32(id) end
    if ints[PROPS_USED] then piece.used=ints[PROPS_USED] end
    if ints[PROPS_LIMIT] then piece.limit=ints[PROPS_LIMIT] end
    for _,props in ipairs(GATE_PROPS) do
        if I(props[1])>0 then piece.gates[#piece.gates+1]={type=I(props[1]),key=I(props[2]),value=I(props[3])} end
    end
    read_text_gates(piece,description)

    local bullets=bullets_of(use)
    if #bullets==0 then bullets=bullets_of(description) end
    local zone_locked=false
    for _,b in ipairs(bullets) do if starts(b,"Zone Locked") then zone_locked=true break end end
    local lines=parse_lines(bullets,piece)
    local version=I(VERSION)
    local numeric=false
    for _,m in ipairs(MODS) do if ints[m.value_id] then numeric=true break end end

    for _,m in ipairs(MODS) do
        if unreadable[m.value_id] then add_unknown(piece,m.key);piece.warnings[#piece.warnings+1]="unreadable numeric value for "..m.name end
    end
    if version>=1 and numeric then
        piece.format="Numeric";read_numeric(piece,ints,lines,zone_locked)
    elseif #lines>0 or zone_locked then
        piece.format="Text";read_text(piece,lines,zone_locked)
        if version>=1 then piece.warnings[#piece.warnings+1]="version marker without numeric lines: read from the text" end
    elseif version>=1 then
        piece.format,piece.incomplete="Numeric","tier 11+ marker with no lines in either source"
    else
        piece.format="Retail"
        for _,r in ipairs(RETAIL) do if I(r[1])>0 then piece.stats[r[2]]=I(r[1]) end end
        piece.unmodeled=#piece.spells>0 or (type(use)=="string" and strip(use)~="")
    end
    return piece
end

local CHASE={33,47,48,41,42,44,45,46}
local function preset(important,secondary)
    local p={wanted={},rules={}}
    for _,k in ipairs(CHASE) do p.wanted[k]=true end
    local imp,sec={},{}
    for _,k in ipairs(important) do imp[k]=true end
    for _,k in ipairs(secondary) do sec[k]=true end
    for _,m in ipairs(MODS) do
        if not p.wanted[m.key] then
            if m.key==32 then p.rules[m.key]={priority=IGNORED,min=0,loss=0}
            elseif imp[m.key] then p.rules[m.key]={priority=IMPORTANT,min=5,loss=3}
            elseif sec[m.key] then p.rules[m.key]={priority=SECONDARY,min=10,loss=10}
            else p.rules[m.key]={priority=MINOR,min=10,loss=15} end
        end
    end
    return p
end
local PRESETS={balanced=preset({28,19,43},{29,50}),damage=preset({28,29,43},{19,50}),survival=preset({19,50,43},{28,51,52})}
local DEFAULT_RULE={priority=MINOR,min=10,loss=15}
local function rule(policy,key) return policy.rules[key] or DEFAULT_RULE end
local function matters(policy,key) return policy.wanted[key] or rule(policy,key).priority~=IGNORED end
local function key_name(key) return MOD_BY_KEY[key] and MOD_BY_KEY[key].name or tostring(key) end
local function main(c) return c.wanted or c.priority==IMPORTANT end

local function total(pieces,key)
    if MAX_WINS[key] then
        local best=0
        for i,p in ipairs(pieces) do local v=p.stats[key] or 0 if i==1 or v>best then best=v end end
        return best
    end
    local sum=0
    for _,p in ipairs(pieces) do sum=sum+(p.stats[key] or 0) end
    return key==LIFE_ON_HIT and math.min(sum,LIFE_ON_HIT_CAP) or sum
end

-- A worn piece proves its own gates, since it could not be worn without them. Nothing else here knows the
-- character's values, so an unproven gate can't be judged.
local function check_gates(candidate,baseline)
    for _,gate in ipairs(candidate.gates) do
        -- only requirements that are a minimum: a heritage or creature type gate has to match exactly
        local minimum=(gate.type>=1 and gate.type<=8) or gate.type==INT64_STAT
        local unnamed=gate.type==INT64_STAT and gate.key==0
        local proven=false
        if minimum and not unnamed then
            for _,p in ipairs(baseline) do
                for _,g in ipairs(p.gates) do if g.type==gate.type and g.key==gate.key and g.value>=gate.value then proven=true end end
            end
        end
        if not proven then return "cannot tell whether requirement "..gate.key.." ("..gate.value..") is met" end
    end
end

local function choices(candidate,baseline)
    local function where(test) local out={} for _,p in ipairs(baseline) do if test(p) then out[#out+1]=p end end return out end
    local cat=candidate.category
    if cat=="Ring" or cat=="Bracelet" then
        local a,b=cat=="Ring" and LEFT_FINGER or LEFT_WRIST,cat=="Ring" and RIGHT_FINGER or RIGHT_WRIST
        local word=cat=="Ring" and "ring" or "bracelet"
        return {{name="left "..word,replaces=where(function(p) return p.equipped&a~=0 end)},
            {name="right "..word,replaces=where(function(p) return p.equipped&b~=0 end)}}
    end
    if cat=="Necklace" or cat=="Trinket" then
        return {{name=string.lower(cat),replaces=where(function(p) return p.equipped&candidate.equipable~=0 end)}}
    end
    if candidate.coverage==0 then return nil end
    -- Armor and clothing clash by coverage, not equip mask: two pieces that cover any of the same bits can't both be worn.
    return {{name="coverage",replaces=where(function(p)
        return (p.object_class==2 or p.object_class==3) and p.category~="Cloak" and p.coverage&candidate.coverage~=0 end)}}
end

local function set_verdict(option,verdict,reason) option.verdict,option.reason=V[verdict],reason return option end

local function decide(option,replaces)
    local credited,secondary=false,false
    for _,c in ipairs(option.gains) do
        if main(c) then credited=true end
        if c.priority==SECONDARY then secondary=true end
    end
    local any_gain=credited or secondary
    local lost=#option.losses>0
    local lost_important=false
    for _,c in ipairs(option.losses) do if c.priority==IMPORTANT then lost_important=true end end

    if option.fills_empty then
        return credited and set_verdict(option,"ClearUpgrade","fills an empty slot")
            or set_verdict(option,"Equal","fills an empty slot but has no line that was asked for")
    end
    -- Good on the stats that matter, over something the numbers cannot value: that goes to a person.
    local unmodeled
    for _,p in ipairs(replaces) do if p.unmodeled then unmodeled=p break end end
    if unmodeled and any_gain and not lost_important then
        return set_verdict(option,"NeedsReview",unmodeled.name.." has spells or effects this comparison cannot value")
    end
    -- Main means Important or wanted under the preset, counted line by line, never added up.
    if lost and any_gain then
        local gained_main,lost_main=0,0
        for _,c in ipairs(option.gains) do if main(c) then gained_main=gained_main+1 end end
        for _,c in ipairs(option.losses) do if main(c) then lost_main=lost_main+1 end end
        return gained_main>=lost_main and set_verdict(option,"Sidegrade","gains and losses on stats that matter")
            or set_verdict(option,"Downgrade","gives up more main stats than it gains")
    end
    if lost then return set_verdict(option,"Downgrade","no gain that outweighs the losses") end
    if not any_gain then return set_verdict(option,"Equal","nothing clears a threshold") end
    if #option.set_notes>0 then
        for _,p in ipairs(replaces) do
            if p.set_id>0 then return set_verdict(option,"NeedsReview","changes a set whose bonus this comparison cannot value") end
        end
    end
    return credited and set_verdict(option,"ClearUpgrade","better on stats that matter, with no loss beyond tolerance")
        or set_verdict(option,"MinorUpgrade","better on a Secondary stat only, with nothing lost")
end

local function evaluate(candidate,baseline,replaces,name,policy)
    local option={replaces=replaces,slot=name=="coverage" and "" or name,fills_empty=#replaces==0,
        gains={},losses={},tolerated={},spells_lost={},set_notes={}}
    if option.fills_empty and name=="coverage" then option.slot="an empty slot" end
    for _,p in ipairs(replaces) do
        if p.incomplete then return set_verdict(option,"InsufficientData","baseline piece "..p.name..": "..p.incomplete) end
    end
    for _,p in ipairs(replaces) do
        for _,k in ipairs(p.unknown) do
            if matters(policy,k) then return set_verdict(option,"InsufficientData","baseline value unknown: "..key_name(k)) end
        end
    end
    local replaced={}
    for _,p in ipairs(replaces) do replaced[p]=true end
    local after={}
    for _,p in ipairs(baseline) do if not replaced[p] then after[#after+1]=p end end
    -- A capped or best-of stat depends on every worn piece, so an unknown one on kept gear can change the delta too.
    -- An unappraised kept piece could hold any of them.
    local function moved(k)
        if (candidate.stats[k] or 0)~=0 then return true end
        for _,r in ipairs(replaces) do if (r.stats[k] or 0)~=0 then return true end end
        return false
    end
    for _,p in ipairs(after) do
        if p.incomplete then
            for k in pairs(MAX_WINS) do
                if matters(policy,k) and moved(k) then return set_verdict(option,"InsufficientData","kept piece "..p.name..": "..p.incomplete) end
            end
            if matters(policy,LIFE_ON_HIT) and moved(LIFE_ON_HIT) then return set_verdict(option,"InsufficientData","kept piece "..p.name..": "..p.incomplete) end
        end
        for _,k in ipairs(p.unknown) do
            if (MAX_WINS[k] or k==LIFE_ON_HIT) and matters(policy,k) and moved(k) then
                return set_verdict(option,"InsufficientData","kept gear value unknown: "..key_name(k))
            end
        end
    end
    after[#after+1]=candidate

    local keys,seen={},{}
    for _,p in ipairs(baseline) do for k in pairs(p.stats) do if not seen[k] then seen[k]=true;keys[#keys+1]=k end end end
    for k in pairs(candidate.stats) do if not seen[k] then seen[k]=true;keys[#keys+1]=k end end
    table.sort(keys)
    for _,key in ipairs(keys) do
        local delta=total(after,key)-total(baseline,key)
        local wanted=policy.wanted[key]==true
        local r=rule(policy,key)
        if delta~=0 and (wanted or r.priority~=IGNORED) then
            local change={key=key,name=key_name(key),delta=delta,priority=r.priority,wanted=wanted}
            if delta>0 then
                if wanted or delta>=r.min then option.gains[#option.gains+1]=change end
            elseif wanted or -delta>r.loss then option.losses[#option.losses+1]=change
            else option.tolerated[#option.tolerated+1]=change end
        end
    end

    -- A spell only counts as lost when nothing left in the outfit gives it. Without spell families, a spell is its own
    -- family at level 0, as in the C# tool, so only the same spell id keeps it.
    local remaining={}
    for _,p in ipairs(after) do for _,id in ipairs(p.spells) do remaining[id]=true end end
    local listed={}
    for _,p in ipairs(replaces) do
        for _,id in ipairs(p.spells) do
            if not listed[id] then
                listed[id]=true
                if not remaining[id] then option.spells_lost[#option.spells_lost+1]="spell "..id end
            end
        end
    end

    local sets,order={},{}
    for _,p in ipairs(baseline) do if p.set_id>0 and not sets[p.set_id] then sets[p.set_id]=true;order[#order+1]=p.set_id end end
    if candidate.set_id>0 and not sets[candidate.set_id] then order[#order+1]=candidate.set_id end
    for _,set in ipairs(order) do
        local before,now=0,0
        for _,p in ipairs(baseline) do if p.set_id==set then before=before+1 end end
        for _,p in ipairs(after) do if p.set_id==set then now=now+1 end end
        if before~=now and not (before<2 and now<2) then
            option.set_notes[#option.set_notes+1]="set "..set.." "..before.." to "..now.." pieces"
        end
    end
    return decide(option,replaces)
end

local function count(list,test) local n=0 for _,c in ipairs(list) do if test(c) then n=n+1 end end return n end
local function important(c) return c.priority==IMPORTANT end

-- candidate and baseline are pieces from gc.read. Returns {verdict=..., reason=..., options=..., best=..., warnings=...}.
function gc.compare_pieces(candidate,baseline,policy_name)
    local policy=PRESETS[string.lower(policy_name or "balanced")]
    if not policy then return nil,"Supported presets are balanced, damage and survival." end
    local result={category=candidate.category,options={},warnings={}}
    for _,w in ipairs(candidate.warnings) do result.warnings[#result.warnings+1]=w end
    local function finish(verdict,reason) result.verdict,result.reason=V[verdict],reason return result end
    local cat=candidate.category
    if cat=="None" or cat=="Shield" or cat=="Cloak" then return finish("NotManaged","not a managed category") end
    if candidate.id~=0 then
        for _,p in ipairs(baseline) do if p.id==candidate.id then return finish("Equal","this is a baseline piece") end end
    end
    if candidate.incomplete then return finish("InsufficientData",candidate.incomplete) end
    local unknown={}
    for _,k in ipairs(candidate.unknown) do if matters(policy,k) then unknown[#unknown+1]=key_name(k) end end
    if #unknown>0 then return finish("InsufficientData","cannot read "..table.concat(unknown,", ")) end
    local gate=check_gates(candidate,baseline)
    if gate then return finish("InsufficientData",gate) end
    local list=choices(candidate,baseline)
    if not list then return finish("InsufficientData","no coverage or slot to compare") end
    for i,choice in ipairs(list) do
        local option=evaluate(candidate,baseline,choice.replaces,choice.name,policy)
        option.index=i
        result.options[i]=option
    end
    local ranked={}
    for i,o in ipairs(result.options) do
        ranked[i]=o
        o.rank={-o.verdict,count(o.losses,main),#o.losses,count(o.losses,main)+count(o.tolerated,main),-count(o.gains,main),0,o.index}
        for _,c in ipairs(o.gains) do if important(c) then o.rank[6]=o.rank[6]-c.delta end end
    end
    table.sort(ranked,function(a,b)
        for n=1,7 do if a.rank[n]~=b.rank[n] then return a.rank[n]<b.rank[n] end end
        return false
    end)
    result.best=ranked[1]
    result.verdict,result.reason=result.best.verdict,result.best.reason
    return result
end

local function signed(n) return n>0 and "+"..n or tostring(n) end
local function changes(list)
    local out={}
    for _,c in ipairs(list) do out[#out+1]=c.name.." "..signed(c.delta) end
    return table.concat(out,", ")
end
local function describe(option)
    local text
    if option.fills_empty then text="fills "..option.slot
    else
        local names={}
        for _,p in ipairs(option.replaces) do names[#names+1]=p.name end
        text="replaces "..table.concat(names," + ")..(#option.slot>0 and " ("..option.slot..")" or "")
    end
    if #option.gains>0 then text=text.."; gains "..changes(option.gains) end
    if #option.losses>0 then text=text.."; loses "..changes(option.losses) end
    if #option.tolerated>0 then text=text.."; within tolerance "..changes(option.tolerated) end
    if #option.spells_lost>0 then text=text.."; spells lost "..table.concat(option.spells_lost,", ") end
    if #option.set_notes>0 then text=text.."; "..table.concat(option.set_notes,", ") end
    if (option.verdict==V.InsufficientData or option.verdict==V.NeedsReview) and option.reason then text=text.."; "..option.reason end
    return text
end

-- Lines a player can read: the verdict, then what each possible replacement gains and loses, then warnings. Rings and
-- bracelets get one line per side, each with its own verdict, because either side could be the one replaced.
function gc.explain(result)
    local lines
    if not result.best then lines={VERDICTS[result.verdict+1]..": "..result.reason}
    elseif #result.options==1 then lines={VERDICTS[result.verdict+1]..": "..describe(result.best)}
    else
        lines={VERDICTS[result.verdict+1]}
        for _,o in ipairs(result.options) do lines[#lines+1]=VERDICTS[o.verdict+1]..": "..describe(o) end
    end
    for _,w in ipairs(result.warnings) do lines[#lines+1]=w end
    return lines
end

-- Reads every baseline row; nil and the reason when one cannot be read at all.
function gc.read_all(rows)
    local pieces={}
    for i,row in ipairs(rows or {}) do
        -- a row saved unappraised may carry no property map: read it as unappraised, like a candidate
        if type(row)=="table" and row.int_properties==nil and row.identified~=true and row.identified~=1 then
            local copy={}
            for k,v in pairs(row) do copy[k]=v end
            copy.int_properties,copy.identified={},false
            row=copy
        end
        local piece,err=gc.read(row)
        if not piece then return nil,err end
        pieces[i]=piece
    end
    return pieces
end

-- The whole check, as UtilityBeltGearCheck.exe gave it: lines, or nil and an error.
function gc.compare(item,baseline_rows,policy_name)
    local pieces,err=gc.read_all(baseline_rows)
    if not pieces then return nil,err end
    local candidate
    candidate,err=gc.read(item)
    if not candidate then return nil,err end
    local result
    result,err=gc.compare_pieces(candidate,pieces,policy_name)
    if not result then return nil,err end
    return gc.explain(result)
end
end)()
