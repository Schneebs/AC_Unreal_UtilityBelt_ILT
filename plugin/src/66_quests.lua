-- Retail tool: QuestTracker (the Quests tab). Reads "/myquests" replies, split into
-- Timed, KillTask and Once like retail (Lib/Quests/QuestFlag.cs). Lines look like:
--   key - 3 solves (1700000000)"Description" 10 72000
-- AutoRequest runs /myquests once after login; QuestRefreshCooldownSeconds limits refreshes.

local QUEST_PAGE = 18
local QUEST_TABS = { "Timed", "KillTask", "Once" }

local quests = { flags = {}, count = 0, tab = "Timed", filter = "", page = 1,
                 status = "Press Refresh to read /myquests", last_request = nil,
                 auto_done = false, login_time = nil, sort_field = "sort_name", descending = false }

-- Decode each two-letter block once, when a character first sees one of its flags.
local quest_names = {}
local function quest_name(key)
    local prefix = string.sub(key, 1, 2)
    local block = quest_name_blocks[prefix]
    if block then
        local pos, previous_key, previous_name = 1, "", ""
        while pos <= #block do
            local tab = string.findplain(block, "\t", pos + 2)
            local stop = string.findplain(block, "\n", tab + 1) or (#block + 1)
            local key_tail = string.sub(block, pos + 2, tab - 1)
            previous_key = string.sub(previous_key, 1, string.byte(block, pos) - 33) .. (quest_name_blocks.suffixes[key_tail] or key_tail)
            local name_tail = string.sub(block, tab + 1, stop - 1)
            previous_name = string.sub(previous_name, 1, string.byte(block, pos + 1) - 33) .. (quest_name_blocks.suffixes[name_tail] or name_tail)
            quest_names[previous_key] = previous_name
            pos = stop + 1
        end
        quest_name_blocks[prefix] = nil
    end
    return quest_names[key] or key
end

local function quest_parse(line)
    local dash = string.findplain(line, " - ")
    if not dash then return nil end
    local key = string.lower(trim(string.sub(line, 1, dash - 1)))
    if key == "" or string.contains(key, " ") then return nil end
    local sv = string.findplain(line, " solves (", dash)
    if not sv then return nil end
    local solves = tonumber(trim(string.sub(line, dash + 3, sv - 1)))
    local close = string.findplain(line, ")", sv)
    if not solves or not close then return nil end
    local completed = tonumber(string.sub(line, sv + 9, close - 1)) or 0
    local q = { key = key, name = quest_name(key), solves = solves, completed = completed, max = 0, rep = 0, desc = "" }
    local rest = trim(string.sub(line, close + 1))
    local first = string.sub(rest, 1, 1) == '"' and 2 or 1
    -- Description ends at the last '" ' before "<max> <repeat>".
    local last, from = nil, first
    while true do
        local i = string.findplain(rest, "\" ", from)
        if not i then break end
        last, from = i, i + 1
    end
    if last then
        q.desc = string.sub(rest, first, last - 1)
        local nums = split_words(trim(string.sub(rest, last + 2)))
        q.max = tonumber(nums[1]) or 0
        q.rep = tonumber(nums[2]) or 0
    end
    return q
end

local function quest_type(q)
    local k = q.key
    local kill = string.contains(k, "killtask") or string.contains(k, "killcount") or string.contains(k, "slayerquest")
        or string.sub(k, -5) == "kills"
    if not kill then
        local g = string.findplain(k, "totalgolem")
        kill = g ~= nil and string.findplain(k, "dead", g) ~= nil
    end
    if kill and q.max >= 0 then return "KillTask" end
    if q.max == 1 and q.solves <= 1 then return "Once" end
    return "Timed"
end

-- Only changes cross the native bridge. UCM reads a single flag per expression.
function quests.bridge_change(change)
    quests.bridge_rows=quests.bridge_rows or {}
    quests.bridge_rows[#quests.bridge_rows+1]=change
end
function quests.publish_tracker(out)
    local refreshing=quests.refresh~=nil
    if refreshing==quests.bridge_refreshing and not quests.bridge_rows and not quests.script_complete then return end
    out.quest_tracker={refreshing=refreshing,changes=quests.bridge_rows,complete=quests.script_complete}
    quests.script_complete=nil
    quests.bridge_rows=nil
    quests.bridge_refreshing=refreshing
end

local function quest_remaining(q)
    return (q.completed + q.rep) - game.unix
end

function quests.physics_coordinates(p)
    if not p or not (p.cell and p.x and p.y and p.z) then return 0 end
    return { ns = ((math.floor(p.cell / 65536) % 256) * 192 + p.y) / 240 - 101.95,
        ew = ((math.floor(p.cell / 16777216) % 256) * 192 + p.x) / 240 - 101.95, z = p.z / 240 }
end

function quests.coord_text(c)
    return string.format("%.2f%s, %.2f%s, %.2fZ", math.abs(c.ns), c.ns >= 0 and "N" or "S",
        math.abs(c.ew), c.ew >= 0 and "E" or "W", c.z)
end

quests.operand = function(expression, snapshot)
    expression = trim(expression)
    if string.sub(expression, 1, 2) == "0x" then
        local value = 0
        for index = 3, #expression do
            local digit = tonumber(string.sub(expression, index, index), 16)
            if not digit or value > 0x0fffffff then
                chat_line("Invalid 32-bit hexadecimal literal")
                return
            end
            value = value * 16 + digit
        end
        if #expression == 2 then chat_line("Expected a hexadecimal digit") return end
        return value >= 0x80000000 and value - 0x100000000 or value
    end
    local number = tonumber(expression)
    if number then return number end
    local open = string.findplain(expression, "[")
    if not open and expression ~= "" then
        local valid = true
        for i = 1, #expression do
            local c = string.byte(expression, i)
            local letter = (c >= 65 and c <= 90) or (c >= 97 and c <= 122)
            if not (letter or c == 95 or c == 34 or c == 39 or (i > 1 and (c == 32 or (c >= 48 and c <= 57)))) then
                valid = false
                break
            end
        end
        if valid then
            local lower = string.lower(expression)
            if lower == "true" then return 1 end
            if lower == "false" then return 0 end
            return expression
        end
    end
    if not open or string.findplain(expression, "]") ~= #expression then
        chat_line("Expected a quest function call, for example getqueststatus[blankaug]")
        return
    end
    local name = string.lower(trim(string.sub(expression, 1, open - 1)))
    local key = string.lower(trim(string.sub(expression, open + 1, -2)))
    if key == "" and (name == "vtgetmeta" or name == "vtgetmetastate") then
        local value = snapshot[name == "vtgetmeta" and "ucm_meta" or "ucm_meta_state"]
        if value == nil then chat_line("UCM meta information unavailable") return end
        return value
    end
    if name == "vtmacroenabled" and key == "" then
        if snapshot.ucm_running ~= nil then return snapshot.ucm_running and 1 or 0 end
        if snapshot.automation_owner == "ucm" then return 1 end
        if not snapshot.automation_owner or snapshot.automation_owner == "" then return 0 end
        chat_line("UCM running state unavailable")
        return
    end
    if name == "getcharburden" and (key == "" or key == "0") then
        if snapshot.burden_percent == nil then chat_line("Character burden unavailable") return end
        return snapshot.burden_percent
    end
    if key == "" and string.sub(name, 1, 13) == "getfellowship" then
        local fellow = snapshot.fellowship or {}
        local valid = fellow.valid == true
        local count = valid and #(fellow.members or {}) or 0
        local leader = valid and fellow.leader or 0
        local is_leader = leader ~= 0 and leader == snapshot.player
        if name == "getfellowshipstatus" then return valid and 1 or 0 end
        if name == "getfellowshipname" then return valid and fellow.name or "" end
        if name == "getfellowshipcount" then return count end
        if name == "getfellowshipleaderid" then return leader end
        if name == "getfellowshipisleader" then return is_leader and 1 or 0 end
        if name == "getfellowshipisfull" then return count == 9 and 1 or 0 end
        if name == "getfellowshipisopen" then return (not valid or fellow.open) and 1 or 0 end
        if name == "getfellowshiplocked" then return (not valid or fellow.locked) and 1 or 0 end
        if name == "getfellowshipcanrecruit" then
            return valid and (is_leader or fellow.open) and count < 9 and 1 or 0
        end
    end
    if key == "" then
        if name == "vitae" then
            if snapshot.vitae_penalty == nil then chat_line("Vitae unavailable") end
            return snapshot.vitae_penalty
        end
        if name == "clearnextlogin" then snapshot.login_request={id="ub_login_expr",service="login_roster",operation="clear"} return 1 end
        if name == "clearmotion" then return ilt_commands.motion(name,nil,nil,snapshot) end
        if name == "getbusystate" then
            if snapshot.inventory_busy_state==nil then chat_line("Inventory busy state unavailable") return end
            return snapshot.inventory_busy_state
        end
        if name == "iscasting" then
            if snapshot.is_casting == nil then chat_line("Player casting state unavailable") return end
            return snapshot.is_casting and 1 or 0
        end
        if name == "isportaling" then
            if snapshot.is_portaling == nil then chat_line("Portal state unavailable") return end
            return snapshot.is_portaling and 1 or 0
        end
        if name == "xpmeter" or name == "xpduration" or name == "xpreset" or name == "xptotal" or name == "lumtotal" or name == "xpavg" or name == "lumavg" then
            local meter = xp.meter
            if not meter or not snapshot.xp_meter then chat_line("XP meter requires the updated Unreal client") return end
            local duration = game.now - meter.started
            if name == "xpduration" then return duration end
            local experience, luminance = meter.last_xp - meter.base_xp, meter.last_lum - meter.base_lum
            if name == "xpmeter" then return xp.meter_text(snapshot, duration, experience, luminance) end
            if name == "xpreset" then return xp.reset_meter(snapshot) end
            if name == "xptotal" then return experience end
            if name == "lumtotal" then return luminance end
            return duration > 0 and (name == "xpavg" and experience or luminance) * 3600 / duration or 0
        end
        if quests.calendar_queries[name] then
            local raw = snapshot.portal_year_ticks
            if raw == nil then chat_line("Server game clock unavailable") return end
            local ticks,hour,day,daylight,minutes=quests.calendar(raw)
            if name == "getgameticks" then return ticks end
            if name == "getgamehour" then return hour end
            if name == "getgameday" then return day % 30 + 1 end
            if name == "getgamemonth" then return math.floor(day / 30) % 12 end
            if name == "getgameyear" then return math.floor(day / 360) end
            if name == "getisday" then return daylight and 1 or 0 end
            if name == "getisnight" then return daylight and 0 or 1 end
            if (name == "getminutesuntilday") == daylight then return 0 end
            return minutes
        end
        if name == "getcorpsesunopenedbyme" then
            if not snapshot.corpse_history then chat_line("Corpse history requires the updated Unreal client") return end
            local items = {}
            for id, opened in pairs(snapshot.corpse_history) do
                if not opened then items[#items + 1] = tonumber(id) end
            end
            table.sort(items)
            return { items = items }
        end
        if name == "getknownspells" then
            local items = {}
            for _, id in ipairs(snapshot.known_spells or {}) do items[#items + 1] = id end
            return { items = items }
        end
        if name == "actiontryequipanywand" then
            local profile = snapshot.ucm_weapon_selection
            if not profile then chat_line("Wand selection requires the updated Unreal client") return 0 end
            if snapshot.inventory_busy or #ilt_commands.actions > 0 then return 0 end
            local types, ids, pets = {}, {}, {}
            for _, id in ipairs(profile.weapons or {}) do types[id] = true end
            for _, id in ipairs(profile.weapon_items or {}) do ids[id] = true end
            local inv = snapshot.inventory or {}
            for _, item in ipairs(inv) do
                local q = item.int_properties or {}
                if item.pet_device or q["280"] == 213 or q["366"] == 54 or q["368"] == 54 or (q["362"] or 0) > 0 or (q["266"] or 0) > 0 then
                    if item.wcid then types[item.wcid] = nil end
                    if item.id then ids[item.id], pets[item.id] = nil, true end
                end
            end
            local wand, unknown
            for _, item in ipairs(inv) do
                if ((item.type or 0) & 0x8000) ~= 0 then
                    if item.equipped then
                        if snapshot.combat_mode == 8 then return 1 end
                        ilt_commands.combatstate("magic")
                        return 0
                    end
                    if (not next(types) or types[item.wcid]) and (not next(ids) or ids[item.id]) and not pets[item.id] then
                        if item.identified or item.combat_identified then
                            if item.can_wield then wand = wand or item end
                        else unknown = unknown or item end
                    end
                end
            end
            if wand then
                if snapshot.combat_mode == 1 then ilt_commands.queue_inventory({action="equip_wand",item=wand.id})
                else ilt_commands.combatstate("peace") end
            elseif unknown then
                for _, id in ipairs(quests.identify_queue) do if id == unknown.id then return 0 end end
                quests.identify_queue[#quests.identify_queue + 1] = unknown.id
            end
            return 0
        end
        if name == "getequippedweapontype" then
            local types = { [4194304] = "Missile", [16777216] = "Wand", [1048576] = "Melee" }
            local result = ""
            for _, item in ipairs(snapshot.inventory or {}) do
                if item.equipped then
                    if types[item.slots] then return types[item.slots] end
                    result = "None"
                end
            end
            return result
        end
        if name == "getcombatstate" then
            local mode = snapshot.combat_mode
            if mode == nil then chat_line("Combat mode unavailable") return end
            return ({ [1] = "Peace", [2] = "Melee", [4] = "Missile", [8] = "Magic" })[mode] or tostring(mode)
        end
        if name == "clearallgvars" then return ilt_commands.gvars.change("clear") and 1 or nil end
        if name == "clearallpvars" then settings.data.pvars = {} data_changed() return 1 end
        if name == "clearallvars" then quests.variables = {} return 1 end
        if name == "stopwatchcreate" then return { elapsed = 0 } end
        if name == "dictcreate" then return { keys = {}, entries = {} } end
        if name == "listcreate" then return { items = {} } end
        if name == "wobjectfindnearestmonster" or name == "wobjectfindnearestdoor" then
            local door = name == "wobjectfindnearestdoor"
            for _, item in ipairs(snapshot.objects or {}) do
                if item.id and item.id ~= 0 and ((door and item.object_type == "door") or (not door and item.monster)) then
                    return { id = item.id, item = item }
                end
            end
            return 0
        end
        if name == "wobjectfindallinventory" or name == "wobjectfindalllandscape" then
            local items = {}
            for _, item in ipairs(snapshot[name == "wobjectfindalllandscape" and "objects" or "inventory"] or {}) do
                if item.id and item.id ~= 0 then items[#items + 1] = { id = item.id, item = item } end
            end
            return { items = items }
        end
        if name == "getfellownames" or name == "getfellowids" then
            local items, fellow = {}, snapshot.fellowship or {}
            local field = name == "getfellownames" and "name" or "id"
            for _, member in ipairs(fellow.valid and fellow.members or {}) do items[#items + 1] = member[field] end
            return { items = items }
        end
        if name == "getfreecontainerslots" then return snapshot.free_container_slots or -1 end
        if name == "getcontaineritemcount" then return snapshot.main_pack_item_count or -1 end
        if name == "getfreeitemslots" then return snapshot.main_pack_slots or -1 end
        if name == "wobjectgetplayer" then return { id = snapshot.player or 0 } end
        if name == "wobjectgetopencontainer" then
            local id = snapshot.container or 0
            if id == 0 then return 0 end
            for _, item in ipairs(snapshot.objects or {}) do
                if item.id == id then return { id = id, item = item } end
            end
            return { id = id }
        end
        if name == "wobjectgetselection" then return { id = snapshot.selected or 0 } end
        local cell = (snapshot.position or {}).cell or 0
        if name == "getplayercoordinates" then return quests.physics_coordinates(snapshot.position) end
        if name == "getplayerlandcell" then return cell end
        if name == "getplayerlandblock" then return cell - (cell % 65536) end
    end
    if name == "getworldname" and key == "" then return snapshot.server or "" end
    if (name == "getdatetimeutc" or name == "getdatetimelocal") and key == "" then
        return ilt_commands.datetime(snapshot, name == "getdatetimeutc" and "utc" or "local", "hh:mm:ss tt")
    end
    if name == "getunixtime" and key == "" then return game.unix end
    if name == "canrefreshquests" and key == "" then return quests.refresh_wait() == 0 and 1 or 0 end
    if name == "isrefreshingquestbonuses" and key == "" then return qb.getting and 1 or 0 end
    if name == "isrefreshingquests" and key == "" then return quests.refresh and 1 or 0 end
    chat_line("Unsupported expression: " .. expression)
end

do
    local quest_query = {
        testquestflag = function(q) return q and 1 or 0 end,
        getqueststatus = function(q)
            return (not q or (quest_type(q) ~= "Once" and quest_remaining(q) <= 0)) and 1 or 0
        end,
        getquestktprogress = function(q) return q and q.solves or 0 end,
        getquestktrequired = function(q) return q and q.max or 0 end
    }
    local precedence = { ["&&"]=0.5, ["||"]=0.5, ["assign_global"]=1.5, ["assign_session"]=1.5, ["assign_persistent"]=1.5, ["=="]=1, ["!="]=1, ["<"]=1, [">"]=1, ["<="]=1, [">="]=1,
        ["+"]=2, ["-"]=2, ["*"]=3, ["/"]=3, ["%"]=3, ["&"]=4, ["|"]=4, ["^"]=4, ["<<"]=5, [">>"]=5 }

    local function option_value(name)
        local entry = settings.by_name[string.lower(name)]
        if not entry then chat_line("Invalid option: " .. name) return 0 end
        local value = settings_get(entry)
        if type(value) == "boolean" then return value and 1 or 0 end
        if entry.type == "list" or entry.type == "complex_list" then
            return { items = deep_copy(value or {}) }
        end
        return value or 0
    end
    local text_functions = {
        getmotion=function(key,s) return ilt_commands.motion("getmotion",key,nil,s) end,
        vtgetsetting = function(name, snapshot)
            local value = (snapshot.ucm_vt_settings or {})[string.lower(name)]
            if value == nil then return "" end
            if type(value) == "boolean" then return value and 1 or 0 end
            return value
        end,
        getdatetimeutc = function(format,snapshot) return ilt_commands.datetime(snapshot,"utc",format) end,
        getdatetimelocal = function(format,snapshot) return ilt_commands.datetime(snapshot,"local",format) end,
        vtsetmetastate = function(state)
            table.insert(ilt_commands.actions, { action = "set_meta_state", meta_state = state })
            return 1
        end,
        setcombatstate = ilt_commands.combatstate,
        setnextlogin = function(selector,snapshot)
            local names=snapshot.character_names or {}
            local offset=tonumber(selector,10)
            if offset and (offset < -2147483648 or offset > 2147483647 or offset~=tonumber(selector)) then offset=nil end
            local target=offset and string.lower(snapshot.character_name or "") or string.lower(selector)
            local index
            if target~="" then
                for i,name in ipairs(names) do
                    local lower=string.lower(name)
                    if (offset and lower==target) or (not offset and string.findplain(lower,target)) then
                        index=i-1
                        if offset then index=(index+offset)%#names end
                        break
                    end
                end
            end
            snapshot.login_request={id="ub_login_expr",service="login_roster",operation=index and "next" or "clear",
                name=index and tostring(index) or nil}
            return index and 1 or 0
        end,
        getcharacterindex = function(name, snapshot)
            if name == "" then name = snapshot.character_name or "" end
            if name == "" then return -1 end
            local needle = string.lower(name)
            for index, candidate in ipairs(snapshot.character_names or {}) do
                if #needle <= #candidate and string.findplain(string.lower(candidate), needle) then return index - 1 end
            end
            return -1
        end,
        testquestbonus = function(flag) return qb.flags[string.lower(flag)] and 1 or 0 end,
        uboptget = option_value,
        coordinateparse = function(s)
            local c = regexmatch(string.lower(s), "(?<ns>[0-9]{1,3}(?:\\.[0-9]{1,3})?)(?<north>[ns])[,\\s]*(?<ew>[0-9]{1,3}(?:\\.[0-9]{1,3})?)(?<east>[ew])?(?:,?\\s*(?<height>-?[0-9]+(?:\\.[0-9]+)?)z)?")
            if not c then return { ns = 0, ew = 0, z = 0 } end
            return { ns = tonumber(c.ns) * (c.north == "s" and -1 or 1),
                ew = tonumber(c.ew) * (c.east == "w" and -1 or 1), z = (tonumber(c.height) or 0) / 240 }
        end,
        cnumber = function(s) return tonumber(s) or 0 end,
        strlen = function(s)
            -- Retail String.Length counts UTF-16 code units. The client supplies UTF-8.
            local units = 0
            for i = 1, #s do
                local byte = string.byte(s, i)
                if byte < 128 or byte >= 192 then units = units + 1 end
                if byte >= 240 then units = units + 1 end
            end
            return units
        end
    }
    quests.delayed, quests.last_delay_id = {}, 0
    function quests.schedule(delay, expression, command)
        if type(delay) ~= "number" or delay - delay ~= 0 or type(expression) ~= "string" then
            chat_line("Expected delayexec[milliseconds,expression]") return
        end
        local queue = quests.delayed
        if #queue >= 512 then chat_line("Delayed expression queue is full") return end
        local due = game.now + delay / 1000
        local slot = #queue + 1
        while slot > 1 and queue[slot - 1].due > due do slot = slot - 1 end
        if not command then quests.last_delay_id = quests.last_delay_id + 1 end
        table.insert(queue, slot, { id = not command and quests.last_delay_id, due = due, expression = expression, command = command })
        return quests.last_delay_id
    end
    function ilt_commands.delay(ms, text)
        quests.schedule(ms, text, true)
    end
    function quests.run_delayed(snapshot, requests)
        local queue = quests.delayed
        local remaining = #queue
        while remaining > 0 and queue[1] and queue[1].due <= game.now and workavailable() do
            local task = table.remove(queue, 1)
            local text = task.expression
            if task.command then
                local verb = string.lower(split_words(text, 2)[1] or "")
                if verb == "/ub" then ub_command(text, requests, snapshot)
                elseif verb == "/say" then
                    local message = split_words(text, 2)[2]
                    if message then game.sends[#game.sends + 1] = message end
                elseif string.sub(text, 1, 1) == "@" then game_send(text)
                else chat_line("Delayed command is unavailable: " .. verb) end
            else quests.eval(text, snapshot, 0) end
            remaining = remaining - 1
        end
    end
    quests.calendar_queries = { getgameticks=true, getgamehour=true, getgameday=true, getgamemonth=true,
        getgameyear=true, getisday=true, getisnight=true, getminutesuntilday=true, getminutesuntilnight=true }
    function quests.round_ticks(n)
        local whole = math.floor(n)
        if n - whole == 0.5 then return whole + whole % 2 end
        return math.floor(n + 0.5)
    end
    function quests.calendar(raw)
        local hour_length=476.25
        local ticks=raw-210+hour_length*(8+16*360*10)
        local elapsed=math.floor(ticks/hour_length)
        local hour=elapsed%16
        local daylight=hour>=4 and hour<12
        local remaining=(((daylight and 12 or 4)-hour)%16)*hour_length-ticks%hour_length
        return ticks,hour,math.floor(elapsed/16),daylight,math.floor(quests.round_ticks(remaining)/60)
    end
    function quests.calendar_name(names, value, label)
        if value >= 0 and value < #names then return names[math.floor(value) + 1] end
        chat_line("Bad " .. label .. " index: " .. tostring(math.modf(value)))
        return ""
    end
    quests.months = { "Morningthaw", "Solclaim", "Seedsow", "Leafdawning", "Verdantine", "Thistledown",
        "HarvestGain", "Leafcull", "Frostfell", "Snowreap", "Coldeve", "Wintersebb" }
    quests.hours = { "Darktide", "Darktide-and-Half", "Foredawn", "Foredawn-and-Half", "Dawnsong",
        "Dawnsong-and-Half", "Morntide", "Morntide-and-Half", "Midsong", "Midsong-and-Half", "Warmtide",
        "Warmtide-and-Half", "Evensong", "Evensong-and-Half", "Gloaming", "Gloaming-and-Half" }
    local numeric = {
        spelldata = function(n)
            if not datspelldata then chat_line("Spell data requires the updated Unreal client") return end
            local entries = datspelldata(math.modf(n)) or {}
            if entries.ComponentIds then entries.ComponentIds = { items = entries.ComponentIds } end
            local keys = {}
            for key in pairs(entries) do keys[#keys + 1] = key end
            table.sort(keys)
            return { keys = keys, entries = entries }
        end,
        componentdata = function(n)
            if not datcomponentdata then chat_line("Component data requires the updated Unreal client") return end
            local id = math.modf(n)
            local entries = datcomponentdata(id)
            if not entries then chat_line("Unknown spell component: " .. tostring(id)) return end
            return { keys = { "BurnRate", "GestureId", "GestureSpeed", "IconId", "Id", "Name", "SortKey", "Type", "Word" }, entries = entries }
        end,
        componentname = function(n)
            if not datcomponentname then chat_line("Component names require the updated Unreal client") return end
            local id = math.modf(n)
            local name = datcomponentname(id)
            if not name then chat_line("Unknown spell component: " .. tostring(id)) return end
            return name
        end,
        spellname = function(n)
            if not datspellname then chat_line("Spell names require the updated Unreal client") return end
            local id = math.modf(n) % 4294967296
            return datspellname(id) or ("UnknownSpell:" .. tostring(id))
        end,
        getgamemonthname = function(n) return quests.calendar_name(quests.months, n, "Month") end,
        getgamehourname = function(n) return quests.calendar_name(quests.hours, n, "Hour") end,
        clearexec = function(id)
            id = math.modf(id)
            for i, task in ipairs(quests.delayed) do
                if task.id == id then table.remove(quests.delayed, i) return 1 end
            end
            return 0
        end,
        hexstr = function(n)
            local integer = math.modf(n)
            if not (integer >= -2147483648 and integer <= 2147483647) then integer = -2147483648 end
            return string.format("0x%X", integer % 4294967296)
        end,
        chr = function(n)
            local unit = math.modf(n) % 65536
            if unit >= 55296 and unit <= 57343 then return utf8.char(65533) end
            return utf8.char(unit)
        end,
        cstr = function(n) return string.format("%.15G", n) end,
        floor = math.floor, ceiling = math.ceil, abs = math.abs,
        sqrt = math.sqrt, sin = math.sin, cos = math.cos, tan = math.tan,
        sinh = function(n)
            local x = math.abs(n)
            if x < 0.01 then return n * (1 + n*n/6 * (1 + n*n/20)) end
            local half = math.exp(x/2)
            local magnitude = (half/2) * half - math.exp(-x)/2
            return n < 0 and -magnitude or magnitude
        end,
        cosh = function(n)
            local half = math.exp(math.abs(n)/2)
            return (half/2) * half + math.exp(-math.abs(n))/2
        end,
        tanh = function(n)
            if math.abs(n) < 0.001 then return n * (1 - n*n/3 * (1 - 2*n*n/5)) end
            local decay = math.exp(-2 * math.abs(n))
            local magnitude = (1 - decay) / (1 + decay)
            return n < 0 and -magnitude or magnitude
        end,
        acos = math.acos, asin = math.asin, atan = math.atan,
        round = function(n)
            local lower = math.floor(n)
            if n - lower > 0.5 or (n - lower == 0.5 and lower % 2 ~= 0) then return lower + 1 end
            return lower
        end
    }

    local function apply(op, a, b)
        if type(a) == "table" or type(b) == "table" then
            local same = type(a) == "table" and type(b) == "table" and (a == b or (a.id ~= nil and a.id == b.id))
            if op == "==" then return same and 1 or 0 end
            if op == "!=" then return same and 0 or 1 end
            return nil
        end
        if type(a) == "string" or type(b) == "string" then
            if type(a) == "string" then
                if op == "+" then return a .. tostring(b) end
                if op == "-" and type(b) == "string" then return a .. "-" .. b end
                a, b = string.lower(a), string.lower(tostring(b))
            end
            if op == "==" then return a == b and 1 or 0 end
            if op == "!=" then return a ~= b and 1 or 0 end
            return nil
        end
        if precedence[op] and precedence[op] >= 4 then
            local left, right = numeric.round(a), numeric.round(b)
            if not (left >= -2147483648 and left <= 2147483647 and right >= -2147483648 and right <= 2147483647) then return nil end
            if op == ">>" then return math.floor(left / 2 ^ (right & 31)) end
            local result
            if op == "<<" then result = left << (right & 31)
            elseif op == "&" then result = left & right
            elseif op == "|" then result = left | right
            else result = left ~ right end
            result = result & 0xffffffff
            return result >= 0x80000000 and result - 0x100000000 or result
        end
        if op == "+" then return a + b end
        if op == "-" then return a - b end
        if op == "*" then return a * b end
        if op == "/" then return a / b end
        if op == "%" then
            if b == 0 then return 0 / 0 end
            local magnitude = math.abs(a) % math.abs(b)
            return a < 0 and -magnitude or magnitude
        end
        local matched = (op == ">" and a > b) or (op == "<" and a < b)
            or (op == ">=" and a >= b) or (op == "<=" and a <= b)
            or (op == "==" and a == b) or (op == "!=" and a ~= b)
        return matched and 1 or 0
    end

    local vital_prefix = { getcharvital_base = "base_", getcharvital_current = "", getcharvital_buffedmax = "max_" }
    local quality_map = { getcharintprop = "char_ints", getcharquadprop = "char_quads",
        getchardoubleprop = "char_doubles", getcharboolprop = "char_bools", getcharstringprop = "char_strings" }
    local member_field = { getfellowid = "id", getfellowname = "name" }
    local expiration = { getspellexpiration = "id", getspellexpirationbyname = "name", getcooldownexpiration = "cooldown" }
    local attribute_field = { getcharattribute_base = "base", getcharattribute_buffed = "current" }
    local skill_field = { getcharskill_base = "base", getcharskill_buffed = "current", getcharskill_traininglevel = "training" }
    quests.cast_school = { ["Creature Enchantment"]="31", ["Item Enchantment"]="32", ["Life Magic"]="33", ["War Magic"]="34", ["Void Magic"]="43" }
    function quests.can_cast(spell_id, mode, snapshot)
        local spell = datspelldata(spell_id)
        local margins = snapshot.ucm_spell_margins
        if not margins then chat_line("Spell eligibility requires the updated Unreal client") return 0 end
        local skill = spell and (snapshot.skills or {})[quests.cast_school[spell.School]]
        if not skill or not spell.Difficulty or skill.current < spell.Difficulty + margins[mode] then return 0 end
        if snapshot.components_required == false then return 1 end
        local needed = {}
        for _, component_id in ipairs(spell.ComponentIds or {}) do
            local name = datcomponentname(component_id)
            if not name then return 0 end
            if string.contains(name, "Scarab") then needed[name] = (needed[name] or 0) + 1 end
        end
        for _, item in ipairs(snapshot.inventory or {}) do
            if needed[item.name] then needed[item.name] = needed[item.name] - (item.count or 1) end
        end
        for _, count in pairs(needed) do if count > 0 then return 0 end end
        return 1
    end
    local vital_name = { "health", "stamina", "mana" }
    local function target_record(object, snapshot)
        local selected = snapshot.selection
        if selected and selected.id == object.id then return selected end
        return ilt_commands.tracked_target(snapshot, object.id) or object.item
    end
    function quests.last_id_time(row, snapshot)
        if not row or not row.identified or not row.assessment_age or not snapshot.unix_time then return 0 end
        return math.max(0, snapshot.unix_time - math.floor(row.assessment_age))
    end
    local function object_vital(object, snapshot, key, fraction)
        local current, maximum
        if object.id == 0 then return -1 end
        if object.id == snapshot.player then
            current, maximum = snapshot[key], snapshot["max_" .. key]
        else
            local target = target_record(object, snapshot)
            local vital = target and target.vitals and target.vitals[key]
            if not vital then return -1 end
            if fraction and vital.fraction ~= nil then return vital.fraction end
            current, maximum = vital.current, vital.max
        end
        if not fraction then return current or -1 end
        if current ~= nil and maximum and maximum > 0 then return current / maximum end
        return -1
    end
    quests.coord_field = { coordinatedistanceflat = "distance", coordinatedistancewithz = "distance", coordinategetns = "ns", coordinategetwe = "ew", coordinategetz = "z", coordinatetostring = "text" }
    function quests.object_position(object, snapshot)
        if object.id == snapshot.player then return snapshot.position end
        for _, row in ipairs(snapshot.objects or {}) do
            if row.id == object.id and row.position then return row.position end
        end
        local row = target_record(object, snapshot)
        return row and row.position
    end
    function ilt_commands.pos(id, snapshot)
        local p = quests.object_position({ id = id }, snapshot)
        local c = quests.physics_coordinates(p)
        if c == 0 then chat_line("pos: Position unavailable for selected object") return end
        chat_line("Coords: " .. quests.coord_text(c))
        chat_line(string.format("Phys lb: %08X", p.cell))
        chat_line(string.format("Phys pos: x:%.9g y:%.9g z:%.9g", p.x, p.y, p.z))
    end
    -- Retail custom decimal formats round the decimal digits away from zero at a midpoint.
    function quests.custom_decimal(number, format)
        if #format > 99 or number ~= number or math.abs(number) == math.huge then return nil end
        local percent = string.sub(format, -1) == "%"
        if percent then format = string.sub(format, 1, -2) end
        local before, after, minimum, fraction = 0, 0, 0, 0
        local point, grouped = false, false
        for i = 1, #format do
            local ch = string.sub(format, i, i)
            if ch == "." and not point then point = true
            elseif ch == "," and not point and before > 0 and
                (string.sub(format, i+1, i+1) == "#" or string.sub(format, i+1, i+1) == "0") then grouped = true
            elseif ch == "#" or ch == "0" then
                if point then
                    after = after + 1
                    if ch == "0" then fraction = after end
                else
                    before = before + 1
                    if ch == "0" and minimum == 0 then minimum = before end
                end
            else return nil end
        end
        if before + after == 0 then return nil end
        if minimum > 0 then minimum = before - minimum + 1 end
        local scientific = string.format("%.14e", math.abs(number))
        local e = string.findplain(scientific, "e")
        local digits = string.sub(scientific,1,1) .. string.sub(scientific,3,e-1)
        local places = 1 + tonumber(string.sub(scientific,e+1)) + (percent and 2 or 0)
        if places <= 0 then digits = string.rep("0", 1-places) .. digits places = 1 end
        local keep = places + after
        digits = digits .. string.rep("0", math.max(0,keep+1-#digits))
        local carry = string.byte(digits,keep+1) >= 53
        digits = string.sub(digits,1,keep)
        if carry then
            local n = #digits
            while n > 0 and string.byte(digits,n) == 57 do n = n-1 end
            local tail = string.rep("0",#digits-n)
            if n == 0 then digits = "1" .. tail places = places+1
            else digits = string.sub(digits,1,n-1) .. string.char(string.byte(digits,n)+1) .. tail end
        end
        local nonzero = string.findplain(digits, string.rep("0",#digits)) == nil
        local whole, decimals = string.sub(digits,1,places), string.sub(digits,places+1)
        while #whole > minimum and string.sub(whole,1,1) == "0" do whole = string.sub(whole,2) end
        whole = string.rep("0", math.max(0,minimum-#whole)) .. whole
        if grouped then
            for i = #whole-2,2,-3 do whole = string.sub(whole,1,i-1) .. "," .. string.sub(whole,i) end
        end
        while #decimals > fraction and string.sub(decimals,-1) == "0" do decimals = string.sub(decimals,1,-2) end
        return (number < 0 and nonzero and "-" or "") .. whole .. (#decimals > 0 and "." .. decimals or "") .. (percent and "%" or ""), nonzero
    end
    function quests.custom_sections(number, format)
        if #format > 256 then return nil end
        local sections = { {} }
        local quote, escaped
        for i = 1, #format do
            local ch = string.sub(format, i, i)
            local section = sections[#sections]
            if escaped then
                section[#section + 1] = { literal = ch }
                escaped = false
            elseif quote then
                if ch == quote then quote = nil else section[#section + 1] = { literal = ch } end
            elseif ch == "\\" then escaped = true
            elseif ch == "'" or ch == '"' then quote = ch
            elseif ch == ";" then
                if #sections == 3 then return nil end
                sections[#sections + 1] = {}
            elseif string.contains("0#.,%", ch) then section[#section + 1] = { numeric = ch }
            else section[#section + 1] = { literal = ch } end
        end
        if escaped or quote then return nil end
        local function render(index, magnitude)
            local section = sections[index]
            local prefix, pattern, suffix = {}, {}, {}
            for _, token in ipairs(section) do
                if token.numeric then
                    if #suffix > 0 then return nil end
                    pattern[#pattern + 1] = token.numeric
                elseif #pattern == 0 then prefix[#prefix + 1] = token.literal
                else suffix[#suffix + 1] = token.literal end
            end
            if #pattern == 0 then return table.concat(prefix), false end
            local digits, nonzero = quests.custom_decimal(magnitude, table.concat(pattern))
            if not digits then return nil end
            return table.concat(prefix) .. digits .. table.concat(suffix), not nonzero
        end
        local index = number < 0 and 2 or number == 0 and 3 or 1
        if not sections[index] or #sections[index] == 0 then index = 1 end
        local value, rounded_zero = render(index, math.abs(number))
        if not value then return nil end
        if number ~= 0 and rounded_zero then
            local zero = sections[3] and #sections[3] > 0 and 3 or 1
            return render(zero, 0)
        end
        return (number < 0 and index == 1 and "-" or "") .. value
    end
    function quests.format_number(number, format)
        if type(number) ~= "number" or type(format) ~= "string" then return nil end
        local kind = string.sub(format, 1, 1)
        if format ~= "" and (string.contains(format, ";") or string.contains(format, "#") or
            kind == "0" or kind == "." or kind == "'" or kind == '"' or
            (not string.contains("fFnNeEXgGrRcCpP", kind) and string.contains(format, "0"))) then
            return quests.custom_sections(number, format)
        end
        local precision = 0
        if #format > 3 then return nil end
        for i = 2, #format do
            local digit = string.byte(format, i) - 48
            if digit < 0 or digit > 9 then return nil end
            precision = precision * 10 + digit
        end
        if kind == "X" then
            local value = math.tointeger(math.modf(number) % 4294967296)
            if not value then return nil end
            local hex = string.format("%X", value)
            return string.rep("0", math.max(0, precision - #hex)) .. hex
        end
        local code = string.upper(kind)
        if format == "" or code == "G" or code == "R" then
            local digits = precision
            if format == "" or digits == 0 or code == "R" then digits = 15 end
            local spec = kind == "g" or kind == "r"
            local result = string.format("%." .. digits .. (spec and "g" or "G"), number)
            if code == "R" and tonumber(result) ~= number then
                result = string.format(spec and "%.17g" or "%.17G", number)
            end
            return result
        end
        if code ~= "F" and code ~= "N" and code ~= "E" and code ~= "C" and code ~= "P" then return nil end
        if #format == 1 then precision = code == "E" and 6 or 2 end
        if code == "E" then
            local result = string.format("%." .. precision .. kind, number)
            local pos = string.findplain(result, kind)
            if pos and #result - pos == 3 then return string.sub(result, 1, pos + 1) .. "0" .. string.sub(result, pos + 2) end
            return result
        end
        if code == "P" then number = number * 100 end
        local result = string.format("%." .. precision .. "f", number)
        if code == "N" or code == "C" or code == "P" then
            local last = (string.findplain(result, ".") or (#result + 1)) - 1
            local first = string.sub(result, 1, 1) == "-" and 2 or 1
            for i = last - 2, first + 1, -3 do
                result = string.sub(result, 1, i - 1) .. "," .. string.sub(result, i)
            end
        end
        if code == "P" then return result .. "%" end
        if code == "C" then
            if string.sub(result, 1, 1) == "-" then return "($" .. string.sub(result, 2) .. ")" end
            return "$" .. result
        end
        return result
    end
    quests.self_property_fields = { int_properties = "char_ints", float_properties = "char_doubles",
        bool_properties = "char_bools", string_properties = "char_strings" }
    quests.property_fields = {
        wobjectgetintprop = "int_properties", wobjectgetdoubleprop = "float_properties",
        wobjectgetboolprop = "bool_properties", wobjectgetstringprop = "string_properties"
    }
    local object_queries = {
        wobjectlastidtime = function(object, snapshot)
            return quests.last_id_time(target_record(object, snapshot), snapshot)
        end,
        actiontryuseitem = function(object, snapshot)
            if snapshot.inventory_busy == nil then chat_line("Item use requires the updated Unreal client") return end
            if not ilt_commands.inventory_action then
                ilt_commands.queue_inventory({ action = "use_item", item = object.id })
            end
            return 0
        end,
        actiontrydrop = function(object, snapshot)
            if snapshot.inventory_busy == nil then chat_line("Dropping items requires the updated Unreal client") return end
            if snapshot.inventory_busy or ilt_commands.inventory_action then return 0 end
            ilt_commands.queue_inventory({ action = "drop_item", item = object.id })
            return 1
        end,
        actiontryselect = function(object)
            if object.id ~= 0 then ilt_commands.queue_selection(object.id) end
            return 0
        end,
        wobjectgetphysicscoordinates = function(object, snapshot)
            return quests.physics_coordinates(quests.object_position(object, snapshot))
        end,
        wobjectrequestdata = function(object)
            if object.id == 0 then return 0 end
            for _, id in ipairs(quests.identify_queue) do
                if id == object.id then return 1 end
            end
            if #quests.identify_queue >= 512 then chat_line("Appraisal queue is full") return 0 end
            quests.identify_queue[#quests.identify_queue + 1] = object.id
            return 1
        end,
        wobjectisvalid = function(object, snapshot)
            if not snapshot.physics_object_ids then chat_line("Object validity requires the updated Unreal client") return end
            return snapshot.physics_object_ids[tostring(math.floor(object.id) % 4294967296)] and 1 or 0
        end,
        wobjecthasdata = function(object, snapshot)
            local id = object.id
            local row = snapshot.selection
            if not row or row.id ~= id then row = ilt_commands.tracked_target(snapshot, id) end
            if row and row.identified ~= nil then return row.identified and 1 or 0 end
            for _, field in ipairs({ "inventory", "contents", "objects" }) do
                for _, item in ipairs(snapshot[field] or {}) do
                    if item.id == id and item.identified ~= nil then return item.identified and 1 or 0 end
                end
            end
            return 0
        end,
        wobjectgetisdooropen = function(object, snapshot)
            for _, row in ipairs(snapshot.route_objects or {}) do
                if row.id == object.id then return row.door_open and 1 or 0 end
            end
            return 0
        end,
        wobjectgethealth = function(o, s) return object_vital(o, s, "health", true) end,
        wobjectgethealthvalue = function(o, s) return object_vital(o, s, "health") end,
        wobjectgetstaminavalue = function(o, s) return object_vital(o, s, "stamina") end,
        wobjectgetmanavalue = function(o, s) return object_vital(o, s, "mana") end,
        getobjectinternaltype = function(value)
            local kind = type(value)
            if kind == "number" then return 1 end
            if kind == "string" then return 3 end
            return kind == "table" and 7 or 0
        end,
        wobjectgetobjectclass = function(object, snapshot)
            if object.id == snapshot.player then return 24 end
            local row = target_record(object, snapshot)
            return row and row.object_class or 0
        end,
        wobjectgettemplatetype = function(object, snapshot)
            local row = target_record(object, snapshot)
            if row and row.wcid then return row.wcid end
            return object.id == snapshot.player and 1 or 0
        end,
        hascorpsebeenopenedbyme = function(object, snapshot)
            if not snapshot.corpse_history then chat_line("Corpse history requires the updated Unreal client") return end
            return snapshot.corpse_history[tostring(math.floor(object.id))] and 1 or 0
        end,
        wobjectgetid = function(object) return object.id end,
        wobjectgetname = function(object, snapshot)
            if object.id == snapshot.player then return snapshot.character_name or "" end
            local row = target_record(object, snapshot)
            return row and row.name or ""
        end
    }
    for name, field in pairs({ wobjectgetspellids = "inherent_spell_ids", wobjectgetactivespellids = "active_spell_ids" }) do
        object_queries[name] = function(object, snapshot)
            local row = snapshot.selection
            if not row or row.id ~= object.id then row = ilt_commands.tracked_target(snapshot, object.id) end
            if not row or (row[field] == nil and row.identified ~= false) then
                for _, group in ipairs({ "inventory", "contents", "objects" }) do
                    for _, candidate in ipairs(snapshot[group] or {}) do
                        if candidate.id == object.id and (candidate[field] or candidate.identified == false) then
                            row = candidate
                            break
                        end
                    end
                    if row and (row[field] or row.identified == false) then break end
                end
            end
            local items = {}
            for _, id in ipairs(row and row.identified ~= false and row[field] or {}) do items[#items + 1] = id end
            return { items = items }
        end
    end
    function object_queries.getheadingto(object, snapshot)
        local start = quests.physics_coordinates(snapshot.position)
        local target = object_queries.wobjectgetphysicscoordinates(object, snapshot)
        if start == 0 or target == 0 then return 0 end
        local angle = math.atan(target.ns - start.ns, target.ew - start.ew)
        return (450 - math.deg(angle)) % 360
    end
    local function valid_pattern(pattern)
        if type(pattern) ~= "string" then chat_line("Expected a name regex") return false end
        if not tryregextest then chat_line("Name regex searches require the updated Unreal client") return false end
        if tryregextest("", pattern) == nil then chat_line("Invalid regex or regex work limit reached") return false end
        return true
    end
    quests.nearest_field = { wobjectfindnearestbytemplatetype = "wcid", wobjectfindnearestbyobjectclass = "object_class" }
    local combined_query = { wobjectfindallbynamerx = "name", wobjectfindallbycontainer = "container", wobjectfindallbytemplatetype = "wcid", wobjectfindallbyobjectclass = "object_class" }
    local nearest_by_name = "wobjectfindnearestbynameandobjectclass"
    local regex_scope = { [nearest_by_name] = "objects", wobjectfindininventorybynamerx = "inventory", wobjectfindallinventorybynamerx = "inventory", wobjectfindalllandscapebynamerx = "objects" }
    local inventory_query = { wobjectfindalllandscapebyobjectclass = "object_class", wobjectfindalllandscapebytemplatetype = "wcid", wobjectfindininventorybyname = "name", wobjectfindininventorybytemplatetype = "wcid",
        wobjectfindallinventorybyobjectclass = "object_class", wobjectfindallinventorybytemplatetype = "wcid",
        getitemcountininventorybynamerx = "name", getitemcountininventorybyname = "name", getinventorycountbytemplatetype = "wcid" }
    local container_fields = {
        getfreeitemslots = { player = "main_pack_slots", pack = "free" },
        getcontaineritemcount = { player = "main_pack_item_count", pack = "item_count" },
        getfreecontainerslots = { player = "free_container_slots", pack = "free_container_slots" }
    }
    local list_functions = {
        listcount = function(list) return #list.items end,
        listclear = function(list)
            list.items = {}
            return list
        end,
        listcopy = function(list)
            local items = {}
            for i, item in ipairs(list.items) do items[i] = item end
            return { items = items }
        end,
        listreverse = function(list)
            local items = {}
            for i = #list.items, 1, -1 do items[#items + 1] = list.items[i] end
            return { items = items }
        end
    }
    local list_binary = { listreduce = true, listmap = true, listfilter = true, listsort = true, listpop = true, listadd = true, listgetitem = true, listremoveat = true, listremove = true,
        listcontains = true, listindexof = true, listlastindexof = true }

    local function can_insert(list, value)
        if type(value) ~= "table" or not (value.items or value.entries) then return true end
        local pending, seen = { value }, { [value] = true }
        while #pending > 0 do
            local child = table.remove(pending)
            if child == list then
                chat_line("A list cannot contain itself")
                return false
            end
            for _, item in pairs(child.items or child.entries) do
                if type(item) == "table" and (item.items or item.entries) and not seen[item] then
                    pending[#pending + 1] = item
                    seen[item] = true
                end
            end
        end
        return true
    end
    quests.dict_arity = { dictcreate = 0, dictgetitem = 2, dictadditem = 3, dicthaskey = 2,
        dictremovekey = 2, dictkeys = 1, dictvalues = 1, dictsize = 1, dictclear = 1, dictcopy = 1 }
    function quests.dictionary(name, args)
        if name == "dictcreate" then
            if #args % 2 ~= 0 then chat_line("Expected dictionary key/value pairs") return end
            local dict = { keys = {}, entries = {} }
            for i = 1, #args, 2 do
                local key = args[i]
                if type(key) ~= "string" or dict.entries[key] ~= nil then chat_line("Expected a unique string key") return end
                dict.keys[#dict.keys + 1], dict.entries[key] = key, args[i + 1]
            end
            return dict
        end
        local dict, key = args[1], args[2]
        if #args ~= quests.dict_arity[name] or type(dict) ~= "table" or not dict.entries then
            chat_line("Invalid dictionary arguments") return
        end
        if #args > 1 then
            if type(key) ~= "string" then chat_line("Dictionary keys must be strings") return end
            local old = dict.entries[key]
            if name == "dictgetitem" then
                if old == nil then chat_line("Dictionary key not found: " .. key) end
                return old
            end
            if name == "dictadditem" then
                if not can_insert(dict, args[3]) then return end
                if old == nil then dict.keys[#dict.keys + 1] = key end
                dict.entries[key] = args[3]
            elseif name == "dictremovekey" and old ~= nil then
                for i, k in ipairs(dict.keys) do if k == key then table.remove(dict.keys, i) break end end
                dict.entries[key] = nil
            end
            return old ~= nil and 1 or 0
        end
        if name == "dictclear" then dict.keys, dict.entries = {}, {} return dict end
        if name == "dictsize" then return #dict.keys end
        local items, entries = {}, {}
        for i, k in ipairs(dict.keys) do
            items[i] = k
            if name == "dictvalues" then items[i] = dict.entries[k]
            elseif name == "dictcopy" then entries[k] = dict.entries[k] end
        end
        if name == "dictcopy" then return { keys = items, entries = entries } end
        return { items = items }
    end
    local function list_operation(name, list, value)
        local items = list.items
        if name == "listadd" then
            if not can_insert(list, value) then return end
            items[#items + 1] = value
            return list
        end
        if name == "listgetitem" or name == "listremoveat" or name == "listpop" then
            if type(value) ~= "number" then chat_line("Expected a numeric list index") return end
            if name == "listpop" and value == -1 then value = #items - 1 end
            if value ~= value or value <= -1 or value > #items - 1 then chat_line("List index out of range") return end
            local slot = math.max(0, math.floor(value)) + 1
            if name == "listgetitem" then return items[slot] end
            if name == "listpop" then return table.remove(items, slot) end
            table.remove(items, slot)
            return list
        end
        local found = nil
        for i, item in ipairs(items) do
            if item == value or (type(item) == "table" and item.id ~= nil and type(value) == "table" and item.id == value.id) then
                found = i
                if name ~= "listlastindexof" then break end
            end
        end
        if name == "listcontains" then return found and 1 or 0 end
        if name == "listremove" then
            if found then table.remove(items, found) end
            return list
        end
        if found then return found - 1 end
        -- Retail subtracts the reversed IndexOf result (-1) from Count - 1.
        return name == "listlastindexof" and #items or -1
    end

    local function truthy(value)
        return value ~= 0 and value ~= ""
    end
    local function elapsed(watch)
        return watch.elapsed + (watch.started and game.now - watch.started or 0)
    end
    local function watch_text(watch)
        return "Running:" .. (watch.started and "True" or "False") .. " Elapsed:(" .. tostring(elapsed(watch)) .. ")"
    end
    local watch_functions = {
        stopwatchstart = function(w) w.started = w.started or game.now return w end,
        stopwatchstop = function(w) w.elapsed, w.started = elapsed(w), nil return w end,
        stopwatchelapsedseconds = elapsed
    }
    function quests.display_value(value, snapshot)
        local visiting = {}
        local function display(item)
            if type(item) == "number" then return snapshot and numeric.cstr(item) or tostring(math.tointeger(item) or item) end
            if type(item) ~= "table" then return tostring(item) end
            if item.meta_view then return item.meta_view.."::"..item.meta_control end
            if item.ns ~= nil then return quests.coord_text(item) end
            if item.elapsed ~= nil then return watch_text(item) end
            if visiting[item] then return "[...]" end
            if item.entries then
                local parts = {}
                visiting[item] = true
                for i, key in ipairs(item.keys) do parts[i] = key .. "=>" .. display(item.entries[key]) end
                visiting[item] = nil
                return "[" .. table.concat(parts, ",") .. "]"
            end
            if not item.items then
                if not snapshot or not item.id then return tostring(item.id) end
                local record = target_record(item, snapshot)
                local name = item.id == snapshot.player and snapshot.character_name or (record and record.name)
                local id = string.format("0x%08X", item.id)
                return name and id .. ": " .. name or id .. " (Invalid)"
            end
            local parts = {}
            visiting[item] = true
            for i, child in ipairs(item.items) do parts[i] = display(child) end
            visiting[item] = nil
            return "[" .. table.concat(parts, snapshot and "," or ", ") .. "]"
        end
        return display(value)
    end
    local truth_functions = {
        istrue = function(value) return truthy(value) and 1 or 0 end,
        isfalse = function(value) return value == 0 and 1 or 0 end
    }
    local variable_functions = { getvar = true, setvar = true, testvar = true, touchvar = true, clearvar = true }
    local persistent_ops = { getpvar = "getvar", setpvar = "setvar", testpvar = "testvar", touchpvar = "touchvar", clearpvar = "clearvar" }
    local global_ops = { getgvar="getvar", setgvar="setvar", testgvar="testvar", touchgvar="touchvar", cleargvar="clearvar" }
    for name in pairs(global_ops) do variable_functions[name]=true end
    for name in pairs(persistent_ops) do variable_functions[name] = true end
    local function assign_var(vars, key, value, persistent)
        if persistent=="global" and type(value)=="table" and (value.items or value.entries) then
            return ilt_commands.gvars.change("set",key,value)
        end
        if persistent and type(value) == "table" and value.ns ~= nil then
            for _, n in ipairs({ "ns", "ew", "z" }) do
                local v = value[n]
                if type(v) ~= "number" or v-v ~= 0 then chat_line("Invalid coordinate") return false end
            end
            value = { ns = value.ns, ew = value.ew, z = value.z }
        elseif persistent and (type(value) == "table" or (type(value) == "number" and value - value ~= 0)) then
            chat_line("Persistent variables accept text, finite numbers and coordinates")
            return false
        end
        if persistent=="global" then return ilt_commands.gvars.change("set",key,value) end
        vars[key] = value
        if persistent then data_changed() end
        return true
    end
    -- These names address the current UCM meta's registered VVS views.
    local view_query={uiviewexists=true,uiviewvisible=true}
    local view_control={uigetcontrol=true,uisetlabel=true,uisetvisible=true}
    local function takes_argument(name)
        if view_query[name] or view_control[name] then return true end
        if name == "getdatetimeutc" or name == "getdatetimelocal" then return false end
        return name == "setmotion" or name == "actiontrycastbyid" or name == "actiontrycastbyidontarget" or name == "statushudcolored" or name == "vtsetsetting" or name == "actiontryapplyitem" or name == "actiontrygiveitem" or name == "actiontrymove" or name == "actiontrysplit" or (name ~= "dictcreate" and quests.dict_arity[name]) or quests.coord_field[name] or expiration[name] or regex_scope[name] or quests.nearest_field[name] or combined_query[name] or name == "wobjectfindbyid" or watch_functions[name] or variable_functions[name] or truth_functions[name] or name == "chatboxpaste" or name == "tostring" or name == "ifthen" or name == "iif" or name == "listfromrange" or name == "randint" or quests.property_fields[name] or name == "enlightenmentmaterials" or name == "atan2" or name == "cstrf" or name == "getregexmatch" or name == "delayexec" or name == "uboptset" or name == "listinsert" or list_binary[name] or list_functions[name] or inventory_query[name] or object_queries[name] or name == "getisspellknown" or name == "getcancastspell_hunt" or name == "getcancastspell_buff" or numeric[name] or text_functions[name] or vital_prefix[name] or attribute_field[name] or skill_field[name] or member_field[name] or quality_map[name] or quest_query[name]
    end
    -- The right operand of a logical operator ends before the next logical
    -- operator at the same depth, or at its enclosing expression delimiter.
    function quests.skip_logical_operand(expression, pos)
        local start, closers, quoted = pos, {}, false
        while pos <= #expression do
            local c = string.sub(expression,pos,pos)
            if quoted then
                if c == string.char(92) then pos = pos + 1
                elseif c == "`" then quoted = false end
            elseif c == "`" then quoted = true
            elseif c == "(" or c == "[" or c == "{" then
                closers[#closers+1] = c == "(" and ")" or c == "[" and "]" or "}"
            elseif c == ")" or c == "]" or c == "}" then
                if #closers == 0 then break end
                if closers[#closers] ~= c then chat_line("Unexpected closing delimiter") return end
                closers[#closers] = nil
            elseif #closers == 0 and (c == "," or c == ";" or
                ((c == "&" or c == "|") and string.sub(expression,pos+1,pos+1) == c)) then break end
            pos = pos + 1
        end
        if quoted or #closers > 0 then chat_line("Missing closing delimiter") return end
        if trim(string.sub(expression,start,pos-1)) == "" then chat_line("Expected an expression operand") return end
        return pos
    end
    quests.eval = function(expression, snapshot, depth_level)
        if depth_level > 32 then chat_line("Expression nesting limit reached") return end
        local values, operators, first_arguments = {}, {}, {}
        local function reduce()
            local top = #values
            local op = operators[#operators]
            if op == "&&" then
                values[top-1] = truthy(values[top]) and values[top] or 0
            elseif op == "||" then
                values[top-1] = values[top]
            elseif op == "assign_session" or op == "assign_persistent" or op == "assign_global" then
                local persistent = op == "assign_global" and "global" or op == "assign_persistent"
                quests.variables = quests.variables or {}
                local vars = persistent == "global" and ilt_commands.gvars.values or persistent and data_get("pvars") or quests.variables
                if not assign_var(vars, tostring(values[top - 1]), values[top], persistent) then return false end
                values[top - 1] = values[top]
            else
                values[top - 1] = apply(op, values[top - 1], values[top])
            end
            operators[#operators], values[top] = nil, nil
            if values[top - 1] == nil then chat_line("Operator requires numeric operands") return false end
            return true
        end
        local pos, need_value = 1, true
        while true do
            if not need_value then
                while operators[#operators] == "$" or operators[#operators] == "@" or operators[#operators] == "global_prefix" do
                    local prefix = operators[#operators]
                    while pos <= #expression and trim(string.sub(expression, pos, pos)) == "" do pos = pos + 1 end
                    local outer = operators[#operators - 1]
                    if outer ~= "$" and outer ~= "@" and outer ~= "global_prefix" and string.sub(expression, pos, pos) == "=" and string.sub(expression, pos + 1, pos + 1) ~= "=" then
                        operators[#operators] = prefix == "global_prefix" and "assign_global" or prefix == "@" and "assign_persistent" or "assign_session"
                        pos, need_value = pos + 1, true
                        break
                    end
                    if prefix == "global_prefix" and not ilt_commands.gvars.available() then return end
                    local vars = prefix == "global_prefix" and ilt_commands.gvars.values or prefix == "@" and data_get("pvars") or quests.variables or {}
                    if prefix=="global_prefix" and ilt_commands.gvars.unreadable(tostring(values[#values])) then return end
                    values[#values] = vars[tostring(values[#values])] or 0
                    operators[#operators] = nil
                end
            end
            if pos > #expression then break end
            local ch = string.sub(expression, pos, pos)
            if trim(ch) == "" then
                pos = pos + 1
            elseif need_value and (ch == "$" or ch == "@" or ch == "&") then
                operators[#operators + 1] = ch == "&" and "global_prefix" or ch
                pos = pos + 1
            elseif need_value and ch == "(" then
                operators[#operators + 1] = ch
                pos = pos + 1
            elseif need_value and ch == "`" then
                local parts, closed = {}, false
                pos = pos + 1
                while pos <= #expression do
                    ch = string.sub(expression, pos, pos)
                    pos = pos + 1
                    if ch == "`" then closed = true break end
                    if ch == string.char(92) then
                        if pos > #expression then break end
                        ch = string.sub(expression, pos, pos)
                        pos = pos + 1
                    end
                    parts[#parts + 1] = ch
                end
                if not closed then chat_line("Missing closing backtick") return end
                values[#values + 1], need_value = table.concat(parts), false
            elseif need_value then
                local start, call, entered_call = pos, nil, false
                if ch == "-" then pos = pos + 1 end
                while pos <= #expression do
                    ch = string.sub(expression, pos, pos)
                    if ch == "[" then
                        call = string.lower(trim(string.sub(expression, start, pos - 1)))
                        if container_fields[call] or call == "getdatetimeutc" or call == "getdatetimelocal" or call == "listcreate" or call == "dictcreate" then
                            local first = pos + 1
                            while first <= #expression and trim(string.sub(expression, first, first)) == "" do first = first + 1 end
                            if string.sub(expression, first, first) ~= "]" then
                                operators[#operators + 1] = call
                                pos, entered_call = first, true
                                break
                            end
                        end
                        if takes_argument(call) then
                            operators[#operators + 1] = call
                            pos = pos + 1
                            break
                        end
                        pos = (string.findplain(expression, "]", pos + 1) or #expression) + 1
                        break
                    end
                    if string.contains("(),];+-*/%<>=!&|^", ch) then break end
                    pos = pos + 1
                end
                if not entered_call and not takes_argument(call) then
                    local value = quests.operand(string.sub(expression, start, pos - 1), snapshot)
                    if value == nil then return end
                    values[#values + 1], need_value = value, false
                end
            elseif ch == ";" then
                while precedence[operators[#operators]] do if not reduce() then return end end
                if #operators ~= 0 then chat_line("Expression separator inside a function or group") return end
                pos = pos + 1
                while pos <= #expression and trim(string.sub(expression, pos, pos)) == "" do pos = pos + 1 end
                if pos <= #expression then
                    values = {}
                    need_value = true
                end
            elseif ch == "," then
                while precedence[operators[#operators]] do if not reduce() then return end end
                local depth = #operators
                if operators[depth] == "statushudcolored" or operators[depth] == "actiontrymove" or operators[depth] == "actiontrysplit" or quests.dict_arity[operators[depth]] or operators[depth] == "listcreate" or operators[depth] == "listinsert" or operators[depth] == "ifthen" or operators[depth] == "iif" then
                    local args = first_arguments[depth] or {}
                    args[#args + 1] = values[#values]
                    first_arguments[depth] = args
                elseif (view_control[operators[depth]] or operators[depth] == "setmotion" or operators[depth] == "vtsetsetting" or operators[depth] == "actiontrycastbyidontarget" or operators[depth] == "actiontryapplyitem" or operators[depth] == "actiontrygiveitem" or operators[depth] == "setvar" or operators[depth] == "setgvar" or operators[depth] == "setpvar" or operators[depth] == "listfromrange" or operators[depth] == "randint" or operators[depth] == "cstrf" or operators[depth] == "getregexmatch" or operators[depth] == "delayexec" or operators[depth] == "uboptset" or quests.property_fields[operators[depth]] or operators[depth] == "enlightenmentmaterials" or operators[depth] == "atan2" or quests.coord_field[operators[depth]] == "distance" or operators[depth] == nearest_by_name or list_binary[operators[depth]]) and first_arguments[depth] == nil then
                    first_arguments[depth] = values[#values]
                else
                    chat_line("Unexpected argument separator")
                    return
                end
                values[#values] = nil
                need_value, pos = true, pos + 1
            elseif ch == ")" or ch == "]" then
                while precedence[operators[#operators]] do if not reduce() then return end end
                local opener = operators[#operators]
                if ch == "]" and not view_query[opener] and not view_control[opener] and opener ~= "setmotion" and opener ~= "vtsetsetting" and opener ~= "actiontrycastbyidontarget" and opener ~= "actiontryapplyitem" and opener ~= "actiontrygiveitem" and opener ~= "actiontrymove" and opener ~= "actiontrysplit" and not quests.dict_arity[opener] and not quests.coord_field[opener] and not variable_functions[opener] and not watch_functions[opener] and opener ~= "cstrf" and opener ~= "getregexmatch" and opener ~= "delayexec" and opener ~= "uboptset" and opener ~= "chatboxpaste" and opener ~= "tostring" and opener ~= "ifthen" and opener ~= "iif" and not truth_functions[opener] and opener ~= "listcreate" and not list_binary[opener] and not list_functions[opener] and combined_query[opener] ~= "name" and opener ~= "wobjectfindallbycontainer" and expiration[opener] ~= "name" and not regex_scope[opener] and not container_fields[opener] and inventory_query[opener] ~= "name" and not object_queries[opener] and not quest_query[opener] and not text_functions[opener] and type(values[#values]) ~= "number" then
                    chat_line("Function requires a numeric argument")
                    return
                end
                if ch == "]" and quests.coord_field[opener] then
                    local c = values[#values]
                    if type(c) ~= "table" or c.ns == nil then chat_line("Expected coordinates") return end
                    local field = quests.coord_field[opener]
                    if field == "distance" then
                        local a = first_arguments[#operators]
                        first_arguments[#operators] = nil
                        if type(a) ~= "table" or a.ns == nil then chat_line("Expected two coordinates") return end
                        local dz = opener == "coordinatedistancewithz" and a.z - c.z or 0
                        values[#values] = 240 * math.sqrt((a.ns-c.ns)^2 + (a.ew-c.ew)^2 + dz^2)
                    else values[#values] = field == "text" and quests.coord_text(c) or c[field] end
                elseif ch == "]" and watch_functions[opener] then
                    local w = values[#values]
                    if type(w) ~= "table" or w.elapsed == nil then chat_line("Expected a stopwatch") return end
                    values[#values] = watch_functions[opener](w)
                elseif ch == "]" and view_query[opener] then
                    if type(values[#values])~="string" then chat_line("Expected a meta view name") return end
                    local view=ilt_commands.meta_ui.view(snapshot,values[#values])
                    values[#values]=view and (opener=="uiviewexists" or view.visible) and 1 or 0
                elseif ch == "]" and view_control[opener] then
                    local depth=#operators
                    local first=first_arguments[depth]
                    if first==nil then chat_line(opener.." expects two arguments") return end
                    if opener=="uigetcontrol" and (type(first)~="string" or type(values[#values])~="string") then
                        chat_line("Expected a meta view name and control name") return
                    end
                    first_arguments[depth]=nil
                    values[#values]=ilt_commands.meta_ui.call(opener,first,values[#values],snapshot)
                elseif ch == "]" and variable_functions[opener] then
                    local depth = #operators
                    local key = values[#values]
                    local global = global_ops[opener]
                    if global and not ilt_commands.gvars.available() then return end
                    local persistent = global and "global" or persistent_ops[opener]
                    local operation = global or persistent or opener
                    if operation == "setvar" then key = first_arguments[depth] end
                    if type(key) ~= "string" then chat_line("Expected a variable name") return end
                    quests.variables = quests.variables or {}
                    local vars = persistent == "global" and ilt_commands.gvars.values or persistent and data_get("pvars") or quests.variables
                    local defined = global and ilt_commands.gvars.defined(key) or vars[key] ~= nil
                    if operation == "setvar" then
                        local value = values[#values]
                        if not assign_var(vars, key, value, persistent) then return end
                    elseif operation == "getvar" then
                        if global and ilt_commands.gvars.unreadable(key) then return end
                        values[#values] = vars[key] or 0
                    else
                        if global and (operation=="clearvar" or operation=="touchvar") then
                            if not ilt_commands.gvars.change(operation=="clearvar" and "remove" or "touch",key) then return end
                        elseif operation == "clearvar" and defined then
                            vars[key] = nil
                            if persistent then data_changed() end
                        end
                        if not global and operation == "touchvar" and not defined then assign_var(vars, key, 0, persistent) end
                        values[#values] = defined and 1 or 0
                    end
                    first_arguments[depth] = nil
                elseif ch == "]" and opener == "chatboxpaste" then
                    local draft=values[#values]
                    if type(draft)~="string" then chat_line("chatboxpaste expects one string") return end
                    local ready=(snapshot.capabilities or {}).chatbox_paste and #ilt_commands.actions==0
                        and #draft<=4096 and not string.contains(draft,"\r") and not string.contains(draft,"\n")
                    if ready then ilt_commands.actions[#ilt_commands.actions+1]={action="chatbox_paste",text=draft} end
                    values[#values]=ready and 1 or 0
                elseif ch == "]" and opener == "tostring" then
                    values[#values] = quests.display_value(values[#values], snapshot)
                elseif ch == "]" and truth_functions[opener] then
                    values[#values] = truth_functions[opener](values[#values])
                elseif ch == "]" and opener == "ifthen" then
                    local depth = #operators
                    local args = first_arguments[depth] or {}
                    args[#args + 1] = values[#values]
                    first_arguments[depth] = nil
                    if #args < 2 or #args > 3 or type(args[2]) ~= "string" or (#args == 3 and type(args[3]) ~= "string") then
                        chat_line("Expected ifthen[condition,trueExpression,optionalFalseExpression]")
                        return
                    end
                    local branch = args[3]
                    if truthy(args[1]) then branch = args[2] end
                    local result = 0
                    if branch then
                        result = quests.eval(branch, snapshot, depth_level + 1)
                        if result == nil then return end
                    end
                    values[#values] = result
                elseif ch == "]" and opener == "statushudcolored" then
                    local depth = #operators
                    local args = first_arguments[depth] or {}
                    local updated = #args == 2 and ilt_commands.status_color(args[1], args[2], values[#values])
                    if not updated then chat_line("Expected statushudcolored[key,value,RGB number]") return end
                    values[#values], first_arguments[depth] = updated, nil
                elseif ch == "]" and opener == "iif" then
                    local depth = #operators
                    local args = first_arguments[depth]
                    if not args or #args ~= 2 then chat_line("Expected iif[condition,truevalue,falsevalue]") return end
                    if truthy(args[1]) then values[#values] = args[2] end
                    first_arguments[depth] = nil
                elseif ch == "]" and opener == "listinsert" then
                    local depth = #operators
                    local args, index = first_arguments[depth], values[#values]
                    if not args or #args ~= 2 or type(args[1]) ~= "table" or not args[1].items then
                        chat_line("Expected listinsert[list,item,index]")
                        return
                    end
                    local list = args[1]
                    if index ~= index or index <= -1 or index > #list.items then chat_line("List index out of range") return end
                    if not can_insert(list, args[2]) then return end
                    table.insert(list.items, math.max(0, math.floor(index)) + 1, args[2])
                    values[#values], first_arguments[depth] = list, nil
                elseif ch == "]" and quests.dict_arity[opener] then
                    local depth = #operators
                    local args = first_arguments[depth] or {}
                    args[#args + 1] = values[#values]
                    first_arguments[depth] = nil
                    local result = quests.dictionary(opener, args)
                    if result == nil then return end
                    values[#values] = result
                elseif ch == "]" and opener == "listcreate" then
                    local depth = #operators
                    local args = first_arguments[depth] or {}
                    args[#args + 1] = values[#values]
                    values[#values] = { items = args }
                    first_arguments[depth] = nil
                elseif ch == "]" and opener == "listfromrange" then
                    local start = first_arguments[#operators]
                    first_arguments[#operators] = nil
                    if type(start) ~= "number" then chat_line("Expected two numeric range bounds") return end
                    local low, high = math.modf(start), math.modf(values[#values])
                    if not (low >= -2147483648 and low <= 2147483647 and high >= -2147483648 and high <= 2147483647) then
                        chat_line("Invalid range bounds") return
                    end
                    local items = {}
                    for n = low, high do
                        if not workavailable() then chat_line("Range exceeds remaining plugin work budget") return end
                        items[#items + 1] = n
                    end
                    values[#values] = { items = items }
                elseif ch == "]" and (opener == "actiontrysplit" or opener == "actiontrymove") then
                    local args = first_arguments[#operators] or {}
                    first_arguments[#operators] = nil
                    args[#args + 1] = values[#values]
                    local function id(v) return type(v) == "table" and v.id or v end
                    local moving = opener == "actiontrymove"
                    if moving then
                        if #args < 2 or #args > 4 or type(id(args[2])) ~= "number" then chat_line("Expected actiontrymove[item,destination,slot?,merge?]") return end
                        args = { args[1], 1, args[2], args[3] or 0, args[4] or 1 }
                    end
                    local item, container = id(args[1]), id(args[3] or snapshot.player)
                    if #args < 2 or #args > 5 or type(item) ~= "number" or type(container) ~= "number"
                        or type(args[2]) ~= "number" or type(args[4] or 0) ~= "number" or type(args[5] or 0) ~= "number" then
                        chat_line("Expected actiontrysplit[item,count,destination?,slot?,merge?]") return
                    end
                    if snapshot.inventory_busy == nil then chat_line("Stack splitting requires the updated Unreal client") return end
                    values[#values] = 0
                    if not snapshot.inventory_busy and not ilt_commands.inventory_action then
                        ilt_commands.queue_inventory({ action = moving and "move_item" or "split_stack", item = item, amount = math.modf(args[2]), container = container,
                            slot = math.modf(args[4] or 0), merge = (args[5] or 0) ~= 0 })
                        values[#values] = 1
                    end
                elseif ch == "]" and (opener=="actiontrycastbyid" or opener=="actiontrycastbyidontarget") then
                    local targeted=opener=="actiontrycastbyidontarget"
                    local value=values[#values]
                    local id=targeted and first_arguments[#operators] or value
                    first_arguments[#operators]=nil
                    if type(id)~="number" then chat_line(opener.." expects a numeric spell ID") return end
                    id=numeric.round(id)
                    local target=targeted and type(value)=="table" and value.id or nil
                    values[#values]=2
                    local known=false
                    for _,n in ipairs(snapshot.known_spells or {}) do if id==n then known=true break end end
                    local spell=known and datspelldata(id)
                    if spell and spell.RetailTargetType~=nil and (snapshot.capabilities or {}).companion_cast then
                        local untargeted=spell.IsUntargetted==1 or spell.RetailTargetType==0
                        if targeted~=untargeted and (not targeted or (target and target~=0 and
                            (target~=snapshot.player or (spell.RetailTargetType & 0x8107)~=0))) and quests.can_cast(id,"hunt",snapshot)==1 then
                            values[#values]=0
                            if snapshot.cast_busy==false and quests.operand("actiontryequipanywand[]",snapshot)==1 then
                                ilt_commands.actions[#ilt_commands.actions+1]={action="cast_spell",spell=id,on_target=targeted,target=target or snapshot.player}
                                values[#values]=1
                            end
                        end
                    end
                elseif ch == "]" and (opener == "actiontryapplyitem" or opener == "actiontrygiveitem") then
                    local item, target = first_arguments[#operators], values[#values]
                    first_arguments[#operators] = nil
                    if type(item) ~= "table" or not item.id or type(target) ~= "table" or not target.id then
                        chat_line("Expected " .. opener .. "[item,target] with two world objects") return
                    end
                    if snapshot.inventory_busy == nil then chat_line(opener .. " requires the updated Unreal client") return end
                    values[#values] = 0
                    local apply = opener == "actiontryapplyitem"
                    local row = target_record(item, snapshot)
                    local wrong_mode = apply and row and row.object_class == 20 and snapshot.combat_mode ~= 8
                    if not wrong_mode and not snapshot.inventory_busy and not ilt_commands.inventory_action then
                        ilt_commands.queue_inventory({ action = apply and "apply_item" or "give_item", item = item.id, target = target.id })
                        values[#values] = 1
                    end
                elseif ch == "]" and opener == "setmotion" then
                    local depth=#operators
                    values[#values]=ilt_commands.motion("setmotion",first_arguments[depth],values[#values],snapshot)
                    first_arguments[depth]=nil
                elseif ch == "]" and opener == "vtsetsetting" then
                    local name, value = first_arguments[#operators], tonumber(values[#values])
                    first_arguments[#operators] = nil
                    if not ucmoptionvalue then chat_line("VT settings require the updated Unreal client") return end
                    local option
                    if type(name) == "string" then
                        if value then option = ucmoptionvalue(name, value)
                        elseif type(values[#values]) == "string" and ucmtextoptionvalue then
                            option = ucmtextoptionvalue(name, values[#values])
                        end
                    end
                    values[#values] = 0
                    if option then
                        table.insert(ilt_commands.actions, { action = "command", text = "/acueucm opt set " .. name .. " " .. option })
                        values[#values] = 1
                    end
                elseif ch == "]" and opener == "randint" then
                    local depth = #operators
                    local low = first_arguments[depth]
                    if type(low) ~= "number" then chat_line("Expected randint[min,max] with two numbers") return end
                    first_arguments[depth] = nil
                    local high = numeric.round(values[#values])
                    low = numeric.round(low)
                    if not (low >= -2147483648 and low <= high and high <= 2147483647) then
                        chat_line("Invalid randint bounds") return
                    end
                    values[#values] = low == high and low or math.random(low, high - 1)
                elseif ch == "]" and opener == "cstrf" then
                    local result = quests.format_number(first_arguments[#operators], values[#values])
                    first_arguments[#operators] = nil
                    if not result then chat_line("Expected cstrf[number,format] with a supported numeric format") return end
                    values[#values] = result
                elseif ch == "]" and opener == "getregexmatch" then
                    local depth = #operators
                    local text, pattern = first_arguments[depth], values[#values]
                    first_arguments[depth] = nil
                    if type(text) ~= "string" or type(pattern) ~= "string" then chat_line("Expected getregexmatch[text,pattern]") return end
                    if not tryregexmatchtext then chat_line("Regex extraction requires the updated Unreal client") return end
                    local match = tryregexmatchtext(text, pattern)
                    if match == nil then chat_line("Invalid regex or regex work limit reached") return end
                    values[#values] = match or 0
                elseif ch == "]" and opener == "delayexec" then
                    local depth = #operators
                    local id = quests.schedule(first_arguments[depth], values[#values])
                    if not id then return end
                    values[#values], first_arguments[depth] = id, nil
                elseif ch == "]" and opener == "uboptset" then
                    local key = first_arguments[#operators]
                    first_arguments[#operators] = nil
                    local entry = type(key) == "string" and settings.by_name[string.lower(key)]
                    local v = values[#values]
                    local err
                    if not entry then err = "Invalid option"
                    elseif entry.type == "list" or entry.type == "complex_list" then
                        if type(v) == "table" and v.items then v = deep_copy(v.items)
                        else err = "Expected a list" end
                    elseif type(v) == "table" then err = "Expected a scalar"
                    elseif entry.type ~= "string" then v, err = settings_parse(entry, v)
                    else v = tostring(v) end
                    if err then chat_line(err) else settings_put(entry, v) end
                    values[#values] = err and 0 or 1
                elseif ch == "]" and quests.property_fields[opener] then
                    local object = first_arguments[#operators]
                    first_arguments[#operators] = nil
                    if type(object) ~= "table" or object.id == nil then chat_line("Expected a world object") return end
                    local field = quests.property_fields[opener]
                    local id = tostring(numeric.round(values[#values]))
                    local value
                    if object.id == snapshot.player then
                        local self_field = quests.self_property_fields[field]
                        value = (snapshot[self_field] or {})[id]
                        if value == nil and field == "string_properties" and id == "1" then value = snapshot.character_name end
                    end
                    local function read_row(row)
                        if not row or row.id ~= object.id then return nil end
                        local entry = (row[field] or {})[id]
                        if entry ~= nil then return entry end
                        if field == "int_properties" and id == "218103808" then return row.wcid end
                        if field == "string_properties" and id == "1" then return row.name end
                    end
                    if value == nil then value = read_row(snapshot.selection) end
                    if value == nil then value = read_row(ilt_commands.tracked_target(snapshot, object.id)) end
                    if value == nil then
                        for _, group in ipairs({ "inventory", "contents", "objects" }) do
                            for _, item in ipairs(snapshot[group] or {}) do
                                value = read_row(item)
                                if value ~= nil then break end
                            end
                            if value ~= nil then break end
                        end
                    end
                    if value == nil and object.id == snapshot.player and field == "int_properties" and id == "218103808" then value = 1 end
                    if field == "bool_properties" then value = (value == true or (tonumber(value) or 0) ~= 0) and 1 or 0 end
                    values[#values] = value or (field == "string_properties" and "" or 0)
                elseif ch == "]" and opener == "enlightenmentmaterials" then
                    local current = first_arguments[#operators]
                    if type(current) ~= "number" then chat_line("Expected enlightenmentmaterials[current,target]") return end
                    first_arguments[#operators] = nil
                    local first = math.max(6, math.modf(current) + 1)
                    local target = math.modf(values[#values])
                    local last = math.min(150, target)
                    local tokens = 0
                    if first <= last then
                        local low, high = enl_level_cost(first), enl_level_cost(last)
                        tokens = (low + high) * (last - first + 1) // 2
                    end
                    values[#values] = tokens
                elseif ch == "]" and opener == "atan2" then
                    local depth = #operators
                    local y = first_arguments[depth]
                    if type(y) ~= "number" then chat_line("Expected atan2[y,x] with two numbers") return end
                    values[#values] = math.atan(y, values[#values])
                    first_arguments[depth] = nil
                elseif ch == "]" and list_binary[opener] then
                    local depth = #operators
                    local list = first_arguments[depth]
                    local argument = values[#values]
                    if opener == "listsort" and list == nil then list, argument = argument, "" end
                    if opener == "listpop" and list == nil then list, argument = argument, -1 end
                    if type(list) ~= "table" or not list.items then chat_line("Expected a list as the first argument") return end
                    local result
                    if opener == "listmap" or opener == "listfilter" or opener == "listreduce" then
                        if type(argument) ~= "string" then chat_line("Expected a list expression") return end
                        quests.variables = quests.variables or {}
                        local vars = quests.variables
                        local zero, one, two = vars["0"], vars["1"], vars["2"]
                        result = opener == "listreduce" and 0 or { items = {} }
                        for i, item in ipairs(list_functions.listcopy(list).items) do
                            if not workavailable() then chat_line("List exceeds remaining work budget") return end
                            vars["0"], vars["1"] = i - 1, item
                            if opener == "listreduce" then vars["2"] = result end
                            local value = quests.eval(argument, snapshot, depth_level + 1)
                            vars = quests.variables
                            if value == nil or opener ~= "listfilter" or truthy(value) then
                                vars["0"], vars["1"], vars["2"] = zero, one, two
                                if value == nil then return end
                                if opener == "listreduce" then result = value
                                else result.items[#result.items + 1] = opener == "listfilter" and item or value end
                            end
                        end
                    elseif opener == "listsort" then
                        if type(argument) ~= "string" then chat_line("Expected a sort expression") return end
                        result = list_functions.listcopy(list)
                        local items, buffer = result.items, {}
                        local width = 1
                        while width < #items do
                            for left = 1, #items, width * 2 do
                                local middle = math.min(left + width, #items + 1)
                                local last = math.min(left + width * 2 - 1, #items)
                                local a, b = left, middle
                                for slot = left, last do
                                    if not workavailable() then chat_line("Sort exceeds remaining plugin work budget") return end
                                    local take_left = b > last
                                    if a < middle and b <= last then
                                        if argument == "" then
                                            local kind = type(items[a])
                                            if kind ~= type(items[b]) or (kind ~= "number" and kind ~= "string") then
                                                chat_line("Expected comparable list items") return
                                            end
                                            take_left = items[a] <= items[b]
                                        else
                                            quests.variables = quests.variables or {}
                                            quests.variables["1"], quests.variables["2"] = items[a], items[b]
                                            local order = quests.eval(argument, snapshot, depth_level + 1)
                                            if order == nil then return end
                                            if type(order) ~= "number" then chat_line("Expected numeric sort result") return end
                                            take_left = numeric.round(order) <= 0
                                        end
                                    end
                                    if take_left then buffer[slot], a = items[a], a + 1
                                    else buffer[slot], b = items[b], b + 1 end
                                end
                            end
                            items, buffer = buffer, items
                            width = width * 2
                        end
                        result.items = items
                    else result = list_operation(opener, list, argument) end
                    if result == nil then return end
                    values[#values] = result
                    first_arguments[depth] = nil
                elseif ch == "]" and list_functions[opener] then
                    local list = values[#values]
                    if type(list) ~= "table" or not list.items then chat_line("Expected a list") return end
                    values[#values] = list_functions[opener](list)
                elseif ch == "]" and quests.nearest_field[opener] then
                    local field, wanted = quests.nearest_field[opener], numeric.round(values[#values])
                    values[#values] = 0
                    for _, item in ipairs(snapshot.objects or {}) do
                        if item[field] == wanted and item.id and item.id ~= 0 and item.id ~= snapshot.player then
                            values[#values] = { id = item.id, item = item }
                            break
                        end
                    end
                elseif ch == "]" and opener == "wobjectfindbyid" then
                    local id = numeric.round(values[#values])
                    local object = { id = id }
                    local row = target_record(object, snapshot)
                    if id ~= 0 and (id == snapshot.player or id == snapshot.selected or row) then
                        values[#values] = object
                    else
                        values[#values] = 0
                        for _, field in ipairs({ "inventory", "objects", "packs", "contents" }) do
                            for _, item in ipairs(snapshot[field] or {}) do
                                if item.id == id and id ~= 0 then
                                    object.item = item
                                    values[#values] = object
                                    break
                                end
                            end
                            if object.item then break end
                        end
                    end
                elseif ch == "]" and combined_query[opener] then
                    local field = combined_query[opener]
                    local needle = values[#values]
                    if field == "container" and type(needle) == "table" then needle = needle.id end
                    if field == "name" then
                        if not valid_pattern(needle) then return end
                    elseif type(needle) ~= "number" then chat_line("Expected a numeric query or container object") return
                    else needle = numeric.round(needle) end
                    local failed = false
                    local items, seen = {}, {}
                    local function collect(item)
                        if failed or not item or not item.id or item.id == 0 or seen[item.id] then return end
                        local matched = item[field] == needle
                        if field == "name" then
                            matched = tryregextest(item.name or "", needle)
                            if matched == nil then failed = true return end
                        end
                        if matched then
                            seen[item.id] = true
                            items[#items + 1] = { id = item.id, item = item }
                        end
                    end
                    for _, field in ipairs({ "inventory", "objects", "packs", "contents" }) do
                        for _, item in ipairs(snapshot[field] or {}) do collect(item) end
                    end
                    collect(snapshot.selection)
                    for _, item in pairs(snapshot.tracked_targets or {}) do collect(item) end
                    if snapshot.player then collect({ id = snapshot.player, wcid = 1, object_class = 24, name = snapshot.character_name }) end
                    if failed then chat_line("Regex work limit reached") return end
                    values[#values] = { items = items }
                elseif ch == "]" and regex_scope[opener] then
                    local pattern = values[#values]
                    if not valid_pattern(pattern) then return end
                    local class
                    if opener == nearest_by_name then
                        class = first_arguments[#operators]
                        first_arguments[#operators] = nil
                        if type(class) ~= "number" then chat_line("Expected object class and name regex") return end
                        class = numeric.round(class)
                    end
                    local first = class ~= nil or opener == "wobjectfindininventorybynamerx"
                    local items = {}
                    values[#values] = first and 0 or { items = items }
                    for _, item in ipairs(snapshot[regex_scope[opener]] or {}) do
                        if item.id and item.id ~= 0 and (not class or (item.object_class == class and item.id ~= snapshot.player)) then
                            local matched = tryregextest(item.name or "", pattern)
                            if matched == nil then chat_line("Regex work limit reached") return end
                            if matched then
                                local object = { id = item.id, item = item }
                                if first then values[#values] = object break end
                                items[#items + 1] = object
                            end
                        end
                    end
                elseif ch == "]" and inventory_query[opener] then
                    local field, needle = inventory_query[opener], values[#values]
                    local regex_count = opener == "getitemcountininventorybynamerx"
                    local counting = regex_count or opener == "getitemcountininventorybyname" or opener == "getinventorycountbytemplatetype"
                    if field == "name" then
                        if type(needle) ~= "string" then chat_line("Expected an inventory item name") return end
                        if regex_count then
                            needle = "(?i)" .. needle
                            if not valid_pattern(needle) then return end
                        elseif counting then needle = string.lower(needle) end
                    elseif not counting then needle = numeric.round(needle) end
                    local landscape = opener == "wobjectfindalllandscapebytemplatetype" or opener == "wobjectfindalllandscapebyobjectclass"
                    local all = landscape or opener == "wobjectfindallinventorybyobjectclass" or opener == "wobjectfindallinventorybytemplatetype"
                    local matches = all and {} or nil
                    values[#values] = matches and { items = matches } or 0
                    for _, item in ipairs(snapshot[landscape and "objects" or "inventory"] or {}) do
                        local candidate = item[field]
                        local matched
                        if regex_count then
                            matched = tryregextest(candidate or "", needle)
                            if matched == nil then chat_line("Regex work limit reached") return end
                        else
                            if counting and field == "name" and candidate then candidate = string.lower(candidate) end
                            matched = candidate == needle
                        end
                        if matched then
                            if matches then
                                if item.id and item.id ~= 0 then matches[#matches + 1] = { id = item.id, item = item } end
                            elseif counting then
                                local quantity = (item.max_stack or 0) > 1 and math.max(1, item.count or 1) or 1
                                values[#values] = values[#values] + quantity
                            else
                                values[#values] = { id = item.id, item = item }
                                break
                            end
                        end
                    end
                elseif ch == "]" and object_queries[opener] then
                    local value = values[#values]
                    if opener == "actiontrydrop" and type(value) == "number" then value = { id = value } end
                    if opener ~= "getobjectinternaltype" and (type(value) ~= "table" or value.id == nil) then
                        chat_line("Expected a world object")
                        return
                    end
                    values[#values] = object_queries[opener](value, snapshot)
                elseif ch == "]" and container_fields[opener] then
                    local object = values[#values]
                    if type(object) ~= "table" or object.id == nil then chat_line("Expected a container object") return end
                    local fields = container_fields[opener]
                    local result = -1
                    if object.id ~= 0 and object.id == snapshot.player then
                        result = snapshot[fields.player] or -1
                    else
                        for _, pack in ipairs(snapshot.packs or {}) do
                            if pack.id == object.id then result = pack[fields.pack] or -1 break end
                        end
                    end
                    values[#values] = result
                elseif ch == "]" and text_functions[opener] then
                    if type(values[#values]) ~= "string" then chat_line("Function requires a string argument") return end
                    values[#values] = text_functions[opener](values[#values], snapshot)
                elseif ch == "]" and quest_query[opener] then
                    local key = values[#values]
                    if type(key) ~= "string" then chat_line("Expected a quest flag name") return end
                    values[#values] = quest_query[opener](quests.flags[string.lower(key)])
                elseif ch == "]" and numeric[opener] then
                    values[#values] = numeric[opener](values[#values])
                elseif ch == "]" and quality_map[opener] then
                    local id = tostring(numeric.round(values[#values]))
                    local value = (snapshot[quality_map[opener]] or {})[id]
                    if opener == "getcharstringprop" then
                        if id == "1" and value == nil then value = snapshot.character_name end
                        values[#values] = value and value ~= "" and value or 0
                    elseif opener == "getcharboolprop" then
                        values[#values] = (value == true or (tonumber(value) or 0) ~= 0) and 1 or 0
                    else
                        values[#values] = tonumber(value) or 0
                    end
                elseif ch == "]" and (opener == "getisspellknown" or opener == "getcancastspell_hunt" or opener == "getcancastspell_buff") then
                    local spell_id = numeric.round(values[#values])
                    values[#values] = 0
                    for _, known_id in ipairs(snapshot.known_spells or {}) do
                        if known_id == spell_id then
                            values[#values] = opener == "getisspellknown" and 1 or quests.can_cast(spell_id, opener == "getcancastspell_buff" and "buff" or "hunt", snapshot)
                            break
                        end
                    end
                elseif ch == "]" and member_field[opener] then
                    local fellow = snapshot.fellowship or {}
                    local index = values[#values]
                    local members = fellow.members or {}
                    local member = fellow.valid and index >= 0 and index < #members and members[math.floor(index) + 1]
                    values[#values] = member and member[member_field[opener]] or (opener == "getfellowid" and 0 or "")
                elseif ch == "]" and expiration[opener] then
                    local field, needle = expiration[opener], values[#values]
                    if field == "name" then
                        if type(needle) ~= "string" then chat_line("Expected a spell name") return end
                        needle = string.lower(needle)
                    else needle = math.modf(needle) end
                    if not snapshot.character_enchantments then chat_line("Character enchantments unavailable") return end
                    values[#values] = 0
                    for _, effect in ipairs(snapshot.character_enchantments) do
                        if field == "name" and not effect.name then values[#values] = -1 break end
                        if (field == "name" and string.contains(string.lower(effect.name), needle))
                            or (field == "id" and effect.id == needle)
                            or (field == "cooldown" and effect.cooldown and effect.id % 4096 == needle) then
                            local remaining = effect.remaining
                            values[#values] = remaining < 0 and field ~= "cooldown" and 1.7976931348623157e308 or remaining
                            break
                        end
                    end
                elseif ch == "]" and attribute_field[opener] then
                    local id = numeric.round(values[#values])
                    local row = (snapshot.attributes or {})[tostring(id)]
                    local value = row and row[attribute_field[opener]]
                    if value == nil then chat_line("Character attribute unavailable: " .. tostring(id)) return end
                    values[#values] = value
                elseif ch == "]" and skill_field[opener] then
                    local id = numeric.round(values[#values])
                    local skill = (snapshot.skills or {})[tostring(id)]
                    local value = skill and skill[skill_field[opener]]
                    if value == nil then chat_line("Character skill unavailable: " .. tostring(id)) return end
                    values[#values] = value
                elseif ch == "]" and vital_prefix[opener] then
                    local vital = vital_name[values[#values]]
                    if not vital then chat_line("Expected vital ID 1, 2, or 3") return end
                    local value = snapshot[vital_prefix[opener] .. vital]
                    if value == nil then chat_line("Character vital unavailable: " .. vital) return end
                    values[#values] = value
                elseif ch ~= ")" or opener ~= "(" then
                    chat_line("Unexpected closing delimiter")
                    return
                end
                operators[#operators] = nil
                pos = pos + 1
            else
                local pair = string.sub(expression, pos, pos + 1)
                local op = precedence[pair] and pair or ch
                if not precedence[op] then chat_line("Expected an expression operator") return end
                while (precedence[operators[#operators]] or 0) >= precedence[op] do if not reduce() then return end end
                pos = pos + #op
                if (op == "&&" and not truthy(values[#values])) or (op == "||" and truthy(values[#values])) then
                    if op == "&&" then values[#values] = 0 end
                    pos = quests.skip_logical_operand(expression,pos)
                    if not pos then return end
                else
                    operators[#operators + 1], need_value = op, true
                end
            end
        end
        if need_value then chat_line("Expected an expression operand") return end
        while #operators > 0 do
            if not precedence[operators[#operators]] then chat_line("Missing closing delimiter") return end
            if not reduce() then return end
        end
        if depth_level==0 then ilt_commands.gvars.save_edits() end
        return values[1]
    end
    local function describe_result(result, snapshot)
        local label = type(result) == "string" and "String" or "Number"
        if type(result) == "table" and result.items then
            label, result = "List", quests.display_value(result)
        elseif type(result) == "table" and result.entries then label, result = "Dictionary", quests.display_value(result, snapshot)
        elseif type(result) == "table" and result.ns ~= nil then label, result = "Coordinates", quests.coord_text(result)
        elseif type(result) == "table" and result.elapsed ~= nil then label, result = "Stopwatch", watch_text(result)
        elseif type(result) == "table" and result.meta_view then label,result="UIControl",quests.display_value(result)
        elseif type(result) == "table" then label, result = "WorldObject", result.id end
        return label, tostring(result)
    end
    ilt_commands.list_variables = function(persistent, snapshot)
        if persistent=="global" and not ilt_commands.gvars.available() then return end
        local vars = persistent == "global" and ilt_commands.gvars.values or persistent and data_get("pvars") or quests.variables or {}
        local names = {}
        for name in pairs(vars) do names[#names + 1] = name end
        table.sort(names)
        chat_line(persistent=="global" and "Defined global variables:" or persistent and "Defined persistent variables:" or "Defined variables:")
        for _, name in ipairs(names) do
            local label, text = describe_result(vars[name], snapshot)
            chat_line(name .. " (" .. string.lower(label) .. ") = " .. text)
        end
        if persistent=="global" then
            for name in pairs(ilt_commands.gvars.unsupported()) do chat_line(name.." (unsupported retail value)") end
        end
    end
    ilt_commands.mexec = function(expression, snapshot)
        local result = quests.eval(expression, snapshot, 0)
        if result == nil then return end
        local label, text = describe_result(result, snapshot)
        chat_line("Result: [" .. label .. "] " .. text)
    end
end

function quests.refresh_wait()
    if not quests.last_request then return 0 end
    local cooldown = tonumber(opt("QuestTracker.QuestRefreshCooldownSeconds")) or 0
    return math.max(0, cooldown - (game.now - quests.last_request))
end

local function quests_refresh(manual)
    local wait = quests.refresh_wait()
    if wait > 0 then
        if manual then quests.status = "Wait " .. format_duration(wait) .. " before refreshing again" end
        return
    end
    if quests.refresh then return end
    quests.refresh = { heartbeat = game.now, retries = manual and 0 or 2 }
    quests.last_request = game.now
    quests.status = "Reading /myquests..."
    game_send("/myquests")
end

ilt_commands.myquests = function()
    quests_refresh(true)
    chat_line(quests.status)
end

local favorite_setting = "QuestTracker.FavoriteQuestKeys"
local next_quest_id = 0
local visible_quests = {}

local function favorites()
    local keys = opt(favorite_setting)
    return type(keys) == "table" and keys or {}
end

local function record_quest(q)
    local previous = quests.flags[q.key]
    if previous then
        q.id = previous.id
    else
        next_quest_id = next_quest_id + 1
        q.id = next_quest_id
        quests.count = quests.count + 1
    end
    q.sort_name = string.lower(q.name)
    q.available_at = q.completed + q.rep
    quests.flags[q.key] = q
    quests.bridge_change({op="row",key=q.key,solves=q.solves,max=q.max,ready_at=q.available_at,completed=q.completed,["repeat"]=q.rep,description=q.desc,once=quest_type(q)=="Once"})
    quests.status = quests.count .. " quest flags"
end

cmd_quests = function(args)
    local words = split_words(args, 2)
    if string.lower(args) == "favorites" then
        quests.only_favorites, quests.page = not quests.only_favorites, 1
        chat_line("Show favorites only: " .. (quests.only_favorites and "ON" or "OFF"))
        return
    end
    if string.lower(words[1] or "") == "check" and words[2] then
        local query = string.lower(trim(words[2]))
        local matches = {}
        if quests.flags[query] then
            matches[1] = query
        else
            for key, flag in pairs(quests.flags) do
                if string.contains(key, query) or string.contains(flag.sort_name, query) then matches[#matches + 1] = key end
            end
            table.sort(matches)
        end
        for i = 1, math.min(5, #matches) do
            local q = quests.flags[matches[i]]
            local kind = quest_type(q)
            local status = "is completed"
            if kind == "KillTask" and q.solves < q.max then
                status = "is at " .. q.solves .. " of " .. q.max
            elseif kind == "Timed" then
                local remaining = quest_remaining(q)
                status = remaining > 0 and ("is not ready (" .. format_duration(remaining) .. ")") or "is ready"
            end
            chat_line("Quest: " .. q.key .. " " .. status)
        end
        if #matches > 5 then chat_line("Showing the first 5 matching quest flags.") end
        if #matches == 0 then chat_line("Quest: " .. query .. " has not been completed in the loaded quest list") end
        return
    end
    if string.lower(words[1] or "") ~= "parse" then
        chat_line("Usage: /ub quests favorites | check <flag or name> | parse <line from /myquests>")
        return
    end
    local q = quest_parse(words[2] or "")
    if not q then
        chat_line("Could not parse MyQuestLine")
        return
    end
    record_quest(q)
    local remaining = quest_remaining(q)
    local available = remaining > 0 and format_duration(remaining) or "ready"
    chat_line("Quest " .. q.name .. " repeat:" .. format_duration(q.rep) .. " available:" .. available
        .. " solves:" .. q.solves .. "/" .. q.max)
end

local function quests_chat(lines, snapshot)
    local interrupted=snapshot.chat_gap and quests.refresh~=nil
    if interrupted then
        local current=quests.refresh
        if current.previous then
            quests.flags,quests.count=current.previous,current.count
            quests.bridge_change({op="rollback"})
        end
        quests.refresh=nil
    end
    for _, line in ipairs(lines) do
        if string.contains(line, " solves (") then
            local q = quest_parse(line)
            if q then
                local current = quests.refresh
                if current then
                    if not current.previous then
                        current.previous, current.count = quests.flags, quests.count
                        quests.flags, quests.count = {}, 0
                        quests.bridge_change({op="begin"})
                    end
                    current.heartbeat = game.now
                end
                record_quest(q)
            end
        elseif line == "Quest list is empty." or string.contains(line, "\"myquests\" is not currently enabled") then
            quests.flags, quests.count, quests.refresh = {}, 0, nil
            quests.script_complete=line=="Quest list is empty."
            quests.bridge_change({op="clear"})
            quests.status = line
        elseif quests.refresh and string.contains(line, "This command may only be run once every") then
            if quests.refresh.previous then
                quests.flags, quests.count = quests.refresh.previous, quests.refresh.count
                quests.bridge_change({op="rollback"})
            end
            quests.refresh = nil
            quests.status = line
        end
    end
    if interrupted then
        quests.status="Quest refresh interrupted by missed chat. Refresh again for a complete list."
        chat_line(quests.status)
    end
    if quests.refresh and not snapshot.chat_more then
        local waiting = not quests.refresh.previous
        if game.now - quests.refresh.heartbeat > (waiting and 15 or 1) then
            if waiting and quests.refresh.retries > 0 and opt("QuestTracker.AutoRequest") ~= false then
                quests.refresh.retries = quests.refresh.retries - 1
                quests.refresh.heartbeat, quests.last_request = game.now, game.now
                quests.status = "No /myquests reply yet. Retrying..."
                game_send("/myquests")
            else
                if waiting then quests.status = "No /myquests reply received"
                else
                    quests.last_request = game.now
                    quests.script_complete=true
                    chat_line("Quest data updated.")
                end
                quests.refresh = nil
            end
        end
    end
    -- AutoRequest: once, a few seconds after login.
    if not quests.auto_done and snapshot.character_name then
        quests.login_time = quests.login_time or game.now
        if game.now - quests.login_time > 5 then
            quests.auto_done = true
            if opt("QuestTracker.AutoRequest") ~= false then quests_refresh(false) end
        end
    end
end

local function quests_list(starred)
    local out, f = {}, string.lower(trim(quests.filter))
    for _, q in pairs(quests.flags) do
        if quest_type(q) == quests.tab and (not quests.only_favorites or starred[q.key]) and (f == "" or string.contains(q.key, f) or string.contains(string.lower(q.name), f) or string.contains(string.lower(q.desc), f)) then
            out[#out + 1] = q
        end
    end
    local field, descending, once = quests.sort_field, quests.descending, quests.tab == "Once"
    table.sort(out, function(a, b)
        local ra, rb = a.available_at, b.available_at
        local wa, wb = once or ra > game.unix, once or rb > game.unix
        if wa ~= wb then return wa end              -- waiting ones first (retail order)
        if wa and ra ~= rb then return ra < rb end  -- soonest first
        if a[field] ~= b[field] then
            if descending then return a[field] > b[field] end
            return a[field] < b[field]
        end
        return a.key < b.key
    end)
    return out
end

local sort_headers = { ub_qt_name = "sort_name", ub_qt_solves = "solves", ub_qt_max = "max", ub_qt_date = "completed" }

local function sort_header(id, label)
    if sort_headers[id] == quests.sort_field then
        label = label .. (quests.descending and " v" or " ^")
    end
    return w_button(id, label)
end

local function quests_page()
    local starred = {}
    for _, key in ipairs(favorites()) do starred[key] = true end
    visible_quests = {}
    local list = quests_list(starred)
    local first, last, pages, page = w_page_bounds(#list, quests.page, QUEST_PAGE)
    quests.page = page
    local tabs = {}
    for _, t in ipairs(QUEST_TABS) do
        tabs[#tabs + 1] = w_button("ub_qt_tab_" .. t, t, { color = quests.tab == t and "yellow" or nil, bold = quests.tab == t })
    end
    local rows = {
        w_row("ub_qt_tabs", tabs, { compact = true }),
        w_row("ub_qt_top", {
            { id = "ub_qt_filter", type = "input", text = "Filter", value = quests.filter },
            { id = "ub_qt_only_favorites", type = "checkbox", text = "Favorites only", value = quests.only_favorites == true },
            w_button("ub_qt_refresh", "Refresh", { auto_width = true }),
        }),
    }
    local third = quests.tab == "Timed" and "Next" or (quests.tab == "KillTask" and "Progress" or "Completed (UTC)")
    rows[#rows + 1] = w_row("ub_qt_head", {
        w_label("ub_qt_fav_head", "Favorite", { auto_width = true }), sort_header("ub_qt_name", "Quest"), sort_header("ub_qt_solves", "Solves"),
        sort_header(quests.tab == "KillTask" and "ub_qt_max" or "ub_qt_date", third),
    })
    for i = first, last do
        local q = list[i]
        local remaining = quest_remaining(q)
        local third_text, color
        if quests.tab == "Timed" then
            if remaining > 0 then third_text = format_duration(remaining) else third_text, color = "ready", "green" end
        elseif quests.tab == "KillTask" then
            third_text = q.solves .. " / " .. q.max
            if q.max > 0 and q.solves >= q.max then color = "green" end
        else
            third_text = q.completed > 0 and format_utc(q.completed) or "-"
        end
        local favorite_id = "ub_qt_fav_" .. q.id
        local detail_id = "ub_qt_detail_" .. q.id
        visible_quests[favorite_id], visible_quests[detail_id] = q, q
        rows[#rows + 1] = w_row("ub_qt_r" .. i, {
            { id = favorite_id, type = "checkbox", text = "", value = starred[q.key] == true,
              tooltip = "Favorite " .. q.key, auto_width = true },
            w_button(detail_id, q.name, { tooltip = q.name ~= q.key and (q.key .. " " .. q.desc) or (q.desc ~= "" and q.desc or q.key) }),
            w_label("ub_qt_s" .. i, tostring(q.solves)),
            w_label("ub_qt_x" .. i, third_text, { color = color }),
        })
    end
    if #list == 0 then rows[#rows + 1] = w_text("ub_qt_none", quests.count == 0 and "No quest data yet." or "No quests match.") end
    rows[#rows + 1] = w_text("ub_qt_status", quests.status)
    rows[#rows + 1] = w_pager("ub_qt", page, pages)
    return rows
end

local function quests_events(snapshot)
    for _, e in ipairs(snapshot.events or {}) do
        local id = e.id or ""
        if e.type == "click" then
            local selected = visible_quests[id]
            if selected and starts_with(id, "ub_qt_detail_") then
                local q = quests.flags[selected.key]
                if q and q.id == selected.id then
                    local date = q.completed > 0 and format_utc(q.completed) or "unknown"
                    chat_line("Quest: " .. q.key .. " " .. q.desc .. " Completed (UTC): " .. date
                        .. " Solves: " .. q.solves .. "/" .. q.max .. " Repeat: " .. format_duration(q.rep))
                end
            end
            local field = sort_headers[id]
            if field then
                if quests.sort_field == field then quests.descending = not quests.descending
                else quests.descending = field == "solves" or field == "max" end
                quests.sort_field, quests.page = field, 1
            end
            if id == "ub_qt_refresh" then quests_refresh(true) end
            for _, t in ipairs(QUEST_TABS) do
                if id == "ub_qt_tab_" .. t then quests.tab, quests.page = t, 1 end
            end
            quests.page = w_pager_event(e, "ub_qt", quests.page)
        elseif e.type == "change" and id == "ub_qt_only_favorites" then
            quests.only_favorites, quests.page = e.value == true, 1
        elseif e.type == "change" and starts_with(id, "ub_qt_fav_") and visible_quests[id] then
            local q = visible_quests[id]
            if quests.flags[q.key] and quests.flags[q.key].id == q.id then
                local updated = {}
                for _, key in ipairs(favorites()) do
                    if key ~= q.key then updated[#updated + 1] = key end
                end
                if e.value == true then updated[#updated + 1] = q.key end
                opt_set(favorite_setting, updated)
            end
        elseif e.type == "change" and id == "ub_qt_filter" then
            quests.filter, quests.page = tostring(e.value or ""), 1
        end
    end
end
