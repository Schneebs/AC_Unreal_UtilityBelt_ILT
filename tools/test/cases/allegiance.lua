local steps = {}
local function command(text, operation, target, selected)
    steps[#steps + 1] = { restart = true, snapshot = {
        time = 1, player = 1, selected = selected, objects = {
            { id = 1, player = true, name = "Self", distance = 0 },
            { id = 2, player = false, name = "Red", distance = 1 },
            { id = 20, player = true, name = "Red Oak", distance = 7 },
            { id = 21, player = true, name = "Red", distance = 9 },
        }, events = { { type = "command", text = "/ub " .. text } }
    }, check = function(out,t)
        if target then
            t.ok(out.action == "allegiance" and out.operation == operation and out.target == target, text)
        else
            t.ok(out.action ~= "allegiance" and out.requests[1].text == "Could not find a matching player.", text)
        end
    end }
end
command("swearallegiance Red", "swear", 21)
command("breakallegiancep Red", "break", 20)
command("swearallegiance", "swear", 20)
command("breakallegiance selected", "break", 21, 21)
command("swearallegiance 0x14", "swear", 20)
command("swearallegiance selected", nil, nil, 2)
command("breakallegiance Self")
steps[#steps + 1] = { snapshot = { time = 3, events = {
    { type = "allegiance_error", operation = "swear", error = "Choose another nearby player" }
} }, check = function(out,t)
    t.ok(out.requests[1].text == "Allegiance swear: Choose another nearby player", "departed target is reported in local chat")
end }
return {name="allegiance commands",steps=steps}
