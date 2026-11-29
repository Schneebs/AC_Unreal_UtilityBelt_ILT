-- ILT tools and the Quests tab, driven by the same server replies retail parses.
local clock, unix = 0, 1790000000
local inventory_request
local sent = {}          -- every chat/send text the plugin issued, in order
local last_state = { ub_settings = {} }

local function find_control(list, id)
    for _, c in ipairs(list or {}) do
        if c.id == id then return c end
        local found = find_control(c.children, id)
        if found then return found end
    end
end

local function server(lines, sender_type)
    local events = {}
    for i, text in ipairs(lines) do
        events[i] = { serial = i, text = text, raw_text = text .. "\n", sender = "", sender_type = sender_type or "server" }
    end
    return events
end

local function snap(events, chat, dt)
    clock = clock + (dt or 2)
    return { time = clock, unix_time = unix + clock, server = "Infinite Leaftide", character_name = "Tester",
             level = 275, char_quads = { ["1"] = 9e12, ["2"] = 6e9 }, char_ints = { ["390"] = 160 },
             inventory = { { name = "Enlightenment Token", stack = 300 }, { name = "Medallion of the Ages", stack = 20 },
                           { name = "Part of a Medallion", stack = 5 } },
             state = last_state, events = events or {}, chat_events = chat or {} }
end

