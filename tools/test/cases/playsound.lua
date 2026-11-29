local request_id
return {
    name = "sound command",
    steps = {
        {
            snapshot = { time = 2, events = { { type = "command", text = "/ub playsound Raid Alert" } } },
            check = function(out, t)
                for _, r in ipairs(out.requests or {}) do
                    if r.service == "sound" then
                        request_id = r.id
                        t.ok(r.asset == "Raid Alert.wav" and r.source == "bundled", "preserves spaces and defaults to WAV")
                        t.ok(r.operation == "play" and r.volume == 0.5, "plays at retail default volume")
                    end
                end
                t.ok(request_id ~= nil, "host receives playback request")
            end,
        },
        {
            snapshot = { time = 4, events = { { type = "result", id = "ub_sound_1", ok = false, error = "Missing WAV" } } },
            check = function(out, t)
                local found = false
                for _, r in ipairs(out.requests or {}) do
                    if r.text == "PlaySound: Missing WAV" then found = true end
                end
                t.ok(found, "host playback errors reach local chat")
            end,
        },
    },
}
