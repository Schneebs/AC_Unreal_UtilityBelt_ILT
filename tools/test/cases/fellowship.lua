local function status(time, group)
    return { time = time, player = 4294967294, fellowship = group, events = { { type = "command", text = "/ub fellow status" } } }
end
return {
    name = "fellowship status",
    steps = {
        { snapshot = status(1, { valid = true, name = "Party", leader = 7, open = true, locked = false,
              share_xp = false, even_split = false, members = { { id = 7, name = "Reawakener", level = 275, health = 0, max_health = 500 } } }),
          check = function(out, t)
              t.ok(out.requests[1].text == "00000007 FFFFFFFE Party: 1 member. Open, Not locked, Not sharing XP, Uneven split.", "reports explicit false XP flags")
              t.ok(out.requests[2].text == "Reawakener[275] H:0/500 (Leader)", "shows member level, zero health and leadership")
          end },
        { snapshot = status(3, { valid = false }), check = function(out, t)
              t.ok(out.requests[1].text == "You are not in a fellowship.", "solo status")
          end },
        { snapshot = { time = 5, fellowship = { valid = true, members = { { id = 4294967294, name = "First" } } },
              events = { { type = "command", text = "/ub mexec listcreate[getfellowid[0.9],getfellowid[1],getfellowid[-1],getfellowname[0]]" } } },
          check = function(out, t)
              t.ok(out.requests[1].text == "Result: [List] [4294967294, 0, 0, First]",
                  "fractional indexes truncate, missing indexes yield zero, and unsigned IDs survive")
          end },
        { snapshot = { time = 7, events = { { type = "command", text = "/ub mexec getfellowid[wrong]" } } },
          check = function(out, t)
              t.ok(out.requests[1].text == "Function requires a numeric argument", "rejects text indexes without interrupting the plugin")
          end },
    },
}
