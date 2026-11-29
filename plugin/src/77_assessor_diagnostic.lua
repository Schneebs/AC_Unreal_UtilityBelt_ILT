-- Passive diagnostic: inventory snapshots supply all appraisal observations.
do
local jobs
function ilt_commands.test_assessor_reset() jobs=nil end
function ilt_commands.test_assessor(s)
    if jobs then chat_line("An Assessor observation is already running.") return end
    if not s.inventory or not s.player or s.player==0 then chat_line("Inventory unavailable.") return end
    jobs={pending={},all=0,main=0,deadline=(s.time or 0)+120}
    for _,item in ipairs(s.inventory) do
        if item.id and item.id~=0 and not jobs.pending[item.id] and ilt_commands.assessor_class_allowed(item.object_class) then
            local main=item.container==s.player
            jobs.pending[item.id]={main=main}
            jobs.all=jobs.all+1
            if main then jobs.main=jobs.main+1 end
        end
    end
    chat_line(string.format("Observing %d inventory and %d main-pack appraisals for two minutes.",jobs.all,jobs.main))
end
function ilt_commands.test_assessor_tick(s)
    if not jobs or not s.inventory or s.is_portaling then return end
    local current={}
    for _,item in ipairs(s.inventory) do current[item.id]=item end
    for id,row in pairs(jobs.pending) do
        local item=current[id]
        local status
        if not item then status="left inventory"
        elseif item.identified then status="identified"
        elseif (s.time or 0)>=jobs.deadline then status="unconfirmed" end
        if status then
            chat_line(string.format("(Job#1) %08X %s",id,status))
            jobs.pending[id]=nil
            jobs.all=jobs.all-1
            if row.main then jobs.main=jobs.main-1 end
        end
    end
    if jobs.main==0 and not jobs.main_done then
        jobs.main_done=true
        chat_line("(Job#2) main-pack observation complete.")
    end
    if jobs.all==0 then chat_line("(Job#1) inventory observation complete.") jobs=nil end
end
end
