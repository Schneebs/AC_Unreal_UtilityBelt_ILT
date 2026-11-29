local steps = {}
local function command(text, op, target, name)
    steps[#steps + 1] = { restart = true, snapshot = {
        time = 1, player = 1, selected = 23,
        objects = { { player=true, id=22, name="Red Rose", distance=3 }, { player=true, id=23, name="Red Oak", distance=8 } },
        fellowship = { valid=true, leader=1, members={ { id=23, name="Red Oak" }, { id=4294967293, name="Far Away" } } },
        events = { { type="command", text="/ub fellow " .. text } }
    }, check = function(out,t)
        if op then t.ok(out.action=="fellowship" and out.operation==op and out.target==target and out.name==name, text)
        else t.ok(out.action~="fellowship", text .. " rejected") end
    end }
end
command("create Red Team","create",nil,"Red Team")
for _, op in ipairs({"quit","disband","open","close"}) do command(op,op) end
command("recruitp red","recruit",22)
command("recruit selected","recruit",23)
command("dismissp red","dismiss",23)
command("leader 4294967293","leader",4294967293)
command("dismiss Red Rose")
command("disband extra")
steps[#steps + 1] = { snapshot = { time = 3, events = {
    { type = "fellowship_error", operation = "disband", error = "Fellowship leader permission is required" }
} }, check = function(out,t)
    local message = "Fellowship disband: Fellowship leader permission is required"
    local found = false
    for _, request in ipairs(out.requests or {}) do
        if request.service == "notice" and request.text == message then found = true end
    end
    t.ok(found, "host rejection identifies the failed fellowship command in local chat")
end }
return {name="fellowship commands",steps=steps}
