local function line(t,who) return {text=t,sender_type=who or "server"} end
local function cmd(t) return {type="command",text="/ub "..t} end
local function step(time,events,lines,fn,character,server,gap)
    return {snapshot={time=time,unix_time=1700000100,player=1,character_name=character or "Quest Reader",server=server or "local",chat_gap=gap,events=events or {},chat_events=lines or {}},check=fn}
end
return {name="QuestTracker publication for UCM",steps={
    step(1,{cmd("opt set QuestTracker.AutoRequest false")},{line('killtaskspectralarcherscompleted0812 - 1 solves (1700000000)"Quest" -1 7200')},function(o,t)
        local p=o.quest_tracker
        local q=p and p.changes[#p.changes]
        t.ok(q and q.op=="row" and q.key=="killtaskspectralarcherscompleted0812" and q.ready_at==1700007200 and not q.once,"server row emits exact reset deadline")
    end),
    step(2,nil,{line('forged - 1 solves (0)"intruder" 1 0',"player")},function(o,t)t.ok(o.quest_tracker==nil,"player chat and unchanged state publish nothing")end),
    step(3,{cmd("myquests")},nil,function(o,t)t.ok(o.quest_tracker and o.quest_tracker.refreshing,"manual request exposes refresh immediately")end),
    step(4,nil,{line('totalgolemmagmaexarchdead - 3 solves (0)"Kill" 20 0')},function(o,t)
        local p=o.quest_tracker
        t.ok(p and p.changes[1].op=="begin" and p.changes[2].solves==3 and p.changes[2].max==20,"first replacement line snapshots previous flags and includes kill-task counts")
    end),
    step(5,nil,{line('This command may only be run once every 15 seconds.')},function(o,t)
        t.ok(o.quest_tracker and not o.quest_tracker.refreshing and o.quest_tracker.changes[1].op=="rollback","throttled refresh restores old records")
    end),
    step(6,nil,{line('Quest list is empty.')},function(o,t)t.ok(o.quest_tracker and o.quest_tracker.changes[1].op=="clear","empty server response clears stored flags")end),
    step(10000,{cmd("myquests")},{line('firstchar - 4 solves (0)"Kill" 8 0')},function(o,t)
        t.ok(o.quest_tracker and o.quest_tracker.refreshing,"first character has an active refresh")
    end),
    step(10001,nil,{line('secondchar - 1 solves (0)"Kill" 7 0')},function(o,t)
        local p=o.quest_tracker
        t.ok(p and not p.refreshing and #p.changes==2,"character switch discards pending refresh")
        t.ok(p and p.changes[1].op=="clear" and p.changes[2].key=="secondchar","clear precedes second character flags")
    end,"Second Reader"),
    step(10002,nil,nil,function(o,t)
        local p=o.quest_tracker
        t.ok(p and not p.refreshing and #p.changes==1 and p.changes[1].op=="clear","same name on another server starts empty")
    end,"Second Reader","other"),
    step(10003,{cmd("myquests")},nil,function(o,t)t.ok(o.quest_tracker.refreshing,"begin refresh before delivery gap")end,"Second Reader","other"),
    step(10004,nil,{line('partial - 1 solves (0)"Kill" 5 0')},function(o,t)t.ok(o.quest_tracker.changes[1].op=="begin","partial replacement begun")end,"Second Reader","other"),
    step(10005,nil,{line('survivor - 2 solves (0)"Kill" 5 0')},function(o,t)
        local p=o.quest_tracker
        t.ok(p and not p.refreshing and p.changes[1].op=="rollback","missed chat restores the previous flags")
        t.ok(p and p.changes[2].key=="survivor","confirmed later row merges into restored flags")
    end,"Second Reader","other",true)
}}
