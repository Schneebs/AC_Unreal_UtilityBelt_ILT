local portal={id=17,name="Arch",object_class=14,distance=5,identified=false}
local crowd={}
for i=1,15 do crowd[i]={id=100+i,name="Vendor "..i,object_class=25,distance=i} end
local objects={{id=1,name="Self",player=true,distance=0},{id=2,name="Trader",object_class=25,distance=2},
    {id=3,name="Drudge",monster=true,distance=3,level=12},{id=5,name="Pet",pet=true,distance=4},
    {id=6,name="Gateway",object_class=14,distance=8,portal_destination="Arwic"},{id=4,name="Portal",object_class=14,distance=40}}
local accent,symbol=utf8.char(233),utf8.char(128512)
return {name="Retail world nametags",steps={
    {snapshot={time=1,player=1,capabilities={nametag_layout=true},state={ub_settings={Nametags={Portal={TickerColor=-65536,TagSize=0.3,TickerSize=0.05}}}},objects=objects},check=function(out,t)
        local plates=out.world_plates or {}
        t.ok(#plates==4 and plates[1].id==2 and plates[2].id==3,"labels nearby vendor and monster")
        t.ok(plates[2].name=="Drudge [12]" and plates[3].color=="#00FFFFFF","monster level and pet category")
        t.ok(plates[4].nametag and plates[4].name_scale==2 and plates[4].ticker_scale==0.5 and plates[4].scale==nil,"independent retail label sizes")
        t.ok(plates[4].text_color=="#FF0000FF" and plates[4].color~="#FF0000FF","portal ticker honors its independent color")
        t.ok(plates[2].refresh==false,"monster nametag disables native recurring vital appraisals")
        t.ok(plates[4].role=="<Arwic>","portal destination ticker")
        t.ok(plates[1].color=="#FF00FFFF" and plates[2].color=="#FF0000FF","uses retail category colors")
    end},
    {snapshot={time=1.5,player=1,char_iids={["26"]=42},objects={
        {id=42,player=true,monarch_id=42,name="Queen",distance=1,level=100},
        {id=9,player=true,monarch_id=42,monarch_name="Queen",name="Ally",distance=3},
        {id=10,player=true,monarch_id=90,monarch_name="King",name="Visitor",distance=4}}},check=function(out,t)
        local p=out.world_plates
        t.ok(p[1].role=="<Queen>" and p[1].name=="Queen [100]","monarch displays own name and level")
        t.ok(p[2].color=="#00FF00FF" and p[2].role=="<Queen>","shared monarch selects allegiance style")
        t.ok(p[3].color=="#00FFFFFF" and p[3].role=="<King>","other allegiance retains player style")
    end},
    {snapshot={time=2,player=1,objects=objects,events={{type="change",id="ub_opt_Nametags.Enabled",value=false}}},check=function(out,t)
        t.ok(out.world_plates and #out.world_plates==0,"Main checkbox clears world labels")
    end},
    {snapshot={time=10,player=1,objects={portal},events={{type="change",id="ub_opt_Nametags.Enabled",value=true}}},check=function(out,t)
        t.ok(out.world_plates[1].name=="Arch","unidentified portal immediately shows its name")
    end},
    {snapshot={time=11,player=1,objects={portal}},check=function(out,t)
        t.ok(out.action=="identify" and out.target==17,"missing portal appraisal requests identification")
    end},
    {snapshot={time=22,player=1,objects={portal}},check=function(out,t)
        t.ok(out.action~="identify","stationary portal does not repeat appraisal")
    end},
    {snapshot={time=22.5,player=1,objects={portal}},check=function(out,t)
        t.ok(out.action~="identify","no stationary retry queued after timeout")
    end},
    {snapshot={time=23,player=1,objects={{id=17,name="Arch",object_class=14,distance=4,identified=false}}},check=function(out,t)
        t.ok(out.action~="identify","closer target enters shared queue")
    end},
    {snapshot={time=24,player=1,objects={{id=17,name="Arch",object_class=14,distance=4,identified=false}}},check=function(out,t)
        t.ok(out.action=="identify" and out.target==17,"moving closer after cooldown retries identification")
    end},
    {snapshot={time=25,player=1,objects={{id=17,name="Arch",object_class=14,distance=4,identified=true,portal_destination="Arwic"}}},check=function(out,t)
        t.ok(out.world_plates[1].role=="<Arwic>","appraised portal updates in place")
    end},
    {snapshot={time=25.5,player=1,objects={{id=60,name=string.rep(accent,125)..symbol,monster=true,distance=1,level=9},
        {id=61,name="Portal",object_class=14,distance=2,portal_destination="To\n"..string.rep(symbol,40)}}},check=function(out,t)
        t.ok(out.world_plates[1].name==string.rep(accent,124).." [9]","Unicode name reserves level suffix")
        t.ok(out.world_plates[2].role=="<To "..string.rep(symbol,37)..">","UTF-16 destination budget preserves whole characters")
    end},
    {snapshot={time=26,player=1,objects=crowd,world_plate_limit=12},check=function(out,t)
        t.ok(#out.world_plates==12 and out.world_plates[12].id==112,"expanded host displays twelve nearest vendors")
    end},
    {snapshot={time=27,player=1,objects=crowd},check=function(out,t)
        t.ok(out.world_plates[1].nametag==nil and out.world_plates[1].scale==1,"legacy plate keeps native scale")
        t.ok(#out.world_plates==4 and out.world_plates[4].id==104,"older host retains four-plate payload")
    end}
}}
