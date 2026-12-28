# Translated from MajSimai, MajdataPlayAlpha and MiaCode, GPL-3.0
from pathlib import Path
import base64
import json
import math
import random
import re
import subprocess
import tempfile
import time

from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
TEST = ROOT / "tests"
LEVELS = Path.home() / "Downloads/levels"
DATA = ROOT.parent / "MiaCode/assets/reference/slide_data.json"
lua = LuaRuntime(unpack_returned_tuples=True)
for module in (ROOT / "src").glob("*.lua"):
    if module.stem in {"Chart", "Slides", "Judge", "Sensors"}:
        code = module.read_text()
        assert max(len(code),len(code.encode())) <= 180000
        lua.globals()[module.stem] = lua.execute(code)
        print(module.name, len(code))

compare = lua.eval("""function(chart, first, reference)
    local i, bad, example = 0, 0, ""
    for kind,key,flags,t,d,s,shape in reference:gmatch("(%a+),(%w+),(%d+),([^,]+),([^,]+),([^,]+),([^;]*);") do
        i = i + 1
        local n = chart.notes[i]
        local f = n and (n.isBreak and 1 or 0)+(n.isEx and 2 or 0)+(n.star and 4 or 0)+(n.each and 8 or 0)+(n.firework and 16 or 0)
        if not n or n.kind ~= kind or (n.area or n.key) ~= (tonumber(key) or key) or f ~= tonumber(flags)
            or math.abs(n.time-first-t)>1e-6 or math.abs((n.duration or 0)-d)>1e-6
            or math.abs((n.startTime or first)-first-s)>1e-6 or (n.shape or "") ~= shape then
            if bad == 0 then
                example = table.concat({i,kind,key,flags,t,d,s,shape}," ").." vs "..
                    (n and table.concat({n.kind,n.area or n.key,f,n.time-first,n.duration or 0,n.startTime or 0,n.shape or ""}," ") or "missing")
            end
            bad = bad + 1
        end
    end
    return i,bad+math.max(0,#chart.notes-i),example
end""")

def corpus():
    files = sorted(LEVELS.glob("*/maidata.txt"))
    ordinary = [p for p in files if not p.parent.name.startswith("[") and p.read_bytes().count(b"&inote_") >= 4]
    sample = random.Random(51).sample(ordinary, 200)
    for path in sample:
        text = path.read_text(encoding="utf-8-sig")
        offset = re.search(r"(?m)^&first=([^\n]+)", text)
        first = float(offset[1]) if offset else 0
        for level, body in re.findall(r"(?ms)^&inote_(\d+)=(.*?)(?=^&|\Z)", text):
            if body.strip():
                yield path.parent.name, level, first, body

def charts(reference):
    count = total = skipped = bad = errors = touches = holds = 0
    with subprocess.Popen(["dotnet",reference],
                         stdin=subprocess.PIPE,stdout=subprocess.PIPE) as proc:
        for title, level, first, body in corpus():
            proc.stdin.write(base64.b64encode(body.encode())+b"\n")
            proc.stdin.flush()
            chart = lua.globals().Chart.parse(body,first)
            skip, nt, nh, ref = proc.stdout.readline().decode().rstrip("\n").split(" ",3)
            touches += int(nt)
            holds += int(nh)
            size, diff, example = compare(chart,first,ref)
            if diff or int(skip)!=chart.skipped or len(chart.errors):
                print(title,level,size,len(chart.notes),skip,chart.skipped,diff,example,
                      [e.message for e in chart.errors.values()][:4])
            count += 1
            total += size
            skipped += int(skip)
            bad += diff + abs(int(skip)-chart.skipped)
            errors += len(chart.errors)
        proc.stdin.close()
        assert proc.wait()==0
    print(f"200 songs / {count} difficulties / {total} notes ({touches} touch, {holds} touchhold) / {skipped} skipped / {bad} differences / {errors} errors")
    assert not bad and not errors

