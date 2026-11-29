local function notice(out, text)
    for _, request in ipairs(out.requests or {}) do
        if request.service == "notice" and request.text == text then return true end
    end
end

return {
    name = "retail profile counter",
    lootmatch = function(rule, item) return rule.name == item.name end,
    steps = {
        {
            snapshot = {time=2, events={{type="command", text="/ub count My Loot.UTL"}}},
            check = function(out, t)
                local found = false
                for _, r in ipairs(out.requests or {}) do
                    if r.service == "import" and r.operation == "convert" and r.source == "itemgiver" and r.name == "My Loot.UTL" then found = true end
                end
                t.ok(found, "shorthand preserves the full mixed-case profile name")
            end,
        },
        {
            snapshot = {time=3, events={{type="command", text="/ub count player 20"}}},
            check = function(out, t)
                t.ok(notice(out, "Counter already running."), "overlapping count reports the active scan")
            end,
        },
        {
            snapshot = {time=4, events={{type="result", id="ub_count_profile_1", ok=true,
                data={loot_rules={{action="skip", name="Stone"}, {action="keep", name="Stone"},
                    {action="keep", name="Taper", keep_up_to=2}}}}},
                inventory={{id=1,name="Taper",count=7,max_stack=100}, {id=2,name="Stone"},
                    {id=3,name="Taper",equipped=true}}},
            check = function(out, t)
                t.ok(notice(out, "Item Count: Taper - 7"), "counts all owned units matching KeepUpTo")
                t.ok(notice(out, "Total Item Count: 7"), "first decision wins and equipped items are excluded")
            end,
        },
        {snapshot = {time=6, events={{type="command", text="/ub count profile Partial.utl"}}},
            check = function(out,t)
                local requested = false
                for _,r in ipairs(out.requests or {}) do if r.service=="import" and r.name=="Partial.utl" then requested=true end end
                t.ok(requested,"requests the second profile")
            end},
        {
            snapshot = {time=7, inventory={}, events={{type="result", id="ub_count_profile_2", ok=true,
                issues={"unsupported rule"}, data={loot_rules={}}}}},
            check = function(out, t)
                t.ok(notice(out, "Counter could not convert the full profile: unsupported rule"), "reports incomplete conversion")
                t.ok(not notice(out, "Total Item Count: 0"), "partial rules cannot produce a misleading total")
            end,
        },
    },
}
