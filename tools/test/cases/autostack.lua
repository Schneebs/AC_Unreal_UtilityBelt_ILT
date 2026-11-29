return {name = "retail inventory autostack", steps = {
    {snapshot = {time=1, events={{type="command", text="/ub autostack"}}},
     check = function(out,t)
         t.ok(out.action == "command" and out.text == "/acueitems merge", "starts the Item Tools merge job")
     end},
    {snapshot = {time=3, events={{type="command", text="/ub autostack all"}}},
     check = function(out,t)
         t.ok(out.action ~= "command", "invalid arguments cannot start a merge")
         for _,r in ipairs(out.requests or {}) do
             if r.text == "Usage: /ub autostack" then return end
         end
         t.ok(false, "invalid arguments should report usage")
     end},
}}
