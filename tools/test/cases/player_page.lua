local function control(rows, id)
    for _, row in ipairs(rows or {}) do
        if row.id == id then return row end
        local child = control(row.children, id)
        if child then return child end
    end
end
local ints = {}
for id = 1, 17 do ints[tostring(id)] = id end
local function click(time,id)
    return { time=time, char_ints=ints, char_bools={["1"]=false}, events={{type="click",id=id}} }
end
return { name="player inspector navigation", steps={
    { snapshot=click(1,"ub_t_Player"), check=function(o,t)
        for _,kind in ipairs({"int","int64","bool","float","str","did","iid","pos","skill","aug"}) do
            t.ok(control(o.ui,"ub_player_kind_"..kind) ~= nil, "category "..kind)
        end
        t.ok(control(o.ui,"ub_player_value_16") and not control(o.ui,"ub_player_value_17"), "first sixteen properties")
    end },
    { snapshot=click(2,"ub_player_next"), check=function(o,t)
        t.ok(control(o.ui,"ub_player_value_17") and not control(o.ui,"ub_player_value_1"), "second page")
    end },
    { snapshot=click(3,"ub_player_kind_bool"), check=function(o,t)
        t.ok(control(o.ui,"ub_player_title").text=="Player Bools   1 / 1", "category switch returns to first page")
        t.ok(control(o.ui,"ub_player_value_1").text:find("false",1,true), "false property is visible")
    end }
    ,{ snapshot={time=4, char_positions={["4"]={cell=4294967294,x=-1.5,y=2,z=3,qw=1,qx=0,qy=0,qz=0}},
        events={{type="click",id="ub_player_kind_pos"}}}, check=function(o,t)
        local row=control(o.ui,"ub_player_value_4").text
        t.ok(row:find("Sanctuary",1,true) and row:find("FFFFFFFE  (-1.500, 2.000, 3.000)",1,true), "position name, unsigned cell, and local coordinates")
        t.ok(row:find("rotation (1.000, 0.000, 0.000, 0.000)",1,true), "quaternion scalar first")
    end },
    { snapshot={time=5,skills={["34"]={base=10.0,current=12.0,training=3.0}},
        xp_training={skills={["34"]={ranks=2.0,spent=59.0}}},events={{type="click",id="ub_player_kind_skill"}}},check=function(o,t)
        t.ok(control(o.ui,"ub_player_value_34").text:find("Base 10   Current 12   Training 3   Ranks 2   XP spent 59",1,true), "skill investment follows the selected skill")
    end },
    { snapshot={time=6,char_ints={["333"]=2.0,["334"]=5.0},events={{type="click",id="ub_player_kind_aug"}}},check=function(o,t)
        local partial=control(o.ui,"ub_player_value_333")
        t.ok(partial.tooltip:find("LUM_AUG_DAMAGE_RATING (333) Aura of Valor (*5)",1,true) and partial.tooltip:find("Nalicana",1,true), "retail augmentation lookup details")
        t.ok(partial.type=="progress" and partial.value==0.4 and partial.text:find("2/5",1,true), "partial augmentation progress")
        t.ok(control(o.ui,"ub_player_value_334").value==1, "completed augmentation")
        t.ok(control(o.ui,"ub_player_value_335").value==0, "unbought augmentation")
    end },
    { snapshot={time=7,events={{type="click",id="ub_player_kind_aug"}}},check=function(o,t)
        local row=control(o.ui,"ub_player_value_333")
        t.ok(row.type=="text" and row.text:find("?/5",1,true), "missing snapshot keeps progress unknown")
    end },
    { snapshot={time=8,events={{type="click",id="ub_player_details_333"}}},check=function(o,t)
        t.ok(o.requests[1].text:find("Aura of Valor",1,true), "augmentation detail click prints the source record")
    end },
    { snapshot=click(9,"ub_player_kind_bool"),check=function(o,t)
        t.ok(control(o.ui,"ub_player_value_1").tooltip=="1:false", "property tooltip matches retail detail")
    end },
    { snapshot=click(10,"ub_player_value_1"),check=function(o,t)
        t.ok(o.requests[1].text=="1:false", "property click prints the displayed value to local chat")
    end },
    { snapshot={time=11,char_strings={["1"]=string.rep("a",477)..utf8.char(0x1F642).."tail\r\nnext"},
        events={{type="click",id="ub_player_kind_str"}}},check=function(o,t)
        t.ok(control(o.ui,"ub_player_value_1")~=nil, "string property is selectable")
    end },
    { snapshot=click(12,"ub_player_value_1"),check=function(o,t)
        t.ok(o.requests[1].text=="1:"..string.rep("a",477), "notice ends at a whole character")
        t.ok(o.requests[2].text==utf8.char(0x1F642).."tail" and o.requests[3].text=="next", "multiline property keeps Unicode and line order")
    end }
} }
