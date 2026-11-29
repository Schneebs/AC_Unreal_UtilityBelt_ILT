local objects = {
    { id = 4294967290, name = "Summit", player = true, distance = 9 },
    { id = 10, name = "River", player = true, distance = 0 },
    { id = 11, name = "River", player = false, distance = 1 },
    { id = 12, name = "River", player = true, distance = 12 },
    { id = 13, name = "River Stone", player = true, distance = 4 },
}
local function step(command, target, message, selected)
    return {
        restart = true,
        snapshot = { time = 1, player = 10, selected = selected or 11, objects = objects,
            events = { { type = "command", text = "/ub " .. command } } },
        check = function(out,t)
            if target then
                t.ok(out.action == "follow_player" and out.target == target, command)
            else
                t.ok(out.action ~= "follow_player", command .. " preserves the follow target")
                local found = false
                for _, r in ipairs(out.requests or {}) do
                    if r.text == message then found = true end
                end
                t.ok(found, command .. " explains the missing target")
            end
        end,
    }
end
return { name = "UCM follow commands", steps = {
    step("follow rIVer", 12),
    step("follow 12", 12),
    step("follow 4294967290", 4294967290),
    step("follow -6", 4294967290),
    step("follow 0xFFFFFFFA", 4294967290),
    step("follow 0xD", 13),
    step("followp C", 12),
    step("follow selected", 13, nil, 13),
    step("follow selected", nil, "Could not find player selected"),
    step("followp RIV", 13),
    step("follow river stone", 13),
    step("follow stone", nil, "Could not find player stone"),
    step("followp", nil, "Usage: /ub follow[p] <name>"),
} }