local function record(out)
    for _, r in ipairs(out and out.requests or {}) do
        if r.service == "chat" and r.operation == "send" then sent[#sent + 1] = r.text end
    end
    if out and out.state then last_state = out.state end
end

local function was_sent(text)
    for _, s in ipairs(sent) do if s == text then return true end end
    return false
end

local function data(key) return (last_state.ub_data or {})[key] or {} end
local function click(id) return { type = "click", id = id } end
local function change(id, value) return { type = "change", id = id, value = value } end

local function calendar_case(ticks, expression, expected)
    return {
        snapshot = function()
            local s = snap({ { type = "command", text = "/ub mexec " .. expression } })
            s.portal_year_ticks = ticks
            return s
        end,
        check = function(out, t)
            for _, r in ipairs(out.requests or {}) do
                if r.service == "notice" and r.text:sub(-#expected) == expected then
                    t.ok(true, expression)
                    return
                end
            end
            t.ok(false, expression .. " expected " .. expected)
        end,
    }
end

local function bank_reply()
    local e = server({ "[BANK] Your balances are:", "[BANK] Pyreals: 1,234,567", "[BANK] Luminance: 98,765,432,100",
        "[BANK] Weakly Enlightened Coins: 7", "[BANK] Enlightened Coins: 42",
        "Transferred 1,000 Pyreals to Bob Smith", "Received 5 Legendary Keys from Alice --- note" })
    for _, f in ipairs(server({ "[BANK] Pyreals: 999", "Received 1,000,000 Pyreals from Scammer" }, "player")) do e[#e + 1] = f end
    return e
end

return {
    name = "ILT tools and quests",
    steps = {
        { snapshot = function()
              local s = snap({ click("ub_grp_ILT"), click("ub_i_Main") })
              s.inventory = {
                  { name = "Ancient Empyrean Trinket" },
                  { name = "Coalesced Aetheria", identified = true, wcid = 42636, int_properties = { ["319"] = 3 } },
                  { name = "Blue Aetheria Chunk" },
              }
              return s
          end,
          check = function(out, t)
              record(out)
              local status = find_control(out.ui, "ub_ilt_clap")
              t.ok(status and status.text == "Auto-Clap: Red recipe ready", "ILT main matches appraised red Aetheria with the Empyrean trinket")
          end },
        { snapshot = function() return snap({ click("ub_grp_ILT"), click("ub_i_Bank") }) end,
          check = function(out, t)
              record(out)
              t.ok(find_control(out.ui, "ub_bank_title") ~= nil, "ILT > Bank opens")
              t.ok(find_control(out.ui, "ub_ilt_warn") == nil, "no server warning on Infinite Leaftide")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub bank" } }) end, check = function(out, t) record(out) end },
        { snapshot = function() return snap({}, bank_reply()) end,
          check = function(out, t)
              record(out)
              t.ok(was_sent("@b"), "Update from Bank sends /b")
              local b = data("bank")
              t.ok(b.Pyreals == 1234567, "parses Pyreals with commas")
              t.ok(b.Luminance == 98765432100, "parses Luminance")
              t.ok(b.WeaklyEnlightenedCoins == 7 and b.EnlightenedCoins == 42, "tells Weakly Enlightened Coins from Enlightened Coins")
              local tx = data("tx")
              t.ok(#tx == 2, "logs the two server transactions and ignores player text (got " .. #tx .. ")")
              t.ok(tx[1] and tx[1].k == "Sent" and tx[1].a == 1000 and tx[1].c == "Pyreals" and tx[1].p == "Bob Smith", "parses a transfer")
              t.ok(tx[2] and tx[2].k == "Received" and tx[2].p == "Alice", "parses a receipt and drops the --- suffix")
          end },
        { snapshot = function() return snap({ click("ub_i_Trans"), change("ub_bt_amount", "1.5k"), change("ub_bt_item", "Luminance"),
                                               change("ub_bt_target", "Bob"), click("ub_bt_send") }) end,
          check = function(out, t)
              record(out)
              t.ok(find_control(out.ui, "ub_bt_confirm") ~= nil, "Send asks for confirmation first")
              t.ok(not was_sent("@b t l 1500 \"Bob\""), "nothing sent before confirming")
              t.ok(find_control(out.ui, "ub_tx_k1") ~= nil, "transactions are listed")
          end },
        { snapshot = function() return snap({ click("ub_bt_confirm") }) end, check = function(out, t) record(out) end },
        { snapshot = function() return snap({}) end,
          check = function(out, t)
              record(out)
              t.ok(was_sent("@b t l 1500 \"Bob\""), "confirmed transfer sends /b t l 1500 \"Bob\"")
          end },
        { snapshot = function()
              return snap({ change("ub_tx_filter", "RECEIV"), change("ub_tx_currency", "Legendary Keys") },
                  server({ "Received 12 L-Keys from George", "Transferred 5 Legendary Key to Jo" }))
          end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_tx_p1").text == "George" and find_control(out.ui, "ub_tx_p2").text == "Alice"
                  and find_control(out.ui, "ub_tx_p3") == nil, "type text and currency aliases combine in transaction search")
          end },
        { snapshot = function() return snap({ click("ub_tx_export") }) end,
          check = function(out, t)
              local report
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "profiles" and r.operation == "save" and r.group == "BankExports" then report = r.data.ub_transaction_export end
              end
              t.ok(report and report.count == 4 and report.transactions[1].player == "Bob Smith" and report.transactions[4].amount == 5
                  and report.transactions[1].type == "Sent" and string.sub(report.transactions[1].timestamp, -1) == "Z",
                  "transaction export preserves complete log and UTC timestamps despite filters")
          end },
        { snapshot = function() return snap({ { type = "result", id = "ub_tx_export_1", ok = true } }) end,
          check = function(out, t)
              t.ok(string.find(find_control(out.ui, "ub_tx_export_status").text, "BankExports/", 1, true) ~= nil,
                  "successful bank export reports the saved filename")
          end },
        { snapshot = function() return snap({ click("ub_i_QB"), { type = "command", text = "/ub qblist" } }) end, check = function(out, t) record(out) end },
        { snapshot = function() return snap({}, server({ "Your completed quest bonus list:", "AlphaFlag", "Your incomplete quest bonus list:",
                                                          "Beta_Flag!", "You have 2 flags" })) end,
          check = function(out, t) record(out); t.ok(was_sent("@qb list"), "QB Refresh sends /qb list") end },
        { snapshot = function() return snap({}, {}, 6) end,
          check = function(out, t)
              record(out)
              local status = find_control(out.ui, "ub_qb_status")
              t.ok(status and string.find(status.text, "Found 2", 1, true) ~= nil, "QB finds two flags after the reply ends")
              local s1, s2 = find_control(out.ui, "ub_qb_s1"), find_control(out.ui, "ub_qb_s2")
              t.ok(s1 and s1.text == "Completed" and s2 and s2.text == "Incomplete", "completed and incomplete sections")
          end },
        { snapshot = function() return snap({ click("ub_qb_h1") },
              server({ "Your completed quest bonus list:", "DirectFlag", "Your incomplete quest bonus list:", "ZebraFlag" })) end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_qb_n1").text == "ZebraFlag" and find_control(out.ui, "ub_qb_n2").text == "DirectFlag",
                  "direct list refresh replaces old flags and sorts descending")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec isrefreshingquestbonuses[]*100+testquestbonus[DIRECTFLAG]*10+testquestbonus[zebraflag]-testquestbonus[removedflag]" } }, nil, 0) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 111", 1, true) then found = true end
              end
              t.ok(found, "quest bonus queries reflect the active refresh and both retail list sections")
          end },
        { snapshot = function() return snap({ click("ub_qb_n1") }) end,
          check = function(out, t)
              local message = ""
              for _, r in ipairs(out.requests or {}) do if r.service == "notice" then message = message .. r.text end end
              t.ok(string.find(message, "ZebraFlag is incomplete", 1, true) ~= nil, "sorted quest bonus row reports selected flag")
          end },
        { snapshot = function() return snap({}, nil, 7) end, check = function(out, t) record(out) end },
        { snapshot = function() return snap({ change("ub_qb_filter", "Zebra"), click("ub_qb_export") }) end,
          check = function(out, t)
              local report
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "profiles" and r.operation == "save" and r.group == "QuestBonusExports" then report = r.data.ub_quest_bonus_export end
              end
              t.ok(report and report.character == "Tester" and report.count == 2 and report.flags[1].name == "DirectFlag"
                  and report.flags[2].status == "incomplete", "QB exports all flags in name order despite active search and reverse sort")
          end },
        { snapshot = function() return snap({ { type = "result", id = "ub_qb_export_1", ok = true }, change("ub_qb_filter", "") }) end,
          check = function(out, t)
              t.ok(string.find(find_control(out.ui, "ub_qb_status").text, "Exported to QuestBonusExports/", 1, true) ~= nil, "successful export reports its library path")
          end },
        { snapshot = function() return snap({ click("ub_i_XPCalc") }, server({ "[XP] Your XP cost for next 1 Strength level is: 5,535,144,505",
                                                                              "Your base Maximum Stamina is now 648!" })) end,
          check = function(out, t)
              record(out)
              local x = data("xp")
              t.ok(x.costs and x.costs.Strength == 5535144505, "reads attribute costs from /xp all")
              t.ok(x.values and x.values.MaxStamina == 648, "reads raised vitals")
              t.ok(find_control(out.ui, "ub_xp_p1_str") ~= nil, "XP Calc shows +1 buttons")
          end },
        { snapshot = function() return snap({ click("ub_xp_p10_str") }) end, check = function(out, t) record(out) end },
        { snapshot = function() return snap({}) end,
          check = function(out, t) record(out); t.ok(was_sent("@attr str 10"), "+10 sends /attr str 10") end },
        { snapshot = function() return snap({ click("ub_i_Augs"), { type = "command", text = "/ub augs" } }) end, check = function(out, t) record(out) end },
        { snapshot = function() return snap({}, server({ "Advanced Augmentation Levels:", "Creature: 1,000", "Item: 1,249" })) end,
          check = function(out, t)
              record(out)
              t.ok(was_sent("@aug"), "Refresh Current sends /aug")
              local a = data("augs")
              t.ok(a.current and a.current.Creature == 1000 and a.current.Item == 1249, "reads aug levels")
          end },
        { snapshot = function() return snap({ change("ub_aug_t_Creature", 1001), change("ub_aug_t_Item", 1251) }) end,
          check = function(out, t)
              record(out)
              local c = find_control(out.ui, "ub_aug_l_Creature")
              t.ok(c and c.tooltip == "975,750,000", "creature 1000->1001 costs base + 1000 x 130% (got " .. tostring(c and c.tooltip) .. ")")
              local i = find_control(out.ui, "ub_aug_l_Item")
              t.ok(i and i.tooltip == "16,501,400,000", "item 1249->1251 crosses into the x4 tier (got " .. tostring(i and i.tooltip) .. ")")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub enlightenment" }, change("ub_enl_have_tokens", 300), change("ub_enl_have_meds", 20),
                                               change("ub_enl_have_parts", 5) }) end,
          check = function(out, t)
              record(out)
              local cur = find_control(out.ui, "ub_enl_cur")
              t.ok(cur and cur.value == 160, "Enl starts from the character's enlightenment level")
              local med = find_control(out.ui, "ub_enl_s_med_a")
              t.ok(med and med.text == "Have 25", "20 medallions plus 5 parts that tokens can complete (got " .. tostring(med and med.text) .. ")")
              local m1 = find_control(out.ui, "ub_enl_m1")
              t.ok(m1 and m1.text == "156", "level 161 costs 156 medallions")
          end },
        { snapshot = function() return snap({ change("ub_enl_have_trophies", 9), change("ub_enl_have_powder", 2) }) end,
          check = function(out,t)
              record(out)
              t.ok(find_control(out.ui,"ub_enl_s_med_a").text=="Have 27","two trophy and powder pairs add two craftable medallions")
          end },
        { snapshot = function() return snap({ change("ub_enl_cur",0),change("ub_enl_tgt",100000) }) end,
          check = function(out,t)
              record(out)
              t.ok(find_control(out.ui,"ub_enl_s_med_r").tooltip=="4,999,539,425","full range includes medallions beyond level 500")
          end },
        { snapshot = function() return snap({ click("ub_grp_UB"), click("ub_t_Quests") }, server({
                  "killtaskfoo - 3 solves (1789990000)Kill the foo\" 10 3600",
                  "timedthing - 1 solves (1789999000) \"A timed quest\" -1 72000",
                  "oncething - 1 solves (1700000000)\"Once only\" 1 0" })) end,
          check = function(out, t)
              record(out)
              local n1 = find_control(out.ui, "ub_qt_r1").children[2]
              t.ok(n1 and n1.text == "timedthing", "Timed tab lists the timed quest")
              local x1 = find_control(out.ui, "ub_qt_x1")
              t.ok(x1 and string.find(x1.text, "19h", 1, true) ~= nil, "shows time until it's ready (got " .. tostring(x1 and x1.text) .. ")")
          end },
        { snapshot = function() return snap({ click("ub_qt_tab_KillTask") }) end,
          check = function(out, t)
              record(out)
              local x1 = find_control(out.ui, "ub_qt_x1")
              t.ok(x1 and x1.text == "3 / 10", "KillTask shows progress")
              t.ok(was_sent("@myquests"), "AutoRequest sent /myquests after login")
          end },
        { snapshot = function() return snap({ click("ub_qt_tab_Once") }) end,
          check = function(out, t)
              record(out)
              local n1 = find_control(out.ui, "ub_qt_r1").children[2]
              t.ok(n1 and n1.text == "oncething", "Once tab lists one-time quests")
              t.ok(#sent <= 20, "server commands stay bounded")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = '/ub quests parse oncething - 1 solves (1700000000)"Updated description" 1 0' } })
          end,
          check = function(out, t)
              local row = find_control(out.ui, "ub_qt_r1").children[2]
              t.ok(row and row.tooltip == "Updated description", "parse updates the displayed flag")
              t.ok(find_control(out.ui, "ub_qt_status").text == "3 quest flags", "reparsing preserves the count")
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "available:ready solves:1/1", 1, true) then
                      t.ok(true, "parse reports the quest status")
                      return
                  end
              end
              t.ok(false, "parse reports the quest status")
          end },
        { snapshot = function() return snap({ change("ub_qt_fav_3", true), change("ub_qt_only_favorites", true) }) end,
          check = function(out, t)
              record(out)
              t.ok(find_control(out.ui, "ub_qt_r1").children[2].text == "oncething", "favorite survives the favorites-only filter")
              t.ok(find_control(out.ui, "ub_qt_fav_3").value, "favorite checkbox reflects saved state")
              t.ok(last_state.ub_settings.QuestTracker.FavoriteQuestKeys[1] == "oncething", "stores raw key in retail setting")
          end },
        { snapshot = function() return snap({ change("ub_qt_fav_3", false) }) end,
          check = function(out, t)
              record(out)
              t.ok(find_control(out.ui, "ub_qt_none") ~= nil, "unfavoriting removes the row from filtered view")
              t.ok(not (last_state.ub_settings.QuestTracker or {}).FavoriteQuestKeys, "removing the last favorite restores default")
          end },
        { snapshot = function()
              return snap({ change("ub_qt_only_favorites", false), click("ub_qt_tab_Timed"), click("ub_qt_solves") },
                  server({ 'blankaug - 2 solves (10)"Bellas" -1 0', 'aaa - 5 solves (10)"Custom" -1 0' }))
          end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_qt_r1").children[2].text == "timedthing", "cooldowns precede ready quests when sorting")
              t.ok(find_control(out.ui, "ub_qt_r2").children[2].text == "aaa", "solve count starts descending")
          end },
        { snapshot = function() return snap({ click("ub_qt_solves") }) end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_qt_r2").children[2].text == "Aug - Bellas", "second click sorts ascending and shows retail name")
          end },
        { snapshot = function() return snap({ click("ub_qt_detail_4") }) end,
          check = function(out, t)
              local message = ""
              for _, request in ipairs(out.requests or {}) do
                  if request.service == "notice" then message = message .. request.text end
              end
              t.ok(string.find(message, "Quest: blankaug Bellas", 1, true) ~= nil and
                   string.find(message, "Solves: 2/-1", 1, true) ~= nil, "clicking a sorted friendly name reports the original flag")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub quests check KILLTASKFOO" },
                  { type = "command", text = "/ub quests check timedthing" },
                  { type = "command", text = "/ub quests check oncething" } })
          end,
          check = function(out, t)
              local message = ""
              for _, r in ipairs(out.requests or {}) do if r.service == "notice" then message = message .. r.text end end
              t.ok(string.find(message, "killtaskfoo is at 3 of 10", 1, true) ~= nil, "quest check reports kill progress")
              t.ok(string.find(message, "timedthing is not ready (", 1, true) ~= nil, "quest check reports remaining cooldown")
              t.ok(string.find(message, "oncething is completed", 1, true) ~= nil, "quest check reports one-time completion")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec getquestktrequired[KILLTASKFOO]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "Result: [Number] 10", 1, true) then found = true end
              end
              t.ok(found, "mexec reads the selected kill task requirement")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec getquestktrequired[`KILL`+taskfoo]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "Result: [Number] 10", 1, true) then found = true end
              end
              t.ok(found, "mexec evaluates a concatenated quest flag before lookup")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec getquestktprogress[killtaskfoo] < getquestktrequired[killtaskfoo]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "Result: [Number] 1", 1, true) then found = true end
              end
              t.ok(found, "mexec compares two quest functions")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec (getquestktrequired[killtaskfoo]-getquestktprogress[killtaskfoo])*2 + -5 % 3" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "Result: [Number] 12", 1, true) then found = true end
              end
              t.ok(found, "mexec applies grouping, precedence, and signed remainder")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec round[abs[-2.5]] + ceiling[sqrt[9]+0.1] + floor[getquestktprogress[killtaskfoo]/2]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "Result: [Number] 7", 1, true) then found = true end
              end
              t.ok(found, "mexec evaluates nested numeric functions and rounds ties to even")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec getcharvital_buffedmax[3]-getcharvital_current[1+2]+getcharvital_base[1]" } })
              s.max_mana, s.mana, s.base_health = 200, 80, 100
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "Result: [Number] 220", 1, true) then found = true end
              end
              t.ok(found, "vital expressions read current, buffed maximum, and base character vitals")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec getcharskill_buffed[23]-getcharskill_base[20+3]+getcharskill_traininglevel[23]" } })
              s.skills = { ["23"] = { base = 255, current = 280, training = 3 } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "Result: [Number] 28", 1, true) then found = true end
              end
              t.ok(found, "character skill expressions read the base, current, and training fields")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec getcharintprop[25]+getcharquadprop[1]*getchardoubleprop[2]+getcharboolprop[3]+getcharintprop[999]" } })
              s.char_ints, s.char_quads = { ["25"] = 275 }, { ["1"] = 100 }
              s.char_doubles, s.char_bools = { ["2"] = 0.25 }, { ["3"] = 1 }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "Result: [Number] 301", 1, true) then found = true end
              end
              t.ok(found, "character properties use separate maps and default missing values to zero")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec getcharstringprop[1]+getworldname[]" } })
              s.char_strings = { ["1"] = "Tester" }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[String] TesterInfinite Leaftide", 1, true) then found = true end
              end
              t.ok(found, "mexec concatenates character and world strings")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub mexec (getworldname[] + `[+!]`) == (infinite leaftide + `[+!]`)" } })
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "Result: [Number] 1", 1, true) then found = true end
              end
              t.ok(found, "bare world names and backtick-quoted operators compare case insensitively")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec strlen[getcharstringprop[1]]+cnumber[cstr[2.5]]" } })
              s.char_strings = { ["1"] = "é😀" }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 5.5", 1, true) then found = true end
              end
              t.ok(found, "strlen counts UTF-16 units and fractional conversions round trip")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec getfellowshipcount[]+10*getfellowshipisleader[]+100*getfellowshipcanrecruit[]" } })
              s.player = 41
              s.fellowship = { valid = true, leader = 41, open = false, members = { { id = 41 }, { id = 42 } } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 112", 1, true) then found = true end
              end
              t.ok(found, "the leader can recruit in a closed two-member fellowship")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec getfellowshiplocked[]+getfellowshipisopen[]-getfellowshipcanrecruit[]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 2", 1, true) then found = true end
              end
              t.ok(found, "solo fellowship expressions retain retail defaults")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec getfellowname[0]+getfellowname[1]+getfellowname[2]+getfellowid[1]+getfellowid[2]" } })
              s.fellowship = { valid = true, members = { { id = 41, name = "One" }, { id = 42, name = "Two" } } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[String] OneTwo420", 1, true) then found = true end
              end
              t.ok(found, "fellowship lookups use zero-based slots and retail missing-member defaults")
          end },
        { snapshot = function()
              local s=snap({{type="command",text="/ub mexec listcreate[getcancastspell_hunt[2],getcancastspell_buff[2],getcancastspell_buff[3]]"}})
              s.known_spells={2}
              s.skills={["33"]={current=105}}
              s.ucm_spell_margins={hunt=30,buff=5}
              s.components_required=true
              s.inventory={{name="Fixture Scarab",count=2}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do
                  if r.service=="notice" and r.text:find("[0, 1, 0]",1,true) then found=true end
              end
              t.ok(found,"spell eligibility checks knowledge, margin and available scarabs")
          end },
        { snapshot = function()
              local s=snap({{type="command",text="/ub mexec listcreate[getcancastspell_hunt[2],getcancastspell_buff[2],getcancastspell_buff[3]]"}})
              s.known_spells={2}
              s.skills={["33"]={current=105}}
              s.ucm_spell_margins={hunt=30,buff=5}
              s.components_required=true
              s.inventory={{name="Fixture Scarab",count=1}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do
                  if r.service=="notice" and r.text:find("[0, 0, 0]",1,true) then found=true end
              end
              t.ok(found,"spell eligibility checks knowledge, margin and available scarabs")
          end },
        { snapshot = function()
              local s=snap({{type="command",text="/ub mexec listcreate[getcancastspell_hunt[2],getcancastspell_buff[2],getcancastspell_buff[3]]"}})
              s.known_spells={2}
              s.skills={["33"]={current=105}}
              s.ucm_spell_margins={hunt=30,buff=5}
              s.components_required=false
              s.inventory={{name="Fixture Scarab",count=0}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do
                  if r.service=="notice" and r.text:find("[0, 1, 0]",1,true) then found=true end
              end
              t.ok(found,"spell eligibility checks knowledge, margin and available scarabs")
          end },
        { snapshot=function()
              local s=snap({{type="command",text="/ub mexec actiontryequipanywand[]"}})
              s.ucm_weapon_selection={weapon_items={42}}
              s.combat_mode=2
              s.inventory={{id=41,type=32768,identified=true,can_wield=true},{id=42,type=32768,identified=true,can_wield=true,equipped=false}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do if r.service=="notice" and r.text:find("1",1,true) then found=true end end
              t.ok(out.action=="combat_mode" and out.mode==1,"wand expression advances one equipment or stance step")
          end },
        { snapshot=function()
              local s=snap({{type="command",text="/ub mexec actiontryequipanywand[]"}})
              s.ucm_weapon_selection={weapon_items={42}}
              s.combat_mode=1
              s.inventory={{id=41,type=32768,identified=true,can_wield=true},{id=42,type=32768,identified=true,can_wield=true,equipped=false}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do if r.service=="notice" and r.text:find("1",1,true) then found=true end end
              t.ok(out.action=="equip_wand" and out.item==42,"wand expression advances one equipment or stance step")
          end },
        { snapshot=function()
              local s=snap({{type="command",text="/ub mexec actiontryequipanywand[]"}})
              s.ucm_weapon_selection={weapon_items={42}}
              s.combat_mode=1
              s.inventory={{id=41,type=32768,identified=true,can_wield=true},{id=42,type=32768,identified=true,can_wield=true,equipped=true}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do if r.service=="notice" and r.text:find("1",1,true) then found=true end end
              t.ok(out.action=="combat_mode" and out.mode==8,"wand expression advances one equipment or stance step")
          end },
        { snapshot=function()
              local s=snap({{type="command",text="/ub mexec actiontryequipanywand[]"}})
              s.ucm_weapon_selection={weapon_items={42}}
              s.combat_mode=8
              s.inventory={{id=41,type=32768,identified=true,can_wield=true},{id=42,type=32768,identified=true,can_wield=true,equipped=true}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do if r.service=="notice" and r.text:find("1",1,true) then found=true end end
              t.ok(found,"wand expression advances one equipment or stance step")
          end },
        { snapshot=function()
              local s=snap({{type="command",text="/ub date R"}})
              s.clock_parts={["local"]={year=2026,month=11,day=22,weekday=6,hour=23,minute=3,second=4},
                  utc={year=2026,month=11,day=23,weekday=0,hour=4,minute=3,second=4}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do if r.service=="notice" and r.text:find("Sun, 22 Nov 2026 23:03:04 GMT",1,true) then found=true end end
              t.ok(found,"retail standard date format uses the correct clock")
          end },
        { snapshot=function()
              local s=snap({{type="command",text="/ub date u"}})
              s.clock_parts={["local"]={year=2026,month=11,day=22,weekday=6,hour=23,minute=3,second=4},
                  utc={year=2026,month=11,day=23,weekday=0,hour=4,minute=3,second=4}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do if r.service=="notice" and r.text:find("2026-11-22 23:03:04Z",1,true) then found=true end end
              t.ok(found,"retail standard date format uses the correct clock")
          end },
        { snapshot=function()
              local s=snap({{type="command",text="/ub date U"}})
              s.clock_parts={["local"]={year=2026,month=11,day=22,weekday=6,hour=23,minute=3,second=4},
                  utc={year=2026,month=11,day=23,weekday=0,hour=4,minute=3,second=4}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do if r.service=="notice" and r.text:find("Monday, November 23, 2026 4:03:04 AM",1,true) then found=true end end
              t.ok(found,"retail standard date format uses the correct clock")
          end },
        { snapshot=function()
              local s=snap({{type="command",text="/ub dateutc r"}})
              s.clock_parts={["local"]={year=2026,month=11,day=22,weekday=6,hour=23,minute=3,second=4},
                  utc={year=2026,month=11,day=23,weekday=0,hour=4,minute=3,second=4}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do if r.service=="notice" and r.text:find("Mon, 23 Nov 2026 04:03:04 GMT",1,true) then found=true end end
              t.ok(found,"retail standard date format uses the correct clock")
          end },
        { snapshot=function()
              local s=snap({{type="command",text="/ub date ddddd MMMMM HHH mmm sss ttt gg"}})
              s.clock_parts={["local"]={year=2026,month=11,day=22,weekday=6,hour=23,minute=3,second=4}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do if r.service=="notice" and r.text:find("Sunday November 23 03 04 PM AD",1,true) then found=true end end
              t.ok(found,"extended custom date tokens follow retail English date formatting")
          end },
        { snapshot=function()
              local s=snap({{type="command",text="/ub date O"}})
              s.clock_parts={["local"]={year=2026,month=11,day=22,weekday=6,hour=23,minute=3,second=4,fraction=1234000,offset_minutes=-210},
                  utc={year=2026,month=11,day=23,weekday=0,hour=2,minute=33,second=4,fraction=0,offset_minutes=0}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do if r.service=="notice" and r.text:find("2026-11-22T23:03:04.1234000-03:30",1,true) then found=true end end
              t.ok(found,"date formats preserve fractional precision and signed offsets")
          end },
        { snapshot=function()
              local s=snap({{type="command",text="/ub dateutc ss.FFFFFF K"}})
              s.clock_parts={["local"]={year=2026,month=11,day=22,weekday=6,hour=23,minute=3,second=4,fraction=1234000,offset_minutes=-210},
                  utc={year=2026,month=11,day=23,weekday=0,hour=2,minute=33,second=4,fraction=0,offset_minutes=0}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do if r.service=="notice" and r.text:find("04 Z",1,true) then found=true end end
              t.ok(found,"date formats preserve fractional precision and signed offsets")
          end },
        { snapshot=function()
              local s=snap({{type="command",text="/ub date ss.FFFFFFF z zz zzz"}})
              s.clock_parts={["local"]={year=2026,month=11,day=22,weekday=6,hour=23,minute=3,second=4,fraction=1234000,offset_minutes=-210},
                  utc={year=2026,month=11,day=23,weekday=0,hour=2,minute=33,second=4,fraction=0,offset_minutes=0}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do if r.service=="notice" and r.text:find("04.1234 -3 -03 -03:30",1,true) then found=true end end
              t.ok(found,"date formats preserve fractional precision and signed offsets")
          end },
        { snapshot=function()
              local s=snap({{type="command",text="/ub date"}})
              s.clock_parts={["local"]={year=2026,month=11,day=22,weekday=6,hour=23,minute=3,second=4},
                  utc={year=2026,month=11,day=23,weekday=0,hour=4,minute=3,second=4}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do if r.service=="notice" and r.text:find("Current Date: Sunday 22 November 23:03:04",1,true) then found=true end end
              t.ok(found,"date entry point uses its requested time zone and format")
          end },
        { snapshot=function()
              local s=snap({{type="command",text="/ub dateutc yyyy-MM-dd"}})
              s.clock_parts={["local"]={year=2026,month=11,day=22,weekday=6,hour=23,minute=3,second=4},
                  utc={year=2026,month=11,day=23,weekday=0,hour=4,minute=3,second=4}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do if r.service=="notice" and r.text:find("Current Date: 2026-11-23",1,true) then found=true end end
              t.ok(found,"date entry point uses its requested time zone and format")
          end },
        { snapshot=function()
              local s=snap({{type="command",text="/ub mexec getdatetimelocal[`hh:mm:ss tt`]"}})
              s.clock_parts={["local"]={year=2026,month=11,day=22,weekday=6,hour=23,minute=3,second=4},
                  utc={year=2026,month=11,day=23,weekday=0,hour=4,minute=3,second=4}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do if r.service=="notice" and r.text:find("11:03:04 PM",1,true) then found=true end end
              t.ok(found,"date entry point uses its requested time zone and format")
          end },
        { snapshot=function()
              local s=snap({{type="command",text="/ub mexec getdatetimeutc[]"}})
              s.clock_parts={["local"]={year=2026,month=11,day=22,weekday=6,hour=23,minute=3,second=4},
                  utc={year=2026,month=11,day=23,weekday=0,hour=4,minute=3,second=4}}
              return s
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do if r.service=="notice" and r.text:find("04:03:04 AM",1,true) then found=true end end
              t.ok(found,"date entry point uses its requested time zone and format")
          end },
        { snapshot=function()
              return snap({{type="command",text="/ub mexec listcreate[cstrf[-12.3,`0.00;(0.00);'none'`],cstrf[-0.001,`0.00;(0.00);'none'`],cstrf[42,`000' coins'`]]"}})
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do
                  if r.service=="notice" and r.text:find("[(12.30), none, 042 coins]",1,true) then found=true end
              end
              t.ok(found,"cstrf handles negative sections, rounded zero and literal suffixes")
          end },
        { snapshot=function()
              return snap({{type="command",text="/ub mexec listcreate[cstrf[-1234.125,`#,##0.##`],cstrf[0.125,`0000.00`],cstrf[0.125,`0.0%`],cstrf[9.995,`0.00`]]"}})
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do
                  if r.service=="notice" and r.text:find("[-1,234.13, 0000.13, 12.5%, 10.00]",1,true) then found=true end
              end
              t.ok(found,"custom decimal formatting handles optional places, padding, percent and rounding carry")
          end },
        { snapshot=function()
              return snap({{type="command",text="/ub mexec listcreate[cstrf[-1234.5,`C2`],cstrf[-0.125,`P1`],cstrf[123456,`G3`],cstrf[1.25,`R`]]"}})
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do
                  if r.service=="notice" and r.text:find("[($1,234.50), -12.5%, 1.23E+05, 1.25]",1,true) then found=true end
              end
              t.ok(found,"retail currency, percent, general and round-trip expressions")
          end },
        { snapshot=function()
              return snap({{type="command",text="/ub mexec listcreate[cstrf[-1234567.125,`N3`],cstrf[3.5,`F`],cstrf[255,`X8`],cstrf[123,`E2`]]"}})
          end, check=function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do
                  if r.service=="notice" and r.text:find("[-1,234,567.125, 3.50, 000000FF, 1.23E+002]",1,true) then found=true end
              end
              t.ok(found,"cstrf formats grouped, fixed, hexadecimal and scientific values")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec getisspellknown[2930+1]-getisspellknown[2932]" } })
              s.known_spells = { 8, 2931 }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 1", 1, true) then found = true end
              end
              t.ok(found, "spellbook query distinguishes learned and unlearned spell IDs")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listcount[listclear[getknownspells[]]]+listgetitem[getknownspells[],1]" } })
              s.known_spells = { 8, 2931 }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 2931", 1, true) then found = true end
              end
              t.ok(found, "known spells preserve spellbook order and return an independent list each time")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec getgameyear[]*1000+getgamehour[]*100+getgameday[]*10+getminutesuntilnight[]" } })
              s.portal_year_ticks = 210
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 10841", 1, true) then found = true end
              end
              t.ok(found, "Dereth calendar epoch yields year ten, hour eight, day one and 31 minutes to night")
          end },
        { snapshot = function()
              local s = snap({})
              s.xp_meter = { xp = 100, lum = 50 }
              return s
          end, check = function(out, t) record(out) end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec xpavg[]+lumavg[]+xpduration[]+xptotal[]+lumtotal[]" } }, nil, 60)
              s.xp_meter = { xp = 120, lum = 55 }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 1585", 1, true) then found = true end
              end
              t.ok(found, "XP meter computes elapsed seconds, positive gains and hourly rates")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec xpmeter[]" } }, nil, 60)
              s.xp_meter, s.char_quads["7"] = { xp = 120, lum = 55 }, 10000
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("20 XP and 5 LUM, 2m0s, 600 XP/hr and 150 LUM/hr", 1, true) then found = true end
              end
              t.ok(found, "XP meter text includes retail compact totals, time and both hourly rates")
              t.ok(out.hud_text == "20 XP and 5 LUM, 2m0s, 600 XP/hr and 150 LUM/hr", "XP HUD uses the current meter text")

          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub xpmeter reset" } })
              s.xp_meter = { xp = 120, lum = 55 }
              return s
          end, check = function(out, t)
              local resets, expressions = 0, 0
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" then
                      if r.text:find("20 XP, and 5 LUM", 1, true) then resets = resets + 1 end
                      if r.text:find("[Number]", 1, true) then expressions = expressions + 1 end
                  end
              end
              t.ok(resets == 1 and expressions == 0 and out.hud_text == "0 XP, 0s, 0 XP/hr", "reset command reports prior gains once and clears the HUD")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub opt set XPMeter.Enabled false" } })
              s.xp_meter = { xp = 150, lum = 55 }
              return s
          end, check = function(out, t)
              t.ok(out.hud_text == "", "disabling the XP meter through settings clears its HUD")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub opt set XPMeter.Enabled true" } })
              s.xp_meter = { xp = 170, lum = 65 }
              return s
          end, check = function(out, t)
              t.ok(out.hud_text == "0 XP, 0s, 0 XP/hr", "enabling the XP meter through settings starts a fresh session")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec getcharacterindex[MULE]*100+getcharacterindex[``]*10+getcharacterindex[Missing]" } })
              s.character_names = { "Alpha", "First Mule", "Other Mule", "Tester" }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 129", 1, true) then found = true end
              end
              t.ok(found, "character index uses first substring match, current character default, and minus one for a miss")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub mexec enlightenmentmaterials[4.9,7.8]+enlightenmentmaterials[148,152]+enlightenmentmaterials[160,165]+enlightenmentmaterials[150,140]" } })
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 292", 1, true) then found = true end
              end
              t.ok(found, "enlightenment token expression truncates levels and excludes medallion-only and reversed ranges")
          end },
        { snapshot = function()
              local s = snap({{type="command",text="/ub mexec listcreate[wobjectisvalid[wobjectfindbyid[81]],wobjectisvalid[wobjectfindbyid[82]]]"}})
              s.inventory={{id=81},{id=82}}
              s.physics_object_ids={["81"]=true}
              return s
          end, check = function(out,t)
              local found=false
              for _,r in ipairs(out.requests or {}) do
                  if r.service=="notice" and r.text:find("[1, 0]",1,true) then found=true end
              end
              t.ok(found,"object validity distinguishes an inventory record with deleted physics")
          end },
        { snapshot = function()
              local s = snap({{type="command",text="/ub mexec $o=wobjectgetplayer[];listcreate[wobjectgetintprop[$o,25],wobjectgetboolprop[$o,9],wobjectgetstringprop[$o,1],wobjectgetintprop[wobjectgetselection[],218103808]]"}})
              s.player, s.selected = 1, 82
              s.char_ints, s.char_bools = {["25"]=275}, {["9"]=0}
              s.selection = {id=82,int_properties={}}
              s.inventory = {{id=82,wcid=1234}}
              return s
          end, check = function(out,t)
              local found = false
              for _,r in ipairs(out.requests or {}) do
                  if r.service=="notice" and r.text:find("[275, 0, Tester, 1234]",1,true) then found=true end
              end
              t.ok(found,"world object properties resolve self qualities and the selected item's template ID")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec $o=wobjectgetselection[];listcreate[wobjectgetintprop[$o,4.5],wobjectgetdoubleprop[$o,5],wobjectgetboolprop[$o,3],wobjectgetstringprop[$o,1],wobjectgetintprop[$o,99]]" } })
              s.selected = 81
              s.selection = { id = 81, int_properties = { ["4"] = 45 }, float_properties = { ["5"] = 2.5 },
                  bool_properties = { ["3"] = true }, string_properties = { ["1"] = "Stone" } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[45, 2.5, 1, Stone, 0]", 1, true) then found = true end
              end
              t.ok(found, "world object queries read four property types with retail rounding and missing-key defaults")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec $saveditem=wobjectfindbyid[82]" } })
              s.inventory = { { id = 82, name = "Gem", int_properties = { ["19"] = 40 } } }
              return s
          end, check = function(out, t) record(out) end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec wobjectgetintprop[$saveditem,19]" } })
              s.inventory = { { id = 82, name = "Gem", int_properties = { ["19"] = 55 } } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 55", 1, true) then found = true end
              end
              t.ok(found, "saved object reference reads the current inventory appraisal")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub mexec wobjectgetintprop[$saveditem,19]" } })
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 0", 1, true) then found = true end
              end
              t.ok(found, "removed item cannot expose its previous appraisal")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec actiontryselect[wobjectfindbyid[82]]" } })
              s.inventory = { { id = 82, name = "Gem" } }
              return s
          end, check = function(out, t)
              local returned_zero = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 0", 1, true) then returned_zero = true end
              end
              t.ok(out.action == "select" and out.target == 82 and returned_zero, "actiontryselect sends the resolved ID to the client and returns zero")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub mexec listcreate[spellname[1.9],spellname[900001]]" } })
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Strength Other I, UnknownSpell:900001]", 1, true) then found = true end
              end
              t.ok(found, "spellname queries DAT IDs after truncation and preserves retail missing-name text")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub mexec componentname[1.9]" } })
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[String] Fixture Scarab", 1, true) then found = true end
              end
              t.ok(found, "componentname uses the integer component ID and displays the DAT name")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub mexec $c=componentdata[1];listcreate[dictgetitem[$c,BurnRate],dictgetitem[$c,SortKey],dictgetitem[$c,Type],dictgetitem[$c,Word]]" } })
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[0.25, 6, Scarab, fixture]", 1, true) then found = true end
              end
              t.ok(found, "componentdata exposes independent burn rate and sort key and preserves text fields")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub mexec listcreate[dictgetitem[spelldata[1],Name],dictgetitem[spelldata[1],CasterEffect],dictgetitem[spelldata[1],Mana],listgetitem[dictgetitem[spelldata[1],ComponentIds],1],listcount[dictgetitem[spelldata[1],ComponentIds]],dicthaskey[spelldata[999999],Id]]" } })
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Strength Other I, 17, 12, 9, 3, 0]", 1, true) then found = true end
              end
              t.ok(found, "spell data returns DAT fields and an empty dictionary for missing IDs")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec $c=getcorpsesunopenedbyme[];listcreate[hascorpsebeenopenedbyme[wobjectgetselection[]],listcount[$c],listgetitem[$c,0],listgetitem[$c,1]]" } })
              s.selected = 2147483650.0
              s.corpse_history = { ["2147483650"] = true, ["81"] = false, ["7"] = false }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[1, 2, 7, 81]", 1, true) then found = true end
              end
              t.ok(found, "corpse history resolves the selected unsigned ID and lists only unopened corpses")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec actiontrysplit[wobjectgetselection[],3,91,4,1]" } })
              s.selected, s.inventory_busy = 84, false
              return s
          end, check = function(out,t)
              t.ok(out.action == "split_stack" and out.item == 84 and out.amount == 3 and out.container == 91
                  and out.slot == 4 and out.merge, "stack split forwards the selected item, count, destination, slot and merge flag")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec actiontrysplit[84,3]" } })
              s.player, s.inventory_busy = 100, true
              return s
          end, check = function(out,t)
              local zero = false
              for _,r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 0",1,true) then zero = true end
              end
              t.ok(zero and out.action ~= "split_stack", "busy client returns zero and sends no stack split")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec actiontrymove[wobjectgetselection[],91]" } })
              s.selected, s.inventory_busy = 83, false
              return s
          end, check = function(out,t)
              t.ok(out.action == "move_item" and out.item == 83 and out.container == 91 and out.slot == 0 and out.merge,
                  "retail move defaults to slot zero and automatic merging")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec actiontrydrop[wobjectgetselection[]]" } })
              s.selected, s.inventory_busy = 84, false
              return s
          end, check = function(out,t)
              t.ok(out.action == "drop_item" and out.item == 84, "drop targets the selected inventory object")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec actiontryuseitem[wobjectgetplayer[]]" } })
              s.player, s.inventory_busy = 100, false
              return s
          end, check = function(out,t)
              local zero = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 0",1,true) then zero = true end
              end
              t.ok(zero and out.action == "use_item" and out.item == 100, "retail use targets self and returns zero")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec actiontrygiveitem[wobjectfindbyid[84],wobjectgetselection[]]" } })
              s.selected, s.inventory_busy = 91, false
              s.inventory = { { id = 84, name = "Test item" } }
              return s
          end, check = function(out,t)
              t.ok(out.action == "give_item" and out.item == 84 and out.target == 91, "give preserves item and recipient order")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec actiontryapplyitem[wobjectgetselection[],wobjectgetplayer[]]" } })
              s.player, s.selected, s.inventory_busy = 100, 84, false
              s.selection = { id = 84, object_class = 29 }
              return s
          end, check = function(out,t)
              t.ok(out.action == "apply_item" and out.item == 84 and out.target == 100, "apply uses the selected item on the player")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec actiontryapplyitem[wobjectgetselection[],wobjectgetplayer[]]" } })
              s.player, s.selected, s.inventory_busy, s.combat_mode = 100, 84, false, 1
              s.selection = { id = 84, object_class = 20 }
              return s
          end, check = function(out,t)
              local zero = false
              for _,r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 0",1,true) then zero = true end
              end
              t.ok(zero and out.action ~= "apply_item", "wand use outside magic mode returns zero")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub help CoMbAtStAtE" } })
          end, check = function(out,t)
              local found = false
              for _,r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("/ub combatstate <peace|melee|missile|magic>",1,true) then found = true end
              end
              t.ok(found, "help resolves command topics independent of case")
          end },
        { snapshot = function()
              local s = snap({ {type="command",text="/ub portalp GATE"} })
              s.objects = {{id=1,name="Gatekeeper",object_class=37,distance=9},{id=2,name="Stone Gate",object_class=14,distance=3},{id=3,name="Gate",object_class=5,distance=1}}
              return s
          end, check = function(out,t)
              t.ok(out.action == "use_item" and out.item == 2 and out.portal_navigation_seconds == 5.5, "portalp chooses nearest eligible portal or NPC")
          end },
        { snapshot = function()
              local s = snap({})
              s.is_portaling = true
              return s
          end, check = function(out,t)
              t.ok(out.action ~= "use_item", "entering portal space stops the use sequence")
          end },
        { snapshot = function()
              local s = snap({{type="command",text="/ub closestportal"}})
              s.objects = {{id=81,name="Gateway",object_class=14,distance=2}}
              s.teleport_sequence = 65535
              return s
          end, check = function(out,t)
              t.ok(out.action == "use_item" and out.item == 81, "portal attempt starts before a fast transition")
          end },
        { snapshot = function()
              local s = snap({})
              s.objects = {{id=81,name="Gateway",object_class=14,distance=2}}
              s.time = s.time + 10
              s.is_portaling, s.teleport_sequence = false, 0
              return s
          end, check = function(out,t)
              t.ok(out.action ~= "use_item", "a completed teleport cancels retries even across a sequence wrap")
          end },
        { snapshot = function()
              local s = snap({{type="command",text="/ub useip scarab on scarab"}})
              s.inventory = {{id=81,name="Copper Scarab"},{id=82,name="Pyreal Scarab"}}
              return s
          end, check = function(out,t)
              t.ok(out.action == "apply_item" and out.item == 81 and out.target == 82, "use resolves a second partial match while excluding the source")
          end },
        { snapshot = function()
              local s = snap({{type="command",text="/ub usei Stamina Elixir"}})
              s.inventory = {{id=83,name="Stamina Elixir"}}
              return s
          end, check = function(out,t)
              t.ok(out.action == "use_item" and out.item == 83, "usei dispatches the inventory item")
          end },
        { snapshot = function()
              local s = snap({{type="command",text="/ub selectlp gate"}})
              s.objects = {{id=51,name="West Gate",distance=12},{id=52,name="East Gate",distance=2}}
              s.inventory = {{id=53,name="Gate key"}}
              return s
          end, check = function(out,t)
              t.ok(out.action == "select" and out.target == 52, "landscape selection uses distance even when rows arrive out of order")
          end },
        { snapshot = function()
              local s = snap({{type="command",text="/ub usep gate"}})
              s.contents = {{id=54,name="Container Gate Key"}}
              s.objects = {{id=52,name="East Gate",distance=2}}
              return s
          end, check = function(out,t)
              t.ok(out.action == "use_item" and out.item == 54, "open container matches take precedence over landscape objects")
          end },
        { snapshot = function()
              local s = snap({{type="command",text="/ub close corpse"}})
              s.container = 412
              return s
          end, check = function(out,t)
              t.ok(out.action == "close_container" and out.container == 412 and out.container_kind == "corpse", "close pins the requested class and currently open root")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub combatstate MaGiC" } })
          end, check = function(out,t)
              t.ok(out.action == "combat_mode" and out.mode == 8, "direct combatstate command selects magic")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub combatstate unknown" } })
          end, check = function(out,t)
              t.ok(out.action ~= "combat_mode", "invalid direct combatstate command leaves mode alone")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub mexec setcombatstate[peace]" } })
          end, check = function(out,t)
              local result = false
              for _,r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 1",1,true) then result = true end
              end
              t.ok(result and out.action == "combat_mode" and out.mode == 1, "combat mode expression handles peace")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub mexec setcombatstate[MELEE]" } })
          end, check = function(out,t)
              local result = false
              for _,r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 1",1,true) then result = true end
              end
              t.ok(result and out.action == "combat_mode" and out.mode == 2, "combat mode expression handles MELEE")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub mexec setcombatstate[Missile]" } })
          end, check = function(out,t)
              local result = false
              for _,r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 1",1,true) then result = true end
              end
              t.ok(result and out.action == "combat_mode" and out.mode == 4, "combat mode expression handles Missile")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub mexec setcombatstate[magic]" } })
          end, check = function(out,t)
              local result = false
              for _,r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 1",1,true) then result = true end
              end
              t.ok(result and out.action == "combat_mode" and out.mode == 8, "combat mode expression handles magic")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub mexec setcombatstate[unknown]" } })
          end, check = function(out,t)
              local result = false
              for _,r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 0",1,true) then result = true end
              end
              t.ok(result and out.action ~= "combat_mode", "combat mode expression handles unknown")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec actiontryuseitem[wobjectgetplayer[]];setcombatstate[magic]" } })
              s.player, s.inventory_busy = 100, false
              return s
          end, check = function(out,t)
              t.ok(out.action == "use_item" and out.item == 100, "item use precedes a later mode change")
          end },
        { snapshot = function() return snap({}) end, check = function(out,t)
              t.ok(out.action == "combat_mode" and out.mode == 8, "the queued mode change follows on the next tick")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec actiontryselect[wobjectgetplayer[]];setcombatstate[melee];actiontryselect[wobjectgetselection[]]" } })
              s.player, s.selected = 100, 82
              return s
          end, check = function(out,t)
              t.ok(out.action == "select" and out.target == 100, "the first selection is dispatched before the mode change")
          end },
        { snapshot = function() return snap({}) end, check = function(out,t)
              t.ok(out.action == "combat_mode" and out.mode == 2, "the intervening mode change retains its position")
          end },
        { snapshot = function() return snap({}) end, check = function(out,t)
              t.ok(out.action == "select" and out.target == 82, "a second selection is dispatched in order")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub mexec vtsetmetastate[`Restock Supplies`]" } })
          end, check = function(out,t)
              local one = false
              for _,r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 1",1,true) then one = true end
              end
              t.ok(one and out.action == "set_meta_state" and out.meta_state == "Restock Supplies",
                  "meta state dispatch preserves the name and returns retail's success value")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub mexec vtsetsetting[EnableCombat,`2`]" } })
          end, check = function(out,t)
              t.ok(out.action == "command" and out.text == "/acueucm opt set EnableCombat false",
                  "VT boolean settings treat numeric values other than one as false")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub mexec vtsetsetting[`BuffProfile-Prots`,`af`]" } })
          end, check = function(out,t)
              t.ok(out.action == "command" and out.text == "/acueucm opt set BuffProfile-Prots AF",
                  "quoted retail option name and text reach the UCM command queue")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub mexec vtsetsetting[`BuffProfile-Prots`,`AX`]" } })
          end, check = function(out,t)
              local rejected = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text == "Result: [Number] 0" then rejected = true end
              end
              t.ok(rejected and out.action ~= "command", "invalid text returns zero without queuing a setting change")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listcreate[vtgetsetting[EnableCombat],vtgetsetting[RingDistance],vtgetsetting[Unknown],vtgetsetting[`BuffProfile-Prots`]]" } })
              s.ucm_vt_settings = { enablecombat = false, ringdistance = 0.25, ["buffprofile-prots"] = "AF" }
              return s
          end, check = function(out,t)
              local found = false
              for _,r in ipairs(out.requests or {}) do
                  if r.text == "Result: [List] [0, 0.25, , AF]" then found = true end
              end
              t.ok(found, "VT setting reads preserve false, distances, missing names and text")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec vtsetsetting[EnableCombat,vtgetsetting[EnableNav]]" } })
              s.ucm_vt_settings = { enablenav = true }
              return s
          end, check = function(out,t)
              t.ok(out.action == "command" and out.text == "/acueucm opt set EnableCombat true",
                  "boolean setting reads feed nested retail setting writes")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec vtgetsetting[RingDistance]*240" } })
              s.ucm_vt_settings = { ringdistance = 0.25 }
              return s
          end, check = function(out,t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.text and tonumber(r.text:match("^Result: %[Number%] (.+)$")) == 60 then found = true end
              end
              t.ok(found, "numeric option reads participate in arithmetic")
          end },
        calendar_case(2115, "getisnight[]*100+getminutesuntilday[]+getminutesuntilnight[]", "[Number] 163"),
        calendar_case(5925, "getisday[]*100+getminutesuntilnight[]+getminutesuntilday[]", "[Number] 163"),
        calendar_case(2739599, "getgamemonthname[getgamemonth[]]", "[String] Wintersebb"),
        calendar_case(2739599, "getgamehourname[getgamehour[]]", "[String] Gloaming-and-Half"),
        calendar_case(2739600, "getgameyear[]*100+getgamemonth[]*10+getgameday[]", "[Number] 1101"),
        calendar_case(0, "getgameticks[]==27435600", "[Number] 1"),
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listgetitem[wobjectgetspellids[wobjectgetselection[]],1]+listgetitem[wobjectgetactivespellids[wobjectgetselection[]],0]" } })
              s.selected = 81
              s.selection = { id = 81, inherent_spell_ids = { 4, 20 }, active_spell_ids = { 7 } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 27", 1, true) then found = true end
              end
              t.ok(found, "selected item exposes distinct inherent and active spell lists")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listgetitem[wobjectgetspellids[wobjectgetselection[]],0]" } })
              s.selected = 81
              s.selection = { id = 81 }
              s.inventory = { { id = 81, identified = true, inherent_spell_ids = { 144 } } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 144", 1, true) then found = true end
              end
              t.ok(found, "selected object resolves spell IDs from the current inventory appraisal")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec getplayerlandcell[]-getplayerlandblock[]+getfreeitemslots[]" } })
              s.position, s.main_pack_slots, s.pack_slots = { cell = 0xABCD0102 }, 7, 99
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 265", 1, true) then found = true end
              end
              t.ok(found, "landblock retains the high cell bits and free slots come from the main pack")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec getfreeitemslots[wobjectgetselection[]]-getfreeitemslots[wobjectgetplayer[]]" } })
              s.selected, s.player, s.main_pack_slots = 43, 41, 3
              s.packs = { { id = 42, free = 0 }, { id = 43, free = 12 } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 9", 1, true) then found = true end
              end
              t.ok(found, "selected pack and explicit player report their own capacity")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec wobjectgetname[wobjectgetselection[]]+wobjectgetid[wobjectgetplayer[]]+getobjectinternaltype[wobjectgetselection[]]" } })
              s.player, s.selected = 41, 43
              s.selection = { id = 43, name = "Satchel" }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[String] Satchel417", 1, true) then found = true end
              end
              t.ok(found, "object functions read the selected name, player ID and retail object type")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec wobjectgethealth[wobjectgetselection[]]*100 + wobjectgethealthvalue[wobjectgetselection[]]+wobjectgetstaminavalue[wobjectgetselection[]]+wobjectgetmanavalue[wobjectgetselection[]]" } })
              s.selected = 43
              s.selection = { id = 43, vitals = { health = { fraction = 0.5, max = 100 }, stamina = { current = 20 }, mana = { current = 0 } } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 69", 1, true) then found = true end
              end
              t.ok(found, "fraction-only health leaves hit points unknown and zero mana remains zero")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec wobjectgetobjectclass[wobjectgetselection[]]+wobjectgettemplatetype[wobjectgetselection[]]+wobjectgetobjectclass[wobjectgetplayer[]]" } })
              s.player, s.selected = 41, 43
              s.selection = { id = 43, object_class = 7, wcid = 5021 }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 5052", 1, true) then found = true end
              end
              t.ok(found, "object classes and template IDs remain distinct")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listcreate[wobjectgetname[wobjectfindnearestbyobjectclass[24]],wobjectfindnearestbyobjectclass[16],wobjectgetname[wobjectfindnearestbytemplatetype[42136.6]],wobjectfindnearestbytemplatetype[24]]" } })
              s.player = 3
              s.objects = { { id = 3, object_class = 24, wcid = 42137 }, { id = 4, object_class = 7, wcid = 16 },
                  { id = 6, object_class = 24, wcid = 42137, name = "Near" }, { id = 7, object_class = 24, wcid = 42137, name = "Far" } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Near, 0, Near, 0]", 1, true) then found = true end
              end
              t.ok(found, "nearest class and template lookups exclude self, respect distance order, and return zero for missing matches")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec $door=wobjectfindnearestdoor[];listcreate[wobjectgetisdooropen[$door],wobjectgetisdooropen[wobjectgetselection[]]]" } })
              s.objects = { { id = 41, object_type = "door" } }
              s.selected = 42
              s.route_objects = { { id = 42, door_open = false }, { id = 41, door_open = true } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[1, 0]", 1, true) then found = true end
              end
              t.ok(found, "nearest door and non-door selection report their current passage states")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec wobjectgetisdooropen[$door]" } })
              s.route_objects = { { id = 41, door_open = false } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 0", 1, true) then found = true end
              end
              t.ok(found, "saved door reference follows a later close")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec listcreate[randint[-4,-3],randint[2.5,3.5]<4,randint[-1.5,-1.5],randint[0,0]]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[-4, 1, -2, 0]", 1, true) then found = true end
              end
              t.ok(found, "randint uses exclusive upper bounds, midpoint-to-even conversion and equal endpoints")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec randint[4,3]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "Invalid randint bounds", 1, true) then found = true end
              end
              t.ok(found, "reversed random bounds produce a command diagnostic")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listcreate[getspellexpiration[515.9],getspellexpirationbyname[acid prot],getcooldownexpiration[5],getspellexpiration[516]>1000000000,getspellexpiration[999]]" } })
              s.character_enchantments = { { id = 515, name = "Acid Protection", remaining = 43.5 },
                  { id = 516, name = "Permanent", remaining = -1 }, { id = 32773, cooldown = true, remaining = 7 } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[43.5, 43.5, 7, 1, 0]", 1, true) then found = true end
              end
              t.ok(found, "spell and cooldown expiration preserve timing, name matching, permanent and absent results")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec vtmacroenabled[]" } })
              s.automation_owner, s.ucm_running = "itemtools", true
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 1", 1, true) then found = true end
              end
              t.ok(found, "macro remains enabled while a helper owns automation")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec vtmacroenabled[]" } })
              s.automation_owner, s.ucm_running = "itemtools", false
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 0", 1, true) then found = true end
              end
              t.ok(found, "a running helper alone does not enable the macro")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listcreate[vtgetmeta[],vtgetmetastate[]]" } })
              s.ucm_meta, s.ucm_meta_state = "Chest circuit", "Return home"
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Chest circuit, Return home]", 1, true) then found = true end
              end
              t.ok(found, "meta name and current state remain distinct and retain their spelling")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec $a=getplayercoordinates[];$b=wobjectgetphysicscoordinates[wobjectgetselection[]];listcreate[round[coordinatedistanceflat[$a,$b]],round[coordinatedistancewithz[$b,$a]],coordinatedistancewithz[$a,$a]==0,round[getheadingto[wobjectgetselection[]]],round[getheadingto[wobjectgetplayer[]]]]" } })
              s.player = 123
              s.position = { cell = 0x80800001, x = 190, y = 0, z = 10 }
              s.selected = 21
              s.objects = { { id = 21, position = { cell = 0x81800001, x = 1, y = 4, z = -2 } } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[5, 13, 1, 37, 90]", 1, true) then found = true end
              end
              t.ok(found, "coordinate distances cross landblocks and include elevation only in the 3D result")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec $c=getplayercoordinates[];listcreate[coordinategetz[$c],coordinatetostring[$c],coordinategetwe[$c]<0,coordinategetns[$c]>0,coordinategetz[wobjectgetphysicscoordinates[wobjectgetselection[]]]]" } })
              s.position = { cell = 0x7F800001, x = 0, y = 0, z = 120 }
              s.selected = 10
              s.objects = { { id = 10, position = { cell = 0x7F800001, x = 48, y = 72, z = -60 } } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[0.5, 0.45N, 0.35W, 0.50Z, 1, 1, -0.25]", 1, true) then found = true end
              end
              t.ok(found, "coordinate expressions preserve landblock axes, elevation units and retail formatting")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec $xs=listcreate[10,20,30,40];listcreate[listpop[$xs],listpop[$xs,0],listpop[$xs,-1],$xs]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[40, 10, 30, [20]]", 1, true) then found = true end
              end
              t.ok(found, "listpop returns removed values and updates the original list for all index forms")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec listpop[listcreate[]]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "List index out of range", 1, true) then found = true end
              end
              t.ok(found, "popping an empty list reports an index error")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec listcreate[listfromrange[-2.9,1.7],listfromrange[2.9,2.1],listfromrange[3,1]]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[[-2, -1, 0, 1], [2], []]", 1, true) then found = true end
              end
              t.ok(found, "list ranges include truncated endpoints and preserve the retail descending result")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec listcreate[hexstr[0],hexstr[255.9],hexstr[-1.9],hexstr[-2147483648],hexstr[2147483647]]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[0x0, 0xFF, 0xFFFFFFFF, 0x80000000, 0x7FFFFFFF]", 1, true) then found = true end
              end
              t.ok(found, "hexstr formats signed 32-bit values after truncating fractional inputs")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec $xs=listcreate[0,2,4];listcreate[listmap[$xs,`$0+$1`],listfilter[$xs,`$1`],$xs,listreduce[$xs,`$2+$0+$1`],listreduce[listcreate[],`$2`]]" } }) end,
          check = function(out, t)
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[[0, 3, 6], [2, 4], [0, 2, 4], 9, 0]", 1, true) then
                      t.ok(true, "list callbacks receive index and item and preserve the input")
                      return
                  end
              end
              t.ok(false, "expected mapped and filtered lists")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec $xs=listcreate[3,1,2,1,4];listcreate[listsort[$xs],listsort[$xs,`$2-$1`],$xs]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[[1, 1, 2, 3, 4], [4, 3, 2, 1, 1], [3, 1, 2, 1, 4]]", 1, true) then found = true end
              end
              t.ok(found, "default and expression sorts return independent lists and preserve duplicate values")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listcreate[getcharburden[],getcharburden[0]]" } })
              s.burden_percent = 125.75
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[125.75, 125.75]", 1, true) then found = true end
              end
              t.ok(found, "burden accepts the retail example and retains fractional overload percentages")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listcreate[getcharattribute_base[3],getcharattribute_buffed[3],getcharattribute_base[4]]" } })
              s.attributes = { ["3"] = { base = 100, current = 160 }, ["4"] = { base = 0, current = 10 } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[100, 160, 0]", 1, true) then found = true end
              end
              t.ok(found, "attributes distinguish base and enchanted levels and preserve zero")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listcreate[listcount[wobjectfindallbycontainer[wobjectgetopencontainer[]]],wobjectgetname[wobjectfindbyid[81]],listcount[wobjectfindallbytemplatetype[31]],listcount[wobjectfindallinventorybytemplatetype[31]]]" } })
              s.container = 80
              s.contents = { { id = 81, name = "Amber", wcid = 31, container = 80 }, { id = 83, name = "Quartz", wcid = 32, container = 80 } }
              s.inventory = { { id = 82, name = "Held amber", wcid = 31, container = 3 } }
              s.selection = s.contents[2]
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[2, Amber, 2, 1]", 1, true) then found = true end
              end
              t.ok(found, "open chest contents participate in world lookups once and remain outside inventory")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listcreate[wobjectgetid[wobjectgetopencontainer[]],wobjectgetname[wobjectgetopencontainer[]]]" } })
              s.container, s.selected = 51, 52
              s.objects = { { id = 51, name = "Old chest" } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[51, Old chest]", 1, true) then found = true end
              end
              t.ok(found, "open container resolves independently of the current selection")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec wobjectgetopencontainer[]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 0", 1, true) then found = true end
              end
              t.ok(found, "closed container returns numeric zero")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listcreate[wobjectgetid[wobjectfindnearestmonster[]],wobjectgetname[wobjectfindnearestdoor[]]]" } })
              s.objects = { { id = 3, object_type = "creature" }, { id = 4, monster = true },
                  { id = 6, monster = true }, { id = 7, object_type = "door", name = "Iron Gate" } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[4, Iron Gate]", 1, true) then found = true end
              end
              t.ok(found, "nearest lookups select the first matching snapshot row and retain object data")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec $rows=wobjectfindallbytemplatetype[12];listcreate[listcount[$rows],wobjectgetname[listgetitem[$rows,0]],wobjectgetname[listgetitem[$rows,1]],listcount[wobjectfindallbytemplatetype[99]]]" } })
              s.inventory = { { id = 51, wcid = 12, name = "In pack" } }
              s.objects = { { id = 52, wcid = 12, name = "On ground" }, { id = 0, wcid = 12 } }
              s.selection = { id = 52, wcid = 12, name = "On ground" }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[2, In pack, On ground, 0]", 1, true) then found = true end
              end
              t.ok(found, "combined template lookup merges visible objects by ID and returns an empty list for no match")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listcreate[listcount[wobjectfindallbycontainer[51]],wobjectgetname[listgetitem[wobjectfindallbycontainer[wobjectfindbyid[51]],0]],listcount[wobjectfindallbycontainer[99]]]" } })
              s.inventory = { { id = 51, name = "Pack", container = 10 }, { id = 52, name = "Pouch", container = 51 },
                  { id = 53, name = "Gem", container = 52 } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[1, Pouch, 0]", 1, true) then found = true end
              end
              t.ok(found, "container IDs and world objects resolve immediate contents without including nested items")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listcreate[listcount[wobjectfindallbyobjectclass[16]],listcount[wobjectfindalllandscapebyobjectclass[16]],listcount[wobjectfindallbyobjectclass[24]]]" } })
              s.player = 3
              s.inventory = { { id = 51, object_class = 16 } }
              s.objects = { { id = 52, object_class = 16 }, { id = 53, wcid = 16, object_class = 7 } }
              s.selection = { id = 52, object_class = 16 }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[2, 1, 1]", 1, true) then found = true end
              end
              t.ok(found, "class searches distinguish landscape from inventory, deduplicate selection, and include the player")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listcreate[listcount[wobjectfindalllandscape[]],wobjectgetname[listgetitem[wobjectfindalllandscapebytemplatetype[12],0]],listcount[wobjectfindalllandscapebytemplatetype[15]]]" } })
              s.inventory = { { id = 51, wcid = 12, name = "In pack" } }
              s.objects = { { id = 52, wcid = 7 }, { id = 53, wcid = 12, name = "Portal" }, { id = 0, wcid = 15 } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[2, Portal, 0]", 1, true) then found = true end
              end
              t.ok(found, "landscape lists exclude inventory and invalid IDs and preserve object data")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listcreate[wobjectgetname[wobjectfindbyid[51]],wobjectgetname[wobjectfindbyid[52]],wobjectfindbyid[53],wobjectfindbyid[0]]" } })
              s.inventory = { { id = 51, name = "Taper" } }
              s.objects = { { id = 52, name = "Portal" } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Taper, Portal, 0, 0]", 1, true) then found = true end
              end
              t.ok(found, "world object IDs resolve inventory and landscape rows and return zero for missing IDs")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec wobjectgetname[wobjectfindininventorybytemplatetype[9060]]+wobjectgetid[wobjectfindininventorybyname[Titan Mana Charge]]+wobjectfindininventorybyname[titan mana charge]" } })
              s.inventory = { { id = 51, wcid = 9060, name = "Titan Mana Charge" }, { id = 52, wcid = 9060, name = "Titan Mana Charge" } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[String] Titan Mana Charge510", 1, true) then found = true end
              end
              t.ok(found, "inventory lookups return the first object and exact names are case-sensitive")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec getitemcountininventorybyname[TAPER]*10+getinventorycountbytemplatetype[5]" } })
              s.inventory = { { name = "Taper", wcid = 5, max_stack = 100, count = 4 },
                  { name = "taper", wcid = 6, max_stack = 100, count = 2 }, { name = "Taper", wcid = 5, max_stack = 1, count = 9 } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 75", 1, true) then found = true end
              end
              t.ok(found, "inventory totals count stacks, single items, and case-insensitive exact names")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec getcontaineritemcount[]-getcontaineritemcount[wobjectgetselection[]]" } })
              s.player, s.selected, s.main_pack_item_count = 41, 43, 12
              s.packs = { { id = 43, item_count = 2, free = 22 } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 10", 1, true) then found = true end
              end
              t.ok(found, "container item counts use occupied slots in the requested pack")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec getfreecontainerslots[]+getfreecontainerslots[wobjectgetselection[]]" } })
              s.player, s.selected, s.free_container_slots = 41, 43, 3
              s.packs = { { id = 43, free_container_slots = 0, free = 22 } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 3", 1, true) then found = true end
              end
              t.ok(found, "container slots are separate from ordinary item space")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listcount[wobjectfindallinventory[]]+listcount[getfellowids[]]" } })
              s.inventory = { { id = 50, count = 28 }, { id = 51 } }
              s.fellowship = { valid = true, members = { { name = "One", id = 41 } } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 3", 1, true) then found = true end
              end
              t.ok(found, "listcount composes with inventory and fellowship lists")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listcount[wobjectfindallinventorybyobjectclass[16]]*10+listcount[wobjectfindallinventorybytemplatetype[9060]]+listcount[wobjectfindallinventorybytemplatetype[999]]" } })
              s.inventory = { { id = 41, object_class = 16, wcid = 9060, count = 20 },
                  { id = 42, object_class = 16, wcid = 9061 }, { id = 0, object_class = 16, wcid = 9060 } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 21", 1, true) then found = true end
              end
              t.ok(found, "filtered lists distinguish class and template, ignore invalid IDs, and count stacks once")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listreverse[listcopy[getfellownames[]]]" },
                  { type = "command", text = "/ub mexec listcount[listclear[getfellownames[]]]" } })
              s.fellowship = { valid = true, members = { { name = "One" }, { name = "Two" } } }
              return s
          end, check = function(out, t)
              local message = ""
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" then message = message .. r.text end
              end
              t.ok(string.find(message, "[List] [Two, One]", 1, true) ~= nil, "reverse returns a roster copy in reverse order")
              t.ok(string.find(message, "[Number] 0", 1, true) ~= nil, "clear returns an empty list")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec wobjectgetname[listgetitem[wobjectfindallinventory[],listgetitem[getfellowids[],0]-40]]" },
                  { type = "command", text = "/ub mexec listgetitem[getfellowids[],1]" } })
              s.inventory = { { id = 70, name = "First" }, { id = 71, name = "Second" } }
              s.fellowship = { valid = true, members = { { id = 41 } } }
              return s
          end, check = function(out, t)
              local message = ""
              for _, r in ipairs(out.requests or {}) do if r.service == "notice" then message = message .. r.text end end
              t.ok(string.find(message, "[String] Second", 1, true) ~= nil, "nested list indexing preserves world objects and uses zero-based indices")
              t.ok(string.find(message, "List index out of range", 1, true) ~= nil, "missing list element reports an error")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listlastindexof[getfellownames[],One]+10*listindexof[getfellownames[],Two]+100*listlastindexof[getfellownames[],Missing]" },
                  { type = "command", text = "/ub mexec listcontains[listremoveat[listremove[getfellownames[],One],1],One]" } })
              s.fellowship = { valid = true, members = { { name = "One" }, { name = "Two" }, { name = "One" } } }
              return s
          end, check = function(out, t)
              local message = ""
              for _, r in ipairs(out.requests or {}) do if r.service == "notice" then message = message .. r.text end end
              t.ok(string.find(message, "[Number] 312", 1, true) ~= nil, "retail list searches handle duplicates and missing values")
              t.ok(string.find(message, "[Number] 0", 1, true) ~= nil, "remove and removeat preserve list order")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec listadd[listcreate[One,2+3,listcreate[]],listcreate[Six,7]]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[List] [One, 5, [], [Six, 7]]", 1, true) then found = true end
              end
              t.ok(found, "listcreate preserves argument order and listadd retains nested lists")
          end },
        { snapshot = function() return snap({
              { type = "command", text = "/ub mexec listinsert[listinsert[listcreate[One,Three],Two,1],Four,3]" },
              { type = "command", text = "/ub mexec listinsert[listcreate[],One,1]" } }) end,
          check = function(out, t)
              local message = ""
              for _, r in ipairs(out.requests or {}) do if r.service == "notice" then message = message .. r.text end end
              t.ok(string.find(message, "[List] [One, Two, Three, Four]", 1, true) ~= nil, "listinsert supports middle and end positions")
              t.ok(string.find(message, "List index out of range", 1, true) ~= nil, "listinsert rejects positions beyond the end")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec listcreate[round[sinh[-1]*1000],round[cosh[-1]*1000],round[tanh[1]*1000],tanh[-1000],round[sinh[0.000000001]*1000000000]]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[-1175, 1543, 762, -1, 1]", 1, true) then found = true end
              end
              t.ok(found, "hyperbolic functions handle negative, small and saturated inputs")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec getcombatstate[]" } })
              s.combat_mode = 8
              return s
          end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("Magic", 1, true) then found = true end
              end
              t.ok(found, "combat state returns the retail mode name")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec listcreate[uboptget[`arrow.hudsize`],uboptget[`Arrow.Visible`],listcount[uboptget[`Networking.Tags`]],uboptget[`missing.option`]]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[32, 1, 0, 0]", 1, true) then found = true end
              end
              t.ok(found, "uboptget resolves profile and character settings, lists and unknown names")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec listcreate[uboptset[`Arrow.Visible`,0],uboptget[`Arrow.Visible`],uboptset[`Arrow.Visible`,1],uboptset[`Networking.Tags`,listcreate[`tag`]],uboptget[`Networking.Tags`],uboptset[`Networking.Tags`,listcreate[]],uboptset[`Arrow.HudSize`,`bad`],uboptget[`Arrow.HudSize`]]" } }) end,
          check = function(out, t)
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[1, 0, 1, 1, [tag], 1, 0, 32]", 1, true) then
                      t.ok(true, "settings writes round trip and invalid input preserves the value")
                      return
                  end
              end
              t.ok(false, "expected settings write results")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec isportaling[]" } })
              s.is_portaling = true
              return s
          end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("1", 1, true) then found = true end
              end
              t.ok(found, "portal transition is visible to expressions")
          end },
        { snapshot = function()
              local s = snap({{type="command",text="/ub player dids"}})
              s.char_dids = {["8"]=0xFEDCBA98}
              return s
          end, check = function(out,t)
              local row = find_control(out.ui,"ub_player_value_8")
              t.ok(row and row.text:find("Icon",1,true) and row.text:find("FEDCBA98",1,true), "player dids show named unsigned IDs")
          end },
        { snapshot = function()
              local s = snap({{type="command",text="/ub player iids"}})
              s.char_iids = {["2"]=0xFEDCBA98}
              return s
          end, check = function(out,t)
              local row = find_control(out.ui,"ub_player_value_2")
              t.ok(row and row.text:find("Container",1,true) and row.text:find("FEDCBA98",1,true), "player iids show named unsigned IDs")
          end },
        { snapshot = function()
              local s = snap({{type="command",text="/ub player pos"}})
              s.char_positions = {["4"]={cell=0xFF000001,x=2,y=3,z=4,qw=1,qx=0,qy=0,qz=0}}
              return s
          end, check = function(out,t)
              local row = find_control(out.ui,"ub_player_value_4")
              t.ok(row and row.text:find("Sanctuary",1,true) and row.text:find("FF000001",1,true) and row.text:find("2.000, 3.000, 4.000",1,true), "position page preserves the saved cell and local coordinates")
          end },
        { snapshot = function()
              local s = snap({{type="command",text="/ub player augs"}})
              s.char_ints = {["333"]=3}
              return s
          end, check = function(out,t)
              local valor = find_control(out.ui,"ub_player_value_333")
              t.ok(valor and valor.text:find("Aura of Valor",1,true) and valor.text:find("3/5",1,true), "augmentation shows retail name and rank")
              local protection = find_control(out.ui,"ub_player_value_334")
              t.ok(protection and protection.text:find("0/5",1,true), "untrained augmentation remains visible")
          end },
        { snapshot=function()
              local s=snap({{type="command",text="/ub propertydump"}})
              s.selected=0xFF000001
              s.selection={id=s.selected,name="Stone",wcid=17,identified=true,int_properties={["25"]=2},bool_properties={["99"]=false}}
              return s
          end, check=function(out,t)
              local lines={}
              for _,r in ipairs(out.requests or {}) do if r.service=="notice" then lines[#lines+1]=r.text end end
              local text=table.concat(lines," ")
              t.ok(text:find("Property Dump for Stone",1,true) and text:find("0xFF000001",1,true) and text:find("Level(25) = 2",1,true) and text:find("(99) = false",1,true),"property dump retains IDs, named properties and false values")
          end },
        { snapshot = function()
              local s = snap({{type="command",text="/ub player ints"}})
              s.char_ints = {}
              for i=1,17 do s.char_ints[tostring(i)] = i end
              return s
          end, check = function(out,t)
              t.ok(find_control(out.ui,"ub_player_value_1").text:find("ItemType",1,true), "player command opens named properties")
              t.ok(not find_control(out.ui,"ub_player_value_17"), "first player page has sixteen rows")
          end },
        { snapshot = function()
              local s = snap({click("ub_player_next")})
              s.char_ints = {}
              for i=1,17 do s.char_ints[tostring(i)] = i end
              return s
          end, check = function(out,t)
              t.ok(find_control(out.ui,"ub_player_value_17") and not find_control(out.ui,"ub_player_value_1"), "next page follows numeric property order")
          end },
        { snapshot = function() return snap({click("ub_t_Quests")}) end, check = function(out,t) t.ok(find_control(out.ui,"ub_qt_only_favorites"), "player browser returns to Quests") end },
        { snapshot = function()
              local s = snap({{type="command", text="/ub count player 10"}, {type="command", text="/ub count player 11"}})
              s.player, s.objects_truncated = 1, true
              s.objects = {{id=1,player=true,distance=0}, {id=2,distance=2}, {id=3,player=true,distance=5}, {id=4,player=true,distance=10}}
              return s
          end, check = function(out,t)
              local exact, partial = false, false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" then
                      exact = exact or r.text:match("Player Count: 1$") ~= nil
                      partial = partial or r.text:find("Player Count: 2 or more", 1, true)
                  end
              end
              t.ok(exact, "radius excludes boundary, self and nonplayers")
              t.ok(partial, "truncated scan reports a lower bound")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec vitae[]+7" }, { type = "command", text = "/ub vitae" } })
              s.vitae_penalty = 5
              return s
          end,
          check = function(out, t)
              local expr, command = false, false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" then
                      expr = expr or r.text:find("12", 1, true)
                      command = command or r.text:find("My vitae is 5%", 1, true)
                  end
              end
              t.ok(expr, "vitae percentage participates in numeric expressions")
              t.ok(command, "vitae command reports percentage privately")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec round[atan2[1,-1]*100]+round[asin[1]*100]+round[acos[0]*100]+round[atan[-1]*100]" },
              { type = "command", text = "/ub mexec atan2[1]" } }) end,
          check = function(out, t)
              local message = ""
              for _, r in ipairs(out.requests or {}) do if r.service == "notice" then message = message .. r.text end end
              t.ok(string.find(message, "[Number] 471", 1, true) ~= nil, "inverse trig uses radians and atan2 preserves its quadrant")
              t.ok(string.find(message, "Expected atan2", 1, true) ~= nil, "atan2 requires both coordinates")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec $branch=0;listcreate[ifthen[1,`$branch=4`,`$branch=99`],ifthen[0,`$branch=88`],ifthen[0,`unknown[]`,`$branch+3`],$branch]" } }) end,
          check = function(out, t)
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[4, 0, 7, 4]", 1, true) then
                      t.ok(true, "ifthen executes only the selected expression and defaults to zero")
                      return
                  end
              end
              t.ok(false, "expected lazy conditional results")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec tostring[listcreate[2.0,listcreate[abc,wobjectgetplayer[]]]]" } })
              s.player = 10
              return s
          end,
          check = function(out, t)
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[String] [2,[abc,0x0000000A: Tester]]", 1, true) then
                      t.ok(true, "tostring uses retail list, number and world-object formatting")
                      return
                  end
              end
              t.ok(false, "expected retail expression string")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listcreate[wobjecthasdata[wobjectgetselection[]],wobjecthasdata[wobjectfindnearestbytemplatetype[20]],wobjecthasdata[wobjectfindininventorybytemplatetype[30]]]" } })
              s.selected = 10
              s.selection = { id = 10, identified = false, assessment_age = 0 }
              s.objects = { { id = 11, wcid = 20, identified = true } }
              s.inventory = { { id = 12, wcid = 30, identified = true } }
              return s
          end, check = function(out, t)
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[0, 1, 1]", 1, true) then
                      t.ok(true, "hasdata distinguishes failed selection and successful landscape and inventory assessments")
                      return
                  end
              end
              t.ok(false, "expected appraisal results")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec listcreate[wobjectrequestdata[wobjectgetselection[]],wobjectrequestdata[wobjectgetselection[]],wobjectrequestdata[wobjectgetplayer[]]]" } })
              s.selected, s.player = 21, 22
              return s
          end, check = function(out, t)
              t.ok(out.action == "identify" and out.target == 21, "first appraisal uses the companion identify action")
          end },
        { snapshot = function()
              local s = snap({}, nil, 0.5)
              s.error = "Identify rate limit (one per second)"
              return s
          end, check = function(out, t)
              t.ok(not out.action, "appraisal rate-limit reply defers retry")
          end },
        { snapshot = function() return snap({}, nil, 1) end, check = function(out, t)
              t.ok(out.action == "identify" and out.target == 21, "rate-limited target retains its place")
          end },
        { snapshot = function()
              local s = snap({}, nil, 1)
              s.error = "Identify target is no longer nearby or owned"
              return s
          end, check = function(out, t)
              local reported = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("21: Identify target is no longer nearby or owned", 1, true) then reported = true end
              end
              t.ok(reported, "permanent appraisal failure identifies the target and cause")
              t.ok(out.action == "identify" and out.target == 22, "duplicate pending targets coalesce and the next target is sent")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub id" } })
              s.selected = 0x8000002A
              return s
          end, check = function(out, t)
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("Id: -2147483606 ( 0x8000002A )", 1, true) then
                      t.ok(true, "selected ID preserves Decal signed decimal and hexadecimal formats")
                      return
                  end
              end
              t.ok(false, "expected selected object ID")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub id" } }) end,
          check = function(out, t)
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("Id: No object selected", 1, true) then
                      t.ok(true, "id reports an empty selection")
                      return
                  end
              end
              t.ok(false, "expected empty selection notice")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub selectlp goLD" } })
              s.inventory = { { id = 9, name = "Gold Coin" } }
              s.objects = { { id = 11, name = "Golden Ring" }, { id = 12, name = "Gold Chest" } }
              return s
          end, check = function(out, t)
              t.ok(out.action == "select" and out.target == 11, "partial landscape selection uses nearest match")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub selecti -2147483647" } })
              s.player = 0x80000001
              return s
          end, check = function(out, t)
              t.ok(out.action == "select" and out.target == 0x80000001, "signed player ID resolves independently of inventory scope")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub select 10" } })
              s.selected = 0x10
              s.contents = { { id = 10, name = "Coin" } }
              return s
          end, check = function(out, t)
              t.ok(out.action == "select" and out.target == 10, "decimal container ID takes precedence over hexadecimal selection")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec $d=dictcreate[A,1,b,2];$c=dictcopy[$d];listcreate[dictadditem[$d,A,0],dictadditem[$d,c,3],dicthaskey[$d,a],dictgetitem[$d,A],dictkeys[$d],dictvalues[$d],dictremovekey[$d,b],dictsize[$d],tostring[$c],dictsize[dictclear[$d]],dictsize[dictcreate[]]]" } }) end,
          check = function(out, t)
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[1, 0, 0, 0, [A, b, c], [0, 2, 3], 1, 2, [A=>1,b=>2], 0, 0]", 1, true) then
                      t.ok(true, "dictionary methods preserve key case, replacement status, order and copy independence")
                      return
                  end
              end
              t.ok(false, "expected dictionary operation results")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec $timer=0;$later=delayexec[2000,`$timer=$timer+2`];$first=delayexec[1000,`$timer=3`];$cancel=delayexec[1000,`$timer=99`];listcreate[clearexec[$cancel],clearexec[$cancel]]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[1, 0]", 1, true) then found = true end
              end
              t.ok(found, "clearexec succeeds only for a pending handle")
          end },
        { snapshot = function() return snap({}, nil, 2) end,
          check = function(out, t) t.ok(not out.action, "timer variable updates need no client action") end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec listcreate[$timer,clearexec[$later]]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[5, 0]", 1, true) then found = true end
              end
              t.ok(found, "delayed expressions execute in deadline order and skip canceled work")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub pos" } })
              s.selected = 77
              s.objects = { { id = 77, position = { cell = 0x80800001, x = 12, y = 24, z = -6 } } }
              return s
          end, check = function(out, t)
              local notices = {}
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" then notices[#notices + 1] = r.text end
              end
              local text = table.concat(notices, " ")
              t.ok(text:find("Id: 77 ( 0x0000004D )", 1, true) and text:find("0.55N, 0.50E", 1, true)
                  and text:find("Phys lb: 80800001", 1, true) and text:find("x:12 y:24 z:-6", 1, true),
                  "pos reports selected ID, map coordinates, landcell and local physics position")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub delay 1000 /ub mexec 41+1" } }) end,
          check = function(out, t)
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 42", 1, true) then t.ok(false, "delay ran early") return end
              end
              t.ok(true, "delayed command waits for its deadline")
          end },
        { snapshot = function() return snap({}, nil, 1) end,
          check = function(out, t)
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[Number] 42", 1, true) then t.ok(true, "delayed command dispatches locally") return end
              end
              t.ok(false, "expected delayed expression result")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub delay 1000 /say /literal" } }) end,
          check = function(out, t) t.ok(not out.action, "delayed say needs no companion action") end },
        { snapshot = function() return snap({}, nil, 1) end,
          check = function(out, t)
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "chat" and r.text == "/literal" then t.ok(true, "delayed say preserves literal text") return end
              end
              t.ok(false, "expected literal say request")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec getequippedweapontype[]" } })
              s.inventory = { { equipped = false, slots = 1048576 }, { equipped = true, slots = 16 },
                  { equipped = true, slots = 16777216, equipped_slot = 1048576 }, { equipped = true, slots = 4194304 } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[String] Wand", 1, true) then found = true end
              end
              t.ok(found, "equipped weapon type uses eligible slots and the first equipped weapon")
          end },
        { snapshot = function()
              local s = snap({ { type = "command", text = "/ub mexec getequippedweapontype[]" } })
              s.inventory = { { equipped = true, slots = 16 } }
              return s
          end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and r.text:find("[String] None", 1, true) then found = true end
              end
              t.ok(found, "equipped armor alone yields None")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec listcreate[iif[0,One,Two],istrue[listcreate[]],isfalse[0],isfalse[``],istrue[``],iif[1,0,3]]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Two, 1, 1, 0, 0, 0]", 1, true) then found = true end
              end
              t.ok(found, "conditional expressions preserve zero branches and retail empty-string predicates")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec setvar[watch,stopwatchstart[stopwatchcreate[]]]" } }) end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do if r.service == "notice" and string.find(r.text, "Running:True", 1, true) then found = true end end
              t.ok(found, "stopwatch reports its running state")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec stopwatchstop[stopwatchstart[getvar[watch]]]" } }, nil, 3.5) end, check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do if r.service == "notice" and string.find(r.text, "Running:False", 1, true) then found = true end end
              t.ok(found, "stopwatch reports its running state")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec stopwatchelapsedseconds[stopwatchstop[getvar[watch]]]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[Number] 3.5", 1, true) then found = true end
              end
              t.ok(found, "a stored stopwatch retains elapsed time across repeated starts and stops")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec listcreate[touchvar[new],testvar[new],getvar[new],touchvar[new],clearvar[new],clearvar[new],setvar[other,0],testvar[other],clearallvars[],testvar[other]]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[0, 1, 0, 1, 1, 0, 0, 1, 1, 0]", 1, true) then found = true end
              end
              t.ok(found, "variable existence is independent of stored zero and clearing restores absence")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec setvar[sequence,listcreate[`One;Two`]]; listadd[getvar[sequence],Three]; listcount[getvar[sequence]] + 4;" } }) end,
          check = function(out, t)
              local results = {}
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "Result:", 1, true) then results[#results + 1] = r.text end
              end
              t.ok(#results == 1 and string.find(results[1], "[Number] 6", 1, true) ~= nil,
                  "expression sequence shares variables, preserves quoted separators and reports the last value")
          end },
        { snapshot = function() return snap({
              { type = "command", text = "/ub mexec setvar[inner,listcreate[]];setvar[outer,listcreate[getvar[inner]]];listinsert[getvar[inner],getvar[outer],0]" },
              { type = "command", text = "/ub mexec listadd[getvar[inner],getvar[inner]]" },
              { type = "command", text = "/ub mexec listadd[getvar[outer],getvar[inner]];listcreate[listcount[getvar[inner]],listcount[getvar[outer]]]" } }) end,
          check = function(out, t)
              local rejected, preserved = 0, false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" then
                      local _, n = string.gsub(r.text, "A list cannot contain itself", "")
                      rejected = rejected + n
                      if string.find(r.text, "[List] [0, 2]", 1, true) then preserved = true end
                  end
              end
              t.ok(rejected == 2 and preserved, "cyclic insertions preserve both lists and shared children remain valid")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec setvar[shared,9];setpvar[shared,0];setpvar[label,Example];listcreate[getvar[shared],testpvar[shared],getpvar[shared]]" } }) end,
          check = function(out, t)
              local saved = out.state and out.state.ub_data and out.state.ub_data.pvars
              t.ok(saved and saved.shared == 0 and saved.label == "Example", "persistent numbers and text reach character state")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec setvar[count,4];setpvar[count,9];setvar[key,count];listcreate[$count+1,@count,$$key,@(co+unt),`$count`,$missing]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[5, 9, 4, 9, $count, 0]", 1, true) then found = true end
              end
              t.ok(found, "variable prefixes resolve nested names, respect grouping and preserve quoted text")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec listcreate[6&3,4|1,7^3,1<<31,2147483647<<1,-9>>1,-1>>31,2<<32,1<<-1]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[2, 5, 4, -2147483648, -2, -5, -1, 2, -2147483648]", 1, true) then found = true end
              end
              t.ok(found, "signed 32-bit binary arithmetic, wrapping and masked shift counts")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec listcreate[2.5|0,3.5|0,-2.5|0,-3.5|0,1+2|4,2*3&1,1|2<<2,7^3&1]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[2, 4, -2, -4, 7, 2, 9, 0]", 1, true) then found = true end
              end
              t.ok(found, "ties to even and retail operator precedence")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec $bitLeft=6;@bitRight=3;listcreate[$bitLeft&@bitRight,$bitLeft^@bitRight,`a&b|c^d`]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[2, 5, a&b|c^d]", 1, true) then found = true end
              end
              t.ok(found, "variable sigils and quoted operator text remain distinct")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec 2147483647.5|0" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "Operator requires numeric operands", 1, true) then found = true end
              end
              t.ok(found, "conversion above Int32 maximum is refused")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec -2147483649&0" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "Operator requires numeric operands", 1, true) then found = true end
              end
              t.ok(found, "conversion below Int32 minimum is refused")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec listcreate[0&&9,``&&4,1&&``,1&&`right`,`left`||0,0||``,0||7,7&&0,1||0&&8]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[0, 0, 0, right, left, , 7, 0, 8]", 1, true) then found = true end
                  t.ok(r.service ~= "global_variables" and r.service ~= "chat", "skipped branch does not issue a service request")
              end
              t.ok(found and not out.action, "retail selected values and left-associative equal precedence")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec $lazy=0;1||setvar[lazy,1];0&&setvar[lazy,2];1||(0||setvar[lazy,3]);listcreate[$lazy,0||setvar[lazy,4],$lazy]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[0, 4, 4]", 1, true) then found = true end
                  t.ok(r.service ~= "global_variables" and r.service ~= "chat", "skipped branch does not issue a service request")
              end
              t.ok(found and not out.action, "nested skipped branches have no variable side effects")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec listcreate[0&&setvar[x,listcreate[`a||b`,(1&&4)]],1||getgvar[neverread],0||6&3,1+1==2&&listcreate[7]]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[0, 1, 2, [7]]", 1, true) then found = true end
                  t.ok(r.service ~= "global_variables" and r.service ~= "chat", "skipped branch does not issue a service request")
              end
              t.ok(found and not out.action, "nested lists and quoted logical separators are skipped without global reads")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec listcreate[0&&actiontrycastbyid[99],1||chatboxpaste[`discarded`],0||1&&`chosen`]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[0, 1, chosen]", 1, true) then found = true end
                  t.ok(r.service ~= "global_variables" and r.service ~= "chat", "skipped branch does not issue a service request")
              end
              t.ok(found and not out.action, "skipped actions and chat edits cannot emit an intent")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec 1||listcreate[0,1" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "Missing closing delimiter", 1, true) then found = true end
                  t.ok(r.service ~= "global_variables" and r.service ~= "chat", "skipped branch does not issue a service request")
              end
              t.ok(found and not out.action, "unbalanced skipped groups are rejected")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec chr[99.9]+chr[937]+chr[65569]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "cΩ!", 1, true) then found = true end
              end
              t.ok(found, "chr converts truncated UTF-16 code units to display text")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub mexec $key=total;$$key = 2+3*4;@(to+tal)=$total-1;listcreate[$total,@total,$total==14]" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "[14, 13, 1]", 1, true) then found = true end
              end
              t.ok(found and out.state.ub_data.pvars.total == 13, "shorthand assignments share normal variable storage and retain arithmetic precedence")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub quests favorites" } }) end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_qt_only_favorites").value == true, "favorites command updates the active quest filter")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub quests favorites" },
              { type = "command", text = "/ub myquests" } }, nil, 600) end,
          check = function(out, t)
              local refresh = false
              for _, r in ipairs(out.requests or {}) do if r.service == "chat" and r.text == "@myquests" then refresh = true end end
              t.ok(out.chat_filters and out.chat_filters[1].sender_type == "server", "refresh filters server quest rows")
              t.ok(refresh and find_control(out.ui, "ub_qt_only_favorites").value == false, "myquests command requests flags and favorites toggles off")
          end },
        { snapshot = function()
              return snap({}, server({ 'replacementflag - 1 solves (1700000000)"Replacement" -1 0' }))
          end, check = function(out, t)
              t.ok(find_control(out.ui, "ub_qt_status").text == "1 quest flags", "fresh list replaces obsolete flags")
          end },
        { snapshot = function() return snap({}, server({ "This command may only be run once every 30 seconds" })) end,
          check = function(out, t)
              t.ok(out.chat_filters and #out.chat_filters == 0, "cooldown clears quest filter")
              t.ok(find_control(out.ui, "ub_qt_r2") ~= nil, "server cooldown restores the previous list after a partial reply")
          end },
        { snapshot = function() return snap({}, server({ "Quest list is empty." })) end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_qt_r1") == nil and find_control(out.ui, "ub_qt_status").text == "Quest list is empty.",
                  "server-confirmed empty list removes all previously loaded flags")
          end },
        { snapshot = function()
              return snap({ click("ub_grp_ILT"), click("ub_i_Tracking"), change("ub_opt_StatusHUD.Enabled", true) },
                  server({ "Ancient Warrior gives you Ancient Pyreal.", "You receive Strawberry Jam Jar from Golem.",
                           "You found Ancient Pyreal.", "Warrior has given you Ancient Pyreal.", "Golem drops Strawberry Jam Jar." }))
          end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_track_total").text == "Session value: 1.31 coins", "tracks all five retail receipt formats at fractional rates")
          end },
        { snapshot = function()
              return snap({ change("ub_track_name", "Ancient Pyreal"), change("ub_track_items", 1), change("ub_track_coins", 2), click("ub_track_add") },
                  server({ "Warrior gives you Ancient Pyreal." }, "player"))
          end,
          check = function(out, t)
              record(out)
              t.ok(find_control(out.ui, "ub_track_total").text == "Session value: 6.20 coins", "editing a rate revalues counts and ignores player chat")
              t.ok(data("tracking").rates["ancient pyreal"].coins == 2, "custom rate saved")
          end },
        { snapshot = function() return snap({ click("ub_track_remove") }) end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_track_total").text == "Session value: 0.20 coins", "removed rate excluded from total")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = '/ub statushud track "Test Item" 4' },
                            { type = "command", text = "/ub statushud test Test Item 8" } })
          end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_track_total").text == "Session value: 2.20 coins", "command rates and counts appear in Tracking")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub statushud reset" } }) end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_track_total").text == "Session value: 0.00 coins", "command resets the session")
          end },
        { snapshot = function()
              return snap({ change("ub_track_name", "test ITEM"), change("ub_track_quantity", 3), click("ub_track_credit") },
                          server({ "You  found  Test Item." }))
          end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_track_total").text == "Session value: 1.00 coins", "manual credit combines with spaced server receipt")
          end },
        { snapshot = function() return snap({ change("ub_track_quantity", -3), click("ub_track_credit") }) end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_track_total").text == "Session value: 1.00 coins", "invalid manual count preserves session")
          end },
        { snapshot = function()
              local sample = snap({}, nil, 3596)
              sample.char_quads["1"] = sample.char_quads["1"] + 12000
              return sample
          end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_track_elapsed").text == "Elapsed: 1:00:00", "session clock restarts on reset")
              t.ok(find_control(out.ui, "ub_track_item_rate").text == "Item value per hour: 1.00 coins", "hourly item value uses fractional conversions")
              t.ok(find_control(out.ui, "ub_track_xp_rate").text == "XP per hour: 12000", "hourly XP uses total character XP gained")
          end },
        { snapshot = function()
              local sample = snap({ click("ub_i_Tracking") }, server({ "[BANK] Pyreals: 1,484,467",
                  "[BANK] Luminance: 98,765,432,460", "[BANK] Enlightened Coins: 54" }), 0)
              sample.inventory = { { wcid = 273, count = 60 }, { name = "Pyreal", count = 40 } }
              return sample
          end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_track_rate_Pyreals").text == "Pyreals per hour: 250000 (1.0 MMD/h)", "combines bank and carried pyreals")
              t.ok(find_control(out.ui, "ub_track_rate_Luminance").text == "Luminance per hour: 360", "tracks bank luminance from reset")
              t.ok(find_control(out.ui, "ub_track_rate_EnlightenedCoins").text == "Enlightened Coins per hour: 12", "tracks enlightened coin balance")
          end },
        { snapshot = function()
              return snap({}, server({ "[BANK] Luminance: 98,765,432,580" }), 60)
          end,
          check = function(out, t)
              record(out)
              t.ok(find_control(out.ui, "ub_track_lum_rolling").text == "Luminance per hour (5-minute average): 7200", "rolling rate uses timed bank observations")

          end },
        { snapshot = function() return snap({}, nil, 301) end,
          check = function(out, t)
              local refreshed = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "chat" and r.text == "@b" then refreshed = true end
              end
              t.ok(refreshed, "enabled tracking requests updated bank balances when the previous request finishes")
              t.ok(find_control(out.ui, "ub_track_lum_rolling") == nil, "rolling samples expire without fresh replies")
          end },
        { snapshot = function()
              return snap({ { type = "command", text = "/ub bankparse [BANK] Your balances are: [BANK] Pyreals: 4,321 [BANK] Weakly Enlightened Coins: 7 [BANK] Enlightened Coins: 15" } })
          end,
          check = function(out, t)
              record(out)
              local b = data("bank")
              t.ok(b.Pyreals == 4321 and b.WeaklyEnlightenedCoins == 7 and b.EnlightenedCoins == 15, "bankparse updates all fields from a pasted retail report")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub enlightenment 149 151" } }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" and string.find(r.text, "145 tokens, 146 medallions, 0 VoD trophies, 0 yellow powders, 166000000000 luminance", 1, true) then found = true end
              end
              t.ok(found, "enlightenment command totals both sides of the medallion threshold")
          end },
        { snapshot = function()
              return snap({ click("ub_i_Enl"), change("ub_enl_cur", 149), change("ub_enl_tgt", 151),
                  change("ub_enl_have_tokens", 145), change("ub_enl_have_meds", 0), change("ub_enl_have_parts", 146) },
                  server({ "[BANK] Luminance: 200,000,000,000" }))
          end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_enl_s_med_a").text == "Have 0", "level 150 tokens cannot also finish medallions")
              t.ok(string.find(find_control(out.ui, "ub_enl_status").text, "1 of 2 levels (short on Medallions)", 1, true) ~= nil, "mixed tier range identifies limiting material")
          end },
        { snapshot = function() return snap({ change("ub_enl_have_tokens", 291) }) end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_enl_status").text == "Status: ready for all 2 levels", "remaining tokens can complete medallion parts")
          end },
        { snapshot = function() return snap({ click("ub_enl_refresh") }) end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do if r.service == "inventory_counts" then inventory_request = r.id; found = true end end
              t.ok(found, "refresh requests owned material counts")
          end },
        { snapshot = function() return snap({ { type = "result", id = inventory_request, ok = true,
              data = { ["Enlightenment Token"] = 8, Medallion = 9, ["Part of a Medallion"] = 7 } } }) end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_enl_have_meds").value == 2 and find_control(out.ui, "ub_enl_have_parts").value == 7,
                  "inventory refresh separates full medallions from parts")
          end },
        { snapshot = function() return snap({ click("ub_enl_refresh") }) end,
          check = function(out, t)
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "inventory_counts" then
                      t.ok(r.id ~= inventory_request, "repeated refresh has its own request id")
                      inventory_request = r.id
                  end
              end
          end },
        { snapshot = function()
              return snap({ change("ub_enl_have_tokens", 25), { type = "result", id = inventory_request, ok = true,
                  data = { ["Enlightenment Token"] = 8, Medallion = 9, ["Part of a Medallion"] = 7 } } })
          end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_enl_have_tokens").value == 25, "late inventory response preserves manual edit")
          end },
        { snapshot = function() return snap({ { type = "command", text = "/ub xpdebug" } }) end,
          check = function(out, t)
              local diagnostic = ""
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" then diagnostic = diagnostic .. r.text end
              end
              t.ok(string.find(diagnostic, "Server: Infinite Leaftide | Character: Tester", 1, true) ~= nil
                  and string.find(diagnostic, "Awaiting confirmation:", 1, true) ~= nil, "XP diagnostic reports current character and automation state")
          end },
        { snapshot = function()
              return snap({ click("ub_i_XPCalc"), change("ub_opt_XPCalculator.AutoUpgradeEnabled", true),
                  change("ub_opt_XPCalculator.AutoUpgradeStrength", true) },
                  server({ "[XP] Your XP cost for next 1 Strength level is: 100" }))
          end,
          check = function(out, t)
              record(out)
              t.ok(was_sent("@attr str 1"), "current strength cost permits an automatic purchase")
          end },
        { snapshot = function() return snap({}, server({ "Your base Strength is now 378!" })) end, check = function(out, t) record(out) end },
        { snapshot = function() return snap({}, server({ "[XP] Your XP cost for next 1 Focus level is: 25" }), 7) end,
          check = function(out, t)
              record(out)
              local purchases = 0
              for _, line in ipairs(sent) do if line == "@attr str 1" then purchases = purchases + 1 end end
              t.ok(purchases == 1, "partial refresh cannot reuse the spent strength quote")
          end },
        { snapshot = function()
              return snap({ change("ub_opt_XPCalculator.AutoUpgradeEnabled", false), click("ub_xp_p1_str"), click("ub_xp_p10_str"),
                  click("ub_i_Trans"), change("ub_bt_amount", "15"), change("ub_bt_target", "Alice"), click("ub_bt_send") })
          end,
          check = function(out, t)
              t.ok(find_control(out.ui, "ub_bt_confirm") ~= nil, "transfer awaiting confirmation before world switch")
          end },
        { snapshot = function()
              local s = snap({ click("ub_bt_confirm") })
              s.server, s.state = "Other world", { ub_settings = {} }
              return s
          end,
          check = function(out, t)
              local sent_command = false
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "chat" and r.operation == "send" then sent_command = true end
              end
              t.ok(not sent_command and find_control(out.ui, "ub_bt_confirm") == nil,
                  "same character on another world discards queued purchase and pending transfer")
          end },
        { snapshot = function()
              local s = snap({ click("ub_i_QB"), { type = "command", text = "/ub questbonus parse SampleFlag" },
                  { type = "command", text = "/ub questbonus parse SAMPLEFLAG" }, { type = "command", text = "/ub questbonus check sampleflag" } })
              s.server, s.state = "Other world", { ub_settings = {} }
              return s
          end,
          check = function(out, t)
              local message = ""
              for _, r in ipairs(out.requests or {}) do if r.service == "notice" then message = message .. r.text end end
              t.ok(string.find(message, "SampleFlag is completed", 1, true) ~= nil, "exact quest bonus lookup ignores case")
              t.ok(find_control(out.ui, "ub_qb_s1").text == "Completed" and find_control(out.ui, "ub_qb_s2") == nil,
                  "repeated manual quest bonus flags share one tracker entry")
          end },
        { snapshot = function()
              local s = snap({})
              s.character_name, s.state = "Tester2", { ub_settings = { QuestBonus = { AutoRequest = true }, QuestTracker = {AutoRequest = false} } }
              return s
          end, check = function(out, t) record(out) end },
        { snapshot = function() local s = snap({}, nil, 9); s.character_name = "Tester2"; return s end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do if r.text == "@qb list" then found = true end end
              t.ok(found, "opted-in character requests quest bonuses after login delay")
          end },
        { snapshot = function() local s = snap({}, nil, 16); s.character_name = "Tester2"; return s end,
          check = function(out, t)
              local found = false
              for _, r in ipairs(out.requests or {}) do if r.text == "@qb list" then found = true end end
              t.ok(found, "login refresh retries a missing server reply")
          end },
        { snapshot = function()
              local s = snap({})
              s.character_name, s.state = "QuestRetry", { ub_settings = { QuestTracker = { AutoRequest = true } } }
              return s
          end, check = function(out, t) record(out) end },
        { snapshot = function()
              local s = snap({}, nil, 6)
              s.character_name = "QuestRetry"
              return s
          end,
          check = function(out, t)
              local refresh = false
              for _, r in ipairs(out.requests or {}) do if r.text == "@myquests" then refresh = true end end
              t.ok(refresh == true, "automatic quest refresh starts after login")
          end },
        { snapshot = function()
              local s = snap({}, nil, 16)
              s.character_name = "QuestRetry"
              return s
          end,
          check = function(out, t)
              local refresh = false
              for _, r in ipairs(out.requests or {}) do if r.text == "@myquests" then refresh = true end end
              t.ok(refresh == true, "first automatic timeout retries")
          end },
        { snapshot = function()
              local s = snap({}, nil, 16)
              s.character_name = "QuestRetry"
              return s
          end,
          check = function(out, t)
              local refresh = false
              for _, r in ipairs(out.requests or {}) do if r.text == "@myquests" then refresh = true end end
              t.ok(refresh == true, "second automatic timeout retries")
          end },
        { snapshot = function()
              local s = snap({}, nil, 16)
              s.character_name = "QuestRetry"
              return s
          end,
          check = function(out, t)
              local refresh = false
              for _, r in ipairs(out.requests or {}) do if r.text == "@myquests" then refresh = true end end
              t.ok(refresh == false, "automatic quest refresh stops after three attempts")
          end },
    },
}
