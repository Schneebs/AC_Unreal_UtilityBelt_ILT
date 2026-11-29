do
local motion_bits={forward=1,backward=2,turnright=4,turnleft=8,straferight=16,strafeleft=32,walk=64}
local function retail_motion(name,key,state,s)
 local data=s.retail_motion
 if type(data)~='table' then return 0 end
 if name=='clearmotion' then data.wanted=0;s.retail_motion_changed=true;return 1 end
 local bit=type(key)=='string' and motion_bits[string.lower(key)]
 if not bit then return 0 end
 local wanted=math.floor(data.wanted/bit)%2
 local active=math.floor(data.active/bit)%2
 if name=='getmotion' then return wanted==1 and (active==1 and 2 or 1) or -active end
 if type(state)~='number' then return 0 end
 data.wanted=data.wanted+((state==0 and 0 or 1)-wanted)*bit;s.retail_motion_changed=true
 return 1
end

ilt_commands.motion=retail_motion
end
