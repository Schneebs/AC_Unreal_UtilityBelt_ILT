return {
    name = "AutoXp policy transfer",
    steps = {
        { snapshot = { time = 1, character_name = "Tester", server = "Test",
              events = { { type = "command", text = "/ub xp import Strength=2.5;Health=0;Unknown=7;Focus=bad" } } },
          check = function(out,t)
              local policy = out.state.ub_settings.AutoXp.Policy
              t.ok(policy.Strength == 2.5 and policy.Health == 0 and policy.Focus == 1 and policy.Unknown == nil,
                  "partial import retains unrelated weights and validates entries")
          end },
        { restart = true, snapshot = function(previous) return { time = 3, character_name = "Tester", server = "Test", state = previous.state, events = { { type = "command", text = "/ub xp export" } } } end,
          check = function(out,t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.text and r.text:find("Strength=2.5",1,true) then found = true end
              end
              t.ok(found, "export includes the changed weight")
          end },
        { restart = true, snapshot = { time = 1, character_name = "Tester", server = "Test",
              state = { ub_settings = { AutoXp = { Policy = { Coordination = 1, Quickness = 1 } } } },
              xp_training = { available = 110, attributes = { ["3"] = 0, ["4"] = 0 }, vitals = {}, skills = {} },
              events = { { type = "command", text = "/ub xp test" } } },
          check = function(out,t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.text == "Coordination: 1 levels for 110 xp" then found = true end
              end
              t.ok(found, "equal costs follow retail default policy order")
          end },
        { restart = true, snapshot = { time = 5, character_name = "Tester", server = "Test",
              state = { ub_settings = { AutoXp = { Policy = { WarMagic = 1, Health = 0, Strength = 2.5, Focus = -1 } } } },
              events = { { type = "command", text = "/ub xp" } } },
          check = function(out,t)
              local lines = {}
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" then lines[#lines + 1] = r.text end
              end
              t.ok(table.concat(lines, "|") == "Current experience policy weights:|Strength: 2.5|WarMagic: 1",
                  "active policy report lists positive weights in name order")
          end },
        { restart = true, snapshot = { time = 1, character_name = "Tester", server = "Test",
              state = { ub_settings = { AutoXp = { Policy = { Strength = 2, Health = 1 } } } },
              xp_training = { available = 183, attributes = { ["1"] = 0 }, vitals = { Health = 0 }, skills = {} },
              events = { { type = "command", text = "/ub xp test" } } },
          check = function(out,t)
              local lines = {}
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" then lines[#lines + 1] = r.text end
              end
              t.ok(table.concat(lines, "|") == "Experience plan for 183 exp:|Strength: 1 levels for 110 xp|Health: 1 levels for 73 xp",
                  "preview uses weighted rank costs and can exhaust the budget exactly")
          end },
        { restart = true, snapshot = { time = 1, character_name = "Tester", server = "Test",
              state = { ub_settings = { AutoXp = { Policy = { WarMagic = 1 } } } },
              xp_training = { available = 507671, attributes = {}, vitals = {}, skills = { ["34"] = { training = 3, ranks = 0 } } },
              events = { { type = "command", text = "/ub xp test" } } },
          check = function(out,t)
              for _, r in ipairs(out.requests or {}) do
                  t.ok(not (r.text or ""):find("Experience plan for", 1, true), "long plan waits for remaining steps")
              end
          end },
        { snapshot = { time = 2, character_name = "Tester", server = "Test" },
          check = function(out,t)
              local found = false
              for _, r in ipairs(out.requests or {}) do
                  if r.text == "WarMagic: 100 levels for 507671 xp" then found = true end
              end
              t.ok(found, "specialized skill plan resumes with accumulated cost and ranks")
          end },
        { restart = true, snapshot = { time = 1, character_name = "Tester", server = "Test",
              state = { ub_settings = { AutoXp = { StopBeforeMax = 2, Policy = { WarMagic = 1, LifeMagic = 5, Focus = 1 } } } },
              xp_training = { available = 9000000000, attributes = {}, vitals = {}, skills = {
                  ["34"] = { training = 2, ranks = 205 }, ["33"] = { training = 1, ranks = 0 } } },
              events = { { type = "command", text = "/ub xp test" } } },
          check = function(out,t)
              local lines = {}
              for _, r in ipairs(out.requests or {}) do
                  if r.service == "notice" then lines[#lines + 1] = r.text end
              end
              t.ok(table.concat(lines, "|") == "Experience plan for 9000000000 exp:|WarMagic: 1 levels for 263693431 xp",
                  "trained skill stops at its configured cap even with surplus XP and skips untrained skills")
          end },
        { restart = true, snapshot = { time = 1, character_name = "First", server = "Test",
              state = { ub_settings = { AutoXp = { Policy = { WarMagic = 1 } } } },
              xp_training = { available = 507671, attributes = {}, vitals = {}, skills = { ["34"] = { training = 3, ranks = 0 } } },
              events = { { type = "command", text = "/ub xp test" },
                  { type = "command", text = "/ub combatstate magic" }, { type = "command", text = "/ub combatstate peace" } } },
          check = function(out,t) t.ok(out.action == "combat_mode", "first character starts its action queue") end },
        { snapshot = { time = 2, character_name = "Second", server = "Test" },
          check = function(out,t)
              t.ok(out.action ~= "combat_mode", "queued command cannot carry over to another character")
              local seen = false
              for _, r in ipairs(out.requests or {}) do
                  if (r.text or ""):find("Experience plan for", 1, true) then seen = true end
              end
              t.ok(not seen, "character switch cancels the unfinished XP preview")
          end },
    },
}
