local BANK_FIELDS = {   -- order matters: "Weakly Enlightened Coins:" before "Enlightened Coins:"
    { key = "WeaklyEnlightenedCoins", label = "Weakly Enlightened Coins", short = "W Coins", code = "we" },
    { key = "EnlightenedCoins", label = "Enlightened Coins", short = "Coins", code = "e" },
    { key = "MythicalKeys", label = "Mythical Keys", short = "MK", code = "mk" },
    { key = "LegendaryKeys", label = "Legendary Keys", short = "LK", code = "k" },
    { key = "Luminance", label = "Luminance", short = "L", code = "l" },
    { key = "Pyreals", label = "Pyreals", short = "P", code = "p" },
}
local BANK_DISPLAY = { 6, 5, 4, 3, 2, 1 }     -- Pyreals first, as retail shows them
local TX_MAX = 200                            -- saved transactions (state is limited to 64 KiB)
local TX_PAGE = 14
local QB_PAGE = 20

local bank = {
    getting = false, got_first = false, heartbeat = 0, status = "",
    tx_page = 1, tx_filter = "", tx_type = "All", tx_currency = "All", tx_clear_armed = false,
    amount = "", item = "Pyreals", target = "", confirm = false, transfer_status = "Ready to transfer",
}

local qb = { getting = false, got_first = false, heartbeat = 0, section = "completed",
             flags = {}, names = {}, filter = "", page = 1, status = "Press Refresh to read /qb list" }

local function bank_refresh()
    if bank.getting then return end
    bank.getting, bank.got_first, bank.heartbeat = true, false, game.now
    bank.status = "Please wait..."
    game_send("/b")
end

