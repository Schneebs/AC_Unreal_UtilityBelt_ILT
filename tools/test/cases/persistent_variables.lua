local function command(text, state)
    return { time = 10, server = "Schneenanigans", character_name = "Reawakener",
        state = state or {}, events = { { type = "command", text = "/ub mexec " .. text } } }
end

local function has_result(out, expected)
    for _, request in ipairs(out.requests or {}) do
        if request.service == "notice" and string.find(request.text, expected, 1, true) then return true end
    end
    return false
end

return {
    name = "persistent expression variable reload",
    steps = {
        { snapshot = command("setvar[counter,9];setpvar[counter,0];setpvar[label,Example]"),
          check = function(out, t) t.ok(out.state and out.state.ub_data.pvars.label == "Example", "save stores the text value") end },
        { restart = true, snapshot = function(previous)
              return command("listcreate[testvar[counter],testpvar[counter],getpvar[counter],getpvar[label],clearpvar[counter]]", previous.state)
          end, check = function(out, t)
              t.ok(has_result(out, "[0, 1, 0, Example, 1]"), "fresh load restores persistent text and zero and drops session variables")
              t.ok(out.state and out.state.ub_data.pvars.counter == nil, "clearing the variable updates saved state")
          end },
        { restart = true, snapshot = function(previous)
              return command("listcreate[testpvar[counter],getpvar[label],touchpvar[counter],touchpvar[label],getpvar[label]]", previous.state)
          end, check = function(out, t)
              t.ok(has_result(out, "[0, Example, 0, 1, Example]"), "a second fresh load preserves the deletion and the unrelated value")
          end },
        { restart = true, snapshot = function(previous)
              return command("listcreate[touchpvar[counter],getpvar[counter]]", previous.state)
          end, check = function(out, t)
              t.ok(has_result(out, "[1, 0]"), "touch saves a previously undefined zero across restart")
          end },
        { snapshot = function(previous)
              local s = command("", previous.state)
              s.time, s.events[1].text = 20, "/ub listpvars"
              return s
          end, check = function(out, t)
              t.ok(has_result(out, "counter (number) = 0") and has_result(out, "label (string) = Example"), "lists restored persistent values with retail types")
          end },
        { snapshot = function(previous)
              local s = command("", previous.state)
              s.time, s.events[1].text = 30, "/ub listvars"
              return s
          end, check = function(out, t)
              t.ok(has_result(out, "Defined variables:") and not has_result(out, "counter"), "session listing excludes character-persistent values")
          end },
        { restart = true, snapshot = function()
              local s = command("@home=getplayercoordinates[]")
              s.position = { cell = 0x7F800001, x = 0, y = 0, z = -120 }
              return s
          end, check = function(out, t)
              t.ok(out.state and out.state.ub_data.pvars.home.z == -0.5, "persistent assignment saves coordinate elevation")
          end },
        { restart = true, snapshot = function(previous)
              return command("coordinatetostring[getpvar[home]]", previous.state)
          end, check = function(out, t)
              t.ok(has_result(out, "0.45N, 0.35W, -0.50Z"), "coordinates retain both axes and elevation after restart")
          end },
    }
}
