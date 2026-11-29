local cases = {
    {"0xffffffff", "[Number] -1"},
    {"0x80000000 + 1", "[Number] -2147483647"},
    {"0x7fffffff", "[Number] 2147483647"},
    {"0x00000000F", "[Number] 15"},
    {"0x100000000", "Invalid 32-bit hexadecimal literal"},
    {"0x", "Expected a hexadecimal digit"},
    {"0xZZ", "Invalid 32-bit hexadecimal literal"},
}
local steps = {}
for i, entry in ipairs(cases) do
    local expression, expected = entry[1], entry[2]
    steps[i] = {
        snapshot = {time=i*3, events={{type="command", text="/ub mexec " .. expression}}},
        check = function(out, t)
            for _, request in ipairs(out.requests or {}) do
                if request.service == "notice" and request.text:sub(-#expected) == expected then
                    t.ok(true, expression)
                    return
                end
            end
            t.ok(false, expression .. " expected " .. expected)
        end
    }
end
return {name="Retail signed hexadecimal expressions", steps=steps}
