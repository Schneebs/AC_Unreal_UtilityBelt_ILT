local function frame(time, available, spent, command)
    return { time = time, character_name = "Tester", server = "Test",
        state = { ub_settings = { AutoXp = { MaxXpChunk = 100, Policy = { Strength = 1 } } } },
        xp_training = { available = available, attributes = { ["1"] = 0 }, attribute_spent = { ["1"] = spent }, vitals = {}, skills = {} },
        events = command and { { type = "command", text = "/ub xp " .. command } } or {} }
end
local function mixed(time, available, strength, health, command)
    local s = frame(time, available, strength, command)
    s.state.ub_settings.AutoXp.Policy.Health = 1
    s.state.ub_settings.AutoXp.TriesTime = 1500
    s.xp_training.vitals.Health = 0
    s.xp_training.vital_spent = { Health = health }
    return s
end
return { name = "AutoXp spending", steps = {
    { snapshot = frame(1,277,0,"slow"), check = function(o,t)
        t.ok(o.action == "spend_xp" and o.target == "attribute" and o.id == 1 and o.amount == 110 and o.expected_spent == 0, "first slow rank")
    end },
    { snapshot = frame(2,277,0), check = function(o,t) t.ok(o.action ~= "spend_xp", "wait for server") end },
    { snapshot = frame(3,167,110), check = function(o,t) t.ok(o.amount == 167 and o.expected_spent == 110, "second rank after confirmation") end },
    { restart = true, snapshot = frame(4,277,0,"level"), check = function(o,t) t.ok(o.amount == 77, "batch remainder sorts before full chunks") end },
    { snapshot = frame(5,200,77), check = function(o,t) t.ok(o.amount == 100, "MaxXpChunk limits batch") end },
    { snapshot = frame(6,100,177,"slow"), check = function(o,t) t.ok(o.action ~= "spend_xp", "repeat command cancels before next spend") end },
    { restart = true, snapshot = mixed(10,183,0,0,"slow"), check = function(o,t)
        t.ok(o.target == "vital" and o.amount == 73, "lowest actual rank cost across targets spends first")
    end },
    { snapshot = mixed(11,110,0,73), check = function(o,t)
        t.ok(o.action ~= "spend_xp", "early confirmation still honors configured interval")
    end },
    { snapshot = mixed(11.5,110,0,73), check = function(o,t)
        t.ok(o.target == "attribute" and o.amount == 110, "next target spends at the interval boundary")
    end }
} }
