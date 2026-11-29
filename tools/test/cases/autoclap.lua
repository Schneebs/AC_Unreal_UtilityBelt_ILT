local function step(time, expected, reply, busy)
    return {
        snapshot = {
            time = time, server = "InfiniteLeaftide", character_name = "Tester",
            state = { ub_settings = { Leaftide = { AutoClapEnabled = true, CheckClapIntervalMs = 300000 } } },
            inventory_busy = busy, inventory = {
                { name = "Blue Aetheria Chunk" }, { name = "Ancient Falatacot Trinket" },
            },
            chat_events = reply and { { sender_type = "server", text = reply } } or {},
        },
        check = function(out, t)
            local count = 0
            for _, request in ipairs((out or {}).requests or {}) do
                if request.service == "chat" and request.operation == "send" and request.text == "@clap all" then
                    count = count + 1
                end
            end
            t.ok(count == expected, "clap sends at time " .. time .. ": expected " .. expected .. ", got " .. count)
        end,
    }
end

return {
    name = "Auto-Clap timer and server replies",
    steps = {
        step(1, 0), step(5, 0), step(500, 0, nil, true), step(502, 1),
        step(504, 0, "The items refuse to combine."), step(510, 0), step(515, 1),
        step(517, 0, "Deposited Weakly Enlightened Coins"), step(550, 0),
        step(1000, 1), step(1012, 0), step(1030, 0),
    },
}
