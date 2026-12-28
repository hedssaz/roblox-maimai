-- Translated from MajdataPlayAlpha NoteBehaviours, Judging and ObjectCounter, GPL-3.0
local Judge = {}
Judge.__index = Judge

-- Break scores distinguish both Perfect tiers and all three Great tiers.
local names = {"Critical","Perfect","Perfect","Great","Great","Great","Good","Miss"}
local value = {tap=500, hold=1000, slide=1500, touch=500, touchhold=1000}
local normal = {1,1,1,.8,.8,.8,.5,0}
local base = {2500,2500,2500,2000,1500,1250,1000,0}
local extra = {100,75,50,40,40,40,30,0}
local eps = 1e-9
local keys = {"A1","A2","A3","A4","A5","A6","A7","A8"}

local function score(j,n,rank,offset,batch,event)
    local count = batch and #batch or 1
    local grade = names[rank]
    j.counts[grade] = j.counts[grade]+count
    if n.isBreak then
        j.points = j.points+base[rank]*count
        j.bonus = j.bonus+extra[rank]*count
    else
        j.points = j.points+value[n.kind]*normal[rank]*count
    end
    if rank == 8 then
        j.combo = 0
    else
        j.combo = j.combo+count
        j.maxCombo = math.max(j.combo,j.maxCombo)
        if (n.kind == "tap" or n.kind == "hold") and offset then
            j.sum = j.sum+offset
            j.samples = j.samples+1
        end
    end
    if not batch then
        event.grade,event.offset = grade,offset
        j.events[#j.events+1] = event
        return
    end
    if rank ~= 8 then
        for i=1,count do batch[i].grade,batch[i].offset = grade,offset end
    end
    if #j.events == 0 then
        j.events = batch
    else
        for i=1,count do j.events[#j.events+1] = batch[i] end
    end
end

local tapFrames = {1,2,3,4,5,6}
local touchFrames = {9,10.5,12,13,14,15}
local function headRank(n,delta)
    if n.isEx and not n.area then return 1 end
    local frames = math.abs(delta)*60
    local limits = n.area and touchFrames or tapFrames
    for rank=1,6 do
        if frames <= limits[rank]+eps then return rank end
    end
    return 7
end

-- NoteLoader.TOUCH_GROUPS, with wraparound at the top of the panel.
local neighbors = {C={}}
local zones = {}
for i=1,8 do
    local left, right = (i+6)%8+1, i%8+1
    neighbors["A"..i] = {"D"..i,"D"..right,"E"..i,"E"..right,"B"..i}
    neighbors["B"..i] = {"E"..i,"E"..right,"B"..left,"B"..right,"A"..i,"C"}
    neighbors["D"..i] = {"A"..i,"A"..left,"E"..i}
    neighbors["E"..i] = {"D"..i,"A"..i,"A"..left,"B"..i,"B"..left}
    neighbors.C[i] = "B"..i
    zones[i],zones[i+8],zones[i+17],zones[i+25] = "A"..i,"B"..i,"D"..i,"E"..i
end
zones[17] = "C"

-- Heads share a group across both kinds. Only touch holds can connect their bodies.
local function groupNotes(notes,groups)
    if #notes < 2 then return end
    local byArea = {}
    for _,n in ipairs(notes) do
        local members = byArea[n.area] or {}
        members[#members+1] = n
        byArea[n.area] = members
    end
    for _,n in ipairs(notes) do
        if not groups[n] then
            local group = {hits=0}
            local function collect(area)
                local members = byArea[area]
                if not members then return end
                byArea[area] = nil
                for _,m in ipairs(members) do
                    group[#group+1],groups[m] = m,group
                end
                for _,near in ipairs(neighbors[area]) do collect(near) end
            end
            collect(n.area)
        end
    end
end

local function held(j,n,t)
    if not n.area then return j.down[n.key] end
    if j.touch[n.area] then return true end
    local group = j.bodies[n]
    if not group then return false end
    local down, live = 0,0
    for _,m in ipairs(group) do
        if m.time+m.duration > t then
            live = live+1
            if j.touch[m.area] then down = down+1 end
        end
    end
    return down*2 > live
end

local function holdRank(h)
    local body = h.note.duration-h.head-.2
    local rank = h.rank
    if body <= eps then return rank end
    local fraction = 1-h.lost/body
    if rank == 8 then return fraction+eps >= .05 and 7 or 8 end
    if fraction+eps < .33 then return 7 end
    if fraction+eps < .67 then return rank == 1 and 5 or 4 end
    if rank == 1 and h.lost > eps then return 2 end
    return math.min(rank,4)
end

local function measureGap(h,t)
    local n = h.note
    local left = math.max(h.up,n.time+h.head)
    local right = math.min(t,n.time+n.duration-.2)
    local gap = right-left
    if gap > 2/60+eps or (h.missed and gap > 0) then h.lost = h.lost+gap end
    h.missed = false
end

local function holdState(j,h,down,t)
    if down == h.down then return end
    if down then measureGap(h,t) else h.up = t end
    h.down = down
    j.events[#j.events+1] = {type="hold",note=h.note,held=down}
end

local function finishHold(j,h,t)
    if h.down then holdState(j,h,false,t) else measureGap(h,t) end
    score(j,h.note,holdRank(h),h.offset,nil,h.event)
    j.holds[h.note] = nil
    local group = j.bodies[h.note]
    if group then
        for _,n in ipairs(group) do
            if j.holds[n] and n.time+n.duration > t then
                holdState(j,j.holds[n],held(j,n,t),t)
            end
        end
    end
end

local function hit(j,event,t,miss)
    local n = event.note
    local zone = n.area or n.key
    j.nextKey[zone] = j.nextKey[zone]+1
    local delta = t-n.time
    local rank = miss and 8 or headRank(n,delta)
    if n.kind == "tap" or n.kind == "touch" then
        score(j,n,rank,not miss and delta or nil,nil,event)
        return
    end
    local h = {note=n,event=event,rank=rank,down=false,up=n.time,lost=0,
        missed=true,offset=delta,head=n.area and .25 or .1}
    j.holds[n] = h
    if held(j,n,t) then
        holdState(j,h,true,t)
        -- The head has its own grade, which decides the sound of the first press.
        if not miss then j.events[#j.events].head = names[rank] end
    end
    if t >= n.time+n.duration then finishHold(j,h,t) end
end

local function touchHead(j,area,t)
    local queue = j.queues[area]
    local e = queue and queue[j.nextKey[area]]
    if e and t >= e.note.time-.15-eps and t <= e.note.time+.3+eps then return e end
end

local function acceptTouch(j,event,t)
    hit(j,event,t,false)
    local group = j.heads[event.note]
    if not group then return end
    group.hits = group.hits+1
    if group.hits*2 <= #group then return end
    -- The press that crosses half fixes the grade and offset of the remaining heads.
    for _,n in ipairs(group) do
        local pending = touchHead(j,n.area,t)
        if pending and pending.note == n then hit(j,pending,t,false) end
    end
end

local function touchPresses(j,old,t)
    local direct = {}
    for _,area in ipairs(zones) do
        if j.touch[area] and not old[area] and j.keyTime[area] ~= t then
            local event = touchHead(j,area,t)
            if event then direct[#direct+1] = event end
        end
    end
    for _,event in ipairs(direct) do
        if touchHead(j,event.note.area,t) == event then acceptTouch(j,event,t) end
    end
    -- TouchScreen also reaches immediate neighbors of a directly judged touch.
    for _,event in ipairs(direct) do
        local n = event.note
        for _,area in ipairs(neighbors[n.area]) do
            local e = touchHead(j,area,t)
            if e and math.abs(e.note.time-n.time) <= .001+eps then acceptTouch(j,e,t) end
        end
    end
end

local function switch(j,key,t)
    local down = j.buttons[key] or j.touch[keys[key]] or false
    if down == j.down[key] then return end
    j.down[key] = down
    for n,h in pairs(j.holds) do
        if n.key == key then holdState(j,h,down,t) end
    end
    if down then
        local event = j.queues[key][j.nextKey[key]]
        if event and math.abs(t-event.note.time) <= .15+eps then
            j.keyTime[keys[key]] = t
            hit(j,event,t,false)
        end
    end
end

local function contact(group,set)
    for i=1,#group do
        if set[group[i]] then return group[i] end
    end
end

-- An intermediate area completes on release or entry into the next area.
-- Play allows one area of look-ahead, except at mandatory corners.
local function advanceLane(lane,groups,set)
    local i = lane.next
    while i <= #groups do
        local area = groups[i]
        local on = lane.on or contact(area,set)
        if i == #groups then
            if on then lane.next, lane.done = i+1,i end
            return
        end
        local nextOn
        if on or not area.required then nextOn = contact(groups[i+1],set) end
        if nextOn then
            i = i+1
            lane.next, lane.on, lane.done = i,nextOn,i
        elseif on and not set[on] then
            lane.done = i
            i = i+1
            lane.next, lane.on = i,nil
        else
            if on then lane.on, lane.done = on,i end
            return
        end
    end
end

local function slideRank(delta,stay)
    local frames = math.abs(delta)*60
    local perfect = 14+math.min(stay*15,22)
    if frames <= perfect*.333333+eps then return 1 end
    if frames <= perfect*.666666+eps then return 2 end
    if frames <= perfect+eps then return 3 end
    if frames <= 21+eps then return 4 end
    if frames <= 25+eps then return 5 end
    if frames <= 29+eps then return 6 end
    return 7
end

local function trace(j,state,t)
    local done,remaining = state.count,0
    for i=1,#state.sequence do
        local lane = state[i]
        advanceLane(lane,state.sequence[i],j.touch)
        done = math.min(done,lane.done)
        remaining = math.max(remaining,state.count+1-lane.next)
    end
    state.remaining = remaining
    local n = state.note
    if done > state.done then
        state.done = done
        for i=1,#state.batch do
            j.events[#j.events+1] = {type="slide",note=state.batch[i].note,done=done}
        end
    end
    if remaining == 0 then
        local stay = state.sequence.stay*n.duration
        local delta = t-(n.startTime+n.duration-stay)
        score(j,n,slideRank(delta,stay),delta,state.batch)
        j.sliding[n] = nil
    end
end

-- A frame can cross a hold end, a key deadline and several slide starts.
-- Consume them in song order even when the caller jumps ahead.
local function advance(j,t)
    local i = j.cursor
    local item = j.timeline[i]
    while item and item.at <= t do
        local n,at = item.note,item.at
        if item.timeout and t <= at+eps then break end
        if item.open then
            j.sliding[n] = item.open
            trace(j,item.open,at)
        elseif n.kind == "slide" then
            local state = j.sliding[n]
            if state then
                score(j,n,state.remaining == 1 and 7 or 8,nil,state.batch)
                j.sliding[n] = nil
            end
        elseif item.timeout then
            local zone = n.area or n.key
            local event = j.queues[zone][j.nextKey[zone]]
            if event and event.note == n then hit(j,event,at,true) end
        elseif j.holds[n] then
            finishHold(j,j.holds[n],at)
        end
        i = i+1
        item = j.timeline[i]
    end
    j.cursor = i
end

function Judge.new(chart,Slides)
    local j = setmetatable({
        sliding={}, holds={}, buttons={}, touch={}, down={}, queues={}, nextKey={},
        heads={}, bodies={}, keyTime={},
        timeline={}, cursor=1, events={}, points=0, bonus=0, total=0, breaks=0,
        combo=0, maxCombo=0, counts={Critical=0,Perfect=0,Great=0,Good=0,Miss=0}, sum=0, samples=0
    },Judge)
    for k=1,8 do j.queues[k],j.nextKey[k],j.down[k] = {},1,false end
    local timeline = j.timeline
    local function schedule(n,at,timeout,open)
        timeline[#timeline+1] = {note=n,at=at,timeout=timeout,open=open,order=#timeline}
    end
    local previous
    local heads,bodies = {},{}
    local function groupChord()
        groupNotes(heads,j.heads)
        groupNotes(bodies,j.bodies)
        heads,bodies = {},{}
    end
    for _,n in ipairs(chart.notes) do
        j.total = j.total+(n.isBreak and 2500 or value[n.kind])
        if n.isBreak then j.breaks = j.breaks+1 end
        if n.kind == "slide" then
            -- Coincident copies of a path share one set of sensors and one deadline.
            local p = previous and previous.note
            if not p or p.time ~= n.time or p.startTime ~= n.startTime or p.duration ~= n.duration
                or p.isBreak ~= n.isBreak or p.shape ~= n.shape or not n.shape then
                local path = Slides.get(n.segments)
                previous = {note=n,sequence=path.sequence,count=path.areas,done=0,batch={}}
                for i=1,#path.sequence do previous[i] = {next=1,done=0} end
                schedule(n,n.time-.05,false,previous)
                schedule(n,n.startTime+n.duration+.6,true)
            end
            local batch = previous.batch
            batch[#batch+1] = {type="judge",note=n,grade="Miss"}
        else
            local zone = n.area or n.key
            if n.area then
                if not j.queues[zone] then j.queues[zone],j.nextKey[zone] = {},1 end
                if heads[1] and heads[1].time ~= n.time then groupChord() end
                heads[#heads+1] = n
                if n.kind == "touchhold" then bodies[#bodies+1] = n end
            end
            local queue = j.queues[zone]
            queue[#queue+1] = {type="judge",note=n,grade="Miss"}
            schedule(n,n.time+(n.area and .3 or .15),true)
            if n.duration then schedule(n,n.time+n.duration,false) end
        end
    end
    groupChord()
    table.sort(timeline,function(a,b)
        if a.at ~= b.at then return a.at < b.at end
        if a.timeout ~= b.timeout then return b.timeout end
        return a.order < b.order
    end)
    return j
end

function Judge:press(key,time)
    advance(self,time)
    self.buttons[key] = true
    switch(self,key,time)
end

function Judge:release(key,time)
    advance(self,time)
    self.buttons[key] = false
    switch(self,key,time)
end

function Judge:areas(set,time)
    advance(self,time)
    local touch = {}
    for name,on in pairs(set) do if on then touch[name] = true end end
    local old = self.touch
    self.touch = touch
    for key=1,8 do switch(self,key,time) end
    for _,state in pairs(self.sliding) do trace(self,state,time) end
    touchPresses(self,old,time)
    for n,h in pairs(self.holds) do
        if n.area then holdState(self,h,held(self,n,time),time) end
    end
end

function Judge:update(time)
    advance(self,time)
    local events = self.events
    self.events = {}
    return events
end

function Judge:result()
    local counts = {}
    for name,count in pairs(self.counts) do counts[name] = count end
    return {achievement=100*self.points/math.max(1,self.total)+self.bonus/math.max(1,self.breaks*100),
        combo=self.combo,maxCombo=self.maxCombo,counts=counts,average=self.sum/math.max(1,self.samples)}
end

return Judge
