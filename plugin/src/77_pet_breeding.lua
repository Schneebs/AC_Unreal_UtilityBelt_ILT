-- Retail ILT PetBreedingRoster and PetBreedingMath. All actions address an owned essence by GUID.
do
local b={}
ilt_commands.breeding=b
local stats={"370","371","372","374","373","375"}
local mutNames={["damage"]=1,["damage resist"]=2,["crit rating"]=3,["vitality"]=4,["potency"]=5}
local filters={{"Male",true},{"Female",true},{"ThisChar",false},{"Tier300",true},{"Tier250",true},{"TierOther",true},{"Ready",false},{"Clean",false},{"Bond100",false}}
local retryId,retryAt
local scan,focus,page,nextScan,nextProgress,raisingUntil,lastSelected
function b.reset()
    scan,focus,page,nextScan,nextProgress,raisingUntil,lastSelected={},nil,1,0,0,0,nil
    retryId,retryAt=nil,0
    b.remote,b.catalog={},nil
end
b.reset()

local function sex(item)
    local underlay=(item.icon_underlay or (item.int_properties or {})["218103850"] or 0)&0xffffff
    if underlay~=0x1b2f and underlay~=0x1b2d then return end
    local name=string.lower(trim(item.name or ""))
    if string.sub(name,-1)==")" then
        local open=string.findplain(name," (")
        if not open or not tonumber(string.sub(name,open+2,-2)) then return end
        name=trim(string.sub(name,1,open-1))
    end
    if name~="essence" and string.sub(name,-8)~=" essence" then return end
    return underlay==0x1b2f and "Male" or "Female"
end

local function find(s,id)
    for _,item in ipairs(s.inventory or {}) do if item.id==id and sex(item) then return item end end
end

