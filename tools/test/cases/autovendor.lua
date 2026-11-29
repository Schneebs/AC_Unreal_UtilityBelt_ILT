local merchant={id=7,name="Provisioner"}
local inventory={{id=1,name="Arrow",count=3},{id=2,wcid=62,name="Rock",identified=true,can_sell=true,count=1,value=5},
    {id=3,name="Rock",identified=true,can_sell=true,count=1,value=1,retained=true}}
local seen={}
local function step(time,events,check,info)
    return {snapshot={time=time,vendor_info=info or merchant,inventory=inventory,events=events or {}},check=function(out,t)
        for _,r in ipairs(out.requests or {}) do
            if r.item_link then seen["object"..r.item_link.id]=r.item_link end
            if r.text then seen[#seen+1]=r.text end
            if r.operation=="autovendor" then seen.profile=r.name end
            if r.operation=="vendor_stock_page" then seen.page=r.offset end
        end
        t.ok(out.action~="buy" and out.action~="sell","preview never transacts")
        if check then check(t,table.concat(seen,"|")) end
    end}
end
local function cmd(v) return {type="command",text="/ub "..v} end
return {name="AutoVendor merchant shopping list",lootmatch=function(rule,item) return rule.name==item.name end,steps={
    step(1,{cmd("opt set AutoVendor.TestMode true"),cmd("autovendor Spaced Profile.utl")},function(t) t.ok(seen.profile=="Spaced Profile.utl","preserves explicit name") end),
    step(2,{{type="result",id="ub_vendor_1",ok=true,file="default.utl",data={loot_rules={
        {name="Arrow",label="restock",keep_up_to=12},{name="Rock",label="dispose",action="sell"}}}}},
        function(t) t.ok(seen.page==0,"requests merchant stock") end),
    step(3,{{type="result",id="ub_vendor_2",ok=true,data={offset=0,total=2,vendor=7,stock={{name="Arrow",wcid=91,id=9,limit=50,price=2},{name="Arrow",wcid=92,id=10,limit=50,price=3}}}}}),
    step(4),step(5),step(6,nil,function(t,output) t.ok(output:find("Buy 9 x Arrow",1,true),"subtracts owned units")
        t.ok(output:find("Sell 1 x Rock",1,true),"previews eligible sale")
        local _,offers=output:gsub("Buy 9 x Arrow","")
        t.ok(offers==2 and output:find("3 rows",1,true),"both merchant templates use the observed inventory and retained items are excluded")
        t.ok(seen.object9 and seen.object9.merchant==7 and seen.object9.scope=="vendor" and seen.object10.wcid==92 and seen.object2.scope=="owned","link preserves exact listing and owned sale item")
        t.ok(output:find("default.utl",1,true),"reports actual fallback file") end),
    step(7,{cmd("autovendor")}),step(8,nil,nil,{id=0}),step(9,nil,function(t,output) t.ok(output:find("merchant closed",1,true),"closing merchant cancels scan") end,{id=0})
}}
