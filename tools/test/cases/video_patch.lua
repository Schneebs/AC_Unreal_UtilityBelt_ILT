local function control(rows,id)
    for _,row in ipairs(rows or {}) do
        if row.id==id then return row end
        local child=control(row.children,id)
        if child then return child end
    end
end
local state={ub_settings={}}
local function tick(time, key, value)
    local events=key and {{type="change",id="ub_opt_Plugin."..key,value=value}} or {}
    return {time=time,character_name="Video fixture",server="Fixture",state=state,events=events}
end
return {name="Video Patch main page and stored profile",steps={
    {snapshot=function()return tick(1)end,check=function(out,t)
        local video=control(out.ui,"ub_opt_Plugin.VideoPatch")
        local focus=control(out.ui,"ub_opt_Plugin.VideoPatchFocus")
        t.ok(video and video.value==false and string.find(video.tooltip,"world rendering",1,true),"Main page explains desktop world rendering")
        t.ok(focus and focus.value==false and string.find(focus.tooltip,"focus",1,true),"Main page explains focus override")
    end},
    {snapshot=function()return tick(3,"VideoPatch",true)end,check=function(out,t)
        state=out.state or state
        t.ok(state.ub_settings.Plugin and state.ub_settings.Plugin.VideoPatch,"source switch reaches native profile field")
    end},
    {snapshot=function()return tick(5,"VideoPatchFocus",true)end,check=function(out,t)
        state=out.state or state
        t.ok(state.ub_settings.Plugin and state.ub_settings.Plugin.VideoPatchFocus and state.ub_settings.Plugin.VideoPatch,"focus switch persists independently")
    end},
    {snapshot=function()return tick(7,"VideoPatch",false)end,check=function(out,t)
        state=out.state or state
        t.ok(state.ub_settings.Plugin and state.ub_settings.Plugin.VideoPatchFocus and not state.ub_settings.Plugin.VideoPatch,"disabling the patch preserves focus preference")
    end}
}}