def geometry():
    data = json.loads(DATA.read_bytes())
    peak = angle = arrows = samples = 0
    trace = lua.eval("""function(name)
        local body = name:sub(1,1).."!"..name:sub(2).."[0##1],E"
        local chart = Chart.parse("(120)"..body,1)
        local j = Judge.new(chart,Slides)
        local path = Slides.get(chart.notes[1].segments)
        for frame=0,120 do
            local set={}
            for _,lane in ipairs(path.lanes) do
                local x,y = lane(frame/120)
                for k in pairs(Sensors.at(x,y,.03)) do set[k]=true end
            end
            j:areas(set,1+frame/120)
        end
        j:areas({},2.1)
        local events = j:update(3)
        return events[#events].grade
    end""")
    for name, spec in (data["slides"] | data["wifi"]).items():
        assert trace(name)=="Critical",name
        path = lua.globals().Slides.get(lua.table_from([name]))
        wifi = "w" in name
        lanes = spec["lane_samples"] if wifi else [spec["samples"]]
        sequences = spec["tri_judge_sequence"] if wifi else [spec["judge_sequence"]]
        assert len(lanes) == len(path.lanes)
        assert path.areas == len(spec["track_arrows"])
        def check(point,x,y,a,field):
            nonlocal peak,angle
            dist = math.hypot(x-point["x"]/240,y-point["y"]/240)
            delta = abs((a-point[field]+180)%360-180)
            assert dist < .01 and delta < .2, (name,point,x,y,a,dist,delta)
            peak,angle = max(peak,dist),max(angle,delta)
        for i,lane in enumerate(lanes,1):
            sample = path.lanes[i]
            for j,point in enumerate(lane):
                check(point,*sample(j/(len(lane)-1)),"angle")
                samples += 1
            seq = path.sequence[i]
            assert len(seq) == len(sequences[i-1])
            for j,g in enumerate(sequences[i-1],1):
                assert set(g)=={seq[j][k] for k in range(1,len(seq[j])+1)}, (name,g,dict(seq[j]))
        index = 0
        for area, group in enumerate(spec["track_arrows"],1):
            for point in group if wifi else reversed(group):
                index += 1
                a = path.arrows[index]
                assert a.area == area and a.index == point.get("image_index"),(name,area,index)
                check(point,a.x,a.y,a.angle,"rotation")
        assert index == len(path.arrows)
        arrows += index
    print(f"{samples} samples / {arrows} arrows / max error {peak:.6f} radii, {angle:.4f}°")

def benchmark(reference):
    result = subprocess.check_output(["dotnet",reference,LEVELS], text=True)
    peak_notes, filename, level = result.strip().split("\t")
    path = Path(filename)
    text = path.read_text(encoding="utf-8-sig")
    offset = re.search(r"(?m)^&first=([^\n]+)", text)
    first = float(offset[1]) if offset else 0
    body = re.search(rf"(?ms)^&inote_{level}=(.*?)(?=^&|\Z)",text)[1]
    chart = lua.globals().Chart.parse(body,first)
    print(f"{path.parent.name} level {level} / peak {peak_notes} notes in one second")
    assert len(chart.errors) == 0
    timed = lua.eval("""function(chart,play)
        local judge = Judge.new(chart,Slides)
        local times, total, burst, pos = {},0,0,1
        for frame=0,math.ceil((chart.endTime+1)*60) do
            local t = frame/60
            if play then
                while chart.notes[pos] and chart.notes[pos].time <= t do
                    local n = chart.notes[pos]
                    if n.area then
                        judge:areas({[n.area]=true},n.time)
                        judge:areas({},n.time)
                    elseif n.kind ~= "slide" then
                        judge:press(n.key,n.time)
                        judge:release(n.key,n.time)
                    end
                    pos = pos+1
                end
            end
            local start = os.clock()
            local events = judge:update(t)
            times[frame+1] = (os.clock()-start)*1000
            burst = math.max(burst,#events)
            total = total+times[frame+1]
        end
        local judged = 0
        for _,n in pairs(judge:result().counts) do judged = judged+n end
        assert(judged==#chart.notes)
        table.sort(times)
        return total/#times, times[math.ceil(#times*.99)], times[#times], burst
    end""")
    for mode in ("timeouts","key presses"):
        avg, p99, peak, burst = timed(chart,mode=="key presses")
        print(f"{mode} 60 fps / {len(chart.notes)} notes / burst {burst} / mean {avg:.6f} ms / p99 {p99:.6f} ms / max {peak:.6f} ms")
        assert peak < .3, peak

