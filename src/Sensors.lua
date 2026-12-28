-- Translated from MajdataPlayAlpha ScreenTouchMapper, JudgeAreas and WideTouchAreas, GPL-3.0
local Sensors = {}
local sourceRing = 4.335
local inner = (sourceRing - 1.6) / sourceRing
local step = 0.125 / 4.8
local zones = {}

-- Boundary vertices of the five collider meshes, before the Init scene transform.
local A = {2.120256,1.29928, 2.004719,1.478614, 1.300943,.952039, 1.30053,.727795,
    1.336207,.641237, 1.371884,.554679, 1.401192,.482564, 1.430501,.410449,
    1.593672,.245906, 2.463311,.363903, 2.433419,.540234, 2.313523,.923573}
local B = {1.213297,.490707, 1.115504,.725222, 1.073558,.725222, .756555,.725222,
    .633842,.600329, .633842,.267105, .877328,.021679, 1.038919,.021679, 1.300919,.279573}
local C = {.200254,-.480311, .482047,-.199425, .482047,.20026, .200254,.479532,
    .029968,.479532, .029968,-.480311}
local D = {2.491906,.000249, 2.471876,.320876, 2.067223,.26214, 1.635153,.199343,
    1.829966,.000122, 1.635722,-.197556, 2.067223,-.263554, 2.475411,-.315664}
local E = {1.098899,0, 1.433727,-.334828, 1.768555,0, 1.433727,.334828}

local function zone(name, angle, distance, radius, mesh, rotation)
    local x = math.sin(angle)*distance/sourceRing
    local y = -math.cos(angle)*distance/sourceRing
    local scale = 2.1432761/4.8
    local s, c = math.sin(rotation)*scale, math.cos(rotation)*scale
    local poly, reach = {}, 0
    for j=1,#mesh,2 do
        local u,v = mesh[j],mesh[j+1]
        local px,py = s*u-c*v, -c*u-s*v
        poly[j],poly[j+1] = px,py
        reach = math.max(reach, math.sqrt((x-px)^2+(y-py)^2))
    end
    zones[#zones+1] = {name=name,x=x,y=y,r=radius/sourceRing,reach=reach,poly=poly}
end

zone("C",0,0,1.8,C,math.pi/2)
zone("C",0,0,1.8,C,-math.pi/2)
for i=1,8 do
    local a = (i-1)*math.pi/4
    zone("A"..i,a+math.pi/8,3.6*1.205,1.66,A,a+math.pi/4)
    zone("B"..i,a+math.pi/8,2,1.4,B,a+math.pi/4)
    zone("D"..i,a,3.8,1.8,D,a)
    zone("E"..i,a,i%2 == 1 and 2.8114 or 2.817962,1.4,E,a)
end

local function overlaps(poly,x,y,r)
    local inside = false
    local u,v = poly[#poly-1],poly[#poly]
    for j=1,#poly,2 do
        local a,b = poly[j],poly[j+1]
        local dx,dy = a-u,b-v
        local t = math.min(1,math.max(0,((x-u)*dx+(y-v)*dy)/(dx*dx+dy*dy)))
        if (u+t*dx-x)^2+(v+t*dy-y)^2 <= r*r then return true end
        if (v>y) ~= (b>y) and x < u+(y-v)*dx/dy then inside = not inside end
        u,v = a,b
    end
    return inside
end

function Sensors.at(x,y,radius)
    local set = {}
    local r = math.ceil((radius or 0)/step)*step
    for i=1,#zones do
        local z = zones[i]
        local d = (x-z.x)^2+(y-z.y)^2
        if d <= z.r*z.r or (d <= (z.reach+r)^2 and overlaps(z.poly,x,y,r)) then
            set[z.name] = true
        end
    end
    if x*x+y*y > (5.4/4.8)^2 then
        local angle = math.deg(math.atan2(x,-y))%360
        local edge = math.floor((angle+22.5)/45)
        if math.abs(angle-45*edge) <= 8 then
            set["D"..(edge%8+1)] = true
        else
            set["A"..(math.floor(angle/45)+1)] = true
        end
    end
    return set
end

function Sensors.key(x,y)
    if x*x+y*y < inner*inner then return nil end
    return math.floor((math.atan2(x,-y)*4/math.pi+1e-12)%8)+1
end

return Sensors
