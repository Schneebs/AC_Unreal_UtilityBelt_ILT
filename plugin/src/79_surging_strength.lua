do
local surge={}
ilt_commands.surge=surge
local state
function surge.reset()
    state={status="Ready",attempts=0,last=-math.huge}
end
surge.reset()
local function enabled() return opt("SurgingStrength.Enabled") end
local function ember(s)
    for _,item in ipairs(s.inventory or {}) do
        local name=string.lower(item.name or "")
        if item.id and item.id~=0 and not item.pending_removal and string.findplain(name,"empowered")
            and string.findplain(name,"volcanic") and string.findplain(name,"ember") then return item end
    end
end
local function observed(s)
    for _,effect in ipairs(s.character_enchantments or {}) do
        if not effect.cooldown and string.lower(effect.name or "")=="surging strength" and effect.remaining~=0 then return true,effect.remaining end
    end
    return false
end
local function put(name,value)
    settings_put(settings.by_name["surgingstrength."..name],value)
end
local function confirmed(now)
    state.pending,state.retry,state.attempts=nil,nil,0
    state.active,state.status,state.last=true,"Surging Strength is active",now
end
function surge.command(args,s)
    if not leaftide_active(s.server) then chat_line("Surging Strength requires InfiniteLeaftide or ForceLeaftideFeatures.") return end
    local cmd=string.lower(split_words(args)[1] or "help")
    if cmd=="now" then
        if state.pending then chat_line("Waiting for the previous ember use.") else state.manual=true end
    elseif cmd=="reset" then surge.reset();chat_line("Surging Strength state reset.")
    elseif cmd=="stayactive" then
        put("stayactive",not opt("SurgingStrength.StayActive"))
        chat_line("Stay Active "..(opt("SurgingStrength.StayActive") and "enabled." or "disabled."))
    elseif cmd=="status" then
        chat_line(string.format("Surging Strength: %s. Automatic use %s; Stay Active %s; cooldown %ds; minimum interval %ds; ember %s.",
            state.status,enabled() and "enabled" or "disabled",opt("SurgingStrength.StayActive") and "on" or "off",
            opt("SurgingStrength.UseCooldownSeconds"),opt("SurgingStrength.MinUseTimeSeconds"),ember(s) and "available" or "missing"))
    else chat_line("Usage: /ub surgingstrength now|status|reset|stayactive|help") end
end
function surge.tick(s,lines,now,out)
    if not leaftide_active(s.server) or not s.player or s.player==0 then state.manual=nil return end
    for _,e in ipairs(s.events or {}) do
        if e.type=="click" and e.id=="ub_surge_now" then surge.command("now",s)
        elseif e.type=="change" and e.id=="ub_surge_cooldown" then
            local seconds=math.tointeger(tonumber(e.value))
            if seconds then put("usecooldownseconds",math.max(5,seconds)) end
        end
    end
    local active,remaining=observed(s)
    if active and (not state.seen or state.pending and remaining and state.remaining and remaining>state.remaining+1) then confirmed(now)
    elseif not active and state.seen then state.active=false;state.status="Surging Strength expired" end
    state.seen,state.remaining=active,remaining
    for _,line in ipairs(lines) do
        local text=string.lower(line)
        if string.findplain(text,"surging strength") then
            if string.findplain(text,"you cast") and string.findplain(text,"on yourself") then confirmed(now)
            elseif string.findplain(text,"has expired") then state.active=false;state.status="Surging Strength expired" end
        end
    end
    local manual=state.manual
    state.manual=nil
    if state.pending then
        if now<state.pending.until_time then return end
        local automatic=state.pending.automatic
        state.pending=nil
        if automatic and enabled() and state.attempts<3 then
            state.retry=now+2;state.status="Waiting to retry ember use"
        else
            state.attempts=0;state.retry=nil;state.status="Ember use unconfirmed"
            state.pause=now+math.max(1,opt("SurgingStrength.UseCooldownSeconds"))
        end
    end
    if not enabled() then state.retry=nil;state.attempts=0 end
    if not manual then
        if not enabled() or state.active or active then return end
        if state.retry then
            if now<state.retry then return end
        else
            local delay=opt("SurgingStrength.StayActive") and opt("SurgingStrength.MinUseTimeSeconds") or opt("SurgingStrength.UseCooldownSeconds")
            if now<state.last+math.max(1,delay) or now<(state.pause or 0) then return end
        end
    end
    if s.is_portaling or s.inventory_busy~=false or s.cast_busy or (s.inventory_busy_state or 0)~=0
        or out.action or ilt_commands.inventory_action or #ilt_commands.actions>0 then
        if manual then chat_line("Character is busy. Use /ub surgingstrength now when ready.") end
        return
    end
    local item=ember(s)
    if not item then
        state.retry=nil;state.attempts=0;state.status="No Empowered Volcanic Ember found"
        if manual then chat_line(state.status) end
        return
    end
    state.retry=nil;state.attempts=state.attempts+1;state.last=now
    state.pending={until_time=now+5,automatic=not manual}
    state.status="Waiting for Surging Strength (attempt "..state.attempts..")"
    ilt_commands.queue_inventory({action="use_item",item=item.id})
    if manual then chat_line(state.status) end
end
function surge.page()
    return {
        w_row("ub_surge_options",{w_setting_check("SurgingStrength.Enabled","Automatic use"),w_setting_check("SurgingStrength.StayActive","Stay active")}),
        w_row("ub_surge_actions",{w_button("ub_surge_now","Use ember"),{id="ub_surge_cooldown",type="number",text="Cooldown (seconds)",value=opt("SurgingStrength.UseCooldownSeconds"),min=5,step=1}}),
        w_text("ub_surge_status",state.status)
    }
end
end