def play():
    scripts = ROOT.parent/"MajdataPlayAlpha/Assets/Scripts"
    game = scripts/"Scenes/Game"
    sources = "\n".join((game/"NoteBehaviours"/name).read_text() for name in
                        ["NoteDrop.cs","NoteLongDrop.cs","SlideBase.cs"])
    fps = int(re.search(r"FRAME_LENGTH_SEC = 1f / (\d+)",(scripts/"Misc/Base/MajEnv.cs").read_text())[1])
    frame_counts = dict(re.findall(r"const float (\w+) = ([\d.]+)f? \* FRAME_LENGTH_",sources))
    sec = lambda key: float(frame_counts[key])/fps
    tables = (game/"Utils/SlideTables.cs").read_text()
    stay = lambda shape: float(re.search(f'Name = "{shape}",.*?\\bConst = ([.0-9]+)f',tables,re.S)[1])
    def head_windows(kind):
        limits = [sec(kind+"_JUDGE_SEG_"+tier) for tier in
                  ("1ST_PERFECT_MSEC","2ND_PERFECT_MSEC","3RD_PERFECT_MSEC",
                   "1ST_GREAT_MSEC","2ND_GREAT_MSEC","3RD_GREAT_MSEC")]
        return limits+[sec(kind+"_JUDGE_GOOD_AREA_MSEC")]
    def windows(shape):
        full = sec("SLIDE_JUDGE_SEG_BASE_3RD_PERFECT_MSEC")+min(stay(shape)/4,sec("SLIDE_JUDGE_MAXIMUM_ALLOWED_EXT_LENGTH_MSEC"))
        return [full*.333333,full*.666666,full]+[sec(f"SLIDE_JUDGE_SEG_{tier}_GREAT_MSEC") for tier in ("1ST","2ND","3RD")]
    hold = [float(v) for v in re.findall(r">= (0\.\d+)f => \d",sources)[:3]]
    assert len(hold)==3
    rules = dict(tap=head_windows("TAP"),touch=head_windows("TOUCH"),
                 touchHead=sec("TOUCH_HOLD_HEAD_IGNORE_LENGTH_SEC"),touchTail=sec("TOUCH_HOLD_TAIL_IGNORE_LENGTH_SEC"),
                 slide=windows("line5"),wifiWindow=windows("wifi"),hold=hold,stay=stay("line5"),wifi=stay("wifi"),
                 head=sec("HOLD_HEAD_IGNORE_LENGTH_SEC"),tail=sec("HOLD_TAIL_IGNORE_LENGTH_SEC"),
                 ignore=sec("DELUXE_HOLD_RELEASE_IGNORE_TIME_SEC"),late=sec("SLIDE_JUDGE_GOOD_AREA_MSEC"),
                 inner=(4.335-1.6)/4.335)
    lua.execute((TEST/"play.lua").read_text(),lua.table_from(rules,recursive=True))
    print("Chart, sensors, TouchScreen judgments and scores OK")

if __name__ == "__main__":
    start = time.perf_counter()
    play()
    with tempfile.TemporaryDirectory(dir=TEST) as build:
        subprocess.run(["dotnet","build","Reference.csproj","--artifacts-path",build,
                        "-p:UseSharedCompilation=false","-v:q","--nologo"],cwd=TEST,check=True)
        dll = Path(build)/"bin/Reference/debug/Reference.dll"
        charts(dll)
        geometry()
        benchmark(dll)
    print(f"Total {time.perf_counter()-start:.2f} s")
