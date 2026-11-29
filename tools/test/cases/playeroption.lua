local steps = {}
local function command(args, check)
    steps[#steps + 1] = { restart = true, snapshot = { time = 1,
        events = { { type = "command", text = "/ub playeroption " .. args } } }, check = check }
end
local function setting(args, option, value)
    command(args, function(out,t)
        t.ok(out.action == "player_option" and out.option == option and out.enabled == value, args)
    end)
end
setting("AutoRepeatAttack on", 0, true)
setting("fellowshipsharexp FALSE", 15, false)
setting("UseMouseTurning Off", 49, false)
setting("52 true", 52, true)
for _, args in ipairs({"UnknownOption on", "LockUI perhaps", "53 off", "LockUI on extra"}) do
    command(args, function(out,t)
        t.ok(out.action ~= "player_option" and out.requests[1].service == "notice", args)
    end)
end
command("list", function(out,t)
    local names = {}
    local count = 0
    for _,r in ipairs(out.requests or {}) do
        if r.service == "notice" then
            for name in r.text:gmatch("[%w]+") do
                if not names[name] then count = count + 1 end
                names[name] = true
            end
        end
    end
    t.ok(count == 53 and names.AutoRepeatAttack and names.HearPKDeath, "all supported names reach local chat")
end)
return { name = "retail player options", steps = steps }
