-- /ub commands. AC:Unreal delivers "/plugin utilitybelt <text>" (or /acueplugin) as a
-- {type="command", text=...} event; text is parsed like retail's "/ub <text>".
-- Output goes to local chat through the notice service (one line, at most 500
-- characters, four requests per callback, half a second apart), so lines are queued.

local NOTICE_MAX = 480          -- keep under the service's 500-character limit
local NOTICE_INTERVAL = 0.5

local chat = {
    queue = {},       -- lines waiting to be shown
    pending = {},     -- request id -> line, until its result arrives
    next_id = 0,
    last_sent = -1000,
}

function chat.prefix_end(text, limit)
    local byte = string.byte(text, limit + 1)
    while byte and byte >= 128 and byte < 192 do
        limit = limit - 1
        byte = string.byte(text, limit + 1)
    end
    return limit
end

local function chat_line(text)
    text = tostring(text)
    local start = 1
    while start <= #text do
        local last = chat.prefix_end(text, math.min(#text, start + NOTICE_MAX - 1))
        local chunk = string.sub(text, start, last)
        local newline = math.min(string.findplain(chunk, "\r") or #chunk + 1, string.findplain(chunk, "\n") or #chunk + 1)
        if newline > 1 then chat.queue[#chat.queue + 1] = string.sub(chunk, 1, newline - 1) end
        start = start + math.min(newline, #chunk)
    end
end

-- Packs many short items into as few notice lines as possible.
local function chat_lines_packed(items, separator)
    local line = ""
    for _, item in ipairs(items) do
        if line ~= "" and #line + #separator + #item > NOTICE_MAX then
            chat_line(line)
            line = item
        else
            line = line == "" and item or (line .. separator .. item)
        end
    end
    if line ~= "" then chat_line(line) end
end

-- Handles notice results (requeues rate-limited lines) and returns new requests.
local function chat_tick(snapshot, budget)
    for _, e in ipairs(snapshot.events or {}) do
        if e.type == "fellowship_error" or e.type == "allegiance_error" then
            local label = e.type == "allegiance_error" and "Allegiance " or "Fellowship "
            chat_line(label .. tostring(e.operation) .. ": " .. tostring(e.error))
        elseif e.type=="result" and e.id=="ub_login_expr" and not e.ok then
            chat_line(e.error or "Next login unavailable")
        elseif e.type=="result" and e.id=="ub_login_next" then
            chat_line(e.message or e.error or "Next login unavailable")
        elseif e.type=="result" and e.id=="ub_login_roster" then
            if e.ok and e.characters then
                table.sort(e.characters,function(a,b) return string.lower(a.name)<string.lower(b.name) end)
                chat_line("Listing "..#e.characters.." logins.")
                chat_line("Index | Name | ID | Filter Index")
                for index,row in ipairs(e.characters) do
                    local name=row.name==snapshot.character_name and ("**"..row.name.."**") or row.name
                    chat_line(string.format("%d | %s | %u | %d",index-1,name,row.id,row.index))
                end
            else chat_line(e.error or "Character roster unavailable") end
        elseif e.type=="result" and string.sub(tostring(e.id or ""),1,13)=="ub_prepclick_" then
            chat_line(e.message or e.error or "Unable to watch for a confirmation")
        elseif e.type=="result" and string.sub(tostring(e.id or ""),1,7)=="ub_lsd_" then
            chat_line(e.message or e.error or "Spawn data unavailable")
        elseif e.type == "result" and string.sub(tostring(e.id or ""), 1, 9) == "ub_sound_" and not e.ok then
            chat_line("PlaySound: " .. tostring(e.error or "Playback failed"))
        elseif e.type == "result" and string.sub(tostring(e.id or ""), 1, 9) == "ub_arrow_" and not e.ok then
            chat_line("Waypoint could not set the arrow. Check the coordinates and that Waypoint is enabled.")
        elseif e.type=="result" and e.id=="ub_waypoint_visibility" and not e.ok then
            chat_line("Waypoint could not save floating arrow visibility")
        elseif e.type == "result" and e.id and chat.pending[e.id] then
            if not e.ok then
                local err = string.lower(tostring(e.error or ""))
                if string.contains(err, "rate") or string.contains(err, "limit") or string.contains(err, "busy") then
                    table.insert(chat.queue, 1, chat.pending[e.id])
                end
            end
            chat.pending[e.id] = nil
        end
    end
    local now = snapshot.time or 0
    local requests = {}
    if #chat.queue == 0 or budget <= 0 or now - chat.last_sent < NOTICE_INTERVAL then return requests end
    while #chat.queue > 0 and #requests < budget do
        local line = table.remove(chat.queue, 1)
        chat.next_id = chat.next_id + 1
        local id = "ub_chat_" .. chat.next_id
        chat.pending[id] = line
        local request = { id = id, service = "notice", operation = "show", text = line }
        if type(line) == "table" then request.text, request.palette_index,request.item_link = line.text,line.palette_index,line.item_link end
        requests[#requests + 1] = request
    end
    chat.last_sent = now
    return requests
end

-- Splits on spaces, keeping the remainder after `count` words in the last item.
local function split_words(text, count)
    local words, i, n = {}, 1, #text
    while i <= n do
        while i <= n and string.sub(text, i, i) == " " do i = i + 1 end
        if i > n then break end
        if count and #words == count - 1 then
            words[#words + 1] = trim(string.sub(text, i))
            break
        end
        local j = i
        while j <= n and string.sub(text, j, j) ~= " " do j = j + 1 end
        words[#words + 1] = string.sub(text, i, j - 1)
        i = j
    end
    return words
end

local function opt_list(filter)
    local f = filter and string.lower(filter) or nil
    local items = {}
    for _, entry in ipairs(settings.list) do
        if not f or string.contains(string.lower(entry.name), f) then
            items[#items + 1] = entry.name .. " (" .. (entry.store == "state" and "State" or "Profile") .. ") = " .. settings_display(entry)
        end
    end
    chat_line((f and ("Settings matching \"" .. filter .. "\"") or "All Settings") .. ": " .. #items)
    chat_lines_packed(items, " | ")
end

local function opt_invalid(name)
    chat_line("Invalid option: " .. name)
    -- Suggest close names (retail lists every state option, which is too long for chat).
    local l, near = string.lower(name), {}
    for _, entry in ipairs(settings.list) do
        local n = string.lower(entry.name)
        if string.contains(n, l) or string.contains(l, string.lower(entry.short)) then near[#near + 1] = entry.name end
        if #near >= 12 then break end
    end
    if #near > 0 then chat_lines_packed(near, ", ") end
end

-- /ub opt {list | get <option> | set <option> <newValue> | toggle <option>}
local function cmd_opt(args)
    local words = split_words(args, 3)
    local verb = string.lower(words[1] or "")
    if verb == "list" then opt_list(words[2]); return end
    if verb ~= "get" and verb ~= "set" and verb ~= "toggle" then
        -- Retail also accepts "/ub opt <option> [value]".
        words = split_words(args, 2)
        verb = words[2] and "set" or "get"
        table.insert(words, 1, verb)
    end
    local name = words[2]
    if not name or name == "" then
        chat_line("Usage: /ub opt {list | get <option> | set <option> <newValue> | toggle <option>}")
        return
    end
    local entry = settings.by_name[string.lower(name)]
    if not entry then opt_invalid(name); return end
    if verb == "toggle" then
        if entry.type ~= "bool" then chat_line("Unable to toggle setting " .. entry.name .. ": not a true/false setting"); return end
        settings_put(entry, not settings_get(entry))
        chat_line(settings_full_display(entry))
        return
    end
    local value_text = words[3]
    if verb == "get" or not value_text or value_text == "" then
        chat_line(settings_full_display(entry))
        return
    end
    if entry.type == "list" then
        local parts = split_words(value_text, 2)
        local op, list = string.lower(parts[1] or ""), settings_get(entry)
        if type(list) ~= "table" then list = {} end
        if op == "add" or op == "remove" then
            if not parts[2] or parts[2] == "" then chat_line("Missing items to " .. op); return end
            for _, item in ipairs(split_commas(parts[2])) do
                local at
                for i, v in ipairs(list) do if v == item then at = i end end
                if op == "add" and not at then list[#list + 1] = item end
                if op == "remove" and at then table.remove(list, at) end
            end
        elseif op == "clear" then
            list = {}
        else
            chat_line("Unknown verb: " .. tostring(parts[1]) .. " (use add, remove or clear)")
            return
        end
        settings_put(entry, list)
        chat_line(settings_full_display(entry))
        return
    end
    local value, err = settings_parse(entry, value_text)
    if value == nil then chat_line("Unable to set " .. entry.name .. ": " .. err); return end
    settings_put(entry, value)
    chat_line(settings_full_display(entry))
end

local ub_ui = { tool = nil, filter = "", page = 1, visible = nil }   -- shared with the window module

local ilt_commands = { actions = {} }

function ilt_commands.inventory_truncated(snapshot)
    if snapshot.inventory_truncated ~= nil then return snapshot.inventory_truncated end
    return snapshot.inventory and #snapshot.inventory >= 1024
end
function ilt_commands.queue_selection(id)
    table.insert(ilt_commands.actions, { action = "select", target = id })
end
function ilt_commands.queue_inventory(action)
    ilt_commands.inventory_action = action
    table.insert(ilt_commands.actions, action)
end
local cmd_statushud
local cmd_quests  -- Implemented alongside the quest parser.

function ilt_commands.combatstate(text)
    local modes = { peace = 1, melee = 2, missile = 4, magic = 8 }
    local mode = modes[string.lower(text)]
    if not mode then chat_line(string.lower(text) .. " is not a valid option") return 0 end
    table.insert(ilt_commands.actions, { action = "combat_mode", mode = mode })
    return 1
end

function ilt_commands.target_ids(query)
    local decimal = tonumber(query, 10)
    if decimal and decimal >= -2147483648 and decimal <= 4294967295 then decimal = decimal % 4294967296 else decimal = nil end
    local hex = tonumber(string.sub(query, 1, 2) == "0x" and string.sub(query, 3) or query, 16)
    return decimal, hex
end

function ilt_commands.playeroption(rest)
    local options = {
        { "AutoRepeatAttack", 0 },
        { "IgnoreAllegianceRequests", 1 },
        { "IgnoreFellowshipRequests", 2 },
        { "IgnoreTradeRequests", 3 },
        { "DisableMostWeatherEffects", 4 },
        { "PersistentAtDay", 5 },
        { "AllowGive", 6 },
        { "ViewCombatTarget", 7 },
        { "ShowTooltips", 8 },
        { "UseDeception", 9 },
        { "ToggleRun", 10 },
        { "StayInChatMode", 11 },
        { "AdvancedCombatUI", 12 },
        { "AutoTarget", 13 },
        { "VividTargetingIndicator", 14 },
        { "FellowshipShareXP", 15 },
        { "AcceptLootPermits", 16 },
        { "FellowshipShareLoot", 17 },
        { "FellowshipAutoAcceptRequests", 18 },
        { "SideBySideVitals", 19 },
        { "CoordinatesOnRadar", 20 },
        { "SpellDuration", 21 },
        { "DisableHouseRestrictionEffects", 22 },
        { "DragItemOnPlayerOpensSecureTrade", 23 },
        { "DisplayAllegianceLogonNotifications", 24 },
        { "UseChargeAttack", 25 },
        { "UseCraftSuccessDialog", 26 },
        { "HearAllegianceChat", 27 },
        { "DisplayDateOfBirth", 28 },
        { "DisplayAge", 29 },
        { "DisplayChessRank", 30 },
        { "DisplayFishingSkill", 31 },
        { "DisplayNumberDeaths", 32 },
        { "DisplayTimeStamps", 33 },
        { "SalvageMultiple", 34 },
        { "HearGeneralChat", 35 },
        { "HearTradeChat", 36 },
        { "HearLFGChat", 37 },
        { "HearRoleplayChat", 38 },
        { "AppearOffline", 39 },
        { "DisplayNumberCharacterTitles", 40 },
        { "MainPackPreferred", 41 },
        { "LeadMissileTargets", 42 },
        { "UseFastMissiles", 43 },
        { "FilterLanguage", 44 },
        { "ConfirmVolatileRareUse", 45 },
        { "HearSocietyChat", 46 },
        { "ShowHelm", 47 },
        { "DisableDistanceFog", 48 },
        { "UseMouseTurning", 49 },
        { "ShowCloak", 50 },
        { "LockUI", 51 },
        { "HearPKDeath", 52 },
    }
    if string.lower(rest) == "list" then
        local names = {}
        for _, row in ipairs(options) do names[#names + 1] = row[1] end
        chat_lines_packed(names, ", ")
        return
    end
    local args = split_words(string.lower(rest))
    local value = args[2]
    if #args ~= 2 or (value ~= "on" and value ~= "true" and value ~= "off" and value ~= "false") then
        chat_line("Usage: /ub playeroption <option> <on|off>"); return
    end
    for _, row in ipairs(options) do
        if args[1] == string.lower(row[1]) or tonumber(args[1]) == row[2] then
            local enabled = value == "on" or value == "true"
            table.insert(ilt_commands.actions, { action = "player_option", option = row[2], enabled = enabled })
            chat_line("Setting " .. row[1] .. " = " .. tostring(enabled))
            return
        end
    end
    chat_line("Unknown player option. Use /ub playeroption list.")
end

function ilt_commands.find_player(snapshot, text, partial, members)
    local query = string.lower(text)
    local decimal, hex = ilt_commands.target_ids(query)
    local distances = {}
    if members then
        for _, obj in ipairs(snapshot.objects or {}) do distances[obj.id] = obj.distance end
    end
    local nearest, best_distance, special
    for _, obj in ipairs(members or snapshot.objects or {}) do
        if (members or obj.player) and obj.id ~= snapshot.player then
            if obj.id == decimal then return obj end
            if obj.id == hex or (text == "selected" and obj.id == snapshot.selected) then special = obj end
            local name = string.lower(obj.name or "")
            local distance = obj.distance or distances[obj.id] or math.huge
            if (query == "" or name == query or (partial and string.contains(name, query))) and
                (not nearest or distance < best_distance) then nearest, best_distance = obj, distance end
        end
    end
    return special or nearest
end

function ilt_commands.portal(verb, name, snapshot)
    if (verb == "closestportal") ~= (name == "") then
        chat_line("Usage: /ub closestportal or /ub portal[p] <name>")
        return
    end
    local query = string.lower(name)
    local decimal, hex = ilt_commands.target_ids(query)
    local target, nearest, special
    for _, obj in ipairs(snapshot.objects or {}) do
        if obj.id ~= snapshot.player and (obj.object_class == 14 or obj.object_class == 37) then
            if obj.id == decimal then special = obj break end
            if obj.id == hex or (name == "selected" and obj.id == snapshot.selected) then special = obj end
            local label = string.lower(obj.name or "")
            local distance = obj.distance
            if distance and (not nearest or distance < nearest) and
                (query == "" or label == query or (verb == "portalp" and string.contains(label, query))) then
                target, nearest = obj, distance
            end
        end
    end
    target = special or target
    if not target then chat_line("Could not find a portal") return end
    chat_line("Attempting to use portal: " .. target.name)
    ilt_commands.portal_request = { id = target.id, name = target.name, due = snapshot.time or 0, attempts = 0, teleport_sequence = snapshot.teleport_sequence }
end

function ilt_commands.vendor_tick(snapshot)
    local job, now = ilt_commands.vendor_open, snapshot.time or 0
    if not job then return end
    if snapshot.vendor == job.id then ilt_commands.vendor_open = nil return end
    if now < job.due or snapshot.inventory_busy or #ilt_commands.actions > 0 then return end
    local visible = false
    for _, obj in ipairs(snapshot.objects or {}) do
        if obj.id == job.id and obj.object_class == 25 then visible = true break end
    end
    if not visible or job.attempts >= settings_get(settings.by_name["autovendor.tries"]) then
        ilt_commands.vendor_open = nil
        ilt_commands.think_or_write(snapshot,"autovendor.think","AutoVendor failed to open vendor")
        return
    end
    ilt_commands.queue_inventory({action="use_item", item=job.id})
    job.attempts = job.attempts + 1
    job.due = now + settings_get(settings.by_name["autovendor.triestime"]) / 1000
end

function ilt_commands.portal_tick(snapshot)
    local pending = ilt_commands.portal_request
    if not pending then return end
    if snapshot.is_portaling or (pending.teleport_sequence ~= nil and snapshot.teleport_sequence ~= nil
        and snapshot.teleport_sequence ~= pending.teleport_sequence) then
        ilt_commands.portal_request = nil
        return
    end
    local now = snapshot.time or 0
    if now < pending.due or #ilt_commands.actions > 0 then return end
    local visible = false
    for _, obj in ipairs(snapshot.objects or {}) do
        if obj.id == pending.id then visible = true break end
    end
    if not visible or pending.attempts >= settings_get(settings.by_name["plugin.portalattempts"]) then
        chat_line("Unable to use portal " .. pending.name)
        ilt_commands.portal_request = nil
        return
    end
    local timeout = settings_get(settings.by_name["plugin.portaltimeout"]) / 1000
    ilt_commands.queue_inventory({ action = "use_item", item = pending.id, portal_navigation_seconds = timeout + 0.5 })
    pending.attempts = pending.attempts + 1
    pending.due = now + timeout
end

local function cmd_help(topic)
    local topics = {
        bc = " [delay_ms] <command> - Run a game command on this client and other local roster clients.",
        bct = " <tags> [delay_ms] <command> - Run on clients matching any listed tag. Quote tags containing spaces.",
        netclients = " [tags] - List local same-server network clients.",
        lsdlb = " <8-digit hex landcell> - Check or refresh static landblock spawns.",
        lsdclearcache = " - Clear saved Lifestoned spawns and templates.",
        login = " list|clear|next[r][l] <name or index> - List characters or set the next login after logout.",
        prepclick = " yes|no [seconds], or stop - Answer the next server confirmation within the time window.",
        clearbugged = " - Request a fresh appraisal of every inventory item.",
        testassessor = " - Observe inventory and main-pack appraisal results for two minutes.",
        autosalvage = " [list [page]|groups [page]] - Preview active-profile salvage candidates.",
        autovendor = " [profile.utl|status|list [page]|stop] - Preview merchant purchases and sales.",
        autotrade = " <file.utl> - Preview or offer items matching a loot profile in the open trade window.",
        unstack = " - Split the selected carried stack into singles in your main pack (up to 102 free slots).",
        ig = "[p] <loot profile> to <recipient> | stop - Give items matching retail Keep or KeepUpTo rules.",
        queuestatus = " - List carried clap ingredients and chunk candidates with appraisal status.",
        refreshqueues = " - Rescan carried materials and restart loot profile review.",
        revalidate = " - Request missing appraisals for carried aetheria and corrupted weapons.",
        clapstatus = " - Show AutoClap ingredients, recipe readiness and timing.",
        chunkstatus = " - Show corrupted chunk candidates and character state.",
        chunkdebug = " - Show AutoChunk inventory, timing and pending attempts.",
        chunkreset = " - Reset the pending AutoChunk attempt and retry counter.",
        lootprofilestatus = " - Show the corrupted weapon rule and candidate count.",
        give = "[pPr] [count] <item> to <recipient> | stop - Give carried items. p matches partial item names, P partial recipients, and r an item regex.",
        face = " <heading> - Turn to a compass heading in degrees. North is 0 and south is 180.",
        arrow = " point <coordinates> | face - Set the Waypoint destination or turn toward the arrow.",
        autocram = " - Move main-pack items into side packs with free space.",
        vendor = " open[p] [name or ID] | opencancel - Open a nearby vendor or cancel retries.",
        calcdamage = " - Estimate missile weapon damage after mahogany tinkering.",
        tinkcalc = " - Estimate iron and granite tinkering for a selected melee weapon.",
        autostack = " - Merge partial stacks across your packs. Enable Item Tools first.",
        jump = "[swxzc] [heading] [milliseconds] - Jump using UCM. W moves forward, X backward, Z left, C right and S holds Shift. Combine keys for a diagonal. Example: /ub jumpzw 90 400.",
        simplejump = " [milliseconds] - Jump in place using UCM. Hold time ranges from 0 to 1000 ms.",
        augs = " - Show augmentation information.",
        bank = " - Show the ILT bank balance.",
        banktrace = " - Show the bank refresh window and the last 16 bank parser observations.",
        bankparse = " <bank output> - Parse an ILT bank response.",
        chatfilter = " <group|all> <true|false> - Change the group's filter settings. Groups: attackonyou, attackontarget, misc, youcast, otherscast, recharge, message.",
        close = " <corpse|chest> - Close the open container if its type matches.",
        closestportal = " - Use the nearest portal or NPC.",
        portal = " <name> - Use the nearest portal or NPC with that name.",
        portalp = " <partial name> - Use the nearest matching portal or NPC.",
        combatstate = " <peace|melee|missile|magic> - Change combat mode.",
        delay = " <milliseconds> <command> - Queue a command to run later.",
        enlighten = " now | status | check | enable | disable | toggle | test | reset - Check next-level materials or manage Auto-Enlighten settings.",
        enlightenment = " [current target] - Open the enlightenment tool or calculate materials.",
        reload = " - Reload the installed UtilityBelt script for this character.",
        help = " [command] - List commands or show usage for one command.",
        id = " - Show the selected object's ID.",
        swearallegiance = "[p] [name|id|selected] - Swear allegiance to a nearby player.",
        breakallegiance = "[p] [name|id|selected] - Break allegiance with a nearby player.",
        follow = " <name> - Set UCM to follow a nearby player.",
        followp = " <partial name> - Follow the nearest player whose name matches.",
        fellow = " status | create <name> | quit | disband | open | close | recruit[p] | dismiss[p] | leader[p]. Player targets accept a name, ID or selected.",
        dumpskills = " - List skill IDs and training levels.",
        summonsdefaults = " status | reload | reset - Inspect or reload imported monster damage orders, or use bundled defaults for this session.",
        listvars = " - List session expression variables.",
        listgvars = " - List global expression variables for this server.",
        listpvars = " - List persistent expression variables for this character.",
        getjob = " - List the target and salvage bags in the current tinker job.",
        printcolors = " - Show a sample of each chat color.",
        playsound = " [volume percent] <WAV filename> - Play a sound.",
        mexec = " <expression> - Evaluate a meta expression.",
        myquests = " - Request a quest refresh.",
        opt = " list [filter] | get <option> | set <option> <value> | toggle <option>. For lists: set <option> add <items>, remove <items>, or clear.",
        pos = " - Show the selected object's ID and position.",
        qblist = " - List quest bonus information.",
        questbonus = " parse|check <flag> - Inspect a quest bonus.",
        quests = " favorites | check <flag or name> | parse <quest line> - Inspect tracked quests.",
        select = "[li][p] <item> - Select an object by name.",
        settings = " [tool] - Open the settings window.",
        equip = " list [filter] | test|load|create [profile] - List profiles, preview matching gear, equip it, or save your current equipment.",
        miniremote = " show|hide|toggle|resetpos|status|settings|layout - Control the compact stats and portal-gem window.",
        statushud = " help - Show status HUD commands.",
        use = "[li][p] <item> [on <target>] - Use an item or apply it to another object.",
        playeroption = " list | <option> <on|off> - List or change character options.",
        propertydump = " - Print the selected object's known properties and spells.",
        player = " aug|int|int64|bool|float|str|did|iid|pos|skill - Browse character properties.",
        date = " [format] - Print local time. Use dateutc for UTC.",
        dateutc = " [format] - Print UTC time.",
        count = " [item] <name regex> | [profile] <file.utl> | player <range in metres> - Count carried items or nearby players.",
        vitae = " - Show the current vitae penalty.",
        xp = " [test | level | slow | export | import <target=weight;...>] - Preview XP with test, spend in batches with level or by rank with slow. Repeat a spending command to stop.",
        xpdebug = " - Show XP diagnostics.",
        xpmeter = " on|off|reset - Control the XP meter.",
    }
    local name = string.lower(topic or "")
    if topics[name] then
        chat_line("/ub " .. name .. topics[name])
        return
    end
    local names = {}
    for key in pairs(topics) do names[#names + 1] = key end
    table.sort(names)
    names[1] = "All available UB commands: " .. names[1]
    chat_lines_packed(names, ", ")
    chat_line("For usage, type /ub help <command>.")
end

function ilt_commands.find_item(flags, name, snapshot, exclude)
    for i = 1, #flags do
        if not string.contains("ilp", string.sub(flags, i, i)) then chat_line("Unknown object search modifier") return end
    end
    local inventory, landscape = string.contains(flags, "i"), string.contains(flags, "l")
    if inventory and landscape then chat_line("l and i cannot be used in the same command") return end
    if name == "" then chat_line("An object name is required") return end
    local partial, lower = string.contains(flags, "p"), string.lower(name)
    local decimal, hex = ilt_commands.target_ids(lower)
    local by_hex, by_name, nearby, nearest
    for _, id in ipairs({ snapshot.player or 0, snapshot.selected or 0 }) do
        if id ~= 0 and id ~= exclude then
            if id == decimal then return id end
            if id == hex then by_hex = id end
        end
    end
    for _, field in ipairs({ "inventory", "contents", "objects" }) do
        local scoped = not (inventory or landscape) or (inventory and field == "inventory") or (landscape and field == "objects")
        for _, item in ipairs(snapshot[field] or {}) do
            if item.id and item.id ~= 0 and item.id ~= exclude then
                if item.id == decimal then
                    return item.id
                end
                if item.id == hex then by_hex = item.id end
                if scoped and not by_name and item.name and (item.name == name or (partial and string.contains(string.lower(item.name), lower))) then
                    if field ~= "objects" then
                        by_name = item.id
                    elseif not nearby or (item.distance and (not nearest or item.distance < nearest)) then
                        nearby, nearest = item.id, item.distance
                    end
                end
            end
        end
    end
    if not inventory and not by_name and snapshot.player and snapshot.player ~= 0 and snapshot.player ~= exclude and snapshot.character_name then
        if snapshot.character_name == name or (partial and string.contains(string.lower(snapshot.character_name), lower)) then
            by_name = snapshot.player
        end
    end
    local id = by_hex or (name == "selected" and snapshot.selected ~= exclude and snapshot.selected ~= 0 and snapshot.selected) or by_name or nearby
    return id
end

function ilt_commands.select(flags, name, snapshot)
    local id = ilt_commands.find_item(flags, name, snapshot)
    if id then ilt_commands.queue_selection(id) end
end

function ilt_commands.use(flags, text, snapshot)
    local split = string.findplain(text, " on ")
    local name = split and trim(string.sub(text, 1, split - 1)) or text
    local item = ilt_commands.find_item(flags, name, snapshot)
    if not item then chat_line("Could not find object: " .. name) return end
    if split then
        local target_name = trim(string.sub(text, split + 4))
        local target = ilt_commands.find_item(string.contains(flags, "p") and "p" or "", target_name, snapshot, item)
        if not target then chat_line(target_name .. " is null") return end
        ilt_commands.queue_inventory({ action = "apply_item", item = item, target = target })
        return
    end
    for _, obj in ipairs(snapshot.objects or {}) do
        if obj.id == item and obj.object_class == 14 then
            ilt_commands.portal("portal", tostring(item), snapshot)
            return
        end
    end
    ilt_commands.queue_inventory({ action = "use_item", item = item })
end

function ilt_commands.finish_give(reason,snapshot)
    local job=ilt_commands.give_job
    if not job then chat_line("ItemGiver is not running") return end
    ilt_commands.give_job=nil
    local pending=job.before and " (last transfer unconfirmed)" or ""
    chat_line(string.format("ItemGiver %s: %d unit(s) confirmed in %d transfer(s) to %s%s",
        reason,job.confirmed,job.index-1,job.recipient,pending))
    ilt_commands.give_summary(job,snapshot)
end

function ilt_commands.give(flags, args, snapshot, profile_requests)
    local stop = string.lower(args)
    if stop=="stop" or stop=="cancel" or stop=="quit" or stop=="abort" then
        if ilt_commands.profile_scan and ilt_commands.profile_scan.giver then
            ilt_commands.give_summary(ilt_commands.profile_scan.giver,snapshot)
            ilt_commands.profile_scan=nil
            chat_line("ItemGiver profile scan stopped")
        else ilt_commands.finish_give("stopped",snapshot) end
        return
    end
    if ilt_commands.give_job or (ilt_commands.profile_scan and ilt_commands.profile_scan.giver) then
        chat_line("ItemGiver already running") return
    end
    for i=1,#flags do
        if not string.contains("pPr",string.sub(flags,i,i)) then chat_line("Unknown give modifier") return end
    end
    local split=string.findplain(string.lower(args)," to ")
    if not split then chat_line("Usage: /ub give [count] <item> to <recipient>") return end
    local query=trim(string.sub(args,1,split-1))
    local words=split_words(query,2)
    local limit=tonumber(words[1])
    if not profile_requests and limit and words[2] then
        if limit<0 or limit~=math.floor(limit) or limit>2147483647 then chat_line("Invalid give count") return end
        query=words[2]
    else limit=0 end
    if query=="" then chat_line("Enter an item name") return end
    local recipient=string.lower(trim(string.sub(args,split+4)))
    local target
    for _,obj in ipairs(snapshot.objects or {}) do
        local name=string.lower(obj.name or "")
        if recipient~="" and (obj.player or obj.object_class==37) and obj.id~=snapshot.player and obj.distance
            and (name==recipient or (string.contains(flags,"P") and string.contains(name,recipient)))
            and (not target or obj.distance<target.distance) then target=obj end
    end
    local range=settings_get(settings.by_name["inventorymanager.igrange"])
    if not target or target.distance>range then chat_line("Give recipient unavailable or outside IGRange") return end
    if profile_requests then
        if ilt_commands.profile_scan then chat_line("Loot profile scan already running") return end
        if string.lower(string.sub(query,-4))~=".utl" then query=query..".utl" end
        ilt_commands.count_profile(query,profile_requests,snapshot)
        ilt_commands.profile_scan.giver={rows={},index=1,confirmed=0,target=target.id,recipient=target.name,
            label=query,started=snapshot.time or 0,owner=snapshot.character_name,server=snapshot.server}
        ilt_commands.profile_scan.stacks=settings_get(settings.by_name["inventorymanager.treatstackassingleitem"])
        return
    end
    local rows={}
    local remaining=limit==0 and math.huge or limit
    local stacks=settings_get(settings.by_name["inventorymanager.treatstackassingleitem"])
    local regex=string.contains(flags,"r")
    local lower=string.lower(query)
    for _,item in ipairs(snapshot.inventory or {}) do
        local name=string.lower(item.name or "")
        local match=name==lower or (string.contains(flags,"p") and string.contains(name,lower))
        if regex then
            match=tryregextest and tryregextest(item.name or "",query)
            if match==nil then chat_line("Invalid or unavailable item regex") return end
        end
        if match and item.id and not item.equipped then
            local count=math.max(1,item.count or 1)
            local amount=stacks and count or math.min(remaining,count)
            rows[#rows+1]={id=item.id,amount=amount}
            remaining=remaining-(stacks and 1 or amount)
            if remaining<=0 then break end
        end
    end
    if #rows==0 then chat_line("No matching carried items") return end
    ilt_commands.give_job={rows=rows,index=1,target=target.id,recipient=target.name,confirmed=0,
        label=regex and query or lower,started=snapshot.time or 0,owner=snapshot.character_name,server=snapshot.server}
end

function ilt_commands.give_tick(snapshot)
    local job=ilt_commands.give_job
    if not job then return end
    local row=job.rows[job.index]
    local item
    for _,owned in ipairs(snapshot.inventory or {}) do
        if owned.id==row.id then item=owned break end
    end
    if job.before and (snapshot.inventory_failure_serial or 0)>(job.failure_serial or 0)
        and snapshot.inventory_failure_item==row.id then
        ilt_commands.finish_give("stopped because the server rejected the transfer",snapshot)
        return
    end
    if job.before and not item and (not snapshot.inventory or ilt_commands.inventory_truncated(snapshot)) then
        if (snapshot.time or 0)>=job.deadline then
            ilt_commands.finish_give("stopped because inventory did not confirm the requested quantity",snapshot)
        end
        return
    end
    local count=item and math.max(1,item.count or 1) or 0
    if job.before then
        if count==job.before-row.amount then
            job.confirmed=job.confirmed+row.amount
            job.index=job.index+1
            job.before=nil
            if job.index>#job.rows then ilt_commands.finish_give("complete",snapshot) end
        elseif count~=job.before or (snapshot.time or 0)>=job.deadline then
            ilt_commands.finish_give("stopped because inventory did not confirm the requested quantity",snapshot)
        end
        return
    end
    if #ilt_commands.actions>0 or snapshot.inventory_busy then return end
    local range=settings_get(settings.by_name["inventorymanager.igrange"])
    for _,obj in ipairs(snapshot.objects or {}) do
        if obj.id==job.target and obj.distance and obj.distance<=range and item and not item.equipped and count>=row.amount then
            job.failure_serial=snapshot.inventory_failure_serial or 0
            job.before=count
            job.deadline=(snapshot.time or 0)+15
            ilt_commands.queue_inventory({action="give_amount",item=row.id,target=job.target,amount=row.amount})
            return
        end
    end
    ilt_commands.finish_give("stopped because the item or recipient is unavailable",snapshot)
end

local function ub_command(text, requests, snapshot)
    text = trim(text or "")
    -- Accept a leading "/ub" or "ub" so pasted retail commands work.
    local l = string.lower(text)
    if string.sub(l, 1, 4) == "/ub " then text = trim(string.sub(text, 5))
    elseif string.sub(l, 1, 3) == "ub " then text = trim(string.sub(text, 4))
    elseif l == "/ub" or l == "ub" then text = "" end
    local words = split_words(text, 2)
    local verb = string.lower(words[1] or "")
    local rest = words[2] or ""
    if (verb == "jump" or verb == "simplejump") and rest == "" then
        table.insert(ilt_commands.actions, {action = "command", text = "/acueucm tapjump"})
    elseif string.sub(verb, 1, 4) == "jump" or verb == "simplejump" then
        local directions = {w = "forward", x = "backward", z = "strafeleft", c = "straferight"}
        local keys = {}
        local suffix = verb == "simplejump" and "" or string.sub(verb, 5)
        for i = 1, #suffix do
            local key = string.sub(suffix, i, i)
            if key ~= "s" and not directions[key] then
                chat_line("Unknown jump key: " .. key)
                return
            end
            keys[key] = true
        end
        local forward = keys.w ~= keys.x and (keys.w and directions.w or directions.x)
        local strafe = keys.z ~= keys.c and (keys.z and directions.z or directions.c)
        local direction = forward and strafe and (forward .. " " .. strafe) or forward or strafe or "standing"
        local args = split_words(rest, 2)
        local heading = args[2] and tonumber(args[1]) or 361
        local hold = tonumber(args[2] or args[1] or "0", 10)
        if verb == "simplejump" and args[2] then
            chat_line("Usage: /ub simplejump [milliseconds]")
        elseif args[2] and (not tonumber(args[1]) or heading < 0 or heading > 359) then
            chat_line("Direction should be a number between 0 and 359")
        elseif not hold or hold < 0 or hold > 1000 then
            chat_line("Hold time should be an integer between 0 and 1000 milliseconds")
        else
            local command = "/acueucm jump " .. heading .. " " .. tostring(keys.s == true) .. " " .. hold .. " " .. direction
            table.insert(ilt_commands.actions, {action = "command", text = command})
        end
    elseif verb == "face" then
        local heading = tonumber(rest)
        for i=1,#rest do
            if not string.contains("0123456789.",string.sub(rest,i,i)) then heading=nil break end
        end
        if not heading or heading >= math.huge then
            chat_line("Usage: /ub face <heading in degrees>")
            return
        end
        table.insert(ilt_commands.actions, {action="command", text="/acueucm face " .. tostring(heading % 360)})
    elseif verb=="queuestatus" or verb=="refreshqueues" or verb=="revalidate" then
        if rest=="" then ilt_commands.queue_command(verb,snapshot) else chat_line("Usage: /ub "..verb) end
    elseif verb=="clapstatus" then
        if rest=="" then ilt_commands.clap_status(snapshot) else chat_line("Usage: /ub clapstatus") end
    elseif verb=="chunkstatus" or verb=="chunkdebug" or verb=="chunkreset" or verb=="lootprofilestatus" then
        if rest=="" then ilt_commands.chunk_command(verb,snapshot) else chat_line("Usage: /ub "..verb) end
    elseif verb=="ig" or verb=="igp" then
        ilt_commands.give(verb=="igp" and "P" or "",rest,snapshot,requests)
    elseif string.sub(verb,1,4)=="give" then
        ilt_commands.give(string.sub(words[1],5),rest,snapshot)
    elseif verb == "arrow" and string.lower(rest) == "face" then
        table.insert(ilt_commands.actions, {action="command", text="/acueucm facewaypoint"})
    elseif verb == "arrow" then
        local parts = split_words(rest, 2)
        local coordinates = string.upper(parts[2] or "")
        if string.lower(parts[1] or "") ~= "point" or coordinates == "" then
            chat_line("Usage: /ub arrow point 32.7N, 45.5E | /ub arrow face")
            return
        end
        chat.next_id = chat.next_id + 1
        -- Retail accepts adjacent coordinates. Waypoint needs a separator.
        local hemisphere = string.findplain(coordinates, "N") or string.findplain(coordinates, "S")
        if hemisphere and tonumber(string.sub(coordinates, hemisphere+1, hemisphere+1)) then
            coordinates = string.sub(coordinates,1,hemisphere) .. ", " .. string.sub(coordinates,hemisphere+1)
        end
        requests[#requests + 1] = {id="ub_arrow_" .. chat.next_id, service="waypoint", operation="set",
            coordinates=coordinates}
    elseif verb=="bc" or verb=="bct" then
        ilt_commands.network.broadcast(rest,verb=="bct",snapshot,requests)
    elseif verb == "netclients" then
        ilt_commands.network.command(rest,snapshot)
    elseif verb == "lsdlb" or verb == "lsdclearcache" then
        local block=tonumber(rest,16)
        for i=1,#rest do if not string.findplain("0123456789abcdef",string.lower(string.sub(rest,i,i))) then block=nil break end end
        if verb=="lsdlb" and (#rest~=8 or not block or block<0 or block>4294967295) then chat_line("Usage: /ub lsdlb <8 hexadecimal digits>") return end
        if verb=="lsdclearcache" and rest~="" then chat_line("Usage: /ub lsdclearcache") return end
        chat.next_id=chat.next_id+1
        requests[#requests+1]={id="ub_lsd_"..chat.next_id,service="landblock_spawns",operation=verb=="lsdlb" and "ensure" or "clear",
            landblock=block,root=settings_get(settings.by_name["lifestoned.lsdwebroot"]),ttl=settings_get(settings.by_name["lifestoned.lsdcacheseconds"])}
    elseif verb=="login" then
        local args=split_words(rest,2)
        local op=string.lower(args[1] or "")
        if op=="list" and not args[2] then
            requests[#requests+1]={id="ub_login_roster",service="login_roster",operation="list"}
        elseif op=="clear" and not args[2] then
            snapshot.login_request={id="ub_login_next",service="login_roster",operation="clear"}
        elseif (op=="next" or op=="nextr" or op=="nextl" or op=="nextrl") and args[2] then
            snapshot.login_request={id="ub_login_next",service="login_roster",operation="next",name=args[2],
                relative=string.contains(op,"r"),loop=string.contains(op,"l")}
        else chat_line("Usage: /ub login list|clear or /ub login next[r][l] <name or index>") end
    elseif verb=="prepclick" then
        local parts=split_words(rest,3)
        local answer=string.lower(parts[1] or "")
        local seconds=tonumber(parts[2] or "0")
        local valid=true
        for i=1,#(parts[2] or "") do if not string.findplain("0123456789",string.sub(parts[2],i,i)) then valid=false break end end
        if (answer~="yes" and answer~="no" and answer~="stop") or parts[3] or (answer=="stop" and parts[2]) or not valid or not seconds or seconds>3600 then
            chat_line("Usage: /ub prepclick yes|no [0-3600 seconds] or /ub prepclick stop")
        else
            chat.next_id=chat.next_id+1
            requests[#requests+1]={id="ub_prepclick_"..chat.next_id,service="prep_confirmation",operation=answer,seconds=seconds}
        end
    elseif verb == "clearbugged" then
        if rest=="" then ilt_commands.clearbugged(snapshot) else chat_line("Usage: /ub clearbugged") end
    elseif verb == "testassessor" then
        if rest=="" then ilt_commands.test_assessor(snapshot) else chat_line("Usage: /ub testassessor") end
    elseif verb == "autosalvagedebug" then
        ilt_commands.autosalvage.debug(snapshot)
    elseif verb == "autosalvage" or verb == "autosalvagereload" then
        ilt_commands.autosalvage.command(rest,snapshot,requests)
    elseif verb == "autovendor" then
        ilt_commands.autovendor.command(rest,snapshot,requests)
    elseif verb == "vendor" then
        local args = split_words(rest, 2)
        local mode, query = string.lower(args[1] or ""), string.lower(args[2] or "")
        if mode == "opencancel" and query == "" then
            ilt_commands.vendor_open = nil
        elseif mode == "open" or mode == "openp" then
            local decimal, hex = ilt_commands.target_ids(query)
            local best, nearest, hex_match
            for _, obj in ipairs(snapshot.objects or {}) do
                if obj.object_class == 25 then
                    if obj.id == decimal then best, hex_match = obj, nil break end
                    if obj.id == hex then hex_match = obj end
                    local name, distance = string.lower(obj.name or ""), obj.distance or math.huge
                    if (query == "" or name == query or (mode == "openp" and string.contains(name, query)))
                        and (not best or distance < nearest) then best, nearest = obj, distance end
                end
            end
            best = hex_match or best
            ilt_commands.vendor_open = best and {id=best.id, attempts=0, due=0} or nil
            if not best then chat_line("Could not find vendor " .. query) end
        else chat_line("Usage: /ub vendor open[p] [name or ID] or /ub vendor opencancel") end
    elseif verb == "calcdamage" then
        ilt_commands.tink_selected(snapshot, "missile")
    elseif verb == "getjob" then
        ilt_commands.getjob(snapshot)
    elseif verb == "tinkcalc" then
        ilt_commands.tink_selected(snapshot)
    elseif verb=="translateroute" then
        local args=split_words(rest)
        local force=string.lower(args[#args] or "")=="force"
        if force then table.remove(args) end
        local function block(s)
            local hex=string.lower(s or "")
            if string.sub(hex,1,2)=="0x" then hex=string.sub(hex,3) end
            if #hex==0 or #hex>8 then return end
            for i=1,#hex do
                local c=string.sub(hex,i,i)
                if not ((c>="0" and c<="9") or (c>="a" and c<="f")) then return end
            end
            return tonumber(hex,16)
        end
        local from,to=block(args[1]),nil
        local source,output
        for i=2,#args-2 do
            if string.sub(string.lower(args[i]),-4)==".nav" and block(args[i+1]) then
                to=block(args[i+1])
                source=table.concat(args," ",2,i)
                output=table.concat(args," ",i+2)
            end
        end
        if not from or not to or string.sub(string.lower(output or ""),-4)~=".nav" then
            chat_line("Usage: /ub translateroute <start landblock> <input.nav> <end landblock> <output.nav> [force]")
        else
            ilt_commands.translate_serial=(ilt_commands.translate_serial or 0)+1
            requests[#requests+1]={id="ub_translate_"..ilt_commands.translate_serial,service="import",operation="translate_route",name=source,output=output,from=from,to=to,force=force}
        end
    elseif verb=="equip" then
        ilt_commands.equipment.command(rest,snapshot,requests)
    elseif verb=="professor" then
        ilt_commands.professor.command(rest,snapshot,requests)
    elseif verb=="packsort" or verb=="packsortpreview" or verb=="packsortlist" or verb=="packsortreload" or verb=="packsortshow" then
        ilt_commands.packsorter.command(verb,rest,snapshot,requests)
    elseif verb == "autocram" then
        if rest ~= "" then chat_line("Usage: /ub autocram")
        elseif ilt_commands.cram or ilt_commands.unstack or ilt_commands.packsorter.job then chat_line("Inventory job already running")
        elseif not snapshot.inventory or not snapshot.packs or not snapshot.player then chat_line("Inventory unavailable")
        else
            local packs, ids = {}, {}
            for _, bag in ipairs(snapshot.packs) do packs[bag.id] = true end
            for _, item in ipairs(snapshot.inventory) do
                if item.container == snapshot.player and not packs[item.id] and item.type ~= 512 and not item.equipped then
                    ids[#ids + 1] = item.id
                end
            end
            ilt_commands.cram = {ids=ids, index=1}
        end
    elseif verb=="dispel" or verb=="dispeltool" then ilt_commands.dispel.command(verb,rest,snapshot)
    elseif verb == "unstack" then
        if rest ~= "" then chat_line("Usage: /ub unstack")
        elseif ilt_commands.unstack or ilt_commands.cram or ilt_commands.packsorter.job then chat_line("Inventory job already running")
        elseif not snapshot.selected or snapshot.selected == 0 then chat_line("Select a carried stack to unstack")
        else
            ilt_commands.unstack = {id = snapshot.selected, remaining = math.min(102, snapshot.main_pack_slots or 0)}
        end
    elseif verb == "autostack" then
        if rest ~= "" then
            chat_line("Usage: /ub autostack")
        else
            table.insert(ilt_commands.actions, {action = "command", text = "/acueitems merge"})
        end
    elseif verb=="spell" then ilt_commands.spell_manager.command(rest,snapshot,requests)
    elseif verb=="loot" then ilt_commands.loot_editor(rest,snapshot,requests)
    elseif verb == "playsound" then
        local args = split_words(rest, 2)
        local volume = tonumber(args[1])
        local asset = volume and (args[2] or "") or rest
        if asset == "" then
            chat_line("Usage: /ub playsound [volume percent] <WAV filename>")
            return
        end
        if not string.findplain(asset, ".") then asset = asset .. ".wav" end
        chat.next_id = chat.next_id + 1
        local source = "bundled"
        if #asset == 50 and string.sub(asset, 1, 6) == "sound-" then source = "custom" end
        requests[#requests + 1] = { id = "ub_sound_" .. chat.next_id, service = "sound", operation = "play",
            source = source, asset = asset, volume = math.max(0, math.min(100, volume or 50)) / 100 }
    elseif verb == "opt" then
        cmd_opt(rest)
    elseif verb == "chatfilter" then
        local args = split_words(string.lower(rest), 2)
        local group, toggle = args[1], args[2]
        local matched = false
        if toggle == "true" or toggle == "false" then
            for _, entry in ipairs(settings.list) do
                if entry.tool == "ChatFilter" then
                    local dot = string.findplain(entry.short, ".")
                    if dot and (group == "all" or group == string.lower(string.sub(entry.short, 1, dot - 1))) then
                        settings_put(entry, toggle == "true")
                        matched = true
                    end
                end
            end
        end
        if not matched then chat_line("Usage: /ub chatfilter <attackonyou|attackontarget|misc|youcast|otherscast|recharge|message|all> <true|false>") end
    elseif verb == "delay" then
        local args = split_words(rest, 2)
        local ms = tonumber(args[1] or "", 10)
        if not ms or ms <= 0 or not args[2] or args[2] == "" then
            chat_line("Usage: /ub delay <milliseconds> <command>")
        else ilt_commands.delay(ms, args[2]) end
    elseif verb == "xpmeter" then
        ilt_commands.xpmeter(rest, snapshot)
    elseif verb == "xp" then
        local args = split_words(rest, 2)
        local entry = settings.by_name["autoxp.policy"]
        local policy = settings_get(entry)
        if rest == "" then
            chat_line("Current experience policy weights:")
            local targets = {}
            for target, weight in pairs(policy) do
                if type(weight) == "number" and weight > 0 then targets[#targets + 1] = target end
            end
            table.sort(targets)
            for _, target in ipairs(targets) do chat_line(target .. ": " .. tostring(policy[target])) end
        elseif rest == "level" or rest == "slow" then
            ilt_commands.xp_preview(snapshot, policy, rest)
        elseif rest == "test" then
            ilt_commands.xp_preview(snapshot, policy)
        elseif args[1] == "export" then
            local pairs_out = {}
            for target, weight in pairs(policy) do
                pairs_out[#pairs_out + 1] = target .. "=" .. tostring(weight)
            end
            table.sort(pairs_out)
            chat_lines_packed(pairs_out, ";")
        elseif args[1] == "import" and args[2] then
            local remaining = args[2] .. ";"
            while remaining ~= "" do
                local stop = string.findplain(remaining, ";")
                local pair = string.sub(remaining, 1, stop - 1)
                remaining = string.sub(remaining, stop + 1)
                local eq = string.findplain(pair, "=")
                if eq then
                    local target, raw = string.sub(pair, 1, eq - 1), string.sub(pair, eq + 1)
                    local weight = tonumber(raw)
                    if not string.findplain(raw, "=") then
                        if entry.default[target] == nil then chat_line("Unable to parse XpTarget " .. target)
                        elseif not weight or weight ~= weight or math.abs(weight) == math.huge then
                            chat_line("Unable to parse " .. raw .. " for " .. target)
                        else policy[target] = weight end
                    end
                end
            end
            settings_put(entry, policy)
        else chat_line("Usage: /ub xp [test | level | slow | export | import <target=weight;...>]") end
    elseif verb == "xpdebug" then
        ilt_commands.xpdebug(snapshot)
    elseif verb == "augs" then
        ilt_commands.augs()
    elseif verb == "enlighten" then
        ilt_commands.enlighten_check(string.lower(rest),snapshot,requests)
    elseif verb == "enlightenment" then
        if rest == "" then
            ub_ui.goto_enlightenment = true
            requests[#requests + 1] = { id = "ub_window", service = "window", operation = "show" }
        else ilt_commands.enlightenment(rest) end
    elseif verb == "bank" then
        ilt_commands.bank()
    elseif verb == "banktrace" then
        if rest=="" then ilt_commands.banktrace() else chat_line("Usage: /ub banktrace") end
    elseif verb == "bankparse" then
        ilt_commands.bankparse(rest)
    elseif verb == "questbonus" then
        ilt_commands.questbonus(rest)
    elseif verb == "qblist" then
        ilt_commands.qblist()
    elseif verb == "miniremote" then
        ilt_commands.mini.command(rest,snapshot,requests)
    elseif verb == "gearupgrade" then
        ilt_commands.gearbaseline.upgrade(rest,snapshot)
    elseif verb == "gearbaseline" then
        ilt_commands.gearbaseline.command(rest,snapshot,requests)
    elseif verb == "surgingstrength" then
        ilt_commands.surge.command(rest,snapshot)
    elseif verb == "statushud" then
        cmd_statushud(rest)
    elseif string.sub(verb, 1, 3) == "use" then
        ilt_commands.use(string.sub(verb, 4), rest, snapshot)
    elseif string.sub(verb, 1, 6) == "select" then
        ilt_commands.select(string.sub(verb, 7), rest, snapshot)
    elseif verb == "id" or verb == "pos" then
        local id = snapshot.selected or 0
        if rest ~= "" then chat_line("Usage: /ub " .. verb)
        elseif id == 0 then chat_line((verb == "id" and "Id" or "pos") .. ": No object selected")
        else
            chat_line(string.format("Id: %d ( 0x%08X )", id >= 2147483648 and id - 4294967296 or id, id))
            if verb == "pos" then ilt_commands.pos(id, snapshot) end
        end
    elseif verb == "portal" or verb == "portalp" or verb == "closestportal" then
        ilt_commands.portal(verb, rest, snapshot)
    elseif verb == "swearallegiance" or verb == "swearallegiancep" or verb == "breakallegiance" or verb == "breakallegiancep" then
        local target = ilt_commands.find_player(snapshot, rest, string.sub(verb, -1) == "p")
        if not target then chat_line("Could not find a matching player.") return end
        local swear = string.sub(verb, 1, 5) == "swear"
        table.insert(ilt_commands.actions, { action = "allegiance", operation = swear and "swear" or "break", target = target.id })
        chat_line(string.format("%s %s[0x%08X]", swear and "Swearing Allegiance to" or "Breaking Allegiance from", target.name, target.id))
    elseif verb == "follow" or verb == "followp" then
        if rest == "" then chat_line("Usage: /ub follow[p] <name>"); return end
        local nearest = ilt_commands.find_player(snapshot, rest, verb == "followp")
        if nearest then
            table.insert(ilt_commands.actions, { action = "follow_player", target = nearest.id })
            chat_line("UCM follow target requested: " .. nearest.name)
        else chat_line("Could not find player " .. rest) end
    elseif verb == "close" then
        if not snapshot.container or snapshot.container == 0 then chat_line("No container is currently open.")
        elseif rest == "corpse" or rest == "chest" then
            ilt_commands.queue_inventory({ action = "close_container", container = snapshot.container, container_kind = rest })
        end
    elseif verb == "combatstate" then
        ilt_commands.combatstate(rest)
    elseif verb == "printcolors" then
        local names = { "Broadcast", "AllChannels", "Speech", "Tell", "OutgoingTell", "System", "Combat", "Magic", "Channel", "ChannelSend", "Social", "SocialSend", "Emote", "Advancement", "Abuse", "Help", "Appraisal", "Spellcasting", "Allegiance", "Fellowship", "WorldBroadcast", "CombatEnemy", "CombatSelf", "Recall", "Craft", "Salvaging", "ChatError", "General", "Trade", "LFG", "Roleplay", "AdminTell", "Society" }
        for i, name in ipairs(names) do
            chat.queue[#chat.queue + 1] = { text = "[PrintColors]" .. name .. " (" .. (i - 1) .. ")", palette_index = i - 1 }
        end
    elseif verb == "playeroption" then
        ilt_commands.playeroption(rest)
    elseif verb == "propertydump" then
        if rest == "" then ilt_commands.propertydump(snapshot) else chat_line("Usage: /ub propertydump") end
    elseif verb == "player" then
        ilt_commands.player_open(rest, requests)
    elseif verb == "date" or verb == "dateutc" then
        local value = ilt_commands.datetime(snapshot, verb == "dateutc" and "utc" or "local", rest == "" and "dddd dd MMMM HH:mm:ss" or rest)
        if value ~= "" then chat_line("Current Date: " .. value) end
    elseif verb == "autotrade" then
        ilt_commands.trade_command(rest,snapshot,requests)
    elseif verb == "count" then
        if ilt_commands.profile_scan then chat_line("Counter already running.") return end
        -- Retail accepts trailing debug/think flags in any order. Its count
        -- results always use ChatThink; the flags are never part of a filename.
        local lower=string.lower(rest)
        while string.sub(lower,-6)==" debug" or string.sub(lower,-6)==" think" do
            rest=trim(string.sub(rest,1,-7))
            lower=string.lower(rest)
        end
        local args = split_words(rest, 2)
        -- Retail documents both the explicit forms and bare item/profile names.
        if rest ~= "" and args[1] ~= "item" and args[1] ~= "profile" and args[1] ~= "player" then
            local is_profile = string.lower(string.sub(rest, -4)) == ".utl"
            args = { is_profile and "profile" or "item", rest }
        end
        if args[1] == "profile" and args[2] then
            ilt_commands.count_profile(args[2], requests, snapshot)
            return
        end
        if args[1] == "item" and args[2] then
            if not snapshot.inventory then chat_line("Inventory unavailable") return end
            if not tryregextest then chat_line("Item counting requires the updated Unreal client") return end
            local pattern = "(?i)" .. args[2]
            if tryregextest("", pattern) == nil then chat_line("Invalid regex or regex work limit reached") return end
            local totals, names, total = {}, {}, 0
            for _, item in ipairs(snapshot.inventory) do
                if item.name then
                    if totals[item.name] == nil then
                        local matched = tryregextest(item.name, pattern)
                        if matched == nil then chat_line("Regex work limit reached") return end
                        totals[item.name] = matched and 0 or false
                        if matched then names[#names + 1] = item.name end
                    end
                    if totals[item.name] then
                        local quantity = (item.max_stack or 0) > 1 and math.max(1, item.count or 1) or 1
                        totals[item.name] = totals[item.name] + quantity
                        total = total + quantity
                    end
                end
            end
            table.sort(names)
            for _, name in ipairs(names) do ilt_commands.counter_result(snapshot,"Item Count: " .. name .. " - " .. totals[name]) end
            if #names == 0 then ilt_commands.counter_result(snapshot,"Item Count: " .. args[2] .. " - 0") end
            local limit = ilt_commands.inventory_truncated(snapshot) and " (inventory scan limit reached)" or ""
            ilt_commands.counter_result(snapshot,"Total Item Count: " .. total .. limit)
            return
        end
        local radius = tonumber(args[2] or "", 10)
        if args[1] ~= "player" or not radius or radius < 0 then
            chat_line("Usage: /ub count item <name regex> or /ub count profile <file.utl> or /ub count player <range in metres>")
        elseif not snapshot.objects then
            chat_line("Nearby players unavailable")
        else
            local count = 0
            for _, obj in ipairs(snapshot.objects) do
                if obj.player and obj.id ~= snapshot.player and obj.distance and obj.distance < radius then
                    count = count + 1
                end
            end
            local last = snapshot.objects[#snapshot.objects]
            local partial = radius > 240 or (snapshot.objects_truncated and last and last.distance < radius)
            ilt_commands.counter_result(snapshot,"Player Count: " .. count .. (partial and " or more (nearby scan limit)" or ""))
        end
    elseif verb == "vitae" then
        if rest ~= "" then chat_line("Usage: /ub vitae")
        elseif snapshot.vitae_penalty == nil then chat_line("Vitae unavailable")
        else chat_line("My vitae is " .. snapshot.vitae_penalty .. "%") end
    elseif verb == "fellow" then
        if string.lower(rest) ~= "status" then
            local args = split_words(rest, 2)
            local op, name = string.lower(args[1] or ""), args[2] or ""
            local action = { action = "fellowship", operation = op }
            if op == "create" and name ~= "" then action.name = name
            elseif op == "recruit" or op == "recruitp" or op == "dismiss" or op == "dismissp" or op == "leader" or op == "leaderp" then
                local partial = string.sub(op, -1) == "p"
                if partial then action.operation = string.sub(op, 1, -2) end
                local members
                if action.operation ~= "recruit" then members = (snapshot.fellowship or {}).members or {} end
                local target = ilt_commands.find_player(snapshot, name, partial, members)
                if not target then chat_line("Could not find a matching player.") return end
                action.target = target.id
            elseif name ~= "" or (op ~= "quit" and op ~= "disband" and op ~= "open" and op ~= "close") then
                chat_line("Usage: /ub fellow status | create <name> | quit | disband | open | close | recruit[p] | dismiss[p] | leader[p]")
                return
            end
            table.insert(ilt_commands.actions, action)
            return
        end
        local f = snapshot.fellowship
        if not f then chat_line("Fellowship information unavailable") return end
        if not f.valid then chat_line("You are not in a fellowship.") return end
        local members = f.members or {}
        local flags = { f.open and "Open" or "Closed", f.locked and "Locked" or "Not locked" }
        if f.share_xp ~= nil then flags[#flags + 1] = f.share_xp and "Sharing XP" or "Not sharing XP" end
        if f.even_split ~= nil then flags[#flags + 1] = f.even_split and "Even split" or "Uneven split" end
        local ids = f.leader and snapshot.player and string.format("%08X %08X ", f.leader, snapshot.player) or ""
        chat_line(string.format("%s%s: %d member%s. %s.", ids, f.name, #members, #members == 1 and "" or "s", table.concat(flags, ", ")))
        for _, member in ipairs(members) do
            local level = member.level and ("[" .. member.level .. "]") or ""
            chat_line(member.name .. level .. " H:" .. tostring(member.health or "?") .. "/" .. tostring(member.max_health or "?")
                .. (member.id == f.leader and " (Leader)" or ""))
        end
    elseif verb == "dumpskills" then
        if rest == "" then ilt_commands.dump_skills(snapshot)
        else chat_line("Usage: /ub dumpskills") end
    elseif verb == "listvars" or verb == "listpvars" or verb == "listgvars" then
        if rest == "" then ilt_commands.list_variables(verb == "listgvars" and "global" or verb == "listpvars", snapshot)
        else chat_line("Usage: /ub " .. verb) end
    elseif verb == "mexec" then
        ilt_commands.mexec(rest, snapshot)
    elseif verb == "myquests" then
        ilt_commands.myquests()
    elseif verb == "quests" then
        cmd_quests(rest)
    elseif verb == "settings" or verb == "" then
        if rest ~= "" then
            for _, tool in ipairs(settings.tools) do
                if string.lower(tool.name) == string.lower(rest) then
                    ub_ui.tool, ub_ui.page, ub_ui.filter, ub_ui.goto_settings = tool.name, 1, "", true
                end
            end
        end
        requests[#requests + 1] = { id = "ub_window", service = "window", operation = "show" }
    elseif verb=="setmotion" then
        local args=split_words(rest)
        if #args~=2 or (args[2]~="0" and args[2]~="1") or ilt_commands.motion(verb,args[1],tonumber(args[2]),snapshot)==0 then
            chat_line("Usage: /ub setmotion <Forward|Backward|TurnRight|TurnLeft|StrafeRight|StrafeLeft|Walk> <0|1>")
        end
    elseif verb=="clearmotion" and rest=="" then ilt_commands.motion(verb,nil,nil,snapshot)
    elseif verb == "summonsdefaults" then ilt_commands.summons.command(rest,snapshot,requests)
    elseif verb == "help" then
        cmd_help(rest)
    else
        chat_line("Unknown command \"" .. words[1] .. "\". Not ported yet, or try /plugin utilitybelt help")
    end
end

function ilt_commands.tracked_target(snapshot, id)
    local key = math.tointeger(id)
    if key and snapshot.tracked_targets then return snapshot.tracked_targets[tostring(key)] end
end
