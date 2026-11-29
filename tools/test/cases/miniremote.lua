local function snap(at,event)
    return {time=at,server="InfiniteLeaftide",character_name="Tester",capabilities={mini_remote=true},
        combat_kill_serial=100+at,events=event and {event} or {},inventory={{name="Facility Hub Portal Gem",id=12345}}}
end
local function click(view,key) return {type="meta_view_click",view=view,control=key} end
local function command(args) return {type="command",text="/ub miniremote "..args} end
return {name="MiniRemote independent controls",steps={
    {snapshot=snap(1,{type="command",text="/ub statushud enable"}),check=function(o,t)t.ok(o.meta_views and o.meta_views[1].name=="MiniRemoteV","default vertical remote") end},
    {snapshot=snap(2,click("MiniRemoteV","Gems")),check=function(o,t)t.ok(#o.meta_views[1].controls==20,"eighteen gems plus two tabs") end},
    {snapshot=snap(3,click("MiniRemoteV","PortalGemFacButton")),check=function(o,t)t.ok(o.action=="use_item" and o.item==12345,"use matching owned gem") end},
    {snapshot=snap(4,command("layout")),check=function(o,t)t.ok(o.meta_views[1].name=="MiniRemoteH","horizontal layout") end},
    {snapshot=snap(5,command("resetpos")),check=function(o,t)t.ok(o.meta_views[1].reset_position,"reset active layout position") end},
    {snapshot=snap(6,{type="meta_view_close",view="MiniRemoteH"}),check=function(o,t)t.ok(#o.meta_views==0,"close independently") end},
    {snapshot=snap(7,command("show")),check=function(o,t)t.ok(o.meta_views[1].name=="MiniRemoteH","reopen retained layout") end},
    {snapshot=snap(8,click("MiniRemoteH","Stats")),check=function(o,t)
        local info={}
        for _,c in ipairs(o.meta_views[1].controls) do info[c.name]=c.text end
        t.ok(info.KillsText=="Kills: 7","session count uses server kill notifications")
    end},
    {snapshot=snap(9,click("MiniRemoteH","StatusHUDResetButton")),check=function(o,t)
        local found=false
        for _,c in ipairs(o.meta_views[1].controls) do if c.name=="KillsText" then found=c.text=="Kills: 0" end end
        t.ok(found,"StatusHUD reset resets MiniRemote kill baseline")
    end},
}}

