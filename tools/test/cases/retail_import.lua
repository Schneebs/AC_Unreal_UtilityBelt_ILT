-- Retail import walks index -> character list -> settings, then saves the settings
-- in state and remembers the match. Results are fed back with the request ids.
local clock = 1
local function request_of(out)
    return out and out.requests and out.requests[1]
end

local function reply(prev, data, ok)
    local r = request_of(prev)
    clock = clock + 1
    return {
        time = clock, unix_time = 1790000000, server = "Infinite Leaftide", character_name = "Schneebly",
        state = {}, health = 100, max_health = 100,
        events = { { type = "result", id = r and r.id, ok = ok ~= false, data = data } },
    }
end

return {
    name = "retail import",
    steps = {
        {
            snapshot = { time = 1, server = "Infinite Leaftide", character_name = "Schneebly", state = {} },
            check = function(out, t)
                local r = request_of(out)
                t.ok(r ~= nil, "first step requests the index")
                t.ok(r and r.service == "profiles" and r.operation == "read", "uses profiles read")
                t.ok(r and r.group == "r_index" and r.name == "index" and r.field == "ub_index", "reads r_index/index field ub_index")
            end,
        },
        {
            snapshot = function(prev)
                return reply(prev, { worlds = { { name = "Coldeve", group = "r_Coldeve" }, { name = "InfiniteLeaftide", group = "r_InfiniteLeaftide" } } })
            end,
            check = function(out, t)
                local r = request_of(out)
                t.ok(r and r.group == "r_InfiniteLeaftide", "server name matches the world ignoring spaces and case")
                t.ok(r and r.name == "_index" and r.field == "ub_characters", "then reads the character list")
            end,
        },
        {
            snapshot = function(prev)
                return reply(prev, { ["Schneebly"] = "Schneebly", ["++CletusClone"] = "__CletusClone-abc123" })
            end,
            check = function(out, t)
                local r = request_of(out)
                t.ok(r and r.name == "Schneebly" and r.field == "ub_settings", "then reads this character's settings")
            end,
        },
        {
            snapshot = function(prev)
                return reply(prev, { Plugin = { Debug = true }, Looter = { Enabled = false }, Huge = string.rep("x", 5000) })
            end,
            check = function(out, t)
                local s = out.state and out.state.ub_settings or {}
                t.ok(out.profile_patch == nil, "no longer patches the profile")
                t.ok(s.Plugin and s.Plugin.Debug == true, "saves ordinary settings in state")
                t.ok(s.Huge == nil, "drops strings over 4 KiB")
                t.ok(out.state and out.state.ub_retail and out.state.ub_retail.file == "Schneebly", "remembers the match in state")
                t.ok(out.status and string.find(out.status, "applied", 1, true) ~= nil, "status reports success")
            end,
        },
        {
            snapshot = function(prev)
                return reply(prev, { ["transactions.json"] = { { Timestamp = "2026-10-01T10:00:00", Type = "Sent", Amount = 731, Currency = "Pyreals", OtherPlayer = "Bob" } }, ["bankbalances.json"] = { Pyreals = 100, Luminance = 9876543210, LegendaryKeys = 0, MythicalKeys = 3, EnlightenedCoins = 4, WeaklyEnlightenedCoins = 5, LastUpdated = "2026-11-01T08:00:00" }, ["itemconversions.json"] = {
                    { ItemName = "Test Jar", ItemsPerConversion = 3, CoinsPerConversion = 2 },
                } })
            end,
            check = function(out, t)
                local tx = out.state.ub_data.tx[1]
                t.ok(tx.a == 731 and tx.k == "Sent" and tx.p == "Bob" and tx.retail_date == "2026-10-01T10:00:00", "imports the retail transaction into the Unreal log")
                local bank = out.state.ub_data.bank
                t.ok(bank.Luminance == 9876543210 and bank.LegendaryKeys == 0 and bank.retail_updated == "2026-11-01T08:00:00", "restores retail bank balances and timestamp")
                local rates = out.state.ub_data.tracking.rates
                t.ok(rates["test jar"].coins == 2 and rates["test jar"].items == 3, "imports retail character conversion rates")
                t.ok(rates["ancient pyreal"] == nil, "retail conversion list replaces default rates")
                t.ok(request_of(out).field=="ub_aliases","requests retail alias section")
            end,
        },
        {
            snapshot=function(prev)
                return reply(prev,{Aliases={DefinedAliases={{Alias="^test$",Eat=true,Action={Type=2,Command="/say test"}}}}})
            end,
            check=function(out,t)
                local rows=out.state.ub_data.alias_profiles["[character]"]
                t.ok(rows[1].Action.Command=="/say test","imports nested retail alias action")
                t.ok(request_of(out).field=="ub_events","requests retail event handlers")
            end,
        },
        {
            snapshot=function(prev)
                return reply(prev,{GameEvents={GameEventHandlers={["$values"]={{GameEventType=3,Action={Type=0,Expression="$d=$gevt_droppeditems"}}}}}})
            end,
            check=function(out,t)
                local rows=out.state.ub_data.event_profiles["[character]"]
                t.ok(rows[1].GameEventType==3 and rows[1].Action.Expression=="$d=$gevt_droppeditems","imports typed retail event handler")
            end,
        },
    },
}
