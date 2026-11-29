-- Entry point: the client calls this at most twice per second (companion mode)
-- with a fresh snapshot and the active profile. Return nil or one output table.

-- Every service request goes through one outbox: the client allows four requests
-- per callback and rejects a whole batch sent within half a second of the last one.
local SERVICE_INTERVAL = 0.6
local outbox = { items = {}, last = -1000 }

ilt_commands.professor.purge=function(requests)
    for _,items in ipairs({outbox.items,requests}) do
        for i=#items,1,-1 do
            local op=items[i].operation
            if op=="professor_tell" or op=="professor_confirm" then table.remove(items,i) end
        end
    end
end
local function outbox_flush(now)
    if #outbox.items == 0 or now - outbox.last < SERVICE_INTERVAL then return nil end
    local batch = {}
    while #outbox.items > 0 and #batch < 4 do batch[#batch + 1] = table.remove(outbox.items, 1) end
    outbox.last = now
    return batch
end

settings.retail_filters = {
    { "AttackOnYou.YouEvaded", "^You evaded .+!$" },
    { "AttackOnYou.YouResistSpell", "^You resist.*$" },
    { "Misc.BurnedComps", "^The spell consumed the following components:.*$" },
    { "YouCast.SpellFizzle", "^Your spell fizzled.$" },
    { "AttackOnYou.PeriodicDamage", [=[^You receive (\d+) points of periodic.*damage.*$]=] },
    { "AttackOnYou.FailsToAffectYou", [=[^.* fails to affect you.*$]=] },
    { "AttackOnTarget.YourSpellResisted", [=[^.* resists your spell.*$]=] },
    { "AttackOnTarget.MissileAttackMissed", [=[^Your missile attack hit the environment\.$]=] },
    { "Misc.DirtyFighting", [=[^Dirty Fighting! .* delivers a .* to (.*)\!$]=] },
    { "Misc.AetheriaSurge", [=[^Aetheria surges on.*$]=] },
    { "Misc.SpellExpired", [=[.* has expired\.$]=] },
    { "Misc.Cloak", [=[^The cloak of.*$]=] },
    { "Misc.Salvage", [=[^You obtain \d+ .* using your knowledge of Salvaging\.$]=] },
    { "Misc.BankedLuminance", [=[^You've banked \d+,?\d* Luminance\.$]=] },
    { "YouCast.YouFailToAffect", [=[^You failed to affect.*$]=] },
    { "YouCast.YouCast", [=[^You cast(?! .* for \d+ points? (with|of) .*[.!]$)(?! .* on yourself and lose \d+ points of .* and also gain \d+ points of .*$)(?! .* and restore \d+ points of your .*.$).*$]=] },
    { "YouCast.GiveAndTake", [=[^You cast (.*) on yourself and lose (\d+) points of (.*) and also gain (\d+) points of (.*)$]=] },
    { "YouCast.HealSelf", [=[^You cast (.*) and restore (\d+) points of your (.*).$]=] },
    { "Recharge.HealKit", [=[^You heal yourself for (\d+) Health points. Your (.*) has \d+ uses left.$]=] },
    { "Recharge.PeriodicHealing", [=[You receive (\d+) points of periodic healing.$]=] },
    { "Recharge.Consumable", [=[The (.*) restores (\d+) points of your (.*).$]=] },
    { "AttackOnYou.DamageSpellOnYou", [=[^(?!You ).* you for \d+ points with .*\.$]=] },
    { "AttackOnYou.DamageMeleeOnYou", [=[^(?!You ).* your .* for \d+ points? of ?.* damage!.*$]=] },
    { "AttackOnTarget.DamageOnTarget", [=[^((Sneak Attack!|Recklessness!|Critical [Hh]it!|\s)+)?You (hit|mangle|slash|cut|scratch|gore|impale|stab|nick|crush|smash|bash|graze) [\S\s]+? for \d+ points? (with|of) .*[.!]$]=], "damage_on_target_1" },
    { "AttackOnTarget.DamageOnTarget", [=[^((Sneak Attack!|Recklessness!|Critical [Hh]it!|\s)+)?You (incinerate|burn|scorch|singe|freeze|frost|chill|numb|dissolve|corrode|sear|blister|blast) [\S\s]+? for \d+ points? (with|of) .*[.!]$]=], "damage_on_target_2" },
    { "AttackOnTarget.DamageOnTarget", [=[^((Sneak Attack!|Recklessness!|Critical [Hh]it!|\s)+)?You (jolt|shock|spark|eradicate|wither|twist|scar|deplete|siphon|exhaust|drain) [\S\s]+? for \d+ points? (with|of) .*[.!]$]=], "damage_on_target_3" },
}
-- Retail checks buff words first, then debuffs, then damage. A later match wins.
settings.self_spell_words = {
    { "YouCast.SelfBuffs", "^(?!.*(Cruath|Equin|Yanoi|Volae|Jevak|Zojak|Tugak|Slavu|Feazh|Quavosh)).*(Malar|Helkas|Boquar|Puish)" },
    { "YouCast.Debuffs", "^(?!.*(Volae|Jevak|Zojak|Tugak|Slavu|Feazh|Quavosh)).*(Cruath|Equin|Yanoi)" },
    { "YouCast.YouCastDamageSpell", "(Volae|Jevak|Zojak|Tugak|Slavu|Feazh|Quavosh)" },
}
settings.tell_filters = {
    { id = "Message.NpcTells", sender_type = "npc", chat_type = 3, window = -1 },
    { id = "Message.VendorTells", sender_type = "vendor", chat_type = 3, window = -1 },
}
settings.last_filter_key = ""
local last_character, last_server
local UI_REFRESH = 5          -- seconds; also rebuilt at once after any input or reply
local ui_built_at = -1000

return function(snapshot, profile)
    ilt_commands.pet_damage_overrides=profile and profile.combat_pet_overrides
    local now = snapshot.time or 0
    local state = snapshot.state or {}
    game.now, game.unix, game.character = now, snapshot.unix_time or game.unix, snapshot.character_name

    -- A different character in the same session starts over.
    if snapshot.character_name ~= last_character or snapshot.server ~= last_server then
        ilt_commands.autosalvage.job,ilt_commands.autosalvage.plan=nil,nil
        ilt_commands.professor.cancel()
        ilt_commands.equipment.job=nil
        ilt_commands.iteminfo.reset()
        ilt_commands.assessor_reset()
        ilt_commands.test_assessor_reset()
        ilt_commands.pets_reset()
        settings.aliases.reset()
        ilt_commands.last_plates,ilt_commands.tag_assessments=nil,nil
        settings.gameevents.reset()
        settings.chatlog.reset()
        ilt_commands.actions = {}
        ilt_commands.clap_due, ilt_commands.clap_wait, ilt_commands.clap_last = nil, nil, nil
        ilt_commands.chunk_pending, ilt_commands.chunk_next, ilt_commands.chunk_skipped = nil, nil, {}
        ilt_commands.chunk_scan, ilt_commands.chunk_cursor, ilt_commands.chunk_review = nil, nil, nil
        ilt_commands.ilt_imbue,ilt_commands.ilt_damage=nil,nil
        ilt_commands.autovendor.seen,ilt_commands.autovendor.job,ilt_commands.autovendor.plan=nil,nil,nil
        ilt_commands.accept_sent,ilt_commands.accept_check,ilt_commands.accept_edits=nil,nil,nil
        ilt_commands.trade_seen,ilt_commands.trade_job=nil,nil
        ilt_commands.dispel.reset()
        ilt_commands.give_job=nil
        ilt_commands.packsorter.reset_editor()
        ilt_commands.packsorter.job=nil
        ilt_commands.unstack, ilt_commands.cram = nil, nil
        ilt_commands.bulk_scan, ilt_commands.bulk_review = nil, nil
        ilt_commands.tink_pending, ilt_commands.damage_preview, ilt_commands.tink_attempt = nil, nil, nil
        ilt_commands.profile_scan = nil
        ilt_commands.portal_request, ilt_commands.vendor_open = nil, nil
        ilt_commands.network.reset_broadcasts()
        last_character, last_server = snapshot.character_name, snapshot.server
        game.sends, outbox.items, chat.queue, chat.pending = {}, {}, {}, {}
        bank.trace={}
        bank.getting, bank.confirm, bank.tx_clear_armed = false, false, false
        bank.amount, bank.target, bank.transfer_status, bank.status = "", "", "Ready to transfer", ""
        bank.export_id, bank.export_status = nil, nil
        qb.visible, qb.export_id = nil, nil
        qb.getting, qb.status = false, "Press Refresh to read /qb list"
        augs.getting, augs.status = false, ""
        quests.identify_queue, quests.next_identify, quests.identify_sent = {}, 0, false
        quests.variables, quests.delayed = {}, {}
        quests.refresh = nil
        quests.last_request, quests.status = nil, "Press Refresh to read /myquests"
        ui_built_at = -1000
        settings.loaded, settings.values, settings.charstate, settings.data, settings.dirty = false, {}, {}, {}, false
        retail.phase, retail.pending = "start", nil
        quests.flags, quests.count, quests.auto_done, quests.login_time = {}, 0, false, nil
        quests.refresh,quests.bridge_refreshing,quests.bridge_rows=nil,nil,{{op="clear"}}
        xp.quoted_at, xp.waiting, xp.auto_next, xp.getting_until, xp.status = {}, nil, 0, 0, ""
        enl.pending,enl.check,enl.attempt = nil,nil,nil
        enl.next_check,enl.cooldown=nil,nil
        xp.meter = nil
        tracking_reset()
        ilt_commands.surge.reset()
        ilt_commands.gearbaseline.reset()
        qb.flags, qb.names, qb.login_at, qb.login_done, qb.retries = {}, {}, nil, false, 0
    end
    if quests.identify_sent then
        local err = snapshot.error or ""
        if string.sub(err, 1, 19) == "Identify rate limit" then
            quests.next_identify = now + 1
        else
            local id = table.remove(quests.identify_queue, 1)
            if err ~= "" then chat_line("Client reported after appraisal " .. id .. ": " .. err) end
        end
        quests.identify_sent = false
    end
    local counters = snapshot.xp_meter
    if counters then
        local meter = xp.meter
        if not meter or counters.xp < meter.last_xp or counters.lum < meter.last_lum then
            meter = { started = now, base_xp = counters.xp, base_lum = counters.lum }
            xp.meter = meter
        end
        meter.last_xp, meter.last_lum = counters.xp, counters.lum
    end
    settings_load(state)
    ilt_commands.tracking_login(snapshot)
    settings.route_visible=snapshot.ucm_route_preview
    settings.route_request=nil
    settings.arrow_visible=snapshot.waypoint_arrow_visible
    settings.arrow_request=nil
    local target=snapshot.waypoint_target
    settings.arrow_target=target and {ns=target.ns,ew=target.ew}
    settings.send_arrow_target=false

    settings.xp_meter_enabled(opt("XPMeter.Enabled"))

    -- Player input: commands, then each page's controls.
    local wants_import, requests = false, {}
    ilt_commands.meta_ui.begin(snapshot,requests)
    ilt_commands.gvars.tick(snapshot,requests)
    for _, e in ipairs(snapshot.events or {}) do
        if e.type == "click" and e.id == "ub_retail_import" then wants_import = true end
        if e.type == "alias" then settings.aliases.run(e,snapshot,requests) end
        if e.type=="client_message" then ilt_commands.network.receive(e,snapshot,requests) end
        if e.type == "command" then ub_command(e.text, requests, snapshot) end
    end
    quests.run_delayed(snapshot, requests)
    ui_events(snapshot)
    w_setting_events(snapshot)
    bank_events(snapshot, requests)
    xp_events(snapshot)
    augs_events(snapshot)
    local lines = game_server_lines(snapshot)
    enl_events(snapshot, requests, lines)
    quests_events(snapshot)
    window_events(snapshot,requests)
    settings.gameevents.tick(snapshot,requests)
    settings.chatlog.events(snapshot)
    ilt_commands.gvars.flush(now,requests)

    -- Server replies.
    qb_login_tick(snapshot)
    local balances = bank_chat(lines)
    tracking_tick(snapshot, lines, balances)
    ilt_commands.tracking_save(snapshot)
    xp_chat(lines)
    augs_chat(lines)
    quests_chat(lines, snapshot)
    xp_auto_tick(snapshot)

    ilt_commands.bulk_appraise_tick(snapshot, now)
    ilt_commands.check_tink_result(snapshot, now, lines)
    ilt_commands.ilt_imbue_tick(snapshot)
    local pending_tink = ilt_commands.tink_pending
    if pending_tink then
        local item = snapshot.selection
        if not item or item.id ~= pending_tink.id then
            ilt_commands.tink_pending = nil
        elseif item.identified then
            ilt_commands.tink_selected(snapshot, pending_tink.action)
        elseif now >= pending_tink.deadline then
            ilt_commands.tink_pending = nil
            chat_line("AutoTinker appraisal timed out")
        end
    end
    for _,event in ipairs(snapshot.events or {}) do
        if event.type=="result" and string.sub(tostring(event.id),1,13)=="ub_translate_" then
            chat_line(event.ok and ("Translated "..tostring(event.records).." records to "..tostring(event.file)) or ("Route translation failed: "..tostring(event.error)))
        end
    end
    ilt_commands.dispel.tick(snapshot)
    ilt_commands.professor.tick(snapshot,now,requests)
    ilt_commands.equipment.tick(snapshot)
    ilt_commands.spell_manager.tick(snapshot,requests)
    ilt_commands.loot_editor_results(snapshot)
    ilt_commands.iteminfo.tick(snapshot)
    ilt_commands.packsorter.tick(snapshot,requests)
    ilt_commands.cram_tick(snapshot)
    ilt_commands.unstack_tick(snapshot)
    ilt_commands.give_tick(snapshot)
    ilt_commands.trade_tick(snapshot,requests)
    ilt_commands.trade_accept_tick(snapshot,requests)
    ilt_commands.profile_count_tick(snapshot)
    ilt_commands.xp_preview_tick(snapshot)
    ilt_commands.vendor_tick(snapshot)
    ilt_commands.autosalvage.tick(snapshot,requests)
    ilt_commands.autovendor.tick(snapshot,requests)
    ilt_commands.portal_tick(snapshot)
    ilt_commands.pets_tick(snapshot,now,lines,requests)
    local out = retail_tick(snapshot, wants_import)
    ilt_commands.mini.tick(snapshot,out)
    ilt_commands.surge.tick(snapshot,lines,now,out)
    ilt_commands.gearbaseline.tick(snapshot,requests)
    quests.publish_tracker(out)
    ilt_commands.network.publish(snapshot,out)
    ilt_commands.network.send_due(snapshot,out)
    settings.aliases.publish(snapshot,out,requests)
    settings.chatlog.tick(snapshot,out,requests)
    if #ilt_commands.actions > 0 then
        local action = table.remove(ilt_commands.actions, 1)
        if action == ilt_commands.inventory_action then ilt_commands.inventory_action = nil end
        for key, value in pairs(action) do out[key] = value end
    elseif quests.identify_queue and #quests.identify_queue > 0 and now >= quests.next_identify then
        out.action, out.target = "identify", quests.identify_queue[1]
        quests.identify_sent = true
        quests.next_identify = now + 1
    end
    ilt_commands.test_assessor_tick(snapshot)
    ilt_commands.assessor_tick(snapshot,out,now)
    for _, r in ipairs(out.requests or {}) do requests[#requests + 1] = r end
    ilt_commands.clap_tick(snapshot, lines, #requests == 0 and #outbox.items == 0 and #game.sends == 0
        and now - game.last_send >= SEND_INTERVAL and now - outbox.last >= SERVICE_INTERVAL)
    ilt_commands.chunk_tick(snapshot, out, lines, requests)
    if settings.send_arrow_target then
        local ns,ew=settings.arrow_target.ns or 0,settings.arrow_target.ew or 0
        local coords=string.format("%.6f%s, %.6f%s",math.abs(ns),ns<0 and "S" or "N",math.abs(ew),ew<0 and "W" or "E")
        requests[#requests+1]={id="ub_arrow_settings",service="waypoint",operation="set",coordinates=coords}
    end
    if settings.route_request~=nil then
        requests[#requests+1]={id="ub_route_preview",service="route",operation="set_preview_visible",visible=settings.route_request}
    end
    if settings.arrow_request~=nil then
        requests[#requests+1]={id="ub_waypoint_visibility",service="waypoint",operation="set_arrow_visible",visible=settings.arrow_request}
    end
    if snapshot.login_request then requests[#requests+1]=snapshot.login_request end
    local send = game_send_tick(now)
    if send then requests[#requests + 1] = send end
    for _, r in ipairs(requests) do outbox.items[#outbox.items + 1] = r end
    for _, r in ipairs(chat_tick(snapshot, 4 - #outbox.items)) do outbox.items[#outbox.items + 1] = r end
    out.requests = outbox_flush(now)

    local filters, ids = {}, {}
    if opt("ChatFilter.Enabled") then
        for _, rule in ipairs(settings.retail_filters) do
            if opt("ChatFilter." .. rule[1]) then
                filters[#filters + 1] = { id = rule[3] or rule[1], pattern = rule[2], sender_type = "server", case_sensitive = true, window = -1 }
                ids[#ids + 1] = rule[1]
            end
        end
        if snapshot.character_name and snapshot.character_name ~= "" then
            for _, rule in ipairs(settings.self_spell_words) do
                if opt("ChatFilter." .. rule[1]) then
                    filters[#filters + 1] = { id = rule[1], pattern = rule[2], sender = snapshot.character_name, chat_type = 17, case_sensitive = true, window = -1 }
                    ids[#ids + 1] = rule[1] .. snapshot.character_name
                end
            end
        end
        for _, rule in ipairs(settings.tell_filters) do
            if opt("ChatFilter." .. rule.id) then
                filters[#filters + 1] = rule
                ids[#ids + 1] = rule.id
            end
        end
    end
    local filter_key = table.concat(ids, ",")
    local changed_filters = filter_key ~= settings.last_filter_key
    if quests.refresh then
        if changed_filters or not quests.filter_until or now >= quests.filter_until - 5 then
            filters[#filters + 1] = {
                id = "quest_dump", contains = " solves (", sender_type = "server",
                chat_type = 0, window = 0, seconds = 20
            }
            quests.filter_until = now + 20
            out.chat_filters = filters
        end
    elseif changed_filters or quests.filter_until then
        out.chat_filters = filters
        quests.filter_until = nil
    end
    settings.last_filter_key = filter_key

    local saved = settings_state(out.state or state)
    if saved then out.state = saved end

    if (snapshot.capabilities or {}).route_style then
        if opt("VisualNav.Enabled") then
            out.route_style={
                active=true, lines=opt("VisualNav.Display.Lines.Enabled"), line_color=opt("VisualNav.Display.Lines.Color"),
                current=opt("VisualNav.Display.CurrentWaypoint.Enabled"), current_color=opt("VisualNav.Display.CurrentWaypoint.Color"),
                scale_current=opt("VisualNav.ScaleCurrentWaypoint"), offset_m=math.max(-100,math.min(100,opt("VisualNav.LineOffset")))
            }
        else out.route_style={active=false} end
    end
    ilt_commands.nametags(snapshot,out)
    local meter = xp.meter
    local hud_text = ""
    if meter and snapshot.xp_meter and opt("XPMeter.Enabled") then
        hud_text = xp.meter_text(snapshot, now - meter.started, meter.last_xp - meter.base_xp, meter.last_lum - meter.base_lum)
    end
    if opt("DerethTime.Enabled") and type(snapshot.portal_year_ticks)=="number" then
        local _,_,_,daylight,minutes=quests.calendar(snapshot.portal_year_ticks)
        local phase=daylight and "Day" or "Night"
        if opt("DerethTime.ShowLabel") then
            phase=phase.." ("..minutes.."m until "..(daylight and "night" or "day")..")"
        end
        hud_text=hud_text=="" and phase or hud_text.." | "..phase
    end
    if hud_text ~= xp.last_hud_text then
        out.hud_text, xp.last_hud_text = hud_text, hud_text
    end
    out.status = "UtilityBelt " .. UB_VERSION .. " - " .. retail.status
    -- Rebuilding and sending ~150 controls costs real frame time, so only do it when
    -- something changed (input, replies, saved data) or every few seconds for timers.
    local changed = #(snapshot.events or {}) > 0 or #lines > 0 or saved ~= nil or out.requests ~= nil
    if changed or now - ui_built_at >= UI_REFRESH then
        out.ui = window_build(snapshot)
        ui_built_at = now
    end
    if snapshot.retail_motion_changed then out.retail_motion=snapshot.retail_motion.wanted end
    return out
end
