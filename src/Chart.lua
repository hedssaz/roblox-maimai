-- Translated from MajSimai 3.0.1 (MajdataPlayAlpha), GPL-3.0
local Chart = {}

-- MajSimai stores the tempo and subdivision as single precision, then accumulates seconds in double.
local function single(n)
    local mantissa, exponent = math.frexp(n)
    return math.ldexp(math.floor(mantissa * 16777216 + 0.5), exponent - 24)
end

local function duration(body, bpm)
    local wait, tempo
    local delay, rest = body:match("^([%d.]+)##(.+)$")
    if delay then
        wait, body = tonumber(delay), rest
        if not wait then return end
    end
    local rate, value = body:match("^([%d.]*)#(.+)$")
    if rate then
        tempo = rate == "" and bpm or tonumber(rate)
        if not tempo or tempo <= 0 then return end
        wait, body = wait or 60 / tempo, value
    end
    local div, beats = body:match("^(%d+):(%d+)$")
    if div and tonumber(div) > 0 then
        return 240 / (tempo or bpm) / tonumber(div) * tonumber(beats), wait
    end
    if wait and body:match("^[%d.]+$") then return tonumber(body), wait end
end

local function validShape(key, op, target)
    local delta = (tonumber(target:sub(-1)) - key) % 8
    if op == "V" then
        local turn = (tonumber(target:sub(1, 1)) - key) % 8
        return (turn == 6 and delta >= 1 and delta <= 4)
            or (turn == 2 and delta >= 4 and delta <= 7)
    end
    if op == "-" then return delta >= 2 and delta <= 6 end
    if op == "^" then return delta ~= 0 and delta ~= 4 end
    if op == "w" or op == "s" or op == "z" then return delta == 4 end
    return true
end

