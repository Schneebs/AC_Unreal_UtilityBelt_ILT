do
    local function fileKey(name)
        local key,hash={},2166136261
        for i=1,#name do
            local c=string.byte(name,i)
            hash=((hash~c)*16777619)&0xffffffff
            local valid=c>=48 and c<=57 or c>=65 and c<=90 or c>=97 and c<=122 or c==45 or c==95
            if i<=48 then key[#key+1]=valid and string.char(c) or "_" end
        end
        return table.concat(key).."-"..string.format("%08x",hash)
    end
    settings.profile_file_key=fileKey
    function settings.sync_rule_profile(s,requests,name,shared,config)
        if name=="[character]" then return end
        local now=s.time or 0
        local file=fileKey(name)
        local dirty=settings.data[config.unsaved] or {}
        if shared.retry_at and now<shared.retry_at then return end
        shared.retry_at=nil
        if shared.id then
            local reply
            for _,e in ipairs(s.events or {}) do if e.type=="result" and e.id==shared.id then reply=e break end end
            if not reply and now-shared.sent<20 then return end
            shared.id=nil
            if reply and not reply.ok and starts_with(tostring(reply.error or ""),"Service rate limit") and (shared.retries or 0)<3 then
                shared.retries=(shared.retries or 0)+1
                shared.retry_at=now+shared.retries
                return
            end
            shared.retries=nil
            if not reply or not reply.ok then
                shared.error=not reply and "Profile request timed out." or tostring(reply.error or "Profile service failed.")
                shared.stage="error"
                return
            end
            if shared.stage=="list" then
                shared.stage="ready"
                if reply.exists then shared.stage="read"
                elseif reply.exists==nil then
                    for _,f in ipairs(reply.names or {}) do if f==file then shared.stage="read" break end end
                end
            elseif shared.stage=="read" and not dirty[name] then
                local data=reply.data
                if type(data)~="table" or data.name~=name or not config.import(data.rules,true) then
                    shared.stage,shared.error="error","Could not read the shared "..config.group.." profile."
                    return
                end
                shared.stage="ready"
            elseif shared.stage=="saving" then
                if deep_equal(shared.saved,config.rows()) then dirty[name]=nil settings.dirty=true end
                shared.stage,shared.saved="ready",nil
            end
        end
        if shared.stage=="error" then return end
        -- A pending local edit survives logout or a profile switch until it reaches disk.
        if dirty[name] then shared.stage="saving" end
        if not shared.stage then shared.stage="list" end
        if shared.stage=="ready" then return end
        config.sequence=(config.sequence or 0)+1
        shared.id="ub_profile_"..config.group.."_"..config.sequence
        shared.sent=now
        local req={id=shared.id,service="profiles",group=config.group,name=file,operation=shared.stage}
        if shared.stage=="saving" then
            shared.saved=deep_copy(config.rows())
            req.operation,req.data="save",{name=name,rules={[config.field]=shared.saved}}
        end
        requests[#requests+1]=req
    end
end