local function bank_parse_line(line, balances)
    for _, f in ipairs(BANK_FIELDS) do
        local i = string.findplain(line, f.label .. ":")
        if i then
            local v = leading_number(string.sub(line, i + #f.label + 1))
            if v then
                local data = data_get("bank")
                balances[f.key] = v
                data[f.key] = v
                data.updated = game.unix
                data_changed()
            end
            return true
        end
    end
    return false
end

-- "Transferred 1,000 Pyreals to Name" / "Received 5 Legendary Keys from Name" (--- suffix allowed).
local function bank_parse_transaction(line)
    local kind, rest, sep
    if starts_with(line, "Transferred ") then kind, rest, sep = "Sent", string.sub(line, 13), " to "
    elseif starts_with(line, "Received ") then kind, rest, sep = "Received", string.sub(line, 10), " from "
    else return false end
    local dash = string.findplain(rest, "---")
    if dash then rest = trim(string.sub(rest, 1, dash - 1)) end
    local sp = string.findplain(rest, " ")
    if not sp then return false end
    local amount = leading_number(string.sub(rest, 1, sp - 1))
    local at = string.findplain(rest, sep, sp)
    if not amount or not at then return false end
    local currency = trim(string.sub(rest, sp + 1, at - 1))
    local player = trim(string.sub(rest, at + #sep))
    if currency == "" or player == "" or string.contains(currency, "'") then return false end
    local tx = data_get("tx")
    tx[#tx + 1] = { t = game.unix, k = kind, a = amount, c = currency, p = player }
    while #tx > TX_MAX do table.remove(tx, 1) end
    data_changed()
    return true
end

local function qb_is_flag_line(line)
    if line == "" or string.contains(line, " ") then return false end
    if string.contains(line, "command") or string.contains(line, "enabled") or string.contains(line, "list") then return false end
    if string.lower(line) == "questbonusflag" then return false end
    local all_dash = true
    for i = 1, #line do
        local c = string.sub(line, i, i)
        if c ~= "-" then all_dash = false end
        local ok = (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9")
            or c == "_" or c == "-" or c == "!" or c == "@" or c == "(" or c == ")" or c == "?"
        if not ok then return false end
    end
    return not all_dash
end

local function qb_refresh(remaining)
    qb.login_done, qb.retries = true, remaining or 0
    if qb.getting then return end
    qb.getting, qb.got_first, qb.heartbeat, qb.section = true, false, game.now, "completed"
    qb.flags, qb.names = {}, {}
    qb.status = "Please wait..."
    game_send("/qb list")
end

ilt_commands.bank = function()
    bank_refresh()
    chat_line("Refreshing bank balances")
end

local function qb_record(name, section)
    local key = string.lower(name)
    if not qb.flags[key] then qb.names[#qb.names + 1] = name end
    qb.flags[key] = section
end

ilt_commands.questbonus = function(args)
    local words = split_words(args, 2)
    local verb, text = string.lower(words[1] or ""), words[2] or ""
    local pattern = string.lower(text)
    if verb == "parse" and qb_is_flag_line(text) then
        qb_record(text, "completed")
        table.sort(qb.names, function(a, b) return string.lower(a) < string.lower(b) end)
            chat_line("Quest bonus " .. text .. " added to tracker")
        elseif verb == "check" and text ~= "" then
            local matches = 0
            for _, name in ipairs(qb.names) do
                local key = string.lower(name)
                if key == pattern or regextest(key, pattern) then
                    if matches == 5 then chat_line("Showing the first 5 matching quest bonus flags."); break end
                    chat_line("Quest bonus: " .. name .. " is " .. qb.flags[key])
                    matches = matches + 1
                end
            end
            if matches == 0 then chat_line("Quest bonus: " .. text .. " has not been completed") end
        else chat_line("Usage: questbonus {parse|check} <flag>") end
    end

    ilt_commands.qblist = function()
        qb_refresh()
        chat_line("Refreshing quest bonuses")
    end

    ilt_commands.bankparse = function(report)
        local balances = {}
        local start = 1
        while start <= #report do
            local boundary = string.findplain(report, "[BANK]", start + 1)
            bank_parse_line(string.sub(report, start, boundary and boundary - 1 or #report), balances)
            if not boundary then break end
            start = boundary
        end
        local count = 0
        for _ in pairs(balances) do count = count + 1 end
        chat_line(count > 0 and ("Updated bank balances: " .. count) or "Usage: bankparse [BANK] Pyreals: 1,000")
end

local function qb_finish(status)
    qb.getting = false
    table.sort(qb.names, function(a, b) return string.lower(a) < string.lower(b) end)
    qb.status = status
end

local function qb_login_tick(snapshot)
    if qb.login_done or not snapshot.character_name or snapshot.character_name == "" then return end
    if not qb.login_at then
        local stagger = 0
        for i = 1, #snapshot.character_name do stagger = (stagger + string.byte(snapshot.character_name, i)) % 7 end
        qb.login_at = game.now + 2 + stagger
    end
    if game.now >= qb.login_at and (settings.loaded or retail.phase == "done") then
        qb.login_done = true
        if leaftide_active(snapshot.server) and opt("QuestBonus.AutoRequest") then qb_refresh(2) end
    end
end

function bank.remaining_ms()
    if not bank.getting then return 0 end
    local deadline=bank.heartbeat+(bank.got_first and 2 or 15)
    return math.floor(math.max(0,deadline-game.now)*1000)
end

function ilt_commands.banktrace()
    chat_line(string.format("Bank refresh=%s, window remaining=%dms",tostring(bank.getting),bank.remaining_ms()))
    for _,entry in ipairs(bank.trace or {}) do chat_line(entry) end
end

local function bank_chat(lines)
    local balances = {}
    for _, line in ipairs(lines) do
        local marker=string.findplain(line,"[BANK]")
        local parsed="unrecognized"
        if string.contains(line, "[BANK] Your balances are:") then
            parsed="header"
            bank.got_first, bank.heartbeat = true, game.now
        elseif marker and bank_parse_line(line, balances) then
            parsed="balance"
            bank.heartbeat = game.now
        elseif bank_parse_transaction(line) then
            parsed="transaction"
        end
        if marker then
            bank.trace=bank.trace or {}
            if #bank.trace>=16 then table.remove(bank.trace,1) end
            bank.trace[#bank.trace+1]=string.format("%.3fs parser=%s refresh=%s prefixOffset=%d remaining=%dms",
                game.now,parsed,tostring(bank.getting),marker-1,bank.remaining_ms())
        end
        if not qb.getting and line == "Your completed quest bonus list:" then
            qb.flags, qb.names, qb.getting, qb.login_done, qb.retries = {}, {}, true, true, 0
        end
        if qb.getting then
            if line == "Quest bonus list is empty." or string.contains(line, "\"qb\" is not currently enabled") then
                qb_finish(line)
            elseif line == "Your completed quest bonus list:" then
                qb.section, qb.got_first, qb.heartbeat = "completed", true, game.now
            elseif line == "Your incomplete quest bonus list:" then
                qb.section, qb.got_first, qb.heartbeat = "incomplete", true, game.now
            elseif qb_is_flag_line(line) then
                qb_record(line, qb.section)
                qb.got_first, qb.heartbeat = true, game.now
            end
        end
    end
    if bank.getting then
        if bank.got_first and game.now - bank.heartbeat > 2 then
            bank.getting, bank.status = false, ""
        elseif not bank.got_first and game.now - bank.heartbeat > 15 then
            bank.getting, bank.status = false, "Timeout (15s) getting bank data"
        end
    end
    if qb.getting then
        if qb.got_first and game.now - qb.heartbeat > 5 then
            qb_finish("Found " .. #qb.names .. " quest bonus flags")
        elseif not qb.got_first and game.now - qb.heartbeat > 15 then
            qb_finish("Timeout (15s) getting quest bonuses")
            if qb.retries > 0 and opt("QuestBonus.AutoRequest") then qb_refresh(qb.retries - 1) end
        end
    end
    return balances
end

import_bank_balances = function(entries)
    local bank_data = data_get("bank")
    if bank_data.updated then return false end
    local imported = {}
    for _, field in ipairs(BANK_FIELDS) do
        local value = math.tointeger(tonumber(entries[field.key]) or -1)
        if not value or value < 0 then return false end
        imported[field.key] = value
    end
    for key, value in pairs(imported) do bank_data[key] = value end
    local stamp = entries.LastUpdated
    bank_data.retail_updated = type(stamp) == "string" and #stamp <= 40 and stamp or "Retail import"
    data_changed()
    return true
end

import_transactions = function(entries)
    local live, restored = {}, {}
    for _, row in ipairs(data_get("tx")) do
        if not row.retail_date then live[#live + 1] = row end
    end
    for i = math.max(1, #entries - TX_MAX + 1), #entries do
        local row = entries[i]
        if type(row) ~= "table" then return false end
        local amount = math.tointeger(tonumber(row.Amount) or -1)
        if (row.Type ~= "Sent" and row.Type ~= "Received") or not amount or amount < 0
        or type(row.Currency) ~= "string" or #row.Currency > 64
        or type(row.OtherPlayer) ~= "string" or #row.OtherPlayer > 64
        or type(row.Timestamp) ~= "string" or #row.Timestamp > 40 then return false end
        restored[#restored + 1] = { retail_date = row.Timestamp, k = row.Type, a = amount, c = row.Currency, p = row.OtherPlayer }
    end
    for _, row in ipairs(live) do restored[#restored + 1] = row end
    while #restored > TX_MAX do table.remove(restored, 1) end
    settings.data.tx = restored
    data_changed()
    return true
end

local function bank_ingame_text()
    local d = data_get("bank")
    local parts = { "Bank Balances - " .. tostring(game.character or "") }
    for _, i in ipairs(BANK_DISPLAY) do
        local f = BANK_FIELDS[i]
        parts[#parts + 1] = f.short .. ": " .. format_number(d[f.key] or 0)
    end
    parts[#parts + 1] = "Updated: " .. (d.updated and format_utc(d.updated) or d.retail_updated or "Never")
    return table.concat(parts, " | ")
end

local function bank_page()
    local d = data_get("bank")
    local rows = { w_label("ub_bank_title", "Bank Balances", { bold = true }) }
    for _, i in ipairs(BANK_DISPLAY) do
        local f = BANK_FIELDS[i]
        rows[#rows + 1] = w_row("ub_bank_r_" .. f.key, {
            w_label("ub_bank_l_" .. f.key, f.label),
            w_label("ub_bank_v_" .. f.key, format_number(d[f.key] or 0), { align = "right" }),
        })
    end
    rows[#rows + 1] = w_label("ub_bank_updated", "Last Updated: " .. (d.updated and format_ago(d.updated) or d.retail_updated or "Never"))
    rows[#rows + 1] = w_row("ub_bank_btns", {
        w_button("ub_bank_refresh", bank.getting and "Please Wait..." or "Update from Bank", { enabled = not bank.getting }),
    }, { compact = true })
    if bank.status ~= "" then rows[#rows + 1] = w_text("ub_bank_status", bank.status) end
    rows[#rows + 1] = { id = "ub_bank_copy", type = "input", text = "Share", value = bank_ingame_text(),
                        tooltip = "Select and copy (AC:Unreal plugins can't write to the clipboard)" }
    return rows
end

local TX_TYPES = { "All", "Sent", "Received" }

local currency_alias = {
    ["e-coin"] = "enlightened coin", ["we-coin"] = "weakly enlightened coin",
    ["l-key"] = "legendary key", ["m-key"] = "mythical key",
}

local function currency_key(name)
    local key = string.lower(trim(name))
    if string.sub(key, -1) == "s" then key = string.sub(key, 1, -2) end
    return currency_alias[key] or key
end

local function tx_currencies()
    local seen, out = {}, { "All" }
    for _, i in ipairs(BANK_DISPLAY) do
        local label = BANK_FIELDS[i].label
        out[#out + 1] = label
        seen[currency_key(label)] = true
    end
    for _, t in ipairs(data_get("tx")) do
        local key = currency_key(t.c)
        if not seen[key] then seen[key] = true; out[#out + 1] = t.c end
    end
    return out
end

local function tx_filtered()
    local out, f = {}, string.lower(trim(bank.tx_filter))
    local tx = data_get("tx")
    for i = #tx, 1, -1 do
        local t = tx[i]
        if (bank.tx_type == "All" or t.k == bank.tx_type) and (bank.tx_currency == "All" or currency_key(t.c) == currency_key(bank.tx_currency))
        and (f == "" or string.contains(string.lower(t.p), f) or string.contains(string.lower(t.c), f) or string.contains(string.lower(t.k), f)) then
            out[#out + 1] = t
        end
    end
    return out
end

local function bank_item_names()
    local out = {}
    for _, i in ipairs(BANK_DISPLAY) do out[#out + 1] = BANK_FIELDS[i].label end
    return out
end

local function trans_page()
    local list = tx_filtered()
    local first, last, pages, page = w_page_bounds(#list, bank.tx_page, TX_PAGE)
    bank.tx_page = page
    local rows = {
        w_label("ub_tx_title", "Bank Transaction Log", { bold = true }),
        w_row("ub_tx_filters", {
            { id = "ub_tx_filter", type = "input", text = "Search", value = bank.tx_filter, tooltip = "Player, currency, or transfer type" },
            { id = "ub_tx_type", type = "select", text = "Type", value = bank.tx_type, options = TX_TYPES },
            { id = "ub_tx_currency", type = "select", text = "Currency", value = bank.tx_currency, options = tx_currencies() },
        }),
    }
    rows[#rows + 1] = w_row("ub_tx_head", {
        w_label("ub_tx_h1", "Date", { bold = true }), w_label("ub_tx_h2", "Type", { bold = true }),
        w_label("ub_tx_h3", "Amount", { bold = true }), w_label("ub_tx_h4", "Currency", { bold = true }),
        w_label("ub_tx_h5", "Player", { bold = true }),
    })
    for i = first, last do
        local t = list[i]
        rows[#rows + 1] = w_row("ub_tx_" .. i, {
            w_label("ub_tx_d" .. i, t.retail_date or (format_utc(t.t) .. " UTC")), w_label("ub_tx_k" .. i, t.k, { color = t.k == "Sent" and "red" or "green" }),
            w_label("ub_tx_a" .. i, format_number(t.a)), w_label("ub_tx_c" .. i, t.c), w_label("ub_tx_p" .. i, t.p),
        })
    end
    if #list == 0 then rows[#rows + 1] = w_text("ub_tx_none", "No transactions. They are logged automatically from bank messages.") end
    rows[#rows + 1] = w_row("ub_tx_tools", {
        w_button("ub_tx_prev", "< Prev", { enabled = page > 1 }),
        w_label("ub_tx_count", #list .. " shown · page " .. page .. "/" .. pages),
        w_button("ub_tx_next", "Next >", { enabled = page < pages }),
        w_button("ub_tx_export", "Export", { enabled = not bank.export_id }),
        w_button("ub_tx_clear", bank.tx_clear_armed and "Confirm clear" or "Clear Log", { color = bank.tx_clear_armed and "red" or nil }),
    }, { compact = true })

    if bank.export_status then rows[#rows + 1] = w_text("ub_tx_export_status", bank.export_status) end

    local transfer = {
        { id = "ub_bt_item", type = "select", text = "Currency", value = bank.item, options = bank_item_names() },
        w_row("ub_bt_inputs", {
            { id = "ub_bt_amount", type = "input", text = "Amount", value = bank.amount, tooltip = "Supports 1.5k, 2m, 3b, 4t" },
            { id = "ub_bt_target", type = "input", text = "To", value = bank.target, tooltip = "Character name" },
        }),
    }
    if bank.confirm then
        local amount = parse_amount(bank.amount) or 0
        transfer[#transfer + 1] = w_row("ub_bt_confirm_row", {
            w_button("ub_bt_confirm", "Confirm: send " .. format_number(amount) .. " " .. bank.item .. " to " .. bank.target, { color = "yellow" }),
            w_button("ub_bt_cancel", "Cancel", { auto_width = true }),
        })
    else
        transfer[#transfer + 1] = w_button("ub_bt_send", "Send")
    end
    transfer[#transfer + 1] = w_text("ub_bt_status", bank.transfer_status)
    rows[#rows + 1] = w_section("ub_bt", "Bank Transfer", transfer)
    return rows
end

local function qb_page()
    local f = string.lower(trim(qb.filter))
    local list = {}
    for _, name in ipairs(qb.names) do
        if f == "" or string.contains(string.lower(name), f) then list[#list + 1] = name end
    end
    table.sort(list, function(a, b)
        if qb.descending then return string.lower(a) > string.lower(b) end
        return string.lower(a) < string.lower(b)
    end)
    qb.visible = {}
    local first, last, pages, page = w_page_bounds(#list, qb.page, QB_PAGE)
    qb.page = page
    local rows = {
        w_setting_check("QuestBonus.AutoRequest", "Refresh quest bonuses on login"),
        w_row("ub_qb_top", {
            { id = "ub_qb_filter", type = "input", text = "Filter", value = qb.filter },
            w_button("ub_qb_export", "Export", { enabled = not qb.getting and not qb.export_id, auto_width = true }),
            w_button("ub_qb_refresh", qb.getting and "Please Wait..." or "Refresh", { enabled = not qb.getting, auto_width = true }),
        }),
        w_row("ub_qb_head", { w_button("ub_qb_h1", qb.descending and "Quest Bonus Flag (Z-A)" or "Quest Bonus Flag (A-Z)", { bold = true }), w_label("ub_qb_h2", "Status", { bold = true }) }),
    }
    for i = first, last do
        local name = list[i]
        qb.visible["ub_qb_n" .. i] = name
        local done = qb.flags[string.lower(name)] == "completed"
        rows[#rows + 1] = w_row("ub_qb_" .. i, {
            w_button("ub_qb_n" .. i, name),
            w_label("ub_qb_s" .. i, done and "Completed" or "Incomplete", { color = done and "green" or "yellow" }),
        })
    end
    rows[#rows + 1] = w_text("ub_qb_status", qb.status .. (#qb.names > 0 and (" · " .. #list .. " shown") or ""))
    rows[#rows + 1] = w_pager("ub_qb", page, pages)
    return rows
end

function bank.export(snapshot, requests)
    if bank.export_id then return end
    local rows = {}
    for _, row in ipairs(data_get("tx")) do
        local stamp = row.retail_date
        if not stamp then
            local utc = format_utc(row.t)
            stamp = string.sub(utc, 1, 10) .. "T" .. string.sub(utc, 12) .. string.format(":%02dZ", row.t % 60)
        end
        rows[#rows + 1] = { timestamp = stamp, type = row.k, amount = row.a, currency = row.c, player = row.p }
    end
    bank.export_sequence = (bank.export_sequence or 0) + 1
    bank.export_name = "transactions_" .. tostring(game.unix) .. "_" .. bank.export_sequence
    bank.export_id = "ub_tx_export_" .. bank.export_sequence
    bank.export_status = "Saving transaction history..."
    requests[#requests + 1] = { id = bank.export_id, service = "profiles", operation = "save",
        group = "BankExports", name = bank.export_name, data = { ub_transaction_export = {
            character = snapshot.character_name, server = snapshot.server, exported = game.unix,
            count = #rows, transactions = rows,
        } } }
end

function qb.export(snapshot, requests)
    if qb.getting or qb.export_id then return end
    local names, flags = {}, {}
    for i, name in ipairs(qb.names) do names[i] = name end
    table.sort(names, function(a, b) return string.lower(a) < string.lower(b) end)
    for _, name in ipairs(names) do
        flags[#flags + 1] = { name = name, status = qb.flags[string.lower(name)] }
    end
    qb.export_sequence = (qb.export_sequence or 0) + 1
    qb.export_name = "questbonuses_" .. tostring(game.unix) .. "_" .. qb.export_sequence
    qb.export_id = "ub_qb_export_" .. qb.export_sequence
    requests[#requests + 1] = { id = qb.export_id, service = "profiles", operation = "save",
        group = "QuestBonusExports", name = qb.export_name, data = { ub_quest_bonus_export = {
            character = snapshot.character_name, server = snapshot.server, exported = game.unix,
            count = #names, flags = flags,
        } } }
end

local function bank_events(snapshot, requests)
    for _, e in ipairs(snapshot.events or {}) do
        local id = e.id
        if e.type == "result" and bank.export_id and id == bank.export_id then
            bank.export_status = e.ok and ("Exported to BankExports/" .. bank.export_name .. ".json")
                or ("Export failed: " .. tostring(e.error or "profile save failed"))
            bank.export_id = nil
        elseif e.type == "result" and qb.export_id and id == qb.export_id then
            qb.status = e.ok and ("Exported to QuestBonusExports/" .. qb.export_name .. ".json")
                or ("Export failed: " .. tostring(e.error or "profile save failed"))
            qb.export_id = nil
        elseif e.type == "click" then
            if id == "ub_bank_refresh" then bank_refresh()
            elseif id == "ub_qb_refresh" then qb_refresh()
            elseif id == "ub_qb_export" then qb.export(snapshot, requests)
            elseif id == "ub_qb_h1" then qb.descending, qb.page = not qb.descending, 1
            elseif qb.visible and qb.visible[id] then
                local name = qb.visible[id]
                local status = qb.flags[string.lower(name)]
                if status then chat_line("Quest bonus: " .. name .. " is " .. status) end
            elseif id == "ub_tx_prev" then bank.tx_page = math.max(1, bank.tx_page - 1)
            elseif id == "ub_tx_next" then bank.tx_page = bank.tx_page + 1
            elseif id == "ub_tx_export" then bank.export(snapshot, requests)
            elseif id == "ub_tx_clear" then
                if bank.tx_clear_armed then
                    settings.data.tx = {}
                    data_changed()
                    bank.tx_clear_armed = false
                else
                    bank.tx_clear_armed = true
                end
            elseif id == "ub_bt_send" then
                local amount = parse_amount(bank.amount)
                local target = trim(bank.target)
                if not amount then bank.transfer_status = "Error: enter a valid positive amount (supports k/m/b/t)"
                elseif target == "" then bank.transfer_status = "Error: enter a target character name"
                elseif string.contains(target, "\"") then bank.transfer_status = "Error: names can't contain quotes"
                else bank.confirm = true end
            elseif id == "ub_bt_cancel" then
                bank.confirm = false
            elseif id == "ub_bt_confirm" and bank.confirm then
                local amount, target = parse_amount(bank.amount), trim(bank.target)
                local code
                for _, f in ipairs(BANK_FIELDS) do if f.label == bank.item then code = f.code end end
                if amount and code and target ~= "" then
                    game_send(string.format("/b t %s %s \"%s\"", code, tostring(amount), target))
                    bank.transfer_status = "Sent " .. format_number(amount) .. " " .. bank.item .. " to " .. target
                    bank.amount = ""
                end
                bank.confirm = false
            else
                qb.page = w_pager_event(e, "ub_qb", qb.page)
            end
            if id ~= "ub_tx_clear" then bank.tx_clear_armed = false end
        elseif e.type == "change" then
            if id == "ub_tx_filter" then bank.tx_filter, bank.tx_page = tostring(e.value or ""), 1
            elseif id == "ub_tx_type" then bank.tx_type, bank.tx_page = tostring(e.value), 1
            elseif id == "ub_tx_currency" then bank.tx_currency, bank.tx_page = tostring(e.value), 1
            elseif id == "ub_bt_amount" then bank.amount, bank.confirm = tostring(e.value or ""), false
            elseif id == "ub_bt_item" then bank.item, bank.confirm = tostring(e.value), false
            elseif id == "ub_bt_target" then bank.target, bank.confirm = tostring(e.value or ""), false
            elseif id == "ub_qb_filter" then qb.filter, qb.page = tostring(e.value or ""), 1 end
        end
    end
end
