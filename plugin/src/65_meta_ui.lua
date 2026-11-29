do
local ui={serial=0}
ilt_commands.meta_ui=ui
function ui.begin(s,requests)
    ui.requests=requests
    for _,e in ipairs(s.events or {}) do
        if e.type=="result" and starts_with(tostring(e.id or ""),"ub_metaui_") and not e.ok then
            chat_line("Meta control update failed. "..tostring(e.error or "The view changed."))
        end
    end
end
function ui.view(s,name)
    for _,v in ipairs(s.ucm_meta_views or {}) do if v.name==name then return v end end
end
local function control(s,view,name)
    local v=ui.view(s,view)
    for _,c in ipairs(v and v.controls or {}) do if c.name==name then return c end end
end
function ui.call(op,first,value,s)
    if op=="uigetcontrol" then
        return control(s,first,value) and {meta_view=first,meta_control=value} or 0
    end
    if type(first)~="table" or not first.meta_view then return 0 end
    local c=control(s,first.meta_view,first.meta_control)
    if not c then return 0 end
    local label=op=="uisetlabel"
    if label then
        if c.type~="button" or type(value)~="string" or #value>256 then return 0 end
    else
        if type(value)~="number" then return 0 end
        value=value>=1
    end
    ui.serial=ui.serial+1
    ui.requests[#ui.requests+1]={id="ub_metaui_"..ui.serial,service="meta_view_control",operation=label and "label" or "visible",
        view=first.meta_view,control=first.meta_control,value=value}
    return 1
end
end
