do
local mini_layouts = {
    MiniRemoteView = {
        Stats = {
            {name="LayoutToggleButton",kind="button",left=2,top=2,width=20,height=12,text="V/H"},
            {name="SessionTimeText",kind="label",left=5,top=20,width=110,height=14,text="Time: 0s"},
            {name="XPText",kind="label",left=5,top=35,width=110,height=14,text="XP: 0/h"},
            {name="LumText",kind="label",left=5,top=50,width=110,height=14,text="Lum: 0/h"},
            {name="Lum5Text",kind="label",left=5,top=65,width=110,height=14,text="Lum5: 0/h"},
            {name="CoinText",kind="label",left=5,top=80,width=110,height=14,text="Coins: 0/h"},
            {name="ConvertedCoinsText",kind="label",left=5,top=95,width=110,height=14,text="Conv: 0/h"},
            {name="PyrealsText",kind="label",left=5,top=110,width=110,height=14,text="Pyr: 0/h"},
            {name="KillsText",kind="label",left=5,top=125,width=110,height=14,text="Kills: 0"},
            {name="KillsPerHourText",kind="label",left=5,top=140,width=110,height=14,text="Kills/h: 0"},
            {name="StatusHUDResetButton",kind="button",left=5,top=160,width=70,height=18,text="ResetXP"},
            {name="ReportButton",kind="button",left=5,top=183,width=70,height=18,text="Report"},
            {name="BankText",kind="label",left=5,top=208,width=110,height=14,text="P: 0"},
            {name="BankLumText",kind="label",left=5,top=223,width=110,height=14,text="Lum: 0"},
            {name="BankLKText",kind="label",left=5,top=238,width=110,height=14,text="LK: 0"},
            {name="BankMKText",kind="label",left=5,top=253,width=110,height=14,text="MK: 0"},
            {name="BankCoinText",kind="label",left=5,top=268,width=110,height=14,text="EC: 0"},
            {name="BankWEText",kind="label",left=5,top=283,width=110,height=14,text="WE: 0"},
        },
        Gems = {
            {name="PortalGemAMButton",kind="button",left=5,top=5,width=32,height=18,text="Sub"},
            {name="PortalGemTNButton",kind="button",left=42,top=5,width=32,height=18,text="TN"},
            {name="PortalGemVODButton",kind="button",left=5,top=28,width=32,height=18,text="VOD"},
            {name="PortalGemMPButton",kind="button",left=42,top=28,width=32,height=18,text="MP"},
            {name="PortalGemEFacButton",kind="button",left=5,top=51,width=32,height=18,text="EFac"},
            {name="PortalGemFacButton",kind="button",left=42,top=51,width=32,height=18,text="Fac"},
            {name="PortalGemPRButton",kind="button",left=5,top=74,width=32,height=18,text="PR"},
            {name="PortalGem1PRButton",kind="button",left=42,top=74,width=32,height=18,text="1PR"},
            {name="PortalGem2PRButton",kind="button",left=5,top=97,width=32,height=18,text="2PR"},
            {name="PortalGemLSRButton",kind="button",left=42,top=97,width=32,height=18,text="LSR"},
            {name="PortalGemLSSButton",kind="button",left=5,top=120,width=32,height=18,text="LSS"},
            {name="PortalGemTLButton",kind="button",left=42,top=120,width=32,height=18,text="TL"},
            {name="PortalGemWWButton",kind="button",left=5,top=143,width=32,height=18,text="WW"},
            {name="PortalGemTN2Button",kind="button",left=42,top=143,width=32,height=18,text="TN2"},
            {name="PortalGemFVButton",kind="button",left=5,top=166,width=32,height=18,text="FV"},
            {name="PortalGemHoshButton",kind="button",left=42,top=166,width=32,height=18,text="Hosh"},
            {name="PortalGemGYButton",kind="button",left=5,top=189,width=32,height=18,text="GY"},
            {name="PortalGemQBButton",kind="button",left=42,top=189,width=32,height=18,text="QB"},
        },
    },
    MiniRemoteViewH = {
        Stats = {
            {name="LayoutToggleButton",kind="button",left=2,top=2,width=25,height=12,text="V/H"},
            {name="XPText",kind="label",left=10,top=18,width=80,height=14,text="XP: 0/h"},
            {name="LumText",kind="label",left=10,top=33,width=80,height=14,text="Lum: 0/h"},
            {name="Lum5Text",kind="label",left=10,top=48,width=80,height=14,text="Lum5: 0/h"},
            {name="KillsText",kind="label",left=10,top=63,width=80,height=14,text="Kills: 0"},
            {name="SessionTimeText",kind="label",left=95,top=3,width=80,height=14,text="Time: 0s"},
            {name="CoinText",kind="label",left=95,top=18,width=80,height=14,text="Coins: 0/h"},
            {name="ConvertedCoinsText",kind="label",left=95,top=33,width=80,height=14,text="Conv: 0/h"},
            {name="PyrealsText",kind="label",left=95,top=48,width=80,height=14,text="Pyr: 0/h"},
            {name="KillsPerHourText",kind="label",left=95,top=63,width=80,height=14,text="Kills/h: 0"},
            {name="BankLumText",kind="label",left=180,top=18,width=100,height=14,text="Lum: 0"},
            {name="BankCoinText",kind="label",left=180,top=33,width=100,height=14,text="EC: 0"},
            {name="StatusHUDResetButton",kind="button",left=10,top=80,width=70,height=18,text="ResetXP"},
            {name="ReportButton",kind="button",left=85,top=80,width=70,height=18,text="Report"},
        },
        Gems = {
            {name="PortalGemAMButton",kind="button",left=5,top=5,width=30,height=18,text="Sub"},
            {name="PortalGemTNButton",kind="button",left=40,top=5,width=30,height=18,text="TN"},
            {name="PortalGemVODButton",kind="button",left=75,top=5,width=30,height=18,text="VOD"},
            {name="PortalGemMPButton",kind="button",left=110,top=5,width=30,height=18,text="MP"},
            {name="PortalGemEFacButton",kind="button",left=145,top=5,width=30,height=18,text="EFac"},
            {name="PortalGemFacButton",kind="button",left=180,top=5,width=30,height=18,text="Fac"},
            {name="PortalGemPRButton",kind="button",left=5,top=28,width=30,height=18,text="PR"},
            {name="PortalGem1PRButton",kind="button",left=40,top=28,width=30,height=18,text="1PR"},
            {name="PortalGem2PRButton",kind="button",left=75,top=28,width=30,height=18,text="2PR"},
            {name="PortalGemLSRButton",kind="button",left=110,top=28,width=30,height=18,text="LSR"},
            {name="PortalGemLSSButton",kind="button",left=145,top=28,width=30,height=18,text="LSS"},
            {name="PortalGemTLButton",kind="button",left=180,top=28,width=30,height=18,text="TL"},
            {name="PortalGemWWButton",kind="button",left=5,top=51,width=30,height=18,text="WW"},
            {name="PortalGemTN2Button",kind="button",left=40,top=51,width=30,height=18,text="TN2"},
            {name="PortalGemFVButton",kind="button",left=75,top=51,width=30,height=18,text="FV"},
            {name="PortalGemHoshButton",kind="button",left=110,top=51,width=30,height=18,text="Hosh"},
            {name="PortalGemGYButton",kind="button",left=145,top=51,width=30,height=18,text="GY"},
            {name="PortalGemQBButton",kind="button",left=180,top=51,width=30,height=18,text="QB"},
        },
    },
}
local mini_gems = {
    PortalGemEFacButton = "Enlightened Facility Hub Portal Gem",
    PortalGemFacButton = "Facility Hub Portal Gem",
    PortalGemAMButton = "Abandoned Mines Portal Sending Gem",
    PortalGemTNButton = "Infinite Town Network Portal Gem",
    PortalGemVODButton = "Valley of Death Encampment Gem",
    PortalGemMPButton = "Marketplace Recall Gem",
    PortalGemPRButton = "Portal Recall Gem",
    PortalGem1PRButton = "Primary Portal Recall Gem",
    PortalGem2PRButton = "Secondary Portal Recall Gem",
    PortalGemLSRButton = "Lifestone Recall Portal Gem",
    PortalGemLSSButton = "Lifestone Sending Gem",
    PortalGemTLButton = "Thaelaryn Lassel Recall Gem",
    PortalGemWWButton = "Wicked Wares Gem",
    PortalGemTN2Button = "Town Network Sending Gem",
    PortalGemFVButton = "Frozen Valley Everlasting Portal Gem",
    PortalGemHoshButton = "Hoshino Tent Sending Gem",
    PortalGemGYButton = "Mhoire Castle Portal Sending Gem",
    PortalGemQBButton = "Penthouse Penthouse Recall Gem",
}
local function mini_stat_text(now, session, rates, bank, kills)
    local elapsed = math.max(0, now - session.started)
    local function stat(label, value, suffix)
        local display="—"
        if value then
            value=math.max(0,value)
            local unit=0
            while value>=1000 and unit<4 do value=value/1000;unit=unit+1 end
            display=unit>0 and string.format("%.1f%s",value,string.sub("kmbt",unit,unit)) or string.format("%.0f",value)
        end
        return label..": "..display..(suffix or "")
    end
    local function hourly(key)
        local base = session.baselines[key]
        local value = session.bank[key]
        if not base or not value or now <= base.time then return end
        if key == "Pyreals" then
            if not session.carried then return end
            value = value + session.carried
        end
        local delta = value - base.value
        if delta >= 0 then return delta * 3600 / (now - base.time) end
    end
    local total = 0
    for key, rate in pairs(rates) do
        total = total + (session.counts[key] or 0) * rate.coins / rate.items
    end
    local history = session.lum_history
    local first, last = history[1], history[#history]
    local rolling
    if first and last.time > first.time and last.value >= first.value then
        rolling = (last.value - first.value) * 3600 / (last.time - first.time)
    end
    local factor = elapsed > 0 and 3600 / elapsed or nil
    return {
        SessionTimeText=string.format("Time: %d:%02d:%02d",math.floor(elapsed/3600),math.floor(elapsed/60)%60,math.floor(elapsed)%60),
        XPText=stat("XP",factor and session.xp and session.base_xp and (session.xp-session.base_xp)*factor,"/h"),
        LumText=stat("Lum",hourly("Luminance"),"/h"), Lum5Text=stat("Lum5",rolling,"/h"),
        CoinText=stat("Coins",hourly("EnlightenedCoins"),"/h"), ConvertedCoinsText=stat("Conv",factor and total*factor,"/h"),
        PyrealsText=stat("Pyr",hourly("Pyreals"),"/h"), KillsText=stat("Kills",kills), KillsPerHourText=stat("Kills/h",factor and kills and kills*factor),
        BankText=stat("P",bank.Pyreals),BankLumText=stat("Lum",bank.Luminance),BankLKText=stat("LK",bank.LegendaryKeys),
        BankMKText=stat("MK",bank.MythicalKeys),BankCoinText=stat("EC",bank.EnlightenedCoins),BankWEText=stat("WE",bank.WeaklyEnlightenedCoins)
    }
end

local mini={page="Stats",shown=true}
ilt_commands.mini=mini
local function put(key,value)
    settings_put(settings.by_name["miniremote."..key],value)
end
local function horizontal() return opt("MiniRemote.IsHorizontalLayout") end
function mini.command(args,s,requests)
    local cmd=string.lower(args)
    if not leaftide_active(s.server) then chat_line("MiniRemote requires InfiniteLeaftide or ForceLeaftideFeatures.") return end
    if cmd=="show" then mini.shown=true
    elseif cmd=="hide" then mini.shown=false
    elseif cmd=="toggle" then
        local value=not opt("MiniRemote.Enabled")
        put("enabled",value)
        mini.shown=value
    elseif cmd=="layout" then put("ishorizontallayout",not horizontal())
    elseif cmd=="resetpos" then
        local prefix=horizontal() and "horizontalwindow" or "verticalwindow"
        put(prefix.."x",100);put(prefix.."y",100)
        put(prefix.."width",horizontal() and 290 or 110)
        put(prefix.."height",horizontal() and 115 or 315)
        mini.reset=true
    elseif cmd=="settings" then requests[#requests+1]={id="mini_settings",service="window",operation="show"}
    elseif cmd=="status" or cmd=="" then
        chat_line("MiniRemote "..(opt("MiniRemote.Enabled") and "enabled" or "disabled")..", "..(horizontal() and "horizontal" or "vertical")..".")
    else chat_line("Usage: /ub miniremote show|hide|toggle|resetpos|status|settings|layout") end
    mini.last=nil
end
local function useGem(s,name)
    if s.inventory_busy or ilt_commands.inventory_action then chat_line("Inventory is busy.") return end
    for _,item in ipairs(s.inventory or {}) do
        if item.id and item.id~=0 and not item.pending_removal and string.lower(item.name or "")==string.lower(name) then
            ilt_commands.queue_inventory({action="use_item",item=item.id})
            return
        end
    end
    chat_line("Portal gem '"..name.."' not found in inventory.")
end
local function viewname() return horizontal() and "MiniRemoteH" or "MiniRemoteV" end
function mini.tick(s,out)
    if not (s.capabilities or {}).mini_remote then return end
    if mini.player~=s.player or mini.server~=s.server then
        mini.player,mini.server=s.player,s.server
        mini.shown,mini.page,mini.last,mini.reset=true,"Stats",nil,nil
    end
    local enabled=leaftide_active(s.server) and opt("MiniRemote.Enabled")
    if enabled and mini.shown then
        for _,e in ipairs(s.events or {}) do
            if e.view==viewname() then
                if e.type=="meta_view_close" then mini.shown=false break
                elseif e.type=="meta_view_click" then
                    local key=e.control
                    if key=="Stats" or key=="Gems" then mini.page=key
                    elseif key=="LayoutToggleButton" then put("ishorizontallayout",not horizontal())
                    elseif key=="StatusHUDResetButton" then cmd_statushud("reset")
                    elseif key=="ReportButton" then
                        local report=mini_stat_text(game.now,tracking,tracking_rates(),data_get("bank"),tracking.kills)
                        chat_line(table.concat({report.SessionTimeText,report.XPText,report.LumText,report.CoinText,report.ConvertedCoinsText,report.PyrealsText,report.KillsText,report.KillsPerHourText},"  "))
                    elseif mini.page=="Gems" and mini_gems[key] then useGem(s,mini_gems[key]) end
                    mini.last=nil
                end
            end
        end
    end
    if not enabled or not mini.shown then
        if mini.active then out.meta_views={} end
        mini.active=false
        mini.last=nil
        return
    end
    local stamp=viewname()..mini.page..math.floor(game.now)
    if mini.last==stamp then return end
    mini.last=stamp
    local horiz=horizontal()
    local definition=mini_layouts[horiz and "MiniRemoteViewH" or "MiniRemoteView"][mini.page]
    local stats=mini_stat_text(game.now,tracking,tracking_rates(),data_get("bank"),tracking.kills)
    local controls={}
    for i,key in ipairs({"Stats","Gems"}) do controls[i]={type="button",name=key,text=key,left=(i-1)*55,top=0,width=55,height=20} end
    for _,c in ipairs(definition) do
        controls[#controls+1]={name=c.name,type=c.kind,text=stats[c.name] or c.text,left=c.left,top=c.top+21,width=c.width,height=c.height}
    end
    local prefix=horiz and "MiniRemote.HorizontalWindow" or "MiniRemote.VerticalWindow"
    local width,height=opt(prefix.."Width"),opt(prefix.."Height")
    if width==75 and height==400 then width,height=110,315
    elseif width==400 and height==110 then width,height=290,115 end
    local view={name=viewname(),page=mini.page,title="Mini Remote",width=width,height=height+21,
        left=opt(prefix.."X"),top=opt(prefix.."Y"),controls=controls}
    if mini.reset then view.reset_position=true;mini.reset=nil end
    mini.active=true
    out.meta_views={view}
end




end
