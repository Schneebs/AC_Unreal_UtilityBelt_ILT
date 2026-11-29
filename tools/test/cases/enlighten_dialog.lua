local function dialog(context,prompt)
    return {type=1,context=context,prompt=prompt}
end
local old=dialog(1,"Do you wish to enlighten?")
local other=dialog(2,"Confirm trade of Enlightened Coins?")
local fresh=dialog(3,"Do you wish to enlighten?")
local function step(time,cmd,dialogs,expected)
    return {snapshot={time=time,server="InfiniteLeaftide",position={cell=1,x=1,y=1,z=1},char_ints={["390"]=4},
        enlightenment_dialogs=dialogs,events=cmd and {{type="command",text="/ub enlighten now"}} or {}},check=function(out,t)
        if expected then t.ok(out.action=="confirm_enlightenment" and out.context==3 and out.prompt==fresh.prompt,"answers new enlightenment question")
        else t.ok(out.action~="confirm_enlightenment","ignores unrelated, old or previously answered prompt") end
    end}
end
return {name="Scoped enlightenment confirmations",steps={
    step(1,true,{old}),step(3,false,{old}),step(5,false,{old}),step(6,false,{old,other}),
    step(7,false,{old,other,fresh},true),step(8,false,{fresh})
}}
