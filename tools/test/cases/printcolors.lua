local seen, retry_id, attempts = {}, nil, 0
local steps = {}
for tick = 1, 14 do
    steps[#steps + 1] = {
        snapshot = function()
            local events = {}
            if tick == 1 then events = { { type = "command", text = "/ub printcolors" } }
            elseif tick == 2 then events = { { type = "result", id = retry_id, ok = false, error = "rate limited" } } end
            return { time = tick, events = events }
        end,
        check = function(out, t)
            for _, r in ipairs(out.requests or {}) do
                if r.palette_index ~= nil then
                    local i = r.palette_index
                    seen[i] = r.text
                    if i == 0 then attempts, retry_id = attempts + 1, r.id end
                end
            end
            if tick == 14 then
                for i = 0, 32 do
                    t.ok(seen[i] and seen[i]:match("%(" .. i .. "%)$"), "palette sample " .. i)
                end
                t.ok(attempts == 2 and seen[0] == "[PrintColors]Broadcast (0)", "retry preserves broadcast color")
            end
        end,
    }
end
return { name = "chat color samples", steps = steps }
