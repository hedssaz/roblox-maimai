-- Translated from MajdataPlayAlpha and MajSimai, GPL-3.0
local rules = ...
local function close(x,y)
    assert(math.abs(x-y)<1e-7, tostring(x).." vs "..tostring(y))
end

local function game(slot)
    local c = Chart.parse("(120){4}"..slot..",E",1)
    assert(#c.errors == 0, slot)
    return Judge.new(c,Slides),c.notes
end

local c = Chart.parse("(120){4}1bx-5b[8:1]*-3[160#8:3],2!>4[1##2],3h[#2.5],1-5>8[4:3],2/3`4,Cf,E",0)
local n = c.notes
assert(#n==11 and n[1].star and n[1].isEx and n[1].isBreak and n[2].isBreak)
assert(n[1]==n[2].head and n[1]==n[3].head and not n[1].each and n[2].each and not n[4].head)
close(n[2].duration,.25)
close(n[3].duration,.5625)
close(n[3].startTime,.375)
close(n[4].startTime,1.5)
close(n[4].duration,2)
close(n[5].duration,2.5)
close(n[10].time,2+1/64)
close(c.endTime,3.5)
assert(n[7].segments[2]=="5>8" and n[7].shape=="1-5>8" and c.skipped==0 and n[11].firework)
local joint = Slides.get(n[7].segments)
local left,right = Slides.get({"1-5"}),Slides.get({"5>8"})
assert(joint.areas==left.areas+right.areas-1)
local x,y = joint.lanes[1](#left.arrows/#joint.arrows)
local u,v = right.lanes[1](0)
close(x,u)
close(y,v)
local malformed = Chart.parse("(120){#0.25}1,|| 2,,,\n  9/4,3h[xxx],3,C1fh[4:1],E,5,",-.5)
assert(#malformed.errors==2 and malformed.errors[1].line==2 and malformed.errors[1].column==3)
assert(malformed.skipped==0 and #malformed.notes==4 and malformed.notes[4].kind=="touchhold")
close(malformed.notes[3].time,.25)

for k=1,8 do
    local a = (k-.5)*math.pi/4
    local dx,dy = math.sin(a),-math.cos(a)
    local r = rules.inner
    assert(not Sensors.key(dx*(r-.0001),dy*(r-.0001)))
    assert(Sensors.key(dx*(r+.0001),dy*(r+.0001))==k and Sensors.key(2*dx,2*dy)==k)
    assert(Sensors.at(dx,dy,0)["A"..k] and Sensors.at(dx*.46,dy*.46,0)["B"..k])
    a = (k-1)*math.pi/4
    dx,dy = math.sin(a),-math.cos(a)
    assert(Sensors.at(dx,dy,0)["D"..k] and Sensors.at(dx*.65,dy*.65,0)["E"..k])
end
assert(Sensors.at(0,0,0).C and not Sensors.at(0,0,0).A1)
assert(not Sensors.at(0,-1,0).A1 and Sensors.at(0,-1,.17).A1)

local function grade(j,t)
    local events = j:update(t)
    local e = events[#events]
    assert(e and e.type=="judge")
    return e.grade,e.offset
end
local grades = {"Critical","Perfect","Perfect","Great","Great","Great","Good","Miss"}
local scores = {101,100.75,100.5,80.4,60.4,50.4,40.3,0}
local epsilon = .00001
for i,limit in ipairs(rules.tap) do
    for _,sign in ipairs({-1,1}) do
        for _,side in ipairs({-1,0,1}) do
            local rank = side>0 and i+1 or i
            local delta = sign*(limit+side*epsilon)
            local j = game("1b")
            j:press(1,1+delta)
            local g,d = grade(j,2)
            assert(g==grades[rank],delta.." "..g)
            if g=="Miss" then assert(d==nil) else close(d,delta) end
            close(j:result().achievement,scores[rank])
        end
    end
end
local j = game("1x,1,1")
j:press(1,1.13)
j:areas({A1=true},1.13)
j:release(1,1.14)
j:areas({},1.14)
j:areas({A1=true},1.49)
local e = j:update(3)
assert(#e==3 and e[1].grade=="Critical" and e[2].grade=="Critical" and e[3].grade=="Miss")
assert(j:result().maxCombo==2 and j:result().combo==0)
close(j:result().average,.06)
j = game("1/1")
j:areas({A1=true},1)
j:press(1,1)
assert(#j:update(1)==1 and grade(j,2)=="Miss")

local function hold(gap)
    local h = game("1bh[#1.3]")
    h:areas({A1=true},1)
    h:areas({},1+rules.head)
    h:areas({A1=true},1+rules.head+gap)
    local events = h:update(3)
    assert(#events==5 and events[1].held and not events[2].held and events[3].held and not events[4].held)
    return events[5].grade,h:result().achievement
end
assert(hold(rules.ignore-epsilon)=="Critical" and hold(rules.ignore+epsilon)=="Perfect")
for i,percent in ipairs(rules.hold) do
    local before,after = hold(1-percent-epsilon),hold(1-percent+epsilon)
    assert(before==({"Perfect","Great","Good"})[i] and after==({"Great","Good","Good"})[i])
    local function recover(part)
        local h = game("1h[#1.3]")
        h:press(1,2.3-rules.tail-part)
        return grade(h,3)
    end
    if i==3 then assert(recover(percent-epsilon)=="Miss" and recover(percent+epsilon)=="Good") end
end
j = game("1h[4:2]")
j:press(1,1)
j:release(1,1.4)
assert(grade(j,3)=="Great")
j = game("1h[4:2]")
assert(grade(j,3)=="Miss")

local function line()
    local h = game("1!-5b[0##1]")
    h:areas({A1=true},1)
    h:areas({B1=true},1.05)
    h:areas({C=true},1.1)
    return h
end
for i,limit in ipairs(rules.slide) do
    for _,sign in ipairs({-1,1}) do
        for _,side in ipairs({-1,1}) do
            local rank = side>0 and i+1 or i
            local delta = sign*(limit+side*epsilon)
            local h = line()
            h:areas({B5=true},1.15)
            h:areas({A5=true},2-rules.stay+delta)
            local g,d = grade(h,3)
            assert(g==grades[rank],delta.." "..g)
            close(d,delta)
            close(h:result().achievement,scores[rank])
        end
    end
end
j = line()
assert(grade(j,3)=="Miss")
j = line()
j:areas({B5=true},1.5)
j:areas({},1.6)
assert(grade(j,3)=="Good")
j = game("1!-5[0##1]")
for i,name in ipairs({"A5","B5","C","B1","A1"}) do j:areas({[name]=true},1+i*.12) end
assert(grade(j,3)=="Miss")
for _,side in ipairs({-1,1}) do
    j = game("1!>2[0##1]")
    j:areas({A1=true},.95+side*epsilon)
    j:areas({},.95+side*epsilon+epsilon*.5)
    j:areas({A2=true},1.5)
    assert(grade(j,3)==(side<0 and "Miss" or "Critical"))
    j = line()
    j:areas({B5=true},1.5)
    j:areas({A5=true},2+rules.late+side*epsilon)
    assert(grade(j,3)==(side<0 and "Good" or "Miss"))
end
local function wifi(complete,offset)
    local h = game("1!w5b[0##1]")
    h:areas({A1=true},1)
    h:areas({B1=true,B2=true,B8=complete},1.1)
    h:areas({C=true,B3=true,B7=complete},1.2)
    h:areas({A4=true,A5=true,A6=complete},2-rules.wifi+offset)
    local events = h:update(3)
    if complete then
        assert(#events==5 and events[4].done==4)
        close(events[5].offset,offset)
    end
    return events[#events].grade,h:result().achievement
end
assert(wifi(false,0)=="Miss")
for i,limit in ipairs(rules.wifiWindow) do
    for _,sign in ipairs({-1,1}) do
        for _,side in ipairs({-1,1}) do
            local rank = side>0 and i+1 or i
            local g,score = wifi(true,sign*(limit+side*epsilon))
            assert(g==grades[rank])
            close(score,scores[rank])
        end
    end
end
j = game("1b/2h[4:1],3-7[2:1]")
j:press(1,1)
j:press(2,1)
j:areas({A3=true},1.5)
j:areas({B3=true},2.25)
j:areas({C=true},2.5)
j:areas({B7=true},2.7)
j:areas({A7=true},2.85)
j:update(4)
close(j:result().achievement,101)
assert(j:result().counts.Critical==4 and #j:update(5)==0)

j,n = game("1!-5[0##1]*-5[0##1]")
j:areas({A1=true},1)
j:areas({C=true},1.5)
j:areas({A5=true},2-rules.stay)
e = j:update(3)
assert(e[#e-1].note==n[1] and e[#e].note==n[2] and j:result().counts.Critical==2)
close(j:result().achievement,100)

local diameter = Chart.parse("(120)3?v7[10000:1267],E",0).notes[1]
assert(diameter.shape=="3v7")
x,y = Slides.get(diameter.segments).lanes[1](.5)
close(x,0)
close(y,0)

local iso = Chart.parse("(170){4}E6/E7f,,,,1hx[2:1]/E7,E7,E6,E5,E3h[4:3],E",0)
assert(#iso.notes==8 and iso.notes[2].area=="E7" and iso.notes[2].firework)
assert(iso.notes[3].each and iso.notes[4].each and not iso.notes[5].each)
assert(iso.notes[8].area=="E3" and iso.notes[8].kind=="touchhold")
close(iso.notes[8].duration,180/170)
close(iso.endTime,660/170)

for _,slot in ipairs({"E3bxf","E3bxhf[#0.4]"}) do
    local function check(delta,rank)
        local h,notes = game(slot)
        assert(notes[1].firework and notes[1].isEx and notes[1].isBreak)
        h:areas({E3=true},1+delta)
        local g,d = grade(h,2)
        assert(g==grades[rank],slot.." "..delta.." "..g)
        if rank~=8 then close(d,delta) end
        close(h:result().achievement,scores[rank])
    end
    check(-rules.touch[1]-epsilon,8)
    check(-rules.touch[1],1)
    check(-rules.touch[1]+epsilon,1)
    for i,limit in ipairs(rules.touch) do
        check(limit-epsilon,i)
        check(limit,i)
        check(limit+epsilon,i+1)
    end
end

local function touchGap(gap)
    local h,notes = game("C2h[#1.45]")
    assert(notes[1].area=="C")
    h:areas({C=true},1)
    h:areas({},1+rules.touchHead)
    h:areas({C=true},1+rules.touchHead+gap)
    local events = h:update(3)
    assert(#events==5 and events[1].held and not events[2].held and events[3].held and not events[4].held)
    return events[5].grade
end
assert(touchGap(rules.ignore-epsilon)=="Critical" and touchGap(rules.ignore+epsilon)=="Perfect")
for i,percent in ipairs(rules.hold) do
    if i==3 then
        local function recover(part)
            local h = game("C1h[#1.45]")
            h:areas({C=true},2.45-rules.touchTail-part)
            return grade(h,3)
        end
        assert(recover(percent-epsilon)=="Miss" and recover(percent+epsilon)=="Good")
    else
        assert(touchGap(1-percent-epsilon)==({"Perfect","Great"})[i])
        assert(touchGap(1-percent+epsilon)==({"Great","Good"})[i])
    end
end

j,n = game("A1/1")
j:areas({A1=true},1)
e = j:update(2)
assert(n[1].each and n[2].each and #e==2 and e[1].note==n[2] and e[2].grade=="Miss")
j = game("A1/A2h[4:2]")
j:press(1,1)
j:press(2,1)
j:update(3)
assert(j:result().counts.Miss==2)
j = game("E6/E7f")
j:areas({E6=true},1)
j:update(2)
assert(j:result().counts.Critical==1 and j:result().counts.Miss==1)

-- Two of four heads are reached from B1. The third press fixes the fourth grade.
j = game("B1/B2/B3/B4/D7")
j:areas({B1=true},1)
assert(#j:update(1)==2)
j:areas({B3=true},1.23)
e = j:update(2)
assert(#e==3 and e[1].grade=="Great" and e[2].grade=="Great" and e[3].grade=="Miss")
close(e[2].offset,.23)
j = game("B8/B1/E1/C/D1")
j:areas({B1=true},1)
assert(#j:update(1)==5)

-- The non-hold center connects the heads, while the two bodies are independent.
j = game("B1h[#1.45]/C/B5h[#1.45]")
j:areas({B1=true},1)
j:update(3)
assert(j:result().counts.Critical==2 and j:result().counts.Good==1)
j = game("B1h[#1.45]/B2h[#1.45]/B3h[#1.45]")
j:areas({B1=true,B3=true},1)
j:update(3)
assert(j:result().counts.Critical==3)
j = game("B1h[#1.45]/B2h[#1.45]/B3h[#0.5]")
j:areas({B1=true,B3=true},1)
j:update(3)
assert(j:result().counts.Critical==2 and j:result().counts.Good==1)

j = game("1!-5[0##1],C")
j:areas({A1=true},1)
j:areas({B1=true},1.25)
j:areas({C=true},1.5)
j:areas({B5=true},1.7)
j:areas({A5=true},2-rules.stay)
j:update(3)
assert(j:result().counts.Critical==2)
j = game("1/E6/C1h[#1]")
j:press(1,1.01)
j:areas({C=true},1.1)
j:update(3)
close(j:result().achievement,75)
close(j:result().average,.01)