local function slideParts(key, tail, bpm)
    local segments, total, wait, lengths = {}, 0, nil, 0
    while tail ~= "" do
        local op, target, rest = tail:match("^(V)([1-8][1-8])(.*)$")
        if not op then op, target, rest = tail:match("^([pq][pq]?)([1-8])(.*)$") end
        if not op then op, target, rest = tail:match("^([<>%^vszw%-])([1-8])(.*)$") end
        if not op or op == "pq" or op == "qp" or not validShape(key, op, target) then return end
        segments[#segments + 1] = key .. op .. target
        key = tonumber(target:sub(-1))
        tail = rest
        local body, more = tail:match("^%[([^%]]+)%](.*)$")
        if body then
            local seconds, delay = duration(body, bpm)
            if not seconds then return end
            total, wait, lengths = total + seconds, wait or delay, lengths + 1
            tail = more
        elseif lengths > 0 then
            return
        end
        if op == "w" and (#segments > 1 or tail ~= "") then return end
    end
    if lengths ~= 1 and lengths ~= #segments or lengths == 0 then return end
    return segments, total, wait or 60 / bpm
end

local function tap(key, time, br, ex, star)
    return {kind="tap", key=key, time=time, isBreak=br, isEx=ex, star=star, each=false}
end

function Chart.parse(text, first)
    local notes, errors = {}, {}
    local chart = {notes=notes, errors=errors, skipped=0, endTime=0}
    local bpm, div, time = 120, 4, first or 0
    local heads, paths
    local function problem(pos, message)
        local prefix = text:sub(1, pos - 1)
        local _, lines = prefix:gsub("\n", "")
        errors[#errors+1] = {line=lines+1, column=#prefix:match("[^\n]*$")+1, message=message}
    end
    local function add(note)
        notes[#notes+1] = note
        if note.kind == "slide" then paths = paths + 1 else heads = heads + 1 end
        local finish = (note.startTime or note.time) + (note.duration or 0)
        if #notes == 1 or finish > chart.endTime then chart.endTime = finish end
        return note
    end
    local function read(raw, pos, t, shared, continuation)
        if raw:match("^[1-8A-E].*m") or raw:match("^[1-8][PQKABC]") then
            chart.skipped = chart.skipped + 1
            return
        end
        local area = raw:match("^[ABDE][1-8]") or raw:match("^C[1-8]?")
        local key = tonumber(raw:match("^[1-8]"))
        if not key and not area then return problem(pos, "Invalid note "..raw) end
        local ex = raw:find("x", 1, true) ~= nil
        local tail = raw:sub(area and #area+1 or 2):gsub("[xb@!%?%$fc]", "")
        local hold = tail:sub(1,1) == "h"
        if not continuation and (area or hold or tail == "") then
            local br = raw:find("b",1,true) ~= nil
            if not area and not hold then
                return add(tap(key,t,br,ex,raw:find("$",1,true) ~= nil))
            end
            local note = {time=t,each=false,isBreak=br,isEx=ex}
            if area then
                note.kind = hold and "touchhold" or "touch"
                note.area = area:sub(1,1) == "C" and "C" or area
                note.firework = raw:find("f",1,true) ~= nil
            else
                note.kind, note.key = "hold", key
            end
            if hold then
                local body = tail:match("^h%[([^%]]+)%]+$")
                note.duration = tail == "h" and 0 or (body and duration(body,bpm))
                if not note.duration then return problem(pos, "Invalid hold "..raw) end
            elseif tail ~= "" then
                return problem(pos, "Invalid touch "..raw)
            end
            return add(note)
        end
        local br = raw:match("^[1-8][hxb@!%?%$fc]*b") ~= nil
        local star = raw:find("$", 1, true) ~= nil
        local segments, seconds, delay = slideParts(key, tail, bpm)
        if not segments then return problem(pos, "Invalid slide "..raw) end
        if not continuation and not raw:find("[!?]") then
            shared = add(tap(key,t,br,ex,star or not raw:find("@")))
        end
        local pathBreak = raw:match("[<>%^vVszwpq%-].-b%[") or raw:match("[<>%^vVszwpq%-].-b$")
        add({kind="slide", key=key, time=t, startTime=t+delay, duration=seconds,
            isBreak=pathBreak ~= nil, each=false, head=shared, segments=segments,
            shape=key .. tail:gsub("%b[]", "")})
        return shared
    end
    local function group(raw, pos, t)
        local start = #notes+1
        heads, paths = 0, 0
        local pair = raw:match("^%s*([1-8]%s*[1-8])%s*$")
        if pair then
            read(pair:sub(1,1),pos,t)
            read(pair:sub(-1),pos+#pair-1,t)
        else
            for offset, part in (raw.."/"):gmatch("()([^/]*)/") do
                local head, key
                for index, branch in (part.."*"):gmatch("()([^*]*)%*") do
                    local p = pos + offset + index - 2 + (branch:find("%S") or 1) - 1
                    local token = branch:gsub("%s","")
                    if index == 1 then
                        key = token:sub(1,1)
                        head = read(token,p,t)
                    else
                        read(key..token,p,t,head,true)
                    end
                end
            end
        end
        for i=start,#notes do
            local n = notes[i]
            n.each = (n.kind == "slide" and paths or heads) > 1
        end
    end

    local clean = text:gsub("||[^\r\n]*", function(s) return string.rep(" ", #s) end)
    for pos, slot in (clean..","):gmatch("()([^,]*),") do
        local p = slot:find("%S")
        while p do
            local c = slot:sub(p,p)
            if c == "(" or c == "{" then
                local stop = slot:find(c == "(" and ")" or "}",p+1,true)
                local value = slot:sub(p+1,(stop or 1)-1):gsub("%s","")
                local n = tonumber(value:match("^#?([%d.]+)$") or "")
                if not n or n <= 0 or not stop then
                    problem(pos+p-1,"Invalid timing declaration")
                elseif c == "(" then
                    bpm = single(n)
                elseif value:sub(1,1) == "#" then
                    div = single(240 / single(bpm * single(n)))
                else
                    div = single(n)
                end
                p = stop and slot:find("%S",stop+1)
            elseif slot:find("^<[HS][SV]%*",p) then
                local stop = slot:find(">",p,true)
                p = stop and slot:find("%S",stop+1)
            else
                break
            end
        end
        if p then
            local raw = slot:sub(p)
            if raw:match("^E%s*$") or raw:match("^E%s*[\r\n]") then break end
            local t = time
            for offset, chord in (raw.."`"):gmatch("()([^`]*)`") do
                group(chord,pos+p+offset-2,t)
                t = t + 1.875 / bpm
            end
        end
        time = time + 240 / bpm / div
    end
    -- A fake each can cross the following comma at very fine subdivisions.
    for i=2,#notes do
        local n, j = notes[i], i
        while j > 1 and notes[j-1].time > n.time do
            notes[j] = notes[j-1]
            j = j-1
        end
        notes[j] = n
    end
    return chart
end

return Chart
