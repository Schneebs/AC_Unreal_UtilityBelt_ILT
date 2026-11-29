-- ILT StatusHUD item conversion rates and session counts.
local tracking = {}
local function tracking_reset()
    tracking = { hud_entries = {}, started = game.now, bank = {}, baselines = {}, lum_history = {}, name = "", items = 100, coins = 10, quantity = 1, counts = {}, page = 1, status = "" }
end
tracking_reset()

function ilt_commands.tracking_login(s)
    if tracking.login_checked or not s.character_name or not s.server then return end
    tracking.login_checked=true
    local saved=data_get("tracking").session
    if opt("StatusHUD.AutoResetOnLogin") or type(saved)~="table" or saved.character~=s.character_name or saved.server~=s.server then return end
    tracking.counts=deep_copy(saved.counts or {})
    tracking.kills=saved.kills or 0
    tracking.base_xp=saved.base_xp
    local elapsed=saved.elapsed or 0
    if saved.at and s.unix_time then elapsed=elapsed+math.max(0,s.unix_time-saved.at) end
    tracking.started=game.now-elapsed
    for key,base in pairs(saved.baselines or {}) do
        tracking.baselines[key]={value=base.value,time=tracking.started+base.offset}
    end
end

function ilt_commands.tracking_save(s)
    if not s.character_name or not s.server then return end
    local store=data_get("tracking")
    if opt("StatusHUD.AutoResetOnLogin") then
        if store.session then store.session=nil;data_changed() end
        return
    end
    local baselines={}
    for key,base in pairs(tracking.baselines) do baselines[key]={value=base.value,offset=base.time-tracking.started} end
    local saved=store.session
    if saved and saved.character==s.character_name and saved.server==s.server and saved.kills==(tracking.kills or 0)
        and saved.base_xp==tracking.base_xp and deep_equal(saved.baselines,baselines) and deep_equal(saved.counts,tracking.counts)
        and saved.elapsed and math.abs((game.now-tracking.started)-saved.elapsed)<60 then return end
    store.session={character=s.character_name,server=s.server,counts=deep_copy(tracking.counts),kills=tracking.kills or 0,
        base_xp=tracking.base_xp,baselines=baselines,elapsed=game.now-tracking.started,at=s.unix_time}
    data_changed()
end

