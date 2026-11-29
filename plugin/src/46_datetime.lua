do
local months = {"January","February","March","April","May","June","July","August","September","October","November","December"}
local weekdays = {"Monday","Tuesday","Wednesday","Thursday","Friday","Saturday","Sunday"}
local standard = {d="M/d/yyyy",D="dddd, MMMM d, yyyy",t="h:mm tt",T="h:mm:ss tt",
    g="M/d/yyyy h:mm tt",G="M/d/yyyy h:mm:ss tt",s="yyyy-MM-dd'T'HH:mm:ss",
    f="dddd, MMMM d, yyyy h:mm tt",F="dddd, MMMM d, yyyy h:mm:ss tt",M="MMMM d",m="MMMM d",Y="MMMM yyyy",y="MMMM yyyy"}

standard.O = "yyyy-MM-dd'T'HH:mm:ss.fffffffK"
standard.o = standard.O
standard.R = "ddd, dd MMM yyyy HH:mm:ss 'GMT'"
standard.r = standard.R
standard.u = "yyyy-MM-dd HH:mm:ss'Z'"
standard.U = standard.F


function ilt_commands.datetime(snapshot, zone, format)
    if format == "U" then zone = "utc" end
    local v = (snapshot.clock_parts or {})[zone]
    if not v then chat_line("Clock data unavailable") return "" end
    if format == "" then format = "G" end
    if #format == 1 then
        format = standard[format]
        if not format then chat_line("Unsupported date format") return "" end
    end
    local day, month = weekdays[v.weekday+1], months[v.month]
    local hour = (v.hour+11)%12+1
    local marker = v.hour < 12 and "AM" or "PM"
    local tokens = {dddd=day,ddd=string.sub(day,1,3),MMMM=month,MMM=string.sub(month,1,3),
        yyyy=string.format("%04d",v.year),yy=string.format("%02d",v.year%100),y=v.year%100,
        d=v.day,dd=string.format("%02d",v.day),M=v.month,MM=string.format("%02d",v.month),
        H=v.hour,HH=string.format("%02d",v.hour),h=hour,hh=string.format("%02d",hour),
        m=v.minute,mm=string.format("%02d",v.minute),s=v.second,ss=string.format("%02d",v.second),
        t=string.sub(marker,1,1),tt=marker}
    tokens.g = "AD"
    local max_width = {d=4,M=4,H=2,h=2,m=2,s=2,t=2,z=3,g=1}
    local offset = v.offset_minutes or 0
    local sign = offset < 0 and "-" or "+"
    local hours = math.floor(math.abs(offset) / 60)
    tokens.z = sign .. hours
    tokens.zz = string.format("%s%02d",sign,hours)
    tokens.zzz = string.format("%s:%02d",tokens.zz,math.abs(offset)%60)
    tokens.K = zone == "utc" and "Z" or tokens.zzz
    local fraction = string.format("%07d",v.fraction or 0)
    for width = 1,7 do
        local digits = string.sub(fraction,1,width)
        tokens[string.rep("f",width)] = digits
        while string.sub(digits,-1) == "0" do digits = string.sub(digits,1,-2) end
        tokens[string.rep("F",width)] = digits
    end
    local out, i, quote = {}, 1
    while i <= #format do
        local c = string.sub(format,i,i)
        if c == "\\" then
            if i == #format then chat_line("Incomplete date escape") return "" end
            i=i+1
            out[#out+1]=string.sub(format,i,i)
        elseif quote then
            if c == quote then quote=nil else out[#out+1]=c end
        elseif c == "'" or c == '"' then quote=c
        elseif c == "%" then
            i=i+1
            local specifier=string.sub(format,i,i)
            if specifier=="" or specifier=="%" or specifier=="'" or specifier=='"' or specifier=="\\" then
                chat_line("Invalid date token") return ""
            end
            out[#out+1]=tokens[specifier] or specifier
        else
            local start=i
            while i < #format and string.sub(format,i+1,i+1)==c do i=i+1 end
            local token=string.sub(format,start,i)
            if max_width[c] and #token > max_width[c] then token=string.rep(c,max_width[c]) end
            if (c == "f" or c == "F") and #token > 7 then chat_line("Date fractions support up to seven digits") return "" end
            if c == "F" and tokens[token] == "" and out[#out] == "." then out[#out] = nil end
            if c == "y" and #token >= 3 then
                local year = tostring(v.year)
                out[#out+1] = string.rep("0", math.max(0, #token - #year)) .. year
            else
                out[#out+1]=tokens[token] or token
            end
        end
        i=i+1
    end
    if quote then chat_line("Unclosed date literal") return "" end
    return table.concat(out)
end
end
