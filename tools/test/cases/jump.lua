local function jump(input, expected)
    return {
        restart = true,
        snapshot = {time=1, events={{type="command", text="/ub " .. input}}},
        check = function(out, t)
            t.ok(out.action == "command" and out.text == expected, input)
        end,
    }
end
return {name="retail jump bridge", steps={
    jump("jump", "/acueucm tapjump"),
    jump("simplejump", "/acueucm tapjump"),
    jump("jumpsw 180 500", "/acueucm jump 180 true 500 forward"),
    jump("jumpz 300", "/acueucm jump 361 false 300 strafeleft"),
    jump("jumpsx 300", "/acueucm jump 361 true 300 backward"),
    jump("jump 90 400", "/acueucm jump 90 false 400 standing"),
    jump("simplejump 1000", "/acueucm jump 361 false 1000 standing"),
    jump("jumpws 180 500", "/acueucm jump 180 true 500 forward"),
    jump("jumpzsz 250", "/acueucm jump 361 true 250 strafeleft"),
    jump("jumpcsx 300", "/acueucm jump 361 true 300 backward straferight"),
    jump("jumpzw 90 400", "/acueucm jump 90 false 400 forward strafeleft"),
    jump("jumpwxz", "/acueucm jump 361 false 0 strafeleft"),
    jump("jumpc", "/acueucm jump 361 false 0 straferight"),
}}