function ilt_commands.status_rows(rows)
    local keys = {}
    for key in pairs(tracking.hud_entries) do keys[#keys + 1] = key end
    table.sort(keys)
    for index, key in ipairs(keys) do
        local entry = tracking.hud_entries[key]
        rows[#rows + 1] = w_text("ub_meta_status_" .. index, key .. ": " .. entry.value, {color = entry.color})
    end
end

function ilt_commands.status_color(key, value, color)
    if type(key) ~= "string" or type(value) ~= "string" or type(color) ~= "number" or
        color ~= color or color < -2147483648 or color > 2147483647 then return nil end
    local rounded = math.floor(color)
    local fraction = color - rounded
    if fraction > 0.5 or (fraction == 0.5 and rounded % 2 == 1) then rounded = rounded + 1 end
    tracking.hud_entries[key] = {value=value, color=string.format("#%06X", rounded % 16777216)}
    return 1
end

local function tracking_rates()
    local saved = data_get("tracking")
    if saved.rates == nil then
        saved.rates = {
            ["ancient pyreal"] = { name = "Ancient Pyreal", items = 100, coins = 37 },
            ["strawberry jam jar"] = { name = "Strawberry Jam Jar", items = 100, coins = 10 },
        }
    end
    return saved.rates
end

cmd_statushud = function(args)
    local words = split_words(args)
    local action = string.lower(words[1] or "status")
    if action == "start" or action == "enable" or action == "stop" or action == "toggle" then
        local entry = settings.by_name["statushud.enabled"]
        local enabled = action == "start" or action == "enable" or (action == "toggle" and not settings_get(entry))
        settings_put(entry, enabled)
        chat_line(settings_full_display(entry))
    elseif action == "reset" then
        tracking.baselines, tracking.lum_history = {}, {}
        tracking.inventory_base,tracking.inventory_pending=nil,nil
        tracking.counts = {}
        tracking.kills = 0
        tracking.started, tracking.base_xp, tracking.xp = game.now, nil, nil
        chat_line("Tracking session counts reset.")
    elseif action == "test" and #words == 1 then
        ilt_commands.status_color("Test","StatusHUD Working!",0xFFFFFF)
        chat_line("Test entry added - check StatusHUD")
    elseif action == "track" or action == "test" then
        local count = math.tointeger(tonumber(words[#words]) or 0)
        local name = table.concat(words, " ", 2, #words - 1)
        if string.sub(name, 1, 1) == '"' and string.sub(name, -1) == '"' then name = string.sub(name, 2, -2) end
        local key = string.lower(name)
        if name == "" or #name > 128 or not count or count < 1 or count > 1000000 then
            chat_line("Usage: statushud " .. action .. " <item name> <count 1-1000000>")
        elseif action == "track" then
            tracking_rates()[key] = { name = name, items = count, coins = 1 }
            data_changed()
            chat_line("Tracking " .. name .. " at " .. count .. " items per coin.")
        elseif tracking_rates()[key] then
            tracking.counts[key] = (tracking.counts[key] or 0) + count
            chat_line("Added " .. count .. " to the session count for " .. name .. ".")
        else
            chat_line("No tracking rate for " .. name .. ".")
        end
    elseif action == "debug" then
        chat_line("Chat debug "..(opt("StatusHUD.DebugChatParsing") and "enabled" or "disabled"))
        chat_line("Leaftide debug mode: "..(opt("Leaftide.DebugMode") and "enabled" or "disabled"))
    elseif action == "status" then
        local total, entries = 0, {}
        for key, rate in pairs(tracking_rates()) do
            local count = tracking.counts[key] or 0
            total = total + count * rate.coins / rate.items
            entries[#entries + 1] = string.format("%s: %d received (%d items = %d coins)", rate.name, count, rate.items, rate.coins)
        end
        table.sort(entries)
        chat_line(string.format("Session value: %.2f coins", total))
        chat_lines_packed(entries, " | ")
    else
        chat_line("statushud start | enable | stop | toggle | reset | status | debug | track <item name> <count> | test <item name> <count>")
    end
end

local function received_item(line)
    local words = split_words(string.lower(line))
    line = table.concat(words, " ")
    if string.sub(line, -1) ~= "." then return nil end
    line = string.sub(line, 1, -2)
    if starts_with(line, "you found ") then return string.sub(line, 11) end
    if starts_with(line, "you receive ") then
        local stop = string.findplain(line, " from ", 13)
        if stop then return string.sub(line, 13, stop - 1) end
    end
    for _, phrase in ipairs({ " gives you ", " has given you ", " drops " }) do
        local start = string.findplain(line, phrase)
        if start then return string.sub(line, start + #phrase) end
    end
end

local bank_metrics = {
    { key = "Luminance", label = "Luminance", option = "ShowLumPerHour" },
    { key = "EnlightenedCoins", label = "Enlightened Coins", option = "ShowCoinsPerHour" },
    { key = "Pyreals", label = "Pyreals", option = "ShowPyrealsPerHour" },
}

local function tracking_tick(snapshot, lines, balances)
    for key, value in pairs(balances) do tracking.bank[key] = value end
    local carried
    if type(snapshot.combat_kill_serial)=="number" then
        local serial=snapshot.combat_kill_serial
        if tracking.kill_owner==snapshot.player and tracking.kill_server==snapshot.server and tracking.last_kill and leaftide_active(snapshot.server) then
            tracking.kills=(tracking.kills or 0)+(serial-tracking.last_kill)%4294967296
        end
        tracking.last_kill=serial;tracking.kill_owner=snapshot.player;tracking.kill_server=snapshot.server
        tracking.kills=tracking.kills or 0
    end
    if snapshot.inventory and not ilt_commands.inventory_truncated(snapshot) then
        carried = 0
        for _, item in ipairs(snapshot.inventory) do
            if tonumber(item.wcid) == 273 or string.lower(item.name or "") == "pyreal" then
                carried = carried + (tonumber(item.count) or tonumber(item.stack) or 1)
            end
        end
    end
    tracking.carried = carried
    for _, metric in ipairs(bank_metrics) do
        local value = tracking.bank[metric.key]
        if value and not tracking.baselines[metric.key] and (metric.key ~= "Pyreals" or carried) then
            tracking.baselines[metric.key] = { time = game.now, value = value + (metric.key == "Pyreals" and carried or 0) }
        end
    end
    local quads = snapshot.char_quads or {}
    local total_xp = tonumber(quads["1"] or quads[1])
    if total_xp then
        tracking.base_xp = tracking.base_xp or total_xp
        tracking.xp = total_xp
    end
    for _, e in ipairs(snapshot.events or {}) do
        if e.type == "change" then
            if e.id == "ub_track_quantity" then tracking.quantity = tonumber(e.value) or 0 end
            if e.id == "ub_track_name" then tracking.name = trim(tostring(e.value or "")) end
            if e.id == "ub_track_items" then tracking.items = tonumber(e.value) or 0 end
            if e.id == "ub_track_coins" then tracking.coins = tonumber(e.value) or 0 end
        elseif e.type == "click" then
            local key = string.lower(tracking.name)
            if e.id == "ub_track_add" then
                if key ~= "" and #key <= 128 and tracking.items >= 1 and tracking.coins >= 1
                    and math.tointeger(tracking.items) and math.tointeger(tracking.coins) then
                    tracking_rates()[key] = { name = tracking.name, items = tracking.items, coins = tracking.coins }
                    data_changed()
                    tracking.status = "Saved " .. tracking.name
                else tracking.status = "Enter an item name and positive whole numbers." end
            elseif e.id == "ub_track_credit" then
                if not tracking_rates()[key] then
                    tracking.status = "Enter the name of a listed item."
                elseif not math.tointeger(tracking.quantity) or tracking.quantity < 1 or tracking.quantity > 1000000 then
                    tracking.status = "Enter a whole count from 1 to 1000000."
                else
                    tracking.counts[key] = (tracking.counts[key] or 0) + tracking.quantity
                    tracking.status = "Added " .. tracking.quantity .. " " .. tracking_rates()[key].name
                end
            elseif e.id == "ub_track_remove" then
                if tracking_rates()[key] then
                    tracking_rates()[key] = nil
                    data_changed()
                    tracking.status = "Removed " .. tracking.name
                else tracking.status = "Enter the name of a listed item." end
            end
            tracking.page = w_pager_event(e, "ub_track", tracking.page)
        end
    end
    -- Current clients supply inventory revisions. Older snapshots use chat receipts.
    if snapshot.inventory_revision~=nil then
        if not opt("StatusHUD.Enabled") or not leaftide_active(snapshot.server) or not snapshot.inventory or ilt_commands.inventory_truncated(snapshot) then
            tracking.inventory_base,tracking.inventory_pending=nil,nil
        else
            local totals={}
            for key in pairs(tracking_rates()) do totals[key]=0 end
            for _,item in ipairs(snapshot.inventory) do
                local key=string.lower(item.name or "")
                if totals[key] then totals[key]=totals[key]+math.max(1,item.count or item.stack or 1) end
            end
            local base=tracking.inventory_base
            if not base then
                tracking.inventory_base,tracking.inventory_pending=totals,nil
            elseif deep_equal(base,totals) then tracking.inventory_pending=nil
            elseif not deep_equal(tracking.inventory_pending,totals) then
                tracking.inventory_pending,tracking.inventory_since=totals,game.now
            elseif game.now-tracking.inventory_since>=1 then
                for key,count in pairs(totals) do
                    if base[key] and count>base[key] then tracking.counts[key]=(tracking.counts[key] or 0)+count-base[key] end
                end
                tracking.inventory_base,tracking.inventory_pending=totals,nil
            end
        end
    end
    if not leaftide_active(snapshot.server) or not opt("StatusHUD.Enabled") then
        tracking.next_bank, tracking.lum_history = nil, {}
        return
    end
    if not bank.getting and (not tracking.next_bank or game.now >= tracking.next_bank) then
        bank_refresh()
        tracking.next_bank = game.now + 60
    end
    local history = tracking.lum_history
    while history[1] and history[1].time < game.now - 300 do table.remove(history, 1) end
    if balances.Luminance then
        if history[#history] and history[#history].time == game.now then table.remove(history) end
        history[#history + 1] = { time = game.now, value = balances.Luminance }
    end
    if snapshot.inventory_revision~=nil then return end
    tracking.inventory_base,tracking.inventory_pending=nil,nil
    for _, line in ipairs(lines) do
        local key = received_item(line)
        if key and tracking_rates()[key] then tracking.counts[key] = (tracking.counts[key] or 0) + 1 end
    end
end

local function tracking_page()
    local rows = {
        w_setting_check("StatusHUD.Enabled", "Track item receipts"),
        { id = "ub_track_name", type = "input", text = "Item name", value = tracking.name },
        w_row("ub_track_edit", {
            { id = "ub_track_items", type = "number", text = "Items", value = tracking.items, min = 1, max = 1000000, step = 1 },
            { id = "ub_track_coins", type = "number", text = "Coins", value = tracking.coins, min = 1, max = 1000000, step = 1 },
            w_button("ub_track_add", "Save rate"), w_button("ub_track_remove", "Remove by name"),
        }),
        w_row("ub_track_manual", {
            { id = "ub_track_quantity", type = "number", text = "Session count to add", value = tracking.quantity, min = 1, max = 1000000, step = 1 },
            w_button("ub_track_credit", "Add to session"),
        }),
    }
    local keys, total = {}, 0
    local rates = tracking_rates()
    for key, rate in pairs(rates) do
        keys[#keys + 1] = key
        total = total + (tracking.counts[key] or 0) * rate.coins / rate.items
    end
    table.sort(keys)
    local first, last, pages, page = w_page_bounds(#keys, tracking.page, 10)
    tracking.page = page
    for i = first, last do
        local key = keys[i]
        local rate = rates[key]
        rows[#rows + 1] = w_text("ub_track_row" .. i, string.format("%s    %d items = %d coins    Received: %d",
            rate.name, rate.items, rate.coins, tracking.counts[key] or 0))
    end
    if pages > 1 then rows[#rows + 1] = w_pager("ub_track", page, pages) end
    local elapsed = math.max(0, game.now - tracking.started)
    if opt("StatusHUD.ShowElapsedTime") then
        rows[#rows + 1] = w_text("ub_track_elapsed", string.format("Elapsed: %d:%02d:%02d",
            math.floor(elapsed / 3600), math.floor(elapsed / 60) % 60, math.floor(elapsed) % 60))
    end
    if opt("StatusHUD.ShowConvertedCoins") then
        rows[#rows + 1] = w_text("ub_track_total", string.format("Session value: %.2f coins", total))
        if elapsed > 0 then
            rows[#rows + 1] = w_text("ub_track_item_rate", string.format("Item value per hour: %.2f coins", total * 3600 / elapsed))
        end
    end
    if elapsed > 0 and tracking.xp and opt("StatusHUD.ShowXPPerHour") then
        rows[#rows + 1] = w_text("ub_track_xp_rate", string.format("XP per hour: %.0f", (tracking.xp - tracking.base_xp) * 3600 / elapsed))
    end
    for _, metric in ipairs(bank_metrics) do
        local base = tracking.baselines[metric.key]
        if base and tracking.bank[metric.key] ~= nil and game.now > base.time and opt("StatusHUD." .. metric.option) and (metric.key ~= "Pyreals" or tracking.carried) then
            local value = tracking.bank[metric.key] + (metric.key == "Pyreals" and tracking.carried or 0)
            local hourly = (value - base.value) * 3600 / (game.now - base.time)
            if hourly >= 0 then
                local text = string.format("%s per hour: %.0f", metric.label, hourly)
                if metric.key == "Pyreals" then text = text .. string.format(" (%.1f MMD/h)", hourly / 250000) end
                rows[#rows + 1] = w_text("ub_track_rate_" .. metric.key, text)
            end
        end
    end
    local history = tracking.lum_history
    if #history >= 2 and opt("StatusHUD.ShowLumPerHour") then
        local first, last = history[1], history[#history]
        local rate = (last.value - first.value) * 3600 / (last.time - first.time)
        if rate >= 0 then
            rows[#rows + 1] = w_text("ub_track_lum_rolling", string.format("Luminance per hour (5-minute average): %.0f", rate))
        end
    end
    if tracking.status ~= "" then rows[#rows + 1] = w_text("ub_track_status", tracking.status) end
    return rows
end
