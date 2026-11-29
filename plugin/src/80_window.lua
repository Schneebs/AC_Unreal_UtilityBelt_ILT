-- The UtilityBelt window: retail UB's main notebook and the ILT notebook as two tab
-- groups in one window (AC:Unreal gives a plugin a single window). The client counts
-- every control toward its 256 limit and doesn't report native tab switches, so the
-- tab bars are buttons and only the open page is built.

local UB_TABS = { "Main", "Settings", "Quests", "AutoTinker", "Aliases", "Events", "Chat Log", "Import", "Player", "PackSorter" }
local ILT_TABS = { "Main", "QB", "Bank", "Gear", "Trans", "XP Calc", "Surging Str", "Augs", "Enl", "Pets", "Tracking", "Split", "Jewelry", "Dispel" }

local win = { group = "UB", ub = "Main", ilt = "Main" }

local function tab_id(prefix, name)
    local out = {}
    for i = 1, #name do
        local c = string.sub(name, i, i)
        if c ~= " " then out[#out + 1] = c end
    end
    return prefix .. table.concat(out)
end

local function tab_bar(prefix, tabs, selected, per_row)
    local rows, row = {}, {}
    for _, name in ipairs(tabs) do
        row[#row + 1] = w_button(tab_id(prefix, name), name, { size = 11, color = selected == name and "yellow" or nil, bold = selected == name })
        if #row == per_row then rows[#rows + 1] = w_row(prefix .. "row" .. #rows, row, { compact = true }); row = {} end
    end
    if #row > 0 then rows[#rows + 1] = w_row(prefix .. "row" .. #rows, row, { compact = true }) end
    return rows
end

local UB_MAIN_TOGGLES = {
    { "AutoVendor.Enabled", "AutoVendor" }, { "AutoVendor.TestMode", "AutoVendor Test Mode" },
    { "AutoTrade.Enabled", "AutoTrade" }, { "AutoTrade.TestMode", "AutoTrade Test Mode" },
    { "Arrow.Enabled", "Arrow" }, { "ChatFilter.Enabled", "Chat Filter" },
    { "DungeonMaps.Enabled", "Dungeon Maps" }, { "LandscapeMaps.Enabled", "Landscape Maps" },
    { "VisualNav.Enabled", "Visual Nav" }, { "Nametags.Enabled", "Nametags" },
    { "Plugin.VideoPatch", "Video Patch", "Suspend desktop world rendering while keeping the game UI visible." }, { "Plugin.VideoPatchFocus", "Video Patch (focus)", "Restore desktop world rendering while the game window has focus." },
    { "NetworkUI.Enabled", "Network UI" }, { "Plugin.Debug", "Debug" },
}

local ILT_MAIN_TOGGLES = {
    { "DispelTool.AutoDispelEnabled", "Auto-Dispel" }, { "Pets.Enabled", "Heal Buddy" },
    { "SurgingStrength.Enabled", "Surging Str" }, { "Enlightenment.AutoEnlightenEnabled", "Auto-Enlighten" },
}

local function toggle_grid(prefix, toggles)
    local rows = {}
    for i = 1, #toggles, 2 do
        local a, b = toggles[i], toggles[i + 1]
        rows[#rows + 1] = w_row(prefix .. i, {
            w_setting_check(a[1], a[2], a[3]),
            b and w_setting_check(b[1], b[2], b[3]) or w_label(prefix .. "pad" .. i, ""),
        })
    end
    return rows
end

-- Unreal measures plate text in UTF-16 units. Keep whole code points and
-- flatten control characters because one invalid plate rejects the whole list.
local function plate_text(value,limit)
    local units,start=0,1
    local parts={}
    for at,code in utf8.codes(value) do
        units=units+(code>65535 and 2 or 1)
        if units>limit then
            parts[#parts+1]=string.sub(value,start,at-1)
            return table.concat(parts)
        end
        if code<32 or code==127 then
            parts[#parts+1]=string.sub(value,start,at-1).." "
            start=at+1
        end
    end
    if start==1 then return value end
    parts[#parts+1]=string.sub(value,start)
    return table.concat(parts)
end

function ilt_commands.nametags(snapshot,out)
    local plates={}
    local assessments={}
    local now=snapshot.time or 0
    if opt("Nametags.Enabled") then
        local limit=snapshot.world_plate_limit or 4
        local range=opt("Nametags.MaxRange")
        local monarch=(snapshot.char_iids or {})["26"]
        for _,obj in ipairs(snapshot.objects or {}) do
            -- Native snapshots sort by distance, then by object ID.
            if obj.distance and obj.distance>range then break end
            if obj.distance and obj.id and obj.id~=0 and obj.id~=snapshot.player and not obj.dead and obj.name and obj.name~="" then
                local group
                if obj.player then
                    local ally=monarch and monarch~=0 and (monarch==obj.monarch_id or monarch==obj.id)
                    group=ally and "AllegiancePlayer" or "Player"
                elseif obj.pet then group="Pet"
                elseif obj.monster then group="Monster"
                elseif obj.object_class==14 then group="Portal"
                elseif obj.object_class==25 then group="Vendor"
                elseif obj.object_class==37 then group="Npc" end
                if group and opt("Nametags."..group..".Enabled") then
                    if obj.identified==false and (group=="Portal" or ((obj.player or group=="Monster") and (obj.level or 0)<=0)) then
                        quests.identify_queue=quests.identify_queue or {}
                        quests.next_identify=quests.next_identify or 0
                        local previous=(ilt_commands.tag_assessments or {})[obj.id]
                        assessments[obj.id]=previous
                        -- Let interactive appraisals drain first. Retail retries only after moving closer.
                        if #quests.identify_queue==0 and (not previous or
                            (now>=previous.time+5 and obj.distance<previous.distance and previous.count<11)) then
                            quests.identify_queue[1]=obj.id
                            assessments[obj.id]={time=now,distance=obj.distance,count=previous and previous.count+1 or 1}
                        end
                    end
                    local prefix="Nametags."..group.."."
                    local function rgba(setting)
                        local argb=opt(prefix..setting)
                        return string.format("#%06X%02X",argb%16777216,(argb//16777216)%256)
                    end
                    local suffix=""
                    if (obj.player or group=="Monster") and (obj.level or 0)>0 then
                        suffix=string.format(" [%d]",obj.level)
                    end
                    local role
                    if obj.player and obj.monarch_id and obj.monarch_id~=0 then
                        local ruler=obj.id==obj.monarch_id and obj.name or obj.monarch_name
                        if ruler and ruler~="" then role="<"..plate_text(ruler,78)..">" end
                    elseif group=="Portal" and obj.portal_destination and obj.portal_destination~="" then
                        role="<"..plate_text(obj.portal_destination,78)..">"
                    end
                    local plate={id=obj.id,name=plate_text(obj.name,128-#suffix)..suffix,role=role,selection_only=false,refresh=false,
                        color=rgba("TagColor"),text_color=rgba("TickerColor"),scale=math.max(0.25,math.min(4,opt(prefix.."TagSize")/0.15)),background_opacity=0}
                    if (snapshot.capabilities or {}).nametag_layout then
                        plate.nametag=true
                        plate.name_scale=math.max(0,math.min(4,opt(prefix.."TagSize")/0.15))
                        plate.ticker_scale=math.max(0,math.min(4,opt(prefix.."TickerSize")/0.1))
                        plate.scale=nil
                    end
                    plates[#plates+1]=plate
                    if #plates>=limit then break end
                end
            end
        end
    end
    ilt_commands.tag_assessments=assessments
    if not deep_equal(plates,ilt_commands.last_plates) then
        out.world_plates=plates
        ilt_commands.last_plates=plates
    end
end

local function ub_main_page(snapshot)
    local rows = {
        w_text("ub_main_note", "Chat Filter supports combat, spell and recharge messages, plus NPC and vendor tells. Choose messages in Settings.", { color = "yellow", size = 11 }),
    }
    for _, r in ipairs(toggle_grid("ub_main_t", UB_MAIN_TOGGLES)) do rows[#rows + 1] = r end
    ilt_commands.status_rows(rows)
    ilt_commands.network.page(snapshot,rows)
    rows[#rows + 1] = w_text("ub_main_alt", "Arrow shows or hides the floating Waypoint arrow. Set a destination with /ub arrow point.", { size = 11 })
    return rows
end

local function clap_material_status(snapshot)
    local red, blue, empyrean, falatacot = false, false, false, false
    for _, item in ipairs(snapshot.inventory or {}) do
        if item.name == "Red Aetheria Chunk" then red = true
        elseif item.name == "Blue Aetheria Chunk" then blue = true
        elseif item.name == "Ancient Empyrean Trinket" then empyrean = true
        elseif item.name == "Ancient Falatacot Trinket" then falatacot = true
        elseif item.identified and (item.name == "Coalesced Aetheria" or item.name == "Aetheria") then
            local level = (item.int_properties or {})["319"]
            if level and level <= 3 then
                red = red or item.wcid == 42636
                blue = blue or item.wcid == 42635
            end
        end
    end
    local status = "No complete recipe found"
    if red and empyrean and blue and falatacot then status = "Red and blue recipes ready"
    elseif red and empyrean then status = "Red recipe ready"
    elseif blue and falatacot then status = "Blue recipe ready" end
    return status,red,blue,empyrean,falatacot
end

do
local function clap_interval()
    return (math.max(300000, opt("Leaftide.CheckClapIntervalMs")) + math.random(-120000, 120000)) / 1000
end

function ilt_commands.clap_status(snapshot)
    local now=snapshot.time or 0
    local status,red,blue,empyrean,falatacot=clap_material_status(snapshot)
    chat_line("AutoClap enabled: "..tostring(opt("Leaftide.AutoClapEnabled"))..
        ". Interval: "..opt("Leaftide.CheckClapIntervalMs").." ms. Inventory busy: "..tostring(snapshot.inventory_busy))
    chat_line(status..". Red aetheria: "..tostring(red)..". Blue aetheria: "..tostring(blue)..
        ". Empyrean trinket: "..tostring(empyrean)..". Falatacot trinket: "..tostring(falatacot))
    if ilt_commands.clap_last then
        chat_line(string.format("Last clap attempt: %.1f seconds ago",now-ilt_commands.clap_last))
    end
    if ilt_commands.clap_wait then
        chat_line(string.format("Waiting for clap result. Timeout in %.1f seconds",math.max(0,ilt_commands.clap_wait-now)))
    elseif ilt_commands.clap_due then
        chat_line(string.format("Next AutoClap check in %.1f seconds",math.max(0,ilt_commands.clap_due-now)))
    else chat_line("No AutoClap check scheduled") end
end

function ilt_commands.clap_tick(snapshot, lines, can_send)
    local now = snapshot.time or 0
    if not leaftide_active(snapshot.server) or not opt("Leaftide.Enabled") or not opt("Leaftide.AutoClapEnabled") then
        ilt_commands.clap_due, ilt_commands.clap_wait = nil, nil
        return
    end
    if ilt_commands.clap_wait then
        for _, line in ipairs(lines) do
            local text = string.lower(line)
            if not starts_with(text, "[bank]") and (string.findplain(text, "enlightened coin")
                or (string.findplain(text, "clap") and string.findplain(text, "success")) or (string.findplain(text, "combine") and string.findplain(text, "success"))
                or (string.findplain(text, "deposited") and string.findplain(text, "pyreals")) or (string.findplain(text, "deposited") and string.findplain(text, "total cost"))) then
                ilt_commands.clap_wait, ilt_commands.clap_due = nil, now + clap_interval()
                return
            end
            if (string.findplain(text, "items refuse to combine")) or (string.findplain(text, "cannot combine")) or (string.findplain(text, "right materials"))
                or (string.findplain(text, "clap") and string.findplain(text, "fail")) or (string.findplain(text, "combine") and string.findplain(text, "fail")) or (string.findplain(text, "not enough") and string.findplain(text, "materials"))
                or (string.findplain(text, "materials") and string.findplain(text, "insufficient")) then
                ilt_commands.clap_wait = nil
                ilt_commands.clap_due = now + math.max(1, opt("Leaftide.TimeoutMs") / 1000)
                return
            end
        end
        if now < ilt_commands.clap_wait then return end
        ilt_commands.clap_wait = nil
        ilt_commands.clap_due = now + clap_interval()
    end
    ilt_commands.clap_due = ilt_commands.clap_due or now + clap_interval()
    if now >= ilt_commands.clap_due and can_send and not snapshot.inventory_busy
        and clap_material_status(snapshot) ~= "No complete recipe found" then
        game_send("/clap all")
        ilt_commands.clap_last=now
        ilt_commands.clap_wait = now + math.max(1, opt("Leaftide.TimeoutMs") / 1000)
    end
end

end

function ilt_commands.corrupted_candidate(item)
    if not item.identified or item.equipped ~= false or (item.type ~= 1 and item.type ~= 256)
        or not string.findplain(string.lower(item.name or ""), "corrupted") then return false end
    local ints, floats, flags = item.int_properties, item.float_properties, item.bool_properties
    local description = (item.string_properties or {})["16"]
    if not ints or not floats or not flags or flags["9030"] or type(description) ~= "string" then return false end
    local cleave_limit = item.wcid == 64454610 and 3 or 2
    if (ints["171"] or 0) > 0 or (ints["292"] or 0) >= cleave_limit or (ints["9031"] or 0) > 0
        or (floats["136"] or 0) >= 0.01 or (floats["147"] or 0) >= 0.01 then return false end
    if string.findplain(description, "Zone Locked") or string.findplain(description, "Forged ")
        or string.findplain(description, "Honed +") then return false end
    local start, in_details = 1, false
    while start <= #description do
        local stop = string.findplain(description, "\n", start) or (#description + 1)
        local last = stop - 1
        if string.sub(description, last, last) == "\r" then last = last - 1 end
        local line = trim(string.sub(description, start, last))
        if in_details then
            if not starts_with(line, "- ") then break end
            local bullet = trim(string.sub(line, 3))
            if bullet == "Weapon Grade" or bullet == "Weapon Grade:" or starts_with(bullet, "Weapon Grade: ") then
                return (ints["9060"] or 0) > 0
            end
        else
            in_details = line == "Property Details:"
        end
        start = stop + 1
    end
    return (ints["179"] or 0) == 0
end

function ilt_commands.chunk_profile_match(snapshot, item, requests)
    local now = snapshot.time or 0
    local scan = ilt_commands.chunk_scan
    if not scan or scan.item ~= item.id or scan.inventory ~= snapshot.inventory_revision
        or scan.appraisal ~= snapshot.appraisal_revision then
        scan = { item = item.id, inventory = snapshot.inventory_revision, appraisal = snapshot.appraisal_revision,
            offset = 0, index = 1, state = {} }
        ilt_commands.chunk_scan = scan
    end
    local function finish(matched)
        ilt_commands.chunk_cursor = item.id
        ilt_commands.chunk_scan = nil
        ilt_commands.chunk_review = now + 1
        return matched
    end
    if scan.id then
        local event = scan.reply
        if event then
            local data = event.data
            if now >= scan.deadline or not event.ok or not data or type(data.loot_rules) ~= "table" or data.offset ~= scan.offset
                or type(data.revision) ~= "string" or type(data.total) ~= "number"
                or (scan.revision and data.revision ~= scan.revision) then return finish(false) end
            scan.page, scan.revision, scan.total = data.loot_rules, data.revision, data.total
            scan.id, scan.reply = nil, nil
        end
        if scan.id then
            if now >= scan.deadline then return finish(false) end
            return false
        end
    end
    if scan.page then
        while scan.index <= #scan.page and workavailable() do
            local rule = scan.page[scan.index]
            if rule.enabled ~= false then
                local matched = lootmatch(rule, item, snapshot, scan.state)
                if matched == "pending" then return false end
                if matched == nil then return finish(false) end
                if matched then
                    local label = string.lower(trim(rule.label or ""))
                    if item.type ~= 2048 then return finish(label == "chunk corrupted") end
                    return finish(string.findplain(label, "chunk aetheria") ~= nil)
                end
            end
            scan.index, scan.state = scan.index + 1, {}
        end
        if scan.index <= #scan.page then return false end
        scan.offset = scan.offset + #scan.page
        if #scan.page == 0 or scan.offset >= scan.total then return finish(false) end
        scan.page, scan.index = nil, 1
    end
    ilt_commands.chunk_serial = (ilt_commands.chunk_serial or 0) + 1
    scan.id, scan.deadline = "ub_chunk_rules_" .. ilt_commands.chunk_serial, now + 30
    requests[#requests + 1] = { id = scan.id, service = "import", operation = "active_loot_rules",
        offset = scan.offset, revision = scan.revision }
    return false
end

function ilt_commands.queue_command(verb,snapshot)
    if not snapshot.inventory then chat_line("Leaftide inventory unavailable") return end
    quests.identify_queue=quests.identify_queue or {}
    quests.next_identify=quests.next_identify or 0
    local listing=verb=="queuestatus"
    local queued={}
    for _,id in ipairs(quests.identify_queue) do queued[id]=true end
    local details,requested={},0
    for _,item in ipairs(snapshot.inventory) do
        local name=item.name or ""
        local raw=name=="Aetheria" or name=="Coalesced Aetheria"
        local weapon=(item.type==1 or item.type==256) and string.contains(string.lower(name),"corrupted")
        local material=name=="Ancient Empyrean Trinket" or name=="Ancient Falatacot Trinket"
            or name=="Red Aetheria Chunk" or name=="Blue Aetheria Chunk"
        if item.id and not item.equipped and (raw or weapon or material) then
            local missing=not item.identified and (raw or weapon)
            if listing then
                local detail
                if missing then detail="awaiting appraisal"
                elseif material then detail="clap ingredient"
                elseif raw then detail="level "..tostring((item.int_properties or {})["319"] or "unknown")
                elseif ilt_commands.corrupted_candidate(item) then detail="candidate before loot rules" end
                if detail then details[#details+1]=string.format("%s (0x%08X, %s)",name,item.id,detail) end
            elseif missing and not queued[item.id] then
                table.insert(quests.identify_queue,item.id)
                queued[item.id]=true
                requested=requested+1
            end
        end
    end
    if listing then
        chat_line("Leaftide inventory review: "..#details.." item(s). "..clap_material_status(snapshot))
        chat_lines_packed(details,", ")
    else
        if verb=="refreshqueues" then
            ilt_commands.chunk_scan,ilt_commands.chunk_cursor,ilt_commands.chunk_review=nil,nil,nil
        end
        chat_line("Leaftide inventory reviewed. New appraisal requests: "..requested)
    end
end

function ilt_commands.chunk_command(verb,snapshot)
    local now=snapshot.time or 0
    if verb=="chunkreset" then
        ilt_commands.chunk_pending=nil
        ilt_commands.chunk_attempts=0
        ilt_commands.chunk_deadline=nil
        ilt_commands.chunk_next=now+math.max(0,opt("Leaftide.CheckChunkIntervalMs"))/1000
        chat_line("AutoChunk reset; the next check follows the configured interval.")
        return
    end
    local candidates,examples,aetheria,hammer=0,{},0,false
    for _,item in ipairs(snapshot.inventory or {}) do
        if item.name=="Lugian Aetheria Hammer" then hammer=true end
        if item.name=="Aetheria" or item.name=="Coalesced Aetheria" then aetheria=aetheria+1 end
        if not (ilt_commands.chunk_skipped or {})[item.id] and ilt_commands.corrupted_candidate(item) then
            candidates=candidates+1
            if #examples<5 then examples[#examples+1]=item.name end
        end
    end
    chat_line("AutoChunkCorrupted: "..tostring(opt("Leaftide.AutoChunkCorrupted"))..
        ". Corrupted candidates before loot rules: "..candidates)
    if verb=="lootprofilestatus" then
        chat_line("Active UCM loot profile: the first matching rule must be named Chunk Corrupted.")
    elseif verb=="chunkstatus" then
        chat_line("Peace mode: "..tostring(snapshot.combat_mode==1)..". Inventory busy: "..tostring(snapshot.inventory_busy))
        if #examples>0 then chat_line(table.concat(examples,", ")) end
    else
        chat_line("AutoChunkAetheria: "..tostring(opt("Leaftide.AutoChunkAetheria"))..". Aetheria carried: "..aetheria..
            ". Hammer present: "..tostring(hammer))
        chat_line("Interval: "..opt("Leaftide.CheckChunkIntervalMs").." ms. Timeout: "..opt("Leaftide.TimeoutMs").." ms.")
        local pending=ilt_commands.chunk_pending
        chat_line("Pending item: "..tostring(pending or "none")..". Attempt: "..(pending and ilt_commands.chunk_attempts or 0)..
            "/4. Inventory busy: "..tostring(snapshot.inventory_busy)..". Combat mode: "..tostring(snapshot.combat_mode))
    end
end

function ilt_commands.chunk_tick(snapshot, out, lines, requests)
    local scan = ilt_commands.chunk_scan
    if scan and scan.id then
        for _, event in ipairs(snapshot.events or {}) do
            if event.type == "result" and event.id == scan.id then scan.reply = event break end
        end
    end
    local pending = ilt_commands.chunk_pending
    ilt_commands.chunk_skipped = ilt_commands.chunk_skipped or {}
    local skipped = ilt_commands.chunk_skipped
    if pending then
        for _, line in ipairs(lines) do
            if string.findplain(line, "You fail to chunk the corrupted weapon.") or string.findplain(line, "You fail to chunk the aetheria.") then
                ilt_commands.chunk_pending, pending = nil, nil
                break
            end
            if string.findplain(line, "The corrupted weapon is crushed into a fine powder.")
                or string.findplain(line, "You smash the corrupted weapon with the hammer.")
                or string.findplain(line, "The corrupted weapon shatters into fragments.")
                or string.findplain(line, "The corrupted weapon is too powerful to chunk.")
                or string.findplain(line, "You cannot chunk this corrupted weapon.")
                or string.findplain(line, "You smash the aetheria with the hammer.")
                or string.findplain(line, "The two artifacts link together effortlessly.")
                or string.findplain(line, "You successfully chunk the aetheria.")
                or string.findplain(line, "The aetheria is too powerful to chunk.")
                or string.findplain(line, "You cannot chunk this aetheria.")
                or string.findplain(line, "cannot reduced because it has been tinkered") then
                skipped[pending] = true
                ilt_commands.chunk_pending, pending = nil, nil
                break
            end
        end
    end
    if out.action or not leaftide_active(snapshot.server) or not opt("Leaftide.Enabled") or (not opt("Leaftide.AutoChunkAetheria") and not opt("Leaftide.AutoChunkCorrupted"))
        or snapshot.inventory_busy ~= false or ilt_commands.clap_wait or #ilt_commands.actions > 0 then return end
    local now = snapshot.time or 0
    if now < (ilt_commands.chunk_next or 0) then return end
    local hammer, target, pending_present, candidate, first
    local cursor = ilt_commands.chunk_cursor or 0
    for _, item in ipairs(snapshot.inventory or {}) do
        if item.id == pending then pending_present = true end
        if item.name == "Lugian Aetheria Hammer" then hammer = item.id end
        if opt("Leaftide.AutoChunkAetheria") and (not target or item.id == pending) and not skipped[item.id] and (item.name == "Aetheria" or item.name == "Coalesced Aetheria")
            and item.identified and item.type == 2048 and item.equipped == false then
            local props = item.int_properties or {}
            local level = props["319"] or 0
            if level > 0 and (props["171"] or 0) == 0 and item.bool_properties and not item.bool_properties["9030"] then
                if level < opt("Leaftide.ChunkUnderLevel") then target = item.id
                elseif opt("Leaftide.UseLootProfileForAetheriaChunking") then
                    if not first or item.id < first.id then first = item end
                    if item.id > cursor and (not candidate or item.id < candidate.id) then candidate = item end
                end
            end
        elseif opt("Leaftide.AutoChunkCorrupted") and not skipped[item.id] and ilt_commands.corrupted_candidate(item) then
            if not first or item.id < first.id then first = item end
            if item.id > cursor and (not candidate or item.id < candidate.id) then candidate = item end
        end
    end
    candidate = candidate or first
    if pending_present and now < ilt_commands.chunk_deadline then return end
    if not target and hammer and candidate and now >= (ilt_commands.chunk_review or 0) then
        if ilt_commands.chunk_profile_match(snapshot, candidate, requests) then target = candidate.id end
        if ilt_commands.chunk_scan then return end
    end
    if pending_present then
        if now < ilt_commands.chunk_deadline then return end
        if target == pending and ilt_commands.chunk_attempts >= 4 then
            ilt_commands.chunk_next = now + math.max(0, opt("Leaftide.CheckChunkIntervalMs")) / 1000
            ilt_commands.chunk_pending = nil
            return
        end
    end
    ilt_commands.chunk_pending = nil
    if hammer and target then
        ilt_commands.chunk_attempts = target == pending and ilt_commands.chunk_attempts + 1 or 1
        ilt_commands.chunk_deadline = now + math.max(1, opt("Leaftide.TimeoutMs") / 1000)
        out.action, out.item, out.target = "apply_item", hammer, target
        ilt_commands.chunk_pending = target
        ilt_commands.chunk_next = now + math.max(0, opt("Leaftide.CheckChunkIntervalMs")) / 1000
    end
end

local function ilt_main_page(snapshot)
    local rows = {}
    if not leaftide_active(snapshot.server) then
        rows[#rows + 1] = w_tool_note("ub_ilt_gate", "Not on InfiniteLeaftide. For a test server, force ILT features:")
        rows[#rows + 1] = w_setting_check("Plugin.ForceLeaftideFeatures", "Force Leaftide features on this server")
    end
    rows[#rows + 1] = w_text("ub_ilt_note", "Auto-Clap uses eligible materials when enabled. Aetheria chunking uses the configured level limit.", { color = "yellow", size = 11 })
    rows[#rows + 1] = w_setting_check("Leaftide.AutoClapEnabled", "Enable Auto-Clap")
    for _, r in ipairs(toggle_grid("ub_ilt_t", ILT_MAIN_TOGGLES)) do rows[#rows + 1] = r end
    rows[#rows + 1] = w_row("ub_ilt_actions", {
        w_setting_check("Leaftide.AutoChunkAetheria", "Auto-Chunk Aetheria"),
        w_setting_check("Leaftide.AutoChunkCorrupted", "Auto-Chunk Corrupted"),
        w_text("ub_ilt_clap", "Auto-Clap: " .. clap_material_status(snapshot), { size = 11 }),
    })
    return rows
end

local function import_page()
    return {
        w_label("ub_version", "UtilityBelt " .. UB_VERSION .. " for AC:Unreal", { bold = true }),
        w_text("ub_port_note", "UB tools are being ported one at a time. Your settings are kept here by their retail names, so each tool uses them as soon as it's ported."),
        w_text("ub_cmd_note", "Commands: /plugin utilitybelt opt list | get <option> | set <option> <value> | toggle <option>, and /plugin utilitybelt help."),
        w_text("ub_retail_status", retail.status),
        w_button("ub_retail_import", "Import from retail", {
            tooltip = "Replace this character's settings with its retail UtilityBelt settings (run UB Manager's Import first)",
            enabled = retail.pending == nil }),
    }
end

local function window_events(snapshot,requests)
    local ps=ilt_commands.packsorter
    local visible=opt("PackSorter.WindowVisible")
    if visible and not ps.was_visible then win.group,win.ub="UB","PackSorter" end
    ps.was_visible=visible
    if ub_ui.goto_enlightenment then
        win.group, win.ilt, ub_ui.goto_enlightenment = "ILT", "Enl", nil
    end
    if ub_ui.goto_player then
        win.group, win.ub, ub_ui.goto_player = "UB", "Player", nil
    end
    if ub_ui.goto_settings then
        win.group, win.ub, ub_ui.goto_settings = "UB", "Settings", nil
    end
    for _, e in ipairs(snapshot.events or {}) do
        local id = e.id or ""
        if win.group=="ILT" and win.ilt=="Dispel" and e.type=="click" and id=="ub_dispel_now" then ilt_commands.dispel.command("dispel","now",snapshot) end
        if win.group=="ILT" and win.ilt=="Pets" and e.type=="change" and id=="ub_pet_damage" then ilt_commands.pets_damage(e.value) end
        if win.group=="UB" and win.ub=="PackSorter" then ps.event(e,snapshot,requests) end
        if win.group=="UB" and win.ub=="Aliases" then settings.aliases.event(e) end
        if win.group=="ILT" and (win.ilt=="Split" or win.ilt=="Jewelry") then ilt_commands.ilt_imbue_event(win.ilt,e,snapshot) end
        if e.type == "click" then
            if win.group=="ILT" and win.ilt=="Pets" and starts_with(id,"ub_pet_") then ilt_commands.pets_click(id,snapshot) end
            if win.ub == "AutoTinker" and win.group == "UB" then
                local preview = ilt_commands.damage_preview
                if preview and preview.steps and starts_with(id,"ub_tink_row_") then
                    for _,step in pairs(preview.steps) do
                        if id == "ub_tink_row_" .. step.control then
                            for _,owned in ipairs(snapshot.inventory or {}) do
                                if owned.id == step.target then ilt_commands.queue_selection(step.target) break end
                            end
                            break
                        end
                    end
                end
                if preview and id == preview.control .. "_all" then ilt_commands.damage_plan(snapshot, preview.control, preview.steps) end
                if id == "ub_tink_stop" and ilt_commands.tink_attempt then
                    ilt_commands.tink_attempt.sequence = nil
                    chat_line("Stopped remaining planned tinkers")
                end
                if ilt_commands.damage_preview and id == ilt_commands.damage_preview.control then ilt_commands.damage_plan(snapshot, id) end
                if id == "ub_tink_plan_material" then ilt_commands.weapon_plan_material(snapshot.selection,true) end
                if id == "ub_tink_plan" then ilt_commands.tink_selected(snapshot, "plan") end
                if id == "ub_tink_recommend" then ilt_commands.tink_selected(snapshot, "recommend") end
                local review = ilt_commands.bulk_review
                if review and starts_with(id,"ub_bulk_match_") then
                    local first = (review.page-1)*5+1
                    for i=first,math.min(first+4,#review.rows) do
                        local target = review.rows[i].target
                        if id == "ub_bulk_match_" .. target then
                            for _,item in ipairs(snapshot.inventory or {}) do
                                if item.id == target then ilt_commands.queue_selection(target) break end
                            end
                            break
                        end
                    end
                end
                if review and id == "ub_bulk_prev" then review.page = math.max(1,review.page-1) end
                if review and id == "ub_bulk_next" then review.page = math.min(math.ceil(#review.rows/5),review.page+1) end
                if id == "ub_tink_bulk_damage" then ilt_commands.bulk_option("damage",true) end
                if id == "ub_tink_bulk_material" then ilt_commands.bulk_option("material",true) end
                if id == "ub_tink_bulk" then ilt_commands.bulk_imbue_plan(snapshot) end
                if id == "ub_tink_imbue" then ilt_commands.tink_selected(snapshot, "imbue") end
                if id == "ub_tink_chance" then ilt_commands.tink_selected(snapshot, "chance") end
                if id == "ub_tink_melee" then ilt_commands.tink_selected(snapshot) end
                if id == "ub_tink_missile" then ilt_commands.tink_selected(snapshot, "missile") end
            end
            if win.ub == "Player" and win.group == "UB" then
                local detail = ub_ui.player_details and ub_ui.player_details[id]
                if detail then chat_line(detail) end
                for _, kind in ipairs(ilt_commands.player_kinds) do
                    if id == "ub_player_kind_" .. kind then ub_ui.player_kind, ub_ui.player_page = kind, 1 end
                end
                if id == "ub_player_prev" then ub_ui.player_page = ub_ui.player_page - 1 end
                if id == "ub_player_next" then ub_ui.player_page = ub_ui.player_page + 1 end
            end
            if id == "ub_grp_UB" then win.group = "UB" elseif id == "ub_grp_ILT" then win.group = "ILT" end
            for _, name in ipairs(UB_TABS) do if id == tab_id("ub_t_", name) then win.ub = name end end
            for _, name in ipairs(ILT_TABS) do if id == tab_id("ub_i_", name) then win.ilt = name end end
            if starts_with(id, "ub_goto_") then
                win.group, win.ub = "UB", "Settings"
                show_tool_settings(string.sub(id, 9))
            end
        end
    end
    if win.group=="UB" and win.ub=="PackSorter" then ps.ensure_editor(snapshot,requests) end
    ilt_commands.pet_tab_open=win.group=="ILT" and win.ilt=="Pets"
end

-- Final pass over the window: the client rejects the whole UI (and stops the plugin)
-- if any ID is empty, repeated or over 64 characters, or text/tooltips are too long.
-- Also applies the compact default font size.
local UI_FONT = 12
local SIZED = { text = true, button = true, checkbox = true, input = true, select = true, number = true, section = true }

local function ui_finalize(list, seen)
    seen = seen or {}
    for i, c in ipairs(list) do
        local id = tostring(c.id or ("ub_auto_" .. i))
        if #id > 64 then id = string.sub(id, 1, 52) .. "_" .. tostring(#id) .. "_" .. tostring(i) end
        if seen[id] then
            seen[id] = seen[id] + 1
            id = string.sub(id, 1, 56) .. "~" .. seen[id]
        end
        seen[id] = seen[id] or 1
        c.id = id
        if type(c.text) == "string" and #c.text > 4000 then c.text = string.sub(c.text, 1, chat.prefix_end(c.text, 3997)) .. "..." end
        if type(c.tooltip) == "string" and #c.tooltip > 1000 then c.tooltip = string.sub(c.tooltip, 1, chat.prefix_end(c.tooltip, 997)) .. "..." end
        if SIZED[c.type] and c.size == nil then c.size = UI_FONT end
        if type(c.children) == "table" then ui_finalize(c.children, seen) end
    end
    return list
end

local function window_build(snapshot)
    local root = {
        w_row("ub_groups", {
            w_button("ub_grp_UB", "UtilityBelt", { size = 13, color = win.group == "UB" and "yellow" or nil, bold = win.group == "UB" }),
            w_button("ub_grp_ILT", "ILT", { size = 13, color = win.group == "ILT" and "yellow" or nil, bold = win.group == "ILT" }),
        }, { compact = true }),
    }
    local page
    if win.group == "UB" then
        for _, r in ipairs(tab_bar("ub_t_", UB_TABS, win.ub, 8)) do root[#root + 1] = r end
        if win.ub == "Main" then page = ub_main_page(snapshot)
        elseif win.ub == "AutoTinker" then
            local item = snapshot.selection
            page = {
                w_text("ub_tink_selected", item and ("Selected: " .. (item.name or "Unknown")) or "Select a weapon, casting implement, jewelry, or armored item to check its tinkers."),
                w_row("ub_tink_calculators", {
                    w_button("ub_tink_melee", "Calculate iron and granite", {tooltip="Estimate damage for the selected melee weapon. Results appear in chat."}),
                    w_button("ub_tink_missile", "Calculate missile damage", {tooltip="Estimate damage for the selected missile weapon after mahogany tinkers. Results appear in chat."})
                }, {compact=true}),
                w_row("ub_tink_plan_controls",{
                    w_button("ub_tink_plan", "Plan tinkers"),
                    w_button("ub_tink_plan_material", "Material: " .. (ilt_commands.weapon_plan_label(item) or "Select item"),{tooltip="Cycle the materials available for the selected item."})
                },{compact=true}),
                w_button("ub_tink_recommend", "Recommend salvage bags", {tooltip="Find the lowest-workmanship full bag above your minimum success chance for each eligible material."}),
                w_row("ub_tink_bulk_options",{
                    w_button("ub_tink_bulk_damage","Damage: " .. ilt_commands.bulk_option("damage"),{tooltip="Cycle the weapon damage type for bulk imbues."}),
                    w_button("ub_tink_bulk_material","Imbue: " .. ilt_commands.bulk_option("material"),{tooltip="Cycle the imbue material for the inventory preview."})
                },{compact=true}),
                w_button("ub_tink_bulk", "Preview inventory imbues", {tooltip="Match appraised weapons to distinct bags using the bulk imbue exclusions."}),
                w_button("ub_tink_imbue", "Check imbue chances", {tooltip="Estimate success with ordinary and foolproof full imbue bags for weapons, casting implements, and items with armor level."}),
                w_button("ub_tink_chance", "Check salvage success chances", {tooltip="Show the next tinker chance for the best full bag of each suitable material in your packs."}),
                w_button("ub_goto_AutoTinker", "AutoTinker settings")
            }
            local review = ilt_commands.bulk_review
            if review then
                page[#page+1] = w_text("ub_bulk_summary",string.format("Preview: %d matched, %d need appraisal",#review.rows,review.pending))
                local first = (review.page-1)*5+1
                for i=first,math.min(first+4,#review.rows) do
                    local row = review.rows[i]
                    page[#page+1] = w_button("ub_bulk_match_" .. row.target,row.text,{tooltip="Select this weapon in your inventory."})
                end
                if #review.rows > 5 then
                    page[#page+1] = w_row("ub_bulk_pages",{
                        w_button("ub_bulk_prev","Previous"),w_text("ub_bulk_page",string.format("%d / %d",review.page,math.ceil(#review.rows/5))),
                        w_button("ub_bulk_next","Next")},{compact=true})
                end
            end
            local preview = ilt_commands.damage_preview
            if ilt_commands.tink_attempt and ilt_commands.tink_attempt.sequence then
                page[#page+1] = w_button("ub_tink_stop", "Stop remaining tinkers")
            end
            if preview and preview.steps then
                for attempt=1,10 do
                    local step = preview.steps[attempt]
                    if step then
                        page[#page+1] = w_button("ub_tink_row_" .. step.control,step.text,{tooltip="Select the planned item in your inventory."})
                    end
                end
            end
            if preview and item and preview.target == item.id then
                page[#page+1] = w_button(preview.control .. "_all", "Apply planned tinkers", {tooltip="Use the previewed bags in order after each confirmed tink. A failed tink can destroy the item."})
                page[#page+1] = w_button(preview.control, preview.label, {tooltip="Use the first planned bag on this item. A failed tink can destroy it."})
            end
        elseif win.ub == "PackSorter" then page=ilt_commands.packsorter.page(snapshot)
        elseif win.ub == "Aliases" then page = settings.aliases.page(snapshot)
        elseif win.ub == "Player" then page = ilt_commands.player_page(snapshot)
        elseif win.ub == "Events" then page = settings.gameevents.page(snapshot)
        elseif win.ub == "Chat Log" then page = settings.chatlog.page_controls()
        elseif win.ub == "Settings" then page = settings_page(snapshot)
        elseif win.ub == "Quests" then page = quests_page()
        elseif win.ub == "Import" then page = import_page()
        else win.ub = "Main"; page = ub_main_page(snapshot) end
    else
        for _, r in ipairs(tab_bar("ub_i_", ILT_TABS, win.ilt, 6)) do root[#root + 1] = r end
        if win.ilt ~= "Main" and not leaftide_active(snapshot.server) then
            root[#root + 1] = w_tool_note("ub_ilt_warn", "Not on InfiniteLeaftide: these commands need an ILT server (see ILT > Main).")
        end
        if win.ilt == "Main" then page = ilt_main_page(snapshot)
        elseif win.ilt == "Pets" then page = ilt_commands.pets_page(snapshot)
        elseif win.ilt == "Gear" then page=ilt_commands.gearbaseline.page(snapshot)
        elseif win.ilt == "Surging Str" then page=ilt_commands.surge.page()
        elseif win.ilt == "Tracking" then page = tracking_page()
        elseif win.ilt == "QB" then page = qb_page()
        elseif win.ilt == "Bank" then page = bank_page()
        elseif win.ilt == "Trans" then page = trans_page()
        elseif win.ilt == "XP Calc" then page = xp_page(snapshot)
        elseif win.ilt == "Augs" then page = augs_page()
        elseif win.ilt=="Dispel" then page=ilt_commands.dispel.page(snapshot)
        elseif win.ilt == "Split" or win.ilt == "Jewelry" then page = ilt_commands.ilt_imbue_page(win.ilt,snapshot)
        elseif win.ilt == "Enl" then page = enl_page(snapshot)
        else win.ilt = "Main"; page = ilt_main_page(snapshot) end
    end
    root[#root + 1] = w_column("ub_page", page)
    -- A frame overlays its children, so the content goes in one column inside it.
    return ui_finalize({ { id = "ub_frame", type = "frame", color = "#0A0806D9", children = { w_column("ub_root", root) } } })
end
