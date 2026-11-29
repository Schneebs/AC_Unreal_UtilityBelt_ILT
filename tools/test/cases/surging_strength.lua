local function line(text,sender) return {text=text,sender_type=sender or "server"} end
local function cmd(text) return {type="command",text="/ub surgingstrength "..text} end
local function step(time,p,expect)
    return {snapshot=function()
        return {time=time,player=1,character_name="Tester",server=p.server or "InfiniteLeaftide",inventory_busy=p.busy==true,cast_busy=p.cast==true,
            is_portaling=p.portal==true,inventory=p.missing and {} or {{id=21,name="Volcanic Ember"},{id=22,name="Empowered Ancient Volcanic Ember"}},
            character_enchantments=p.active and {{id=81,name="Surging Strength",remaining=p.remaining or 25}} or {},
            state={ub_settings={SurgingStrength={Enabled=true,StayActive=true}}},events=p.events or {},
            chat_events=p.lines or {}}
    end,check=function(o,h)
        local use=o.action=="use_item"
        h.ok(use==expect,"expected ember use at "..time..": "..tostring(expect))
        if use then h.ok(o.item==22,"only qualifying ember") end
    end}
end
return {name="Surging Strength maintenance and manual controls",steps={
    step(1,{active=true},false),step(2,{active=true},false),step(4,{},false),
    step(6,{busy=true},false),step(7,{},true),step(8,{events={cmd("now")}},false),
    step(9,{lines={line("You cast Surging Strength on yourself.")}},false),step(12,{},false),
    step(13,{lines={line("Surging Strength has expired.")}},false),step(14,{},true),
    step(15,{lines={line("You cast Surging Strength on yourself.")},events={cmd("stayactive")}},false),
    step(18,{lines={line("Surging Strength has expired.")}},false),step(29,{},false),step(30,{},true),
    step(35,{},false),step(36,{},false),step(37,{},true),step(42,{},false),step(44,{},true),
    step(49,{},false),step(54,{},false),step(60,{missing=true,events={cmd("now")}},false),
    step(61,{events={cmd("now")}},true),step(66,{},false),step(68,{},false),
    step(80,{server="Schneenanigans",events={cmd("now")}},false),
    step(81,{portal=true,events={cmd("now")}},false),step(82,{cast=true,events={cmd("now")}},false),
    step(83,{active=true},false),step(84,{active=true,events={{type="click",id="ub_surge_now"}}},true),
    step(85,{active=true,remaining=60},false),
    step(86,{active=true,events={cmd("now")}},true),
    step(87,{events={cmd("reset"),{type="change",id="ub_opt_SurgingStrength.Enabled",value=false}}},false),
    step(88,{events={{type="change",id="ub_surge_cooldown",value=2},cmd("now")}},true),
    step(89,{lines={line("You cast Surging Strength on yourself.","player")}},false),
    step(94,{},false),step(98,{},false),
}}

