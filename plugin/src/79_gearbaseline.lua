do
local gear={serial=0,status="No baseline loaded"}
ilt_commands.gearbaseline=gear
function gear.reset()
    if gear.store then gear.store.reset() end
    if gear.history_reset then gear.history_reset() end
    gear.capture,gear.pending,gear.pending_doc,gear.saved,gear.request,gear.file,gear.cache=nil,nil,nil,nil,nil,nil,nil
    gear.observed,gear.last_observation={},nil
    gear.comparison,gear.result=nil,nil
    gear.status="No baseline loaded"
end
local function worn(s)
    local rows={}
    for _,item in ipairs(s.inventory or {}) do
        local class=item.object_class or 0
        if item.id and class>=2 and class<=4 and (item.equipped_slot or 0)~=0 then rows[#rows+1]=item end
    end
    table.sort(rows,function(a,b)return a.id<b.id end)
    return rows
end
local function report(text) gear.status=text;chat_line(text) end
local function loot_report(row,verdict,explanation)
    local mode=opt("GearBrowser.UpgradeMode"..row.category) or 2
    local native=row.action=="keep" or row.action=="keepupto"
    local outcome
    if mode==0 or row.protected or verdict=="NotManaged" then outcome="unchanged"
    elseif mode==1 then outcome="would reject"
    elseif verdict=="InsufficientData" then outcome="insufficient data"
    elseif verdict=="ClearUpgrade" or verdict=="NeedsReview" then outcome="would keep"
    else outcome="would reject" end
    local reason=string.format("%s · %s · %s%s · %s%s",row.name or "Item",outcome,row.action,row.rule~="" and " ("..row.rule..")" or "",verdict or "",row.protected and " · protected rule" or "")
    local new_record={id=row.id,name=row.name,category=row.category,explanation=explanation,outcome=outcome,actual=row.action,amount=row.amount,rule=row.rule,protected=row.protected,native_keep=native,verdict=verdict,message=reason}
    gear.store.add(new_record,row.token)
    gear.last_observation=reason
end
local gear_categories={ring="Ring",bracelet="Bracelet",trinket="Trinket",necklace="Necklace",armor="Armor",underclothes="Underclothes"}
function gear.upgrade(rest,s)
    if not leaftide_active(s.server) then report("Gear upgrade reports require InfiniteLeaftide or ForceLeaftideFeatures.") return end
    local w=split_words(string.lower(rest));local cmd=w[1] or "status"
    local function put(k,v) settings_put(settings.by_name["gearbrowser."..string.lower(k)],v) end
    if cmd=="on" or cmd=="off" then put("UpgradeDryRun",cmd=="on");gear.observed={}
    elseif cmd=="preset" and ({balanced=0,damage=1,survival=2})[w[2]] then put("UpgradePreset",({balanced=0,damage=1,survival=2})[w[2]])
    elseif cmd=="mode" and gear_categories[w[2]] and ({existing=0,off=1,upgrade=2})[w[3]] then put("UpgradeMode"..gear_categories[w[2]],({existing=0,off=1,upgrade=2})[w[3]])
    elseif cmd~="status" then report("Usage: /ub gearupgrade on|off|status|preset balanced|damage|survival|mode <category> existing|off|upgrade") return end
    report("Loot comparison dry run "..(opt("GearBrowser.UpgradeDryRun") and "on" or "off").." · "..#gear.store.view().." recent decisions")
end

local function details(document,s,compare)
    local rows,there,carried={}, {},{}
    for _,item in ipairs(s.inventory or {}) do carried[item.id]=true end
    for _,item in ipairs(worn(s)) do there[item.id]=item.name end
    for _,piece in ipairs(document.pieces or {}) do
        local label=piece.name.." ["..string.format("%08X",piece.id).."]"
        local slots={}
        local bits=piece.object_class==4 and {{0x40000,"left ring"},{0x80000,"right ring"},{0x10000,"left bracelet"},{0x20000,"right bracelet"},{0x8000,"necklace"},{0x4000000,"trinket"}}
            or {{0x4000,"head"},{0x400,"chest"},{0x800,"abdomen"},{0x1000,"upper arms"},{0x2000,"lower arms"},{0x8000,"hands"},{0x100,"upper legs"},{0x200,"lower legs"},{0x10000,"feet"},{8,"under chest"},{16,"under abdomen"},{32,"under upper arms"},{64,"under lower arms"},{2,"under upper legs"},{4,"under lower legs"}}
        local mask=(piece.object_class==4 and piece.equipped_slot or piece.coverage) or 0
        for _,slot in ipairs(bits) do if mask & slot[1] ~=0 then slots[#slots+1]=slot[2] end end
        if #slots>0 then label=label.." · "..table.concat(slots,", ") end
        if (piece.tier or 0)>0 then label=label.." · T"..piece.tier end
        if (piece.spell_count or 0)>0 then label=label.." · "..piece.spell_count.." spells" end
        if piece.modifiers and piece.modifiers~="" then label=label.." · "..piece.modifiers end
        if not piece.identified then label=label.." (unappraised)"
        elseif piece.imported then label=label.." (imported appraisal)"
        elseif not piece.fresh then label=label.." (cached appraisal)" end
        if compare and not there[piece.id] then
            label=label..(not s.inventory and " — inventory unavailable" or carried[piece.id] and " — still carried, not worn" or ilt_commands.inventory_truncated(s) and " — absent from visible inventory" or " — no longer carried")
        end
        rows[#rows+1]=label
        there[piece.id]=nil
    end
    if compare then
        for _,item in ipairs(worn(s)) do if there[item.id] then rows[#rows+1]="Worn now, outside baseline: "..item.name end end
    end
    return rows
end
-- Baselines are files in UB's own profile library (profiles permission), one per server and character: gear_baseline
-- for one saved here, r_gear for one UB Manager imported from retail UB. Comparison runs in Lua (78_gearcheck.lua).
local gc=ilt_commands.gearcheck
local NATIVE,IMPORTED="gear_baseline","r_gear"
function gear.file_key(s) return settings.profile_file_key(tostring(s.server or "").."-"..tostring(s.character_name or "")) end
local function profile(requests,op,group,name,data,done)
    gear.serial=gear.serial+1
    local id="ub_gear_"..gear.serial
    requests[#requests+1]={id=id,service="profiles",operation=op,group=group,name=name,data=data}
    gear.file={id=id,done=done,deadline=game.now+30}
end
local function valid(doc,s)
    if type(doc)~="table" or doc.server~=s.server or doc.character~=s.character_name or doc.schema~=1
        or type(doc.pieces)~="table" or #doc.pieces==0 or #doc.pieces>64 or (tonumber(doc.revision) or 0)<1 then return false end
    local seen={}
    for _,p in ipairs(doc.pieces) do
        if type(p)~="table" then return false end
        local id,class=math.tointeger(tonumber(p.id)),tonumber(p.object_class) or 0
        local slot=math.tointeger(tonumber(p.equipped_slot))
        if not id or id<1 or id>0xffffffff or seen[id] or class<2 or class>4 or not slot or slot<=0 or type(p.name)~="string" then return false end
        seen[id]=true
    end
    return true
end
-- done(doc,error,requests,s,group): no doc and no error means nothing saved or imported yet.
local function load_baseline(s,requests,done)
    local key=gear.file_key(s)
    local function read(group,reqs)
        profile(reqs,"read",group,key,nil,function(e,reqs2,s2)
            if e.ok and valid(e.data,s2) then done(e.data,nil,reqs2,s2,group)
            else done(nil,"Existing baseline Library\\"..group.."\\"..key..".json is unreadable or belongs to another character; move it aside to capture a new one",reqs2,s2) end
        end)
    end
    profile(requests,"list",NATIVE,key,nil,function(e,reqs,s2)
        if not e.ok then done(nil,e.error or "Gear baseline storage unavailable",reqs,s2)
        elseif e.exists then read(NATIVE,reqs)
        else
            profile(reqs,"list",IMPORTED,key,nil,function(e2,reqs2,s3)
                if not e2.ok then done(nil,e2.error or "Gear baseline storage unavailable",reqs2,s3)
                elseif e2.exists then read(IMPORTED,reqs2)
                else done(nil,nil,reqs2,s3) end
            end)
        end
    end)
end
local function remember(s,doc,group) gear.cache={key=gear.file_key(s),doc=doc,native=group==NATIVE} end

-- Numeric LootProps win over older appraisal text. Total armor level includes wearer buffs, so only the rolled
-- armor modifier belongs here.
local CATALOG={{19,379,"HP"},{25,0,"AL"},{28,370,"DR"},{29,374,"CDR"},{31,376,"Heal"},{32,0,"Dur"},{33,372,"Crit"},
    {41,0,"FortV"},{42,0,"Mend"},{43,0,"Attr"},{44,0,"%HP"},{45,0,"Cheat"},{46,0,"Regen"},{47,0,"HP%"},{48,0,"LoH"},
    {49,0,"Reinf"},{50,371,"DRes"},{51,375,"CDRes"},{52,373,"CRes"},{53,377,"NRes"},{54,0,"CoS"}}
local function modifier_summary(piece,ints)
    local function num(k) return tonumber(ints[tostring(k)]) or 0 end
    local numeric=false
    if num(58999)>=1 then for _,line in ipairs(CATALOG) do if ints[tostring(58000+line[1])]~=nil then numeric=true break end end end
    local values={}
    if not numeric then
        for _,field in ipairs({"use","description"}) do
            for _,b in ipairs(gc.bullets(piece[field])) do values[#values+1]=string.sub(b,1,120);if #values>=24 then break end end
            if #values>0 then return string.sub(table.concat(values,", "),1,800) end
        end
        if num(58999)>=1 then return "Tier 11+ marker without numeric or text modifiers" end
    end
    for _,line in ipairs(CATALOG) do
        if numeric or line[2]~=0 then
            local v=gc.int32(num(numeric and 58000+line[1] or line[2]))
            if v~=0 then values[#values+1]=line[3].." "..(v>0 and tostring(v) or "?") end
        end
    end
    return table.concat(values,", ")
end
local function summary(doc)
    local out={pieces={}}
    for _,k in ipairs({"revision","saved_at","source","capture_notes","policy_version","token","server","character"}) do out[k]=doc[k] end
    for _,piece in ipairs(doc.pieces or {}) do
        local row={id=piece.id,name=piece.name,object_class=piece.object_class,equipped_slot=piece.equipped_slot,fresh=piece.fresh,identified=piece.identified}
        if piece.retail~=nil then row.imported=true end
        if type(piece.int_properties)=="table" then
            row.modifiers=modifier_summary(piece,piece.int_properties)
            row.tier=tonumber(piece.int_properties["50109"]) or 0
            row.coverage=tonumber(piece.int_properties["218103821"]) or 0
        end
        if type(piece.spell_ids)=="table" then row.spell_count=#piece.spell_ids end
        out.pieces[#out.pieces+1]=row
    end
    return out
end
local function now_iso(s)
    local v=(s.clock_parts or {}).utc
    if not v then return "" end
    local f=math.floor
    return string.format("%04d-%02d-%02dT%02d:%02d:%02d.%03dZ",f(v.year),f(v.month),f(v.day),f(v.hour),f(v.minute),f(v.second),f((v.fraction or 0)/10000))
end

local function begin(operation,seconds) gear.request={operation=operation,deadline=game.now+(seconds or 30)} end
local function finish(op,ok,data,s)
    gear.request=nil
    if not ok then
        local cmp=gear.comparison;gear.comparison=nil
        -- a loot observation that could not be compared is still a decision for the history
        if op=="check" and cmp and cmp.observation and opt("GearBrowser.UpgradeDryRun") then
            loot_report(cmp.observation,"InsufficientData",{"InsufficientData: "..tostring(data or "comparison failed")})
            return
        end
        report(data or "Gear baseline operation failed.") return
    end
    if op=="check" then
        local cmp=gear.comparison;gear.comparison=nil
        if not cmp then return end
        if cmp.observation then
            local verdict=split_words(data[1])[1] or "InsufficientData"
            if string.sub(verdict,-1)==":" then verdict=string.sub(verdict,1,-2) end
            if opt("GearBrowser.UpgradeDryRun") then loot_report(cmp.observation,verdict,data) end
        else
            gear.result=data;report(cmp.name.." ("..cmp.preset.."): "..data[1])
            for i=2,#data do chat_line(data[i]) end
        end
        return
    end
    local doc=data
    if op=="preview" then gear.pending=doc;report("Gear baseline preview. Use /ub gearbaseline confirm to save.")
    else
        gear.saved=doc
        if op=="confirm" then gear.pending=nil end
        report(doc.revision==0 and "No saved gear baseline." or "Gear baseline revision "..tostring(doc.revision).." · "..tostring(doc.saved_at or ""))
    end
    for _,line in ipairs(details(doc,s,op~="preview" and doc.revision~=0)) do chat_line(line) end
end

local function show(s,requests)
    begin("show")
    load_baseline(s,requests,function(doc,err,_,s2,group)
        if err then gear.cache=nil;finish("show",false,err,s2) return end
        -- every successful load replaces the cache, so a removed file is not compared against later
        if doc then remember(s2,doc,group) else gear.cache=nil end
        finish("show",true,doc and summary(doc) or {revision=0,pieces={}},s2)
    end)
end
local PIECE_FIELDS={"id","wcid","name","object_class","equipped_slot","identified","appraisal_received_at","int_properties",
    "spell_ids","inherent_spell_ids","active_spell_ids"}
local function preview(capture,s,requests)
    begin("preview")
    load_baseline(s,requests,function(saved,err,_,s2)
        if err then finish("preview",false,err,s2) return end
        local before={}
        for _,row in ipairs(capture.rows) do before[row.id]=row.before end
        -- a cut-off inventory could hide a piece equipped meanwhile
        if not s2.inventory or ilt_commands.inventory_truncated(s2) then finish("preview",false,"Inventory incomplete; capture again",s2) return end
        local pieces={}
        for _,item in ipairs(worn(s2)) do
            local stamp=before[item.id]
            if not stamp then finish("preview",false,"Worn gear changed during capture",s2) return end
            before[item.id]=nil
            local piece={}
            for _,k in ipairs(PIECE_FIELDS) do piece[k]=item[k] end
            local strings=type(item.string_properties)=="table" and item.string_properties or {}
            if item.identified then piece.use,piece.description=strings["14"] or "",strings["16"] or "" end
            piece.fresh=(item.appraisal_received_at or 0)>stamp
            pieces[#pieces+1]=piece
        end
        if next(before) or #pieces==0 then finish("preview",false,"Worn gear changed during capture",s2) return end
        gear.pending_doc={schema=1,revision=saved and saved.revision or 0,server=s2.server,character=s2.character_name,
            token=string.format("p%d-%d",gear.serial,math.floor(game.now*1000)),pieces=pieces}
        finish("preview",true,summary(gear.pending_doc),s2)
    end)
end
local function confirm(token,s,requests)
    begin("confirm")
    load_baseline(s,requests,function(saved,err,reqs0,s2,group)
        if err then finish("confirm",false,err,s2) return end
        local doc=gear.pending_doc
        local revision=saved and saved.revision or 0
        if not doc or doc.token~=token or doc.server~=s2.server or doc.character~=s2.character_name or doc.revision~=revision then
            finish("confirm",false,"Preview expired or baseline changed; capture again",s2) return
        end
        local next_doc={}
        for k,v in pairs(doc) do next_doc[k]=v end
        next_doc.revision,next_doc.source,next_doc.saved_at,next_doc.token=revision+1,"native",now_iso(s2),nil
        local key=gear.file_key(s2)
        local function write(reqs)
            profile(reqs,"save",NATIVE,key,next_doc,function(e,_,s3)
                -- the save may still have landed: drop the cache so the next check reads what is on disk
                if not e.ok then gear.cache=nil;finish("confirm",false,"Could not save gear baseline",s3) return end
                gear.pending_doc=nil;remember(s3,next_doc,NATIVE)
                finish("confirm",true,summary(next_doc),s3)
            end)
        end
        -- keep the replaced native baseline beside the new one, as the client's .bak did
        if saved and group==NATIVE then
            profile(reqs0,"save",NATIVE,key.."-bak",saved,function(e,reqs,s3)
                if not e.ok then finish("confirm",false,"Could not save gear baseline",s3) return end
                write(reqs)
            end)
        else write(reqs0) end
    end)
end
-- item is the candidate row (inventory item, or the copy a loot observation captured).
local function check(item,preset,s,requests)
    begin("check",20)
    local function run(s2)
        local cache=gear.cache
        if not cache or not cache.doc then finish("check",false,"Save or import a gear baseline first",s2) return end
        if not cache.pieces then
            cache.pieces=gc.read_all(cache.doc.pieces)
            if not cache.pieces then finish("check",false,"Could not compare these appraisal records",s2) return end
        end
        local row=item
        if row.int_properties==nil or row.identified==nil then
            row={}
            for k,v in pairs(item) do row[k]=v end
            if row.int_properties==nil then row.int_properties={} end
            if row.identified==nil then row.identified=false end
        end
        local candidate=gc.read(row)
        local result=candidate and gc.compare_pieces(candidate,cache.pieces,preset)
        if not result then finish("check",false,"Could not compare these appraisal records",s2) return end
        finish("check",true,gc.explain(result),s2)
    end
    if gear.cache and gear.cache.key==gear.file_key(s) then run(s) return end
    load_baseline(s,requests,function(doc,err,_,s2,group)
        if err then finish("check",false,err,s2) return end
        gear.cache=nil
        if doc then remember(s2,doc,group) end
        run(s2)
    end)
end
function gear.command(rest,s,requests)
    if not leaftide_active(s.server) then report("Gear baseline requires InfiniteLeaftide or ForceLeaftideFeatures.") return end
    local op=string.lower(trim(rest))
    local preset=(string.sub(op,1,6)=="check " and trim(string.sub(op,7))) or (op=="check" and "balanced")
    if preset then
        if preset~="balanced" and preset~="damage" and preset~="survival" then report("Choose balanced, damage or survival.") return end
        if gear.capture or gear.request or gear.comparison then report("A gear operation is already in progress.") return end
        local picked
        for _,item in ipairs(s.inventory or {}) do if item.id==s.selected then picked=item break end end
        if not picked then report("Select an item in your inventory.") return end
        gear.result=nil
        gear.comparison={id=picked.id,name=picked.name or "selected item",preset=preset,deadline=game.now+15}
        report("Checking "..(picked.name or "selected item").." ("..preset..")")
        return
    end
    if gear.comparison then report("A gear comparison is in progress.") return end
    if op=="cancel" then
        if gear.request and gear.request.operation=="confirm" then report("The baseline save is already in progress.") return end
        gear.capture,gear.pending,gear.pending_doc=nil,nil,nil
        -- a profile lookup still running for the preview must not bring it back
        if gear.request and gear.request.operation=="preview" then gear.request,gear.file=nil,nil end
        report("Gear baseline preview canceled.")
        return
    end
    if gear.capture or gear.request then report("A gear baseline operation is already in progress.") return end
    if op=="save" then
        if not s.player or s.player==0 or not s.inventory or ilt_commands.inventory_truncated(s) then
            report("The complete worn inventory is required for a gear baseline.") return
        end
        local capture={}
        for _,item in ipairs(worn(s)) do capture[#capture+1]={id=item.id,before=item.appraisal_received_at or 0} end
        gear.pending,gear.pending_doc=nil,nil
        if #capture==0 then report("You are not wearing armor, clothing or jewelry.") return end
        gear.capture={rows=capture,deadline=game.now+12,queued={}}
        report("Reading "..#capture.." worn pieces. Confirm the preview to save it.")
    elseif op=="confirm" then
        if not gear.pending then report("Run /ub gearbaseline save to preview your worn gear first.") return end
        confirm(gear.pending.token,s,requests)
    elseif op=="show" or op=="" then show(s,requests)
    else report("Usage: /ub gearbaseline show|save|confirm|cancel|check [balanced|damage|survival]") end
end
local function find_item(s,id)
    for _,list in ipairs({s.inventory or {},s.contents or {}}) do
        for _,item in ipairs(list) do if item.id==id then return item end end
    end
end
function gear.tick(s,requests)
    gear.store.tick(s,requests)
    local f=gear.file
    if f then
        for _,e in ipairs(s.events or {}) do
            if e.type=="result" and e.id==f.id then gear.file=nil;f.done(e,requests,s) break end
        end
        if gear.file==f and game.now>=f.deadline then gear.file=nil;f.done({ok=false,error="Gear baseline storage timed out."},requests,s) end
    end
    for _,e in ipairs(s.events or {}) do
        gear.history_event(e,s)
        if e.type=="gear_observation" and opt("GearBrowser.UpgradeDryRun") and leaftide_active(s.server) and gear_categories[string.lower(e.category or "")] then
            gear.observed=gear.observed or {}
            if #gear.observed<64 then gear.observed[#gear.observed+1]=e end
        elseif e.type=="click" and e.id=="ub_gear_observe" then gear.upgrade(opt("GearBrowser.UpgradeDryRun") and "off" or "on",s)
        elseif e.type=="click" and e.id=="ub_gear_check" then gear.command("check",s,requests)
        elseif e.type=="click" and e.id=="ub_gear_save" then gear.command(gear.pending and "confirm" or "save",s,requests)
        elseif e.type=="click" and e.id=="ub_gear_show" then gear.command("show",s,requests)
        elseif e.type=="click" and e.id=="ub_gear_cancel" then gear.command("cancel",s,requests)
        end
    end
    -- while a profile step is running, its own deadline decides; this only catches an operation left with none
    if gear.request and not gear.file and game.now>=gear.request.deadline then
        local op=gear.request.operation
        if op=="check" then finish("check",false,"Gear comparison request timed out.",s)
        else gear.request=nil;report("Gear baseline request timed out. Use show to check the saved revision.") end
    end
    if not gear.comparison and not gear.request and not gear.capture and gear.observed and #gear.observed>0 and opt("GearBrowser.UpgradeDryRun") then
        local row=table.remove(gear.observed,1)
        if opt("GearBrowser.UpgradeMode"..row.category)~=2 then loot_report(row,nil)
        else
            -- the client hands the looted item over with the observation, so a transfer since then doesn't matter
            local item=type(row.item)=="table" and row.item or find_item(s,row.id)
            if not item then loot_report(row,"InsufficientData",{"InsufficientData: the observed item was not captured"})
            else
                local preset=({"balanced","damage","survival"})[(opt("GearBrowser.UpgradePreset") or 0)+1] or "balanced"
                gear.comparison={id=row.id,preset=preset,observation=row}
                check(item,preset,s,requests)
            end
        end
    end
    local cmp=gear.comparison
    if cmp and not gear.request and not cmp.observation then
        local current
        for _,item in ipairs(s.inventory or {}) do if item.id==cmp.id then current=item break end end
        if not current then gear.comparison=nil;report("Selected item left your inventory.")
        elseif current.identified or game.now>=cmp.deadline then check(current,cmp.preset,s,requests)
        elseif not cmp.queued and #quests.identify_queue==0 then
            quests.identify_queue[1]=cmp.id;cmp.queued=true
        end
    end
    local capture=gear.capture
    if not capture then return end
    local current=worn(s)
    if #current~=#capture.rows or ilt_commands.inventory_truncated(s) then gear.capture=nil;report("Worn gear changed during capture.") return end
    local fresh=true
    for i,item in ipairs(current) do
        local row=capture.rows[i]
        if row.id~=item.id then gear.capture=nil;report("Worn gear changed during capture.") return end
        if (item.appraisal_received_at or 0)<=row.before then
            fresh=false
            if not capture.queued[item.id] and game.now<capture.deadline and #quests.identify_queue==0 then
                quests.identify_queue[1]=item.id;capture.queued[item.id]=true
            end
        end
    end
    if fresh or game.now>=capture.deadline then
        gear.capture=nil;preview(capture,s,requests)
    end
end
function gear.page(s)
    local history=gear.history_page();if history then return history end
    local rows={w_row("ub_gear_buttons",{
        w_button("ub_gear_save",gear.pending and "Confirm baseline" or "Preview worn gear",{enabled=not gear.request and not gear.capture}),
        w_button("ub_gear_show","Show saved baseline"),w_button("ub_gear_cancel","Cancel preview",{enabled=gear.pending~=nil or gear.capture~=nil})}),
        w_text("ub_gear_state",gear.status)}
    rows[#rows+1]=w_button("ub_gear_observe",opt("GearBrowser.UpgradeDryRun") and "Stop loot comparison" or "Observe loot decisions")
    if gear.last_observation then rows[#rows+1]=w_text("ub_gear_observation",gear.last_observation) end
    rows[#rows+1]=w_button("ub_gear_check","Check selected item",{enabled=not gear.comparison and not gear.request and not gear.capture})
    for i,line in ipairs(gear.result or {}) do rows[#rows+1]=w_text("ub_gear_result_"..i,line) end
    if gear.upgrade then rows[#rows+1]=w_button("ub_gh_open","Upgrade history and priorities") end
    local doc=gear.pending or gear.saved
    if doc and (gear.pending or doc.revision~=0) then
        for i,text in ipairs(details(doc,s,gear.pending==nil)) do rows[#rows+1]=w_text("ub_gear_row_"..i,text) end
    end
    return rows
end
end