local function record(item)
    local gender=sex(item)
    if not gender then return end
    local ints,floats,flags=item.int_properties or {},item.float_properties or {},item.bool_properties or {}
    local open=string.findplain(item.name," (")
    local r={id=item.id,name=item.name,gender=gender,known=item.identified==true,
        tier=ilt_commands.pet_tiers[item.wcid] or (open and tonumber(string.sub(item.name,open+2,-2))) or 0,
        bond=ints["9053"] or 1,kills=ints["9077"] or 0,total=ints["9075"] or 0,potency=ints["9056"] or 0,
        juvenile=flags["50054"]==true,neutered=flags["9051"]==true,charges=ints["9057"] or 10,
        refill=floats["9057"] or 0,ready=floats["9056"] or 0,incense=floats["9058"] or 0,
        ratings={},muts={0,0,0,0,0},capped=0,sum=0}
    for i,key in ipairs(stats) do
        r.ratings[i]=ints[key] or 0
        if r.ratings[i]>=20 then r.capped=r.capped+1 end
        r.sum=r.sum+r.ratings[i]
    end
    local desc=item.pet_breeding_text or (item.string_properties or {})["16"] or ""
    local at,sawSex=1,false
    while at<=#desc do
        local eol=string.findplain(desc,"\n",at) or #desc+1
        local original=trim(string.sub(desc,at,eol-1))
        local line=string.lower(original)
        at=eol+1
        if starts_with(line,"growth:") then r.growth=line;r.growth_text=original
        elseif starts_with(line,"sex: male") or starts_with(line,"sex: female") then
            sawSex=true
            r.gender=starts_with(line,"sex: male") and "Male" or "Female"
            r.cannot=string.contains(line,"cannot breed")
            r.neutered=string.contains(line,"neutered")
        elseif starts_with(line,"*") then
            local colon=string.findplain(line,":")
            local bracket=string.findplain(line,"[")
            if colon and bracket then
                local k=mutNames[trim(string.sub(line,2,colon-1))]
                local last=bracket+1
                while last<=#line and string.byte(line,last)>=48 and string.byte(line,last)<=57 do last=last+1 end
                if k then r.muts[k]=tonumber(string.sub(line,bracket+1,last-1)) or 0 end
            end
        end
    end
    if r.growth then r.juvenile=not starts_with(r.growth,"growth: adult")
    elseif sawSex and (item.pet_breeding_text~=nil or #desc<1024) then r.juvenile=false end
    return r
end

-- Retail PetBreedingRules.ItemInfoRatings / ItemInfoSummary and MiscCalcs.GetSummonDamage.
local function breedingDuration(seconds)
    if seconds>=3600 then return string.format("%dh%02dm",seconds//3600,(seconds//60)%60) end
    return math.max(1,math.ceil(seconds/60)).."m"
end
local function charges(r,now)
    if r.charges<0 or (r.refill>0 and now>=r.refill+86400) then return 10 end
    return math.min(10,r.charges)
end
function b.itemInfo(item,now)
    local r=record(item)
    if not r or not r.known then return "" end
    local d,dr,c,v=r.muts[1]*10,r.muts[2]*10,r.muts[3]*5,r.muts[4]*50
    local bonus={d,dr,c,d*8//10,dr*8//10,dr*6//10}
    local ratings={}
    for i,key in ipairs({"D","DR","C","CD","CR","CDR"}) do
        local base=r.ratings[i]
        if base>0 or bonus[i]>0 then
            ratings[#ratings+1]=key.." "..(base>0 and math.tointeger(base) or "")..(bonus[i]>0 and "+"..math.tointeger(bonus[i]) or "")
        end
    end
    if v>0 then ratings[#ratings+1]="HP +"..math.tointeger(v) end
    local parts={}
    if #ratings>0 then parts[#parts+1]="["..table.concat(ratings,", ").."]" end
    local open=string.findplain(item.name," (")
    local level=open and tonumber(string.sub(item.name,open+2,-2)) or 200
    local base=({[50]=50,[80]=80,[100]=100,[125]=125,[150]=150,[180]=225,[200]=750})[level] or 0
    local avg=base*(1+r.ratings[1]/100)
    local crit=.1+r.ratings[3]/100
    local estimate=avg*(1-crit)+avg*2*(1+r.ratings[4]/100)*crit
    local rounded=string.format("%.2f",estimate)
    if string.sub(rounded,-3)==".00" then rounded=string.sub(rounded,1,-4)
    elseif string.sub(rounded,-1)=="0" then rounded=string.sub(rounded,1,-2) end
    parts[#parts+1]="Approx DPS: "..rounded
    parts[#parts+1]=r.gender;parts[#parts+1]="Bond "..math.tointeger(r.bond)
    parts[#parts+1]=r.total==0 and "Clean" or (math.tointeger(r.total)..(r.total==1 and " mutation" or " mutations"))
    if r.potency>0 then parts[#parts+1]="Potency "..math.tointeger(r.potency) end
    if r.incense>0 then parts[#parts+1]=string.format("Incense +%g%%",tonumber(string.format("%.1f",r.incense*100))) end
    if r.juvenile then
        local growth=r.growth_text or ""
        local dash=string.findplain(growth,"-") or #growth+1
        local stage=trim(string.sub(growth,8,dash-1))
        parts[#parts+1]=(stage~="" and stage or "Juvenile").." ("..math.tointeger(r.kills).."/300 kills)"
    else
        local male=r.gender=="Male"
        local wait=male and (charges(r,now)>0 and 0 or math.max(0,r.refill+86400-now)) or math.max(0,r.ready-now)
        if wait>0 then parts[#parts+1]=(male and "Charges refill in " or "Resting ")..breedingDuration(wait)
        elseif r.neutered then parts[#parts+1]="Neutered"
        elseif r.cannot then parts[#parts+1]="No breed"
        elseif r.tier>0 and r.tier<100 then parts[#parts+1]="T<100"
        elseif r.bond<100 then parts[#parts+1]="Needs bond 100"
        else parts[#parts+1]=male and ("Ready ("..math.tointeger(charges(r,now)).."/10 charges)") or "Ready to breed" end
    end
    return ", "..table.concat(parts,", ")
end

local function blocked(r,now)
    if not r.known then return "Needs appraisal" end
    if r.neutered then return "Neutered" end
    if r.juvenile then return "Juvenile" end
    if r.cannot then return "Cannot breed" end
    if r.tier>0 and r.tier<100 then return "Tier below 100" end
    if r.bond<100 then return "Bond "..r.bond end
    if r.gender=="Female" and r.ready>now then return "Ready in "..format_duration(r.ready-now) end
    if r.gender=="Male" and charges(r,now)==0 and r.refill+86400>now then return "Charges refill in "..breedingDuration(r.refill+86400-now) end
end

local function odds(a,z)
    local function chance(x,y)
        if x==y then return 0.5 end
        return x>y and 0.55 or 0.45
    end
    local function share(aWins,zWins,p) return (aWins and p or 0)+(zWins and 1-p or 0) end
    local expected,clean,perfect=0,1,1
    for i=1,6 do
        local av,zv=a.ratings[i],z.ratings[i]
        local am,zm=0,0
        if i<=3 then am,zm=a.muts[i],z.muts[i] end
        local step=i==3 and 5 or 10
        local p=chance(av+am*step,zv+zm*step)
        expected=expected+share(av>=20,zv>=20,p)
        perfect=perfect*share(av>=20 and am==0,zv>=20 and zm==0,p)
        clean=clean*share(am==0,zm==0,p)
    end
    local extra=share(a.muts[4]==0,z.muts[4]==0,chance(a.muts[4],z.muts[4]))
        *share(a.muts[5]==0,z.muts[5]==0,chance(a.potency,z.potency))*0.95*0.97
    clean,perfect=clean*extra,perfect*extra
    return perfect*10+expected*clean,expected,clean,perfect
end

local function filterSet()
    local saved=opt("Pets.BreedingFilters") or ""
    local result={}
    for _,entry in ipairs(filters) do
        result[entry[1]]=saved=="" and entry[2] or string.contains(","..string.sub(saved,5)..",",",PetsBreed"..entry[1]..",")
    end
    return result
end

local function rows(s,includeOthers)
    local result={}
    for _,item in ipairs(s.inventory or {}) do
        if sex(item) then result[#result+1]=record(item) end
    end
    if includeOthers then
        local have={}
        for _,r in ipairs(result) do have[r.id]=true end
        for _,other in pairs(b.remote) do
            for _,r in ipairs(other) do
                if not have[r.id] then result[#result+1]=r have[r.id]=true end
            end
        end
    end
    table.sort(result,function(a,z)
        if a.capped~=z.capped then return a.capped>z.capped end
        if (a.total==0)~=(z.total==0) then return a.total==0 end
        if a.sum~=z.sum then return a.sum>z.sum end
        if a.name~=z.name then return a.name<z.name end
        return a.id<z.id
    end)
    return result
end

b.localRows=rows
function b.scan(s)
    scan={}
    b.requestCatalog=true
    for _,item in ipairs(s.inventory or {}) do if sex(item) then scan[#scan+1]=item.id end end
    nextScan=(s.time or 0)+300
end

local function queueText(ids)
    local text={}
    for _,id in ipairs(ids) do text[#text+1]=string.format("%08X",id) end
    return table.concat(text,",")
end
local function queueIds()
    local text=opt("Pets.RaisingQueue") or ""
    local pos,out=1,{}
    while pos<=#text do
        local comma=string.findplain(text,",",pos) or #text+1
        local id=tonumber(string.sub(text,pos,comma-1),16)
        if id and id~=0 then out[#out+1]=id end
        pos=comma+1
    end
    return out
end
local function setMode(mode)
    for _,k in ipairs({"Healing","Stamina","Cosmetic","Combat"}) do
        opt_set("Pets."..(k=="Cosmetic" and "CosmeticKeepOut" or k.."Enabled"),mode==k)
    end
    opt_set("Pets.Enabled",mode~="")
    opt_set("Pets.ActivePetType",mode)
end
local function begin(id,s)
    if opt("Pets.RaisingPetObjectId")==0 then
        opt_set("Pets.RaisingSavedPetType",opt("Pets.Enabled") and (opt("Pets.ActivePetType") or "") or "")
    end
    opt_set("Pets.RaisingPetObjectId",id)
    setMode("Combat")
    raisingUntil=(s.time or 0)+20
    nextProgress=(s.time or 0)+60
end
local function stop()
    local mode=opt("Pets.RaisingSavedPetType") or ""
    opt_set("Pets.RaisingPetObjectId",0)
    opt_set("Pets.RaisingSavedPetType","")
    opt_set("Pets.RaisingQueue","")
    setMode(mode)
    raisingUntil=0
end

function b.raisingItem(s)
    local id=opt("Pets.RaisingPetObjectId")
    if id==0 then return end
    return find(s,id),id
end
function b.immediate(now) return now<=raisingUntil and raisingUntil>0 end
function b.summoned() raisingUntil=0 end

function b.tick(s,now,visible,requests,lines)
    if not leaftide_active(s.server) or s.is_portaling or not s.player or s.player==0 then return end
    for _,line in ipairs(lines or {}) do
        local lower=string.lower(line)
        if string.contains(lower,"mating ritual has begun") or string.contains(lower,"baby pet has been born")
            or string.contains(lower,"has reached adulthood") or string.contains(lower,"spent a breeding charge") then
            nextScan=math.min(nextScan,now+3)
        end
    end
    if visible and now>=nextScan and s.inventory then b.scan(s) end
    local id=opt("Pets.RaisingPetObjectId") or 0
    if id~=0 and s.inventory and not s.inventory_busy then
        local item=find(s,id)
        local r=item and record(item)
        if not item or (r.known and not r.juvenile) then
            local queue=queueIds()
            local advanced,waiting=false,false
            while #queue>0 do
                local nextId=table.remove(queue,1)
                local candidate=find(s,nextId)
                if candidate then
                    local juvenile=record(candidate)
                    if not juvenile.known then
                        if (retryId~=nextId or now>=retryAt) and scan[1]~=nextId then table.insert(scan,1,nextId) end
                        waiting=true
                        break
                    end
                    if juvenile.juvenile then
                        opt_set("Pets.RaisingQueue",queueText(queue))
                        begin(nextId,s)
                        advanced=true
                        break
                    end
                end
            end
            if not advanced and not waiting and #queue==0 then stop() end
        elseif now>=nextProgress then
            table.insert(scan,1,id)
            nextProgress=now+60
        end
    end
    if #scan>0 and s.inventory then
        quests.identify_queue=quests.identify_queue or {}
        quests.next_identify=quests.next_identify or 0
        if #quests.identify_queue==0 then
            local target=table.remove(scan,1)
            if find(s,target) then
                quests.identify_queue[1]=target
                if target~=id then retryId,retryAt=target,now+15 end
            end
        end
    end
    if b.share and requests then b.share(s,now,requests,visible,#scan==0) end
end

function b.click(id,s)
    if not leaftide_active(s.server) then return end
    if id=="ub_pet_b_scan" then b.scan(s) return end
    if id=="ub_pet_b_prev" then page=math.max(1,page-1) return end
    if id=="ub_pet_b_next" then page=page+1 return end
    if id=="ub_pet_b_view" then opt_set("Pets.BreedingView",opt("Pets.BreedingView")==1 and 0 or 1) return end
    if starts_with(id,"ub_pet_b_filter_") then
        local enabled=filterSet()
        local key=string.sub(id,#"ub_pet_b_filter_"+1)
        if enabled[key]==nil then return end
        enabled[key]=not enabled[key]
        local saved={}
        for _,f in ipairs(filters) do if enabled[f[1]] then saved[#saved+1]="PetsBreed"..f[1] end end
        opt_set("Pets.BreedingFilters","set:"..table.concat(saved,","))
        page=1
        return
    end
    if starts_with(id,"ub_pet_b_pick_") then
        local chosen=tonumber(string.sub(id,#"ub_pet_b_pick_"+1))
        if chosen then
            focus,lastSelected=chosen,s.selected
            if find(s,chosen) then ilt_commands.queue_selection(chosen) end
        end
        return
    end
    local item=find(s,focus or s.selected)
    if id=="ub_pet_b_appraise" and item then table.insert(scan,1,item.id) end
    if id=="ub_pet_b_summon" and item then ilt_commands.pet_use_essence(item,s) return end
    if id=="ub_pet_b_raise" and opt("Pets.RaisingPetObjectId")~=0 then stop() return end
    if not (s.capabilities or {}).pet_owner_id then return end
    if id=="ub_pet_b_raise" and item then
        local r=record(item)
        if r.known and r.juvenile then begin(item.id,s) end
    elseif id=="ub_pet_b_all" then
        local candidates=rows(s)
        table.sort(candidates,function(a,z) if a.kills~=z.kills then return a.kills>z.kills end return a.id<z.id end)
        local active=opt("Pets.RaisingPetObjectId")
        local queue=queueIds()
        local seen={[active]=true}
        for _,v in ipairs(queue) do seen[v]=true end
        for _,r in ipairs(candidates) do
            if r.known and r.juvenile and not seen[r.id] then
                if active==0 then begin(r.id,s) active=r.id else queue[#queue+1]=r.id end
                seen[r.id]=true
            end
        end
        opt_set("Pets.RaisingQueue",queueText(queue))
    end
end
function b.page(s)
    local now=s.unix_time or 0
    local all=rows(s,true)
    if s.selected~=lastSelected then
        lastSelected=s.selected
        if find(s,s.selected) then focus=s.selected end
    end
    local view=opt("Pets.BreedingView")==1
    local enabled=filterSet()
    local list,chosen={},nil
    for _,r in ipairs(all) do
        if r.id==(focus or s.selected) then chosen=r end
        local tier=r.tier==300 and "Tier300" or r.tier==250 and "Tier250" or "TierOther"
        if (not enabled.ThisChar or not r.owner) and enabled[r.gender] and enabled[tier] and (not enabled.Ready or not blocked(r,now))
            and (not enabled.Clean or (r.known and r.total==0)) and (not enabled.Bond100 or r.bond>=100) then
            list[#list+1]=r
        end
    end
    local out={w_row("ub_pet_b_actions",{w_button("ub_pet_b_back","Pet types"),w_button("ub_pet_b_scan","Scan pack"),
        w_button("ub_pet_b_view",view and "Show base ratings" or "Show mutations")})}
    local frow={}
    for _,f in ipairs(filters) do
        frow[#frow+1]=w_button("ub_pet_b_filter_"..f[1],f[1],{bold=enabled[f[1]],color=enabled[f[1]] and "yellow" or nil})
        if #frow==3 then out[#out+1]=w_row("ub_pet_b_filters_"..f[1],frow) frow={} end
    end
    local first,last,pages
    first,last,pages,page=w_page_bounds(#list,page,5)
    for i=first,last do
        local r=list[i]
        local details=view and ("Mutations "..table.concat(r.muts,"/")) or ("Ratings "..table.concat(r.ratings,"/"))
        local text=string.format("%s  %s  T%d  Bond %d  %s  %s",(r.owner and (r.owner.." - ") or "")..r.name,r.gender,r.tier,r.bond,details,blocked(r,now) or "Ready")
        out[#out+1]=w_button("ub_pet_b_pick_"..r.id,text,{bold=r.id==focus})
    end
    if #list==0 then out[#out+1]=w_text("ub_pet_b_empty","No matching essences.") end
    if pages>1 then out[#out+1]=w_row("ub_pet_b_pages",{w_button("ub_pet_b_prev","Previous"),w_label("ub_pet_b_num",page.."/"..pages),w_button("ub_pet_b_next","Next")}) end
    if chosen and chosen.known and not chosen.neutered and (not chosen.cannot or chosen.juvenile) and (chosen.tier==0 or chosen.tier>=100) then
        local best,bestScore,summary
        for _,r in ipairs(all) do
            if r.known and r.gender~=chosen.gender and not r.neutered and (not r.cannot or r.juvenile) and (r.tier==0 or r.tier>=100)
                and (chosen.total==0 or chosen.muts[1]+chosen.muts[2]+chosen.muts[3]+chosen.muts[4]+chosen.muts[5]>=chosen.total)
                and (r.total==0 or r.muts[1]+r.muts[2]+r.muts[3]+r.muts[4]+r.muts[5]>=r.total) then
                local score,expected,clean,perfect=odds(chosen,r)
                if not bestScore or score>bestScore then
                    best,bestScore=r,score
                    summary=string.format("%.2f expected ratings at 20; %.2f%% clean; %.2f%% perfect clean",expected,100*clean,100*perfect)
                end
            end
        end
        if best then out[#out+1]=w_text("ub_pet_b_pair","Best pairing with "..chosen.name.." is "..(best.owner and (best.owner.." / ") or "")..best.name..". "..summary.." (without incense).") end
    end
    local id=opt("Pets.RaisingPetObjectId") or 0
    local raised=find(s,id)
    if raised then
        local r=record(raised)
        out[#out+1]=w_text("ub_pet_b_progress",string.format("Raising %s: %d/300 kills, monster level %d+, at least 10%% damage. %d queued.",r.name,r.kills,r.tier,#queueIds()))
    end
    out[#out+1]=w_row("ub_pet_b_controls",{w_button("ub_pet_b_summon","Use selected essence",{enabled=(chosen and chosen.known and not chosen.owner and not s.inventory_busy) or false}),w_button("ub_pet_b_appraise","Appraise",{enabled=chosen~=nil and not chosen.owner}),
        w_button("ub_pet_b_raise",id~=0 and "Stop raising" or "Raise to adult",{enabled=id~=0 or (chosen and not chosen.owner and chosen.known and chosen.juvenile and (s.capabilities or {}).pet_owner_id==true) or false}),
        w_button("ub_pet_b_all","Raise all juveniles",{enabled=(s.capabilities or {}).pet_owner_id==true})})
    if b.catalog and b.catalog.error then out[#out+1]=w_text("ub_pet_b_catalog",b.catalog.error) end
    return out
end
end
