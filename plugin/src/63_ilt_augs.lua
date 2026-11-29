-- ILT tools: Augs (advanced augmentation cost calculator, levels from "/aug") and
-- Enl (enlightenment materials calculator). Cost models and tiers are UB ILT's
-- Augs.cs and Enlightenment.cs; retail sums level by level, here each tier is an
-- arithmetic series (same totals, within the client's per-callback work limit).

local AUG_ORDER = { "Creature", "Item", "Life", "War", "Void", "Duration", "Specialization", "Summon", "Melee", "Missile" }
local AUG_LABEL = { Specialization = "SPEC" }
local AUG_MODEL = {
    Creature = { base = 750000, pct = 130, coin = 3, caps = { 2750, 4000, 4750, 5250 } },
    Item = { base = 1000000, pct = 165, coin = 18, caps = { 1250, 2000, 3000, 3500 } },
    Life = { base = 975000, pct = 195, coin = 12, caps = { 1000, 2000, 3000, 3750 } },
    War = { base = 750000, pct = 140, coin = 5, caps = { 1750, 2500, 3000, 3750 } },
    Void = { base = 800000, pct = 160, coin = 5, caps = { 1750, 2500, 3000, 3750 } },
    Duration = { base = 400000, pct = 120, coin = 5, caps = { 1000, 2000, 2500, 3000 } },
    Specialization = { base = 3000000, pct = 200, coin = 5, caps = { 1750, 2500, 3000, 3750 } },
    Summon = { base = 500000, pct = 125, coin = 5, caps = { 1750, 2500, 3000, 3750 } },
    Melee = { base = 750000, pct = 140, coin = 5, caps = { 1750, 2500, 3000, 3750 } },
    Missile = { base = 750000, pct = 140, coin = 5, caps = { 1750, 2500, 3000, 3750 } },
}
local AUG_MULT = { 1, 4, 8, 16, 24 }

local augs = { getting = false, got_first = false, heartbeat = 0, status = "" }
local enl = { page = 1, sequence = 0 }

-- Sum of (base + (i - 1) * inc) for i = a..b.
local function series(base, inc, a, b)
    if b < a then return 0 end
    local n = b - a + 1
    return n * base + inc * ((a - 1) + (b - 1)) * n / 2
end

-- Retail GetCumulativeCost: levels below cap1 cost x1, then x4, x8, x16, and x24.
local function aug_cumulative(name, level)
    local m = AUG_MODEL[name]
    if not m or level <= 0 then return 0 end
    local inc = m.base * (m.pct / 100)
    local bounds = { 1, m.caps[1], m.caps[2], m.caps[3], m.caps[4] }
    local total = 0
    for t = 1, 5 do
        local a = bounds[t]
        local b = (t < 5) and (bounds[t + 1] - 1) or level
        if b > level then b = level end
        if a <= b then total = total + AUG_MULT[t] * series(m.base, inc, a, b) end
    end
    return total
end

local function aug_values(name)
    local d = data_get("augs")
    d.current = d.current or {}
    d.target = d.target or {}
    local cur = tonumber(d.current[name]) or 0
    local tgt = tonumber(d.target[name]) or cur
    local inc = math.max(0, tgt - cur)
    local lum = inc > 0 and (aug_cumulative(name, tgt) - aug_cumulative(name, cur)) or 0
    return cur, tgt, inc, lum, inc * AUG_MODEL[name].coin
end

local function augs_refresh()
    if augs.getting then return end
    augs.getting, augs.got_first, augs.heartbeat, augs.status = true, false, game.now, "Loading..."
    game_send("/aug")
end

ilt_commands.augs = function()
    augs_refresh()
    chat_line("Refreshing augmentation levels")
end

local function augs_chat(lines)
    if not augs.getting then return end
    for _, line in ipairs(lines) do
        if string.contains(line, "Advanced Augmentation Levels:") then
            augs.got_first, augs.heartbeat = true, game.now
        elseif augs.got_first then
            -- "Creature: 1,234" (a word, a colon, digits with commas)
            local colon = string.findplain(line, ":")
            if colon and colon > 1 then
                local name = string.sub(line, 1, colon - 1)
                local value_text = trim(string.sub(line, colon + 1))
                local word = true
                for i = 1, #name do
                    local c = string.sub(name, i, i)
                    if not ((c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "_") then word = false end
                end
                local v = leading_number(value_text)
                if word and v then
                    for _, n in ipairs(AUG_ORDER) do
                        if string.lower(n) == string.lower(name) then
                            local d = data_get("augs")
                            d.current = d.current or {}
                            d.target = d.target or {}
                            d.current[n] = v
                            if (tonumber(d.target[n]) or 0) < v then d.target[n] = v end
                            d.updated = game.unix
                            data_changed()
                        end
                    end
                    augs.heartbeat = game.now
                end
            end
        end
    end
    if augs.got_first and game.now - augs.heartbeat > 2 then
        augs.getting, augs.status = false, ""
    elseif not augs.got_first and game.now - augs.heartbeat > 15 then
        augs.getting, augs.status = false, "Timeout (15s) reading /aug"
    end
end

local function augs_share_text()
    local parts, tl, tc = {}, 0, 0
    for _, n in ipairs(AUG_ORDER) do
        local cur, tgt, inc, lum, coin = aug_values(n)
        if inc > 0 then parts[#parts + 1] = n .. " " .. cur .. "->" .. tgt end
        tl, tc = tl + lum, tc + coin
    end
    if #parts == 0 then return "Augs: no targets set" end
    return "Augs: " .. table.concat(parts, ", ") .. " | Lum " .. short_number(tl) .. " | Coins " .. format_number(tc)
end

local function augs_page()
    local rows = {
        w_row("ub_aug_head", {
            w_label("ub_aug_h1", "Aug", { bold = true }), w_label("ub_aug_h2", "Current", { bold = true }),
            w_label("ub_aug_h3", "Target", { bold = true }), w_label("ub_aug_h4", "+", { bold = true }),
            w_label("ub_aug_h5", "Lum", { bold = true }), w_label("ub_aug_h6", "Coins", { bold = true }),
        }),
    }
    local tc, tt, ti, tl, tco = 0, 0, 0, 0, 0
    for _, n in ipairs(AUG_ORDER) do
        local cur, tgt, inc, lum, coin = aug_values(n)
        tc, tt, ti, tl, tco = tc + cur, tt + tgt, ti + inc, tl + lum, tco + coin
        rows[#rows + 1] = w_row("ub_aug_r_" .. n, {
            w_label("ub_aug_n_" .. n, AUG_LABEL[n] or string.upper(n)),
            { id = "ub_aug_c_" .. n, type = "number", value = cur, min = 0, max = 100000, step = 1 },
            { id = "ub_aug_t_" .. n, type = "number", value = tgt, min = 0, max = 100000, step = 1 },
            w_label("ub_aug_i_" .. n, tostring(inc)),
            w_label("ub_aug_l_" .. n, short_number(lum), { tooltip = format_number(lum) }),
            w_label("ub_aug_o_" .. n, format_number(coin)),
        })
    end
    rows[#rows + 1] = w_row("ub_aug_total", {
        w_label("ub_aug_tn", "TOTAL", { bold = true }), w_label("ub_aug_tc", format_number(tc), { bold = true }),
        w_label("ub_aug_tt", format_number(tt), { bold = true }), w_label("ub_aug_ti", format_number(ti), { bold = true }),
        w_label("ub_aug_tl", short_number(tl), { bold = true, tooltip = format_number(tl) }),
        w_label("ub_aug_to", format_number(tco), { bold = true }),
    })
    rows[#rows + 1] = w_row("ub_aug_btns", {
        w_button("ub_aug_refresh", augs.getting and "Loading..." or "Refresh Current", { enabled = not augs.getting }),
        w_button("ub_aug_reset", "Reset Target"),
    }, { compact = true })
    if augs.status ~= "" then rows[#rows + 1] = w_text("ub_aug_status", augs.status) end
    rows[#rows + 1] = { id = "ub_aug_copy", type = "input", text = "Share", value = augs_share_text(),
                        tooltip = "Select and copy (plugins can't write to the clipboard)" }
    return rows
end

local function augs_events(snapshot)
    for _, e in ipairs(snapshot.events or {}) do
        local id = e.id or ""
        if e.type == "click" and id == "ub_aug_refresh" then augs_refresh()
        elseif e.type == "click" and id == "ub_aug_reset" then
            local d = data_get("augs")
            d.target = {}
            for _, n in ipairs(AUG_ORDER) do d.target[n] = (d.current or {})[n] or 0 end
            data_changed()
        elseif e.type == "change" and (starts_with(id, "ub_aug_c_") or starts_with(id, "ub_aug_t_")) then
            local n, v = string.sub(id, 10), tonumber(e.value)
            if AUG_MODEL[n] and v then
                local d = data_get("augs")
                local key = starts_with(id, "ub_aug_c_") and "current" or "target"
                d[key] = d[key] or {}
                d[key][n] = math.max(0, math.tointeger(math.floor(v + 0.5)) or 0)
                data_changed()
            end
        end
    end
end

-- Enlightenment ------------------------------------------------------------------

local ENL_PAGE = 12

local function enl_level_cost(level)
    if level >= 151 then
        return 0, level - 5, (level >= 301 and level * 2000000000 or level * 1000000000)
    elseif level >= 6 then
        return level - 5, 0, (level >= 50 and level * 100000000 or 0)
    end
    return 0, 0, 0
end

function enl.range_cost(cur,tgt)
    local tokens, meds, lum_units = 0, 0, 0
    for _, tier in ipairs({ {6,49}, {50,150}, {151,300}, {301,100000} }) do
        local first, last = math.max(cur + 1, tier[1]), math.min(tgt, tier[2])
        if first <= last then
            local ft, fm, fl = enl_level_cost(first)
            local lt, lm, ll = enl_level_cost(last)
            local n = last - first + 1
            tokens = tokens + (ft + lt) * n // 2
            meds = meds + (fm + lm) * n // 2
            lum_units = lum_units + ((fl + ll) // 100000000) * n // 2
        end
    end
    return tokens,meds,lum_units
end

ilt_commands.enlightenment = function(args)
    local words = split_words(args)
    local cur = math.tointeger(tonumber(words[1]) or -1)
    local tgt = math.tointeger(tonumber(words[2]) or -1)
    if #words ~= 2 or not cur or not tgt or cur < 0 or tgt < 0 or cur > 100000 or tgt > 100000 then
        chat_line("Usage: enlightenment <current level> <target level> (0-100000)")
        return
    end
    local tokens, meds, lum_units = enl.range_cost(cur,tgt)
    local lum = lum_units == 0 and "0" or tostring(lum_units) .. "00000000"
    chat_line(string.format("Enlightenment %d to %d: %d tokens, %d medallions, 0 VoD trophies, 0 yellow powders, %s luminance.", cur, tgt, tokens, meds, lum))
end

-- Counts come from typed-in numbers (saved per character): reading the whole
-- inventory every callback cost too much frame time for one tab.
local function enl_available(snapshot)
    local d = data_get("enl")
    local tokens, meds, parts = tonumber(d.have_tokens) or 0, tonumber(d.have_meds) or 0, tonumber(d.have_parts) or 0
    return {
        lum = tonumber(data_get("bank").Luminance) or 0,
        tokens = tokens,
        meds = meds,
        parts = parts,
        trophies = tonumber(d.have_trophies) or 0,
        powder = tonumber(d.have_powder) or 0,
    }
end

local function enl_levels(snapshot)
    local d = data_get("enl")
    local char_level = tonumber((snapshot.char_ints or {})["390"])
    local cur = tonumber(d.current) or char_level or 150
    local tgt = tonumber(d.target) or (cur + 5)
    return cur, tgt
end

local function enl_page(snapshot)
    local cur, tgt = enl_levels(snapshot)
    local count = math.max(0,tgt-cur)
    local avail = enl_available(snapshot)
    local craft_materials = avail.parts + math.min(avail.trophies,avail.powder)
    local function shortage(level)
        local tokens,meds,lum_units=enl.range_cost(cur,level)
        if avail.tokens<tokens then return "Tokens" end
        if meds>avail.meds+math.min(craft_materials,avail.tokens-tokens) then return "Medallions" end
        if lum_units>avail.lum//100000000 then return "Luminance" end
    end
    local affordable,upper=0,count
    while affordable<upper do
        local mid=(affordable+upper+1)//2
        if shortage(cur+mid) then upper=mid-1 else affordable=mid end
    end
    local blocked_by=affordable<count and shortage(cur+affordable+1)
    local need_tokens,need_meds,lum_units=enl.range_cost(cur,tgt)
    local need_lum=lum_units*100000000.0
    local first,last_row,pages,page=w_page_bounds(count,enl.page,ENL_PAGE)
    enl.page = page
    local rows = {
        w_row("ub_enl_inputs", {
            { id = "ub_enl_cur", type = "number", text = "Current", value = cur, min = 0, max = 100000, step = 1 },
            { id = "ub_enl_tgt", type = "number", text = "Target", value = tgt, min = 0, max = 100000, step = 1 },
            w_label("ub_enl_count", "(" .. math.max(0, tgt - cur) .. " levels)"),
            w_button("ub_enl_refresh", "Refresh", { auto_width = true, tooltip = "Refresh your level, inventory materials, and bank luminance (/b)" }),
        }),
        w_row("ub_enl_head", {
            w_label("ub_enl_h1", "Level", { bold = true }), w_label("ub_enl_h2", "Tokens", { bold = true }),
            w_label("ub_enl_h3", "Medallions", { bold = true }), w_label("ub_enl_h4", "Luminance", { bold = true }),
        }),
    }
    for i = first, last_row do
        local r = {cur+i,enl_level_cost(cur+i)}
        rows[#rows + 1] = w_row("ub_enl_r" .. i, {
            w_label("ub_enl_l" .. i, tostring(r[1]), { color = (i <= affordable) and "green" or nil }),
            w_label("ub_enl_t" .. i, tostring(r[2])), w_label("ub_enl_m" .. i, tostring(r[3])),
            w_label("ub_enl_u" .. i, short_number(r[4]), { tooltip = format_number(r[4]) }),
        })
    end
    if count > ENL_PAGE then rows[#rows + 1] = w_pager("ub_enl", page, pages) end
    local function summary(id, label, need, have, exact_need)
        local ok = have >= need
        return w_row(id, {
            w_label(id .. "_n", label),
            w_label(id .. "_r", "Need " .. short_number(need), { tooltip = exact_need or format_number(need) }),
            w_label(id .. "_a", "Have " .. short_number(have), { tooltip = format_number(have) }),
            w_label(id .. "_s", ok and "OK" or ("Short " .. short_number(need - have)), { color = ok and "green" or "red" }),
        })
    end
    rows[#rows + 1] = w_section("ub_enl_summary", "Material Summary", {
        summary("ub_enl_s_lum", "Luminance (bank)", need_lum, avail.lum, lum_units==0 and "0" or format_number(lum_units*100)..",000,000"),
        summary("ub_enl_s_tok", "Enlightenment Tokens", need_tokens, avail.tokens),
        summary("ub_enl_s_med", "Medallions (including craftable)", need_meds, avail.meds + math.min(craft_materials, math.max(0, avail.tokens - need_tokens))),
        w_row("ub_enl_have", {
            { id = "ub_enl_have_tokens", type = "number", text = "Tokens I have", value = avail.tokens, min = 0, max = 1000000, step = 1 },
            { id = "ub_enl_have_meds", type = "number", text = "Medallions", value = tonumber(data_get("enl").have_meds) or 0, min = 0, max = 1000000, step = 1 },
            { id = "ub_enl_have_parts", type = "number", text = "Parts", value = avail.parts, min = 0, max = 1000000, step = 1 },
        }),
        w_row("ub_enl_raw_materials", {
            { id = "ub_enl_have_trophies", type = "number", text = "VoD trophies", value = avail.trophies, min = 0, max = 1000000, step = 1 },
            { id = "ub_enl_have_powder", type = "number", text = "Yellow powders", value = avail.powder, min = 0, max = 1000000, step = 1 },
        }),
        w_text("ub_enl_status", (affordable >= count and count > 0) and ("Status: ready for all " .. count .. " levels")
            or ("Status: enough for " .. affordable .. " of " .. count .. " levels" .. (blocked_by and (" (short on " .. blocked_by .. ")") or "")),
            { color = (affordable >= count and count > 0) and "green" or "yellow" }),
    })
    return rows
end

enl.material_names={"Enlightenment Token","Medallion","Part of a Medallion","Void Trophy","VoD Trophy","Yellow Powder","Enlightened Coin","Weakly Enlightened Coin"}

function ilt_commands.enlighten_check(action,snapshot,requests)
    if not leaftide_active(snapshot.server) then chat_line("Enlightenment requires InfiniteLeaftide or ForceLeaftideFeatures") return end
    if action=="enable" or action=="disable" or action=="toggle" or action=="test" then
        local testing=action=="test"
        local setting=settings.by_name[testing and "enlightenment.testmode" or "enlightenment.autoenlightenenabled"]
        local value=action=="enable" or ((action=="toggle" or testing) and not settings_get(setting))
        settings_put(setting,value)
        chat_line((testing and "Enlightenment test mode " or "Auto-enlighten setting ")..(value and "enabled" or "disabled"))
        return
    end
    if action=="now" then
        if enl.attempt then chat_line("Enlightenment attempt already pending") return end
        local current=tonumber((snapshot.char_ints or {})["390"])
        if not current then chat_line("Character enlightenment level unavailable") return end
        enl.attempt={level=current,position=snapshot.position,due=(snapshot.time or 0)+2}
        return
    end
    if action=="reset" then
        enl.attempt=nil
        enl.check=nil
        enl.next_check=nil
        chat_line("Enlightenment check reset")
        return
    end
    if action~="status" and action~="check" then
        chat_line("Usage: /ub enlighten now | status | check | enable | disable | toggle | test | reset")
        return
    end
    local current=tonumber((snapshot.char_ints or {})["390"])
    if not current then chat_line("Character enlightenment level unavailable") return end
    if action=="status" then
        chat_line("Auto-enlighten setting: "..tostring(opt("Enlightenment.AutoEnlightenEnabled"))..
            ". Test mode: "..tostring(opt("Enlightenment.TestMode")))
    end
    enl.sequence=enl.sequence+1
    enl.check={id="ub_enl_check_"..enl.sequence,level=current+1,deadline=(snapshot.time or 0)+15}
    requests[#requests+1]={id=enl.check.id,service="inventory_counts",operation="count",
        names=enl.material_names}
end

function enl.attempt_tick(snapshot,lines)
    local attempt=enl.attempt
    if not attempt then return end
    local now=snapshot.time or 0
    local level=tonumber((snapshot.char_ints or {})["390"])
    if not leaftide_active(snapshot.server) then enl.attempt=nil return end
    if attempt.sent then
        local success,failure=false,nil
        for _,line in ipairs(lines) do
            local text=string.lower(line)
            if string.contains(text,"you have been enlightened") or string.contains(text,"enlightenment successful")
                or string.contains(text,"you have risen to a higher tier of enlightenment") then success=true
            elseif string.contains(text,"you must be outside") or string.contains(text,"you must not be moving")
                or string.contains(text,"you do not meet the requirements")
                or string.contains(text,"you must be level 275 plus 1 per previous enlightenment") then failure=line end
        end
        if success or (level and level>attempt.level) then
            if level and level>attempt.level then chat_line("Enlightenment confirmed at level "..level)
            else chat_line("Server confirmed enlightenment") end
            local calculator=data_get("enl")
            calculator.current,calculator.target=nil,nil
            data_changed()
            if opt("Enlightenment.AutoStopAfterSuccess") then
                settings_put(settings.by_name["enlightenment.autoenlightenenabled"],false)
            end
        elseif failure then chat_line("Enlightenment stopped: "..failure)
        elseif now-attempt.sent<60 then
            if not attempt.confirmed and not opt("Enlightenment.TestMode") and #ilt_commands.actions==0 then
                for _,dialog in ipairs(snapshot.enlightenment_dialogs or {}) do
                    local key=tostring(dialog.type).."/"..tostring(dialog.context)
                    local prompt=string.lower(dialog.prompt or "")
                    if not attempt.previous_dialogs[key] and
                        (string.contains(prompt,"to enlighten?") or string.contains(prompt,"to enlighten your character")
                        or string.contains(prompt,"to become enlightened") or string.contains(prompt,"confirm your enlightenment")) then
                        table.insert(ilt_commands.actions,{action="confirm_enlightenment",type=dialog.type,context=dialog.context,prompt=dialog.prompt})
                        attempt.confirmed=true
                        break
                    end
                end
            end
            return
        else chat_line("Enlightenment attempt timed out awaiting level change") end
        enl.attempt=nil
        return
    end
    if attempt.jumped and (snapshot.error or "")~="" then
        chat_line("Enlightenment preparation stopped: "..snapshot.error)
        enl.attempt=nil
        return
    end
    local pos=snapshot.position or {}
    local start=attempt.position or {}
    local cell=(pos.cell or 0)%65536
    local reason
    if level~=attempt.level or snapshot.is_portaling then reason="Character state changed"
    elseif opt("Enlightenment.RequireOutside") and (cell<1 or cell>64) then reason="Character must be outside"
    elseif opt("Enlightenment.RequireStationary") and (not pos.x or not pos.y or not pos.z or
        pos.cell~=start.cell or pos.x~=start.x or pos.y~=start.y or (pos.z~=start.z and (not attempt.jumped or now>=attempt.due))) then reason="Character must be stationary" end
    if reason then chat_line(reason) enl.attempt=nil return end
    if now<attempt.due then return end
    if opt("Enlightenment.TestMode") then
        chat_line("Test mode: would request enlightenment from level "..level)
        enl.attempt=nil
    elseif #game.sends==0 and now-game.last_send>=1.1 then
        local available=tonumber((snapshot.xp_training or {}).available) or xp_unassigned(snapshot)
        if attempt.xp_before then
            if available<attempt.xp_before then
                attempt.xp_spent=(attempt.xp_spent or 0)+1
                attempt.xp_index=1
            else
                attempt.xp_index=attempt.xp_index+1
            end
            attempt.xp_before=nil
        end
        local order={"sta","hea","man","str","end","coo","qui","foc","sel"}
        local index=attempt.xp_index or 1
        if not attempt.jumped and available>0 and order[index] and (attempt.xp_spent or 0)<100 then
            game_send("/attr "..order[index].." 1")
            attempt.xp_index=index
            attempt.xp_before=available
            attempt.due=now+1.1
            return
        end
        if not attempt.jumped then
            if #ilt_commands.actions>0 then return end
            table.insert(ilt_commands.actions,{action="command",text="/acueucm jump 361 false 10 standing"})
            attempt.jumped=true
            attempt.due=now+2
            return
        end
        game_send("/enl")
        attempt.previous_dialogs={}
        for _,dialog in ipairs(snapshot.enlightenment_dialogs or {}) do
            attempt.previous_dialogs[tostring(dialog.type).."/"..tostring(dialog.context)]=true
        end
        attempt.sent=now
        enl.cooldown=now+60
        chat_line("Requesting enlightenment from level "..level)
    elseif now-attempt.due>15 then
        chat_line("Enlightenment command timed out waiting to send")
        enl.attempt=nil
    end
end

local function enl_events(snapshot, requests, lines)
    local now=snapshot.time or 0
    local current=tonumber((snapshot.char_ints or {})["390"])
    local enabled=opt("Enlightenment.AutoEnlightenEnabled") and leaftide_active(snapshot.server)
    local eligible=enabled and current and (snapshot.level or 0)>=275+current
    local interval=math.max(1,opt("Enlightenment.CheckIntervalSeconds"))
    if not enabled then enl.next_check=nil end
    if enl.check and enl.check.automatic and (not eligible or current+1~=enl.check.level) then enl.check=nil end
    if enl.attempt and enl.attempt.automatic and not enl.attempt.sent and not eligible then enl.attempt=nil end
    if enabled then
        enl.next_check=enl.next_check or now+interval
        if now>=enl.next_check and not enl.attempt and not enl.check then
            enl.next_check=now+interval
            if eligible and now>=(enl.cooldown or 0) then
                ilt_commands.enlighten_check("check",snapshot,requests)
                enl.check.automatic=true
            end
        end
    end
    enl.attempt_tick(snapshot,lines)
    if enl.check and (snapshot.time or 0)>enl.check.deadline then
        enl.check=nil
        chat_line("Enlightenment inventory check timed out")
    end
    for _, e in ipairs(snapshot.events or {}) do
        local id = e.id or ""
        if e.type=="result" and enl.check and id==enl.check.id then
            local level=enl.check.level
            local automatic=enl.check.automatic
            enl.check=nil
            if e.ok and type(e.data)=="table" then
                local counts=e.data
                local tokens,meds,lum=enl_level_cost(level)
                local have=counts["Enlightenment Token"] or 0
                local parts=counts["Part of a Medallion"] or 0
                local full=math.max(0,(counts.Medallion or 0)-parts)
                local raw=math.min((counts["Void Trophy"] or 0)+(counts["VoD Trophy"] or 0),counts["Yellow Powder"] or 0)
                local craft=math.min(math.max(0,have-tokens),parts+raw)
                local balance=tonumber(data_get("bank").Luminance)
                if automatic then
                    if eligible and not enl.attempt and have>=tokens and full+craft>=meds and (lum==0 or (balance and balance>=lum)) then
                        enl.attempt={automatic=true,level=current,position=snapshot.position,due=now+2}
                    end
                else
                    chat_line(string.format("Enlightenment %d: tokens %d/%d, medallions %d/%d (%d craftable)",level,have,tokens,full,meds,craft))
                    chat_line("Bank luminance: "..(balance and format_number(balance) or "unknown").." / "..format_number(lum))
                    local missing={}
                    if have<tokens then missing[#missing+1]=(tokens-have).." enlightenment token(s)" end
                    if full+craft<meds then missing[#missing+1]=(meds-full-craft).." more medallion(s) after crafting" end
                    if balance and balance<lum then missing[#missing+1]=format_number(lum-balance).." luminance" end
                    if #missing>0 then
                        chat_line("Missing: "..table.concat(missing,", "))
                        local coins=math.max(0,(counts["Enlightened Coin"] or 0)-(counts["Weakly Enlightened Coin"] or 0))
                        if have<tokens and coins>=20 then
                            chat_line(string.format("%d Enlightened Coins can be converted into %d token(s)",coins,coins//20))
                        end
                    elseif lum==0 or balance then chat_line("Material requirements met") end
                    if lum>0 and not balance then chat_line("Refresh bank balances to finish the check") end
                end
            else chat_line("Enlightenment inventory unavailable") end
        elseif e.type == "change" and starts_with(id, "ub_enl_have_") then
            local v = tonumber(e.value)
            if v then
                enl.pending = nil
                data_get("enl")["have_" .. string.sub(id, 13)] = math.max(0, math.tointeger(math.floor(v + 0.5)) or 0)
                data_changed()
            end
        elseif e.type == "change" and (id == "ub_enl_cur" or id == "ub_enl_tgt") then
            local v = tonumber(e.value)
            if v then
                local d = data_get("enl")
                d[id == "ub_enl_cur" and "current" or "target"] = math.max(0, math.tointeger(math.floor(v + 0.5)) or 0)
                enl.page = 1
                data_changed()
            end
        elseif e.type == "click" and id == "ub_enl_refresh" then
            local d = data_get("enl")
            enl.sequence = enl.sequence + 1
            enl.pending = "ub_enl_inventory_" .. enl.sequence
            requests[#requests + 1] = { id = enl.pending, service = "inventory_counts", operation = "count",
                names = enl.material_names }
            d.current, d.target = nil, nil
            data_changed()
            bank_refresh()
        elseif e.type == "result" and id == enl.pending then
            enl.pending = nil
            if e.ok and type(e.data) == "table" then
                local d = data_get("enl")
                d.have_tokens = e.data["Enlightenment Token"]
                d.have_parts = e.data["Part of a Medallion"]
                d.have_meds = math.max(0, (e.data.Medallion or 0) - (d.have_parts or 0))
                d.have_trophies=(e.data["Void Trophy"] or 0)+(e.data["VoD Trophy"] or 0)
                d.have_powder=e.data["Yellow Powder"] or 0
                data_changed()
            else chat_line("Inventory refresh unavailable. You can enter your material counts in the calculator.") end
        elseif e.type == "click" then
            enl.page = w_pager_event(e, "ub_enl", enl.page)
        end
    end
end
