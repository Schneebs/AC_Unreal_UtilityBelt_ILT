return {
    name = "skill training report",
    steps = {
        { snapshot = { time = 1, skills = { ["10"] = { training = 0 }, ["2"] = { training = 3 } },
            events = { { type = "command", text = "/ub dumpskills" } } },
          check = function(out, t)
              local lines = {}
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" then lines[#lines + 1] = r.text end
              end
              t.ok(lines[2] == "Bow (2) = Specialized (3)" and lines[3] == "Staff (10) = Inactive (0)",
                  "prints numeric ID order and preserves inactive and specialized training")
          end },
    },
}
