-- 画面、声音和操作。StarterPlayerScripts 里的 LocalScript；读谱、轨迹、判定在 ReplicatedStorage.Ring 里。
-- 音符怎么飞、怎么淡入照 MajdataPlayAlpha 的 NoteBehaviours，GPL-3.0。
local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local library = ReplicatedStorage:WaitForChild("Ring")
local function need(name)
	return require(library:WaitForChild(name))
end
local Chart, Slides, Sensors, Judge = need("Chart"), need("Slides"), need("Sensors"), need("Judge")
local Sprites, song = need("Sprites"), need("Song")

local player = Players.LocalPlayer
local KEYS = { W = 1, E = 2, D = 3, C = 4, X = 5, Z = 6, A = 7, Q = 8 }
local LETTERS = { "W", "E", "D", "C", "X", "Z", "A", "Q" }
local FINGER = 0.5 / 4.8 -- 手指的半径，圈的半径是 1
local EDGE, INNER, GROW = 4.8, 1.225, 0.265 -- 圈的半径、音符冒出来的位置、变大的快慢
local LEAD = 2 -- 开始前空几秒
local CENTER, MIDDLE = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
local WHITE, DARK = Color3.new(1, 1, 1), Color3.fromRGB(16, 16, 24)
local PINK, YELLOW = Color3.fromRGB(255, 88, 150), Color3.fromRGB(255, 212, 60)
local ORANGE, BLUE, GREEN = Color3.fromRGB(255, 120, 50), Color3.fromRGB(70, 205, 255), Color3.fromRGB(90, 220, 110)
local GREY = Color3.fromRGB(150, 150, 165)
local GRADES = {
	{ "Critical", "critical", YELLOW }, { "Perfect", "perfect", ORANGE }, { "Great", "great", PINK },
	{ "Good", "good", GREEN }, { "Miss", "miss", GREY },
}
local gradeSprite, gradeColor = {}, {}
for _, grade in ipairs(GRADES) do
	gradeSprite[grade[1]], gradeColor[grade[1]] = grade[2], grade[3]
end

local settings = { speed = 7.5, offset = 0, chart = song.charts[1] } -- offset：毫秒，正数是音符晚一点到

local function make(class, parent, properties)
	local object = Instance.new(class)
	for name, value in pairs(properties) do
		object[name] = value
	end
	object.Parent = parent
	return object
end

local function direction(key)
	local angle = math.rad(45 * key - 112.5)
	return math.cos(angle), math.sin(angle)
end

local DISTANCE = { A = 4.0, B = 2.2, C = 0, D = 4.1, E = 3.1 }
local function spot(area) -- 触摸区的中心
	local ring, index = area:sub(1, 1), tonumber(area:sub(2)) or 1
	local angle = math.rad(45 * index - ((ring == "A" or ring == "B") and 112.5 or 135))
	local radius = DISTANCE[ring] / EDGE
	return math.cos(angle) * radius, math.sin(angle) * radius
end

---------------------------------------------------------------- 底图

StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
GuiService.TouchControlsEnabled = false
local playerGui = player:WaitForChild("PlayerGui")
playerGui.ScreenOrientation = Enum.ScreenOrientation.Sensor

local gui = make("ScreenGui", playerGui, { Name = "Ring", IgnoreGuiInset = true, ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
local back = make("Frame", gui, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = DARK, BorderSizePixel = 0, Active = true })
local box = make("Frame", back, { Size = UDim2.fromScale(1, 1), Position = MIDDLE, AnchorPoint = CENTER, BackgroundTransparency = 1 })
make("UIAspectRatioConstraint", box, { AspectRatio = 1 })
-- field 的边长正好是圈的直径，里面的位置都按圈的半径算。
local field = make("Frame", box, { Name = "Field", Size = UDim2.fromScale(0.88, 0.88), Position = MIDDLE, AnchorPoint = CENTER, BackgroundTransparency = 1 })

local function place(object, x, y)
	object.Position = UDim2.fromScale(0.5 + x / 2, 0.5 + y / 2)
end

local function resize(object, width, height)
	object.Size = UDim2.fromScale(width / 2, height / 2)
end

local function pixels(size) -- 皮肤里的像素换成屏幕像素
	return size * field.AbsoluteSize.X / 960
end

local function circle(parent, color, thickness)
	local frame = make("Frame", parent, { AnchorPoint = CENTER, Position = MIDDLE, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
	make("UICorner", frame, { CornerRadius = UDim.new(1, 0) })
	return frame, make("UIStroke", frame, { Color = color, Thickness = thickness })
end

local outline, outlineStroke = circle(field, WHITE, 3)
outline.BackgroundTransparency, outline.BackgroundColor3 = 0, Color3.fromRGB(26, 26, 40)

local layers = {}
for order, name in ipairs({ "center", "slides", "guides", "notes", "stars", "effects", "texts", "menu" }) do
	layers[name] = make("Frame", field, { Name = name, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = order + 1 })
end

local function text(parent, y, height, color, properties)
	local label = make("TextLabel", parent, {
		Size = UDim2.fromScale(0.66, height), Position = UDim2.fromScale(0.5, y), AnchorPoint = CENTER, BackgroundTransparency = 1,
		Text = "", TextColor3 = color, TextScaled = true, Font = Enum.Font.GothamBold,
	})
	for name, value in pairs(properties or {}) do
		label[name] = value
	end
	return label
end

local function button(parent, x, y, width, height, caption, color, action)
	local object = make("TextButton", parent, {
		Size = UDim2.fromScale(width, height), Position = UDim2.fromScale(x, y), AnchorPoint = CENTER, BackgroundColor3 = color,
		Text = "", AutoButtonColor = true,
	})
	make("UICorner", object, { CornerRadius = UDim.new(1, 0) })
	text(object, 0.5, 0.56, WHITE, { Text = caption, Size = UDim2.fromScale(0.86, 0.56) })
	object.Activated:Connect(action)
	return object
end

local dots = {}
for key = 1, 8 do
	local x, y = direction(key)
	local dot = make("Frame", outline, { AnchorPoint = CENTER, BackgroundColor3 = WHITE })
	make("UICorner", dot, { CornerRadius = UDim.new(1, 0) })
	resize(dot, 0.035, 0.035)
	place(dot, x, y)
	dots[key] = dot
	local letter = text(outline, 0, 0.034, GREY, { Text = LETTERS[key], Size = UDim2.fromScale(0.06, 0.034) })
	place(letter, x * 1.09, y * 1.09)
	local function keyboard()
		letter.Visible = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(keyboard)
	keyboard()
end

local comboLabel = text(layers.center, 0.46, 0.13, WHITE, { TextTransparency = 0.25 })
local rateLabel = text(layers.center, 0.56, 0.04, WHITE, { TextTransparency = 0.4, Font = Enum.Font.GothamMedium })

---------------------------------------------------------------- 图片和线，用完收回来再用
-- 不用的挪到屏幕外面。藏起来（Visible）再叫出来的话，第一帧画的还是上次的位置和大小。
local AWAY = UDim2.fromScale(-20, -20)

local SHEETS = { notes = song.sheets.notes, wifi = song.sheets.wifi }

local function pool(build)
	local free = {}
	return function()
		return table.remove(free) or build()
	end, function(object)
		object.Position = AWAY
		table.insert(free, object)
	end
end

local takeImage, giveImage = pool(function()
	return make("ImageLabel", nil, { AnchorPoint = CENTER, BackgroundTransparency = 1 })
end)

local function image(layer, order)
	local label = takeImage()
	label.ImageTransparency, label.ImageColor3, label.Rotation = 0, WHITE, 0
	label.ScaleType, label.ZIndex, label.Parent = Enum.ScaleType.Stretch, order, layer
	return label
end

local function paint(label, sheet, name)
	local rect = Sprites[sheet][name]
	label.Image = SHEETS[sheet]
	label.ImageRectOffset, label.ImageRectSize = Vector2.new(rect[1], rect[2]), Vector2.new(rect[3], rect[4])
	return rect[5], rect[6]
end

local function fade(...) -- 从圈的一头到另一头，每个位置有多透明
	local points = {}
	for _, point in ipairs({ ... }) do
		table.insert(points, NumberSequenceKeypoint.new(point[1], point[2]))
	end
	return NumberSequence.new(points)
end
local GUIDE = fade({ 0, 1 }, { 0.55, 1 }, { 1, 0.35 })
local ARCS = {} -- 双押之间连的弧，跨几个键就露出多长
for span = 1, 4 do
	local from = (1 + math.cos(math.rad(22.5 * span))) / 2
	ARCS[span] = fade({ 0, 1 }, { from - 0.002, 1 }, { from, 0.25 }, { 1, 0.25 })
end

local takeGuide, giveGuide = pool(function()
	local frame, stroke = circle(nil, WHITE, 2)
	make("UIGradient", stroke, { Name = "Fade" })
	return frame
end)

local function guide(angle, color, shape, thickness)
	local frame = takeGuide()
	frame.Rotation, frame.Position, frame.Parent = angle, MIDDLE, layers.guides
	frame.UIStroke.Color, frame.UIStroke.Thickness = color, math.max(1, pixels(thickness))
	frame.UIStroke.Fade.Transparency = shape
	return frame
end

---------------------------------------------------------------- 打击音

local group = make("SoundGroup", SoundService, { Name = "Ring", Volume = 1 })
-- 照 Play：每种音预备三份轮着放，同一帧里同一种只放一次。
local voices, wanted = {}, {}
for name, id in pairs(song.sounds) do
	voices[name] = { next = 1 }
	for index = 1, 3 do
		voices[name][index] = make("Sound", SoundService, { Name = name, SoundId = id, Volume = 0.4, SoundGroup = group })
	end
end
local riser, rising = voices.touch_Hold_riser[1], 0

local function sound(name)
	wanted[name] = true
end

local function playSounds()
	for name in pairs(wanted) do
		local voice = voices[name]
		voice[voice.next]:Play()
		voice.next = voice.next % 3 + 1
		wanted[name] = nil
	end
end

local function hitSound(grade, isBreak, isEx)
	if grade == "Miss" then
		return
	elseif isBreak then
		sound("break_tap")
		if grade == "Critical" then
			sound("break")
		end
	elseif isEx then
		sound("tap_ex")
	else
		sound(grade == "Great" and "tap_great" or grade == "Good" and "tap_good" or "tap_perfect")
	end
end

local function rise(change) -- 有几个 TouchHold 正按着
	rising = math.max(0, rising + change)
	if rising > 0 and not riser.IsPlaying then
		riser:Play()
	elseif rising == 0 then
		riser:Stop()
	end
end

---------------------------------------------------------------- 音符

local velocity -- 每秒飞多远
local touchLead -- Touch 提前几秒出现
local views = {}

local function travel(time, now)
	local distance = (now - time) * velocity + EDGE
	return math.max(distance, INNER) / EDGE, math.clamp(1 + (distance - INNER) * GROW, 0, 1)
end

local function suffix(note)
	return note.isBreak and "_break" or note.each and "_each" or ""
end

local function tint(note)
	return note.isBreak and ORANGE or note.each and YELLOW or note.star and BLUE or PINK
end

local function rings(entry) -- 跟着音符往外扩的弧线
	local note = entry.note
	local own = guide(45 * note.key - 112.5, tint(note), GUIDE, 3)
	local arc = entry.arc and guide(entry.arc.angle, YELLOW, ARCS[entry.arc.span], 3)
	return function(radius, visible)
		for _, frame in ipairs({ own, arc or nil }) do
			frame.UIStroke.Transparency = visible and 0 or 1
			resize(frame, radius * 2, radius * 2)
		end
	end, function()
		giveGuide(own)
		if arc then
			giveGuide(arc)
		end
	end
end

local function tapView(entry)
	local note = entry.note
	local x, y = direction(note.key)
	local double = note.star and (entry.stars or 0) > 1 and "_double" or ""
	local kind = note.star and "star" or "tap"
	local body = image(layers.notes, entry.order)
	local width, height = paint(body, "notes", kind .. suffix(note) .. double)
	local glow, glowWidth, glowHeight
	if note.isEx then
		glow = image(layers.notes, entry.order)
		glowWidth, glowHeight = paint(glow, "notes", kind .. "_ex" .. double)
		glow.ImageColor3 = tint(note)
	end
	local moveRings, closeRings = rings(entry)
	local turn = 45 * note.key - 22.5
	return {
		step = function(now)
			local radius, scale = travel(note.time, now)
			local angle = turn + (note.star and (now - note.time) * (entry.spin or 0) or 0)
			resize(body, width * scale, height * scale)
			place(body, x * radius, y * radius)
			body.Rotation = angle
			if glow then
				resize(glow, glowWidth * scale, glowHeight * scale)
				glow.Position, glow.Rotation = body.Position, angle
			end
			moveRings(radius, scale > 0.3 and radius <= 1)
		end,
		close = function()
			giveImage(body)
			if glow then
				giveImage(glow)
			end
			closeRings()
		end,
	}
end

local function holdView(entry)
	local note = entry.note
	local x, y = direction(note.key)
	local parts = { image(layers.notes, entry.order) }
	if note.isEx then
		parts[2] = image(layers.notes, entry.order)
		parts[2].ImageColor3 = tint(note)
	end
	local widths, heights = {}, {}
	local function dress(index, name)
		local part = parts[index]
		widths[index], heights[index] = paint(part, "notes", name)
		local rect = Sprites.notes[name]
		local cap = 58 - (200 - rect[4]) / 2 -- 两头各留多少像素不拉伸
		part.ScaleType, part.SliceScale = Enum.ScaleType.Slice, pixels(1)
		part.SliceCenter = Rect.new(rect[3] / 2 - 1, cap, rect[3] / 2 + 1, rect[4] - cap)
		part.Rotation = 45 * note.key - 22.5
	end
	dress(1, "hold" .. suffix(note))
	if parts[2] then
		dress(2, "hold_ex")
	end
	local moveRings, closeRings = rings(entry)
	local view = {}
	function view.step(now)
		local head, scale = travel(note.time, now)
		local tail = math.min(1, (travel(note.time + note.duration, now)))
		head = math.min(1, head)
		for index, part in ipairs(parts) do
			-- 原图高 200 像素，长度为 0 时画成 140 像素高。
			resize(part, widths[index] * scale, (head - tail + heights[index] - 60 / 480) * scale)
			place(part, x * (head + tail) / 2, y * (head + tail) / 2)
		end
		moveRings(head, scale > 0.3 and head < 1)
	end
	function view.held(down)
		dress(1, down and "hold" .. suffix(note) .. "_on" or "hold_off")
	end
	function view.close()
		for _, part in ipairs(parts) do
			giveImage(part)
		end
		closeRings()
	end
	return view
end

local function slideView(entry)
	local note = entry.note
	local path = Slides.get(note.segments)
	local arrows, stars = {}, {}
	for index = #path.arrows, 1, -1 do -- 前面的箭头压着后面的
		local arrow = path.arrows[index]
		local label = image(layers.slides, entry.order)
		local width, height
		if arrow.index then
			width, height = paint(label, "wifi", "wifi" .. suffix(note) .. "_" .. arrow.index)
		else
			width, height = paint(label, "notes", "slide" .. suffix(note))
		end
		resize(label, width, height)
		place(label, arrow.x, arrow.y)
		label.Rotation = -arrow.angle
		label.ImageTransparency = 1
		arrows[index] = label
	end
	for lane = 1, #path.lanes do
		stars[lane] = image(layers.stars, entry.order)
		stars[lane].ImageTransparency = 1
	end
	local starWidth, starHeight
	for _, star in ipairs(stars) do
		starWidth, starHeight = paint(star, "notes", "star" .. suffix(note))
	end
	local first, shown, moving = 1, nil, false
	local view = {}
	function view.step(now)
		local age = now - (note.time - 3.926913 / velocity)
		local alpha = now > note.time - 0.05 and 1 or 0.5 * math.clamp(age / 0.2, 0, 1)
		if alpha ~= shown then
			shown = alpha
			for index = first, #arrows do
				arrows[index].ImageTransparency = 1 - alpha
			end
		end
		if now >= note.time then
			local grown = math.clamp((now - note.time) / math.max(0.001, note.startTime - note.time), 0, 1)
			local progress = math.clamp((now - note.startTime) / note.duration, 0, 1)
			if not moving and now >= note.startTime then
				moving = true
				sound(note.isBreak and "slide_break_start" or "slide")
			end
			for lane, star in ipairs(stars) do
				local x, y, angle = path.lanes[lane](progress)
				star.ImageTransparency = 1 - grown
				star.Rotation = -angle
				place(star, x, y)
				resize(star, starWidth * (0.5 + grown), starHeight * (0.5 + grown))
			end
		end
	end
	function view.passed(areas)
		while first <= #arrows and path.arrows[first].area <= areas do
			arrows[first].ImageTransparency = 1
			first = first + 1
		end
	end
	function view.close()
		for _, group in ipairs({ arrows, stars }) do
			for _, label in ipairs(group) do
				giveImage(label)
			end
		end
	end
	return view
end

-- 四个三角从外面合到中间。TouchHold 的三角斜着放，按住时外面走一圈进度。
local HALF = fade({ 0, 0 }, { 0.5, 0 }, { 0.502, 1 }, { 1, 1 })
local takeProgress, giveProgress = pool(function()
	local frame = make("Frame", nil, { AnchorPoint = CENTER, BackgroundTransparency = 1 })
	for side, name in ipairs({ "Right", "Left" }) do
		local half = make("Frame", frame, { Name = name, Size = UDim2.fromScale(0.5, 1), Position = UDim2.fromScale(side == 1 and 0.5 or 0, 0), BackgroundTransparency = 1, ClipsDescendants = true })
		local label = make("ImageLabel", half, { Size = UDim2.fromScale(2, 1), Position = UDim2.fromScale(side == 1 and -1 or 0, 0), BackgroundTransparency = 1 })
		make("UIGradient", label, { Transparency = HALF })
	end
	return frame
end)

local function touchView(entry)
	local note = entry.note
	local x, y = spot(note.area)
	local long = note.kind == "touchhold"
	local fans, width, height = {}, nil, nil
	for index = 1, 4 do
		fans[index] = image(layers.notes, entry.order)
		width, height = paint(fans[index], "notes", long and "touchhold_" .. (index - 1) or "touch" .. suffix(note))
		resize(fans[index], width, height)
		fans[index].Rotation = 90 * index + (long and 135 or 90)
	end
	local point = image(layers.notes, entry.order)
	resize(point, paint(point, "notes", note.isBreak and "touch_break_point" or note.each and "touch_point_each" or "touch_point"))
	place(point, x, y)
	local just = image(layers.notes, entry.order)
	resize(just, paint(just, "notes", "touch_just"))
	place(just, x, y)
	local progress
	if long then
		progress = takeProgress()
		progress.ZIndex, progress.Parent = entry.order, layers.notes
		for _, half in ipairs(progress:GetChildren()) do
			resize(progress, paint(half.ImageLabel, "notes", "touchhold_border"))
		end
		place(progress, x, y)
	end
	local view = {}
	function view.step(now)
		local early = now - note.time
		local alpha = math.clamp((early + touchLead) / (0.2 * touchLead), 0, 1)
		local gap = 0.42 - math.exp(8 * math.min(0, early) * 0.43 / (0.8 * touchLead) - 0.85)
		local radius = (0.226 + math.clamp(gap * 0.75, 0, 0.3)) / EDGE
		for index, fan in ipairs(fans) do
			local angle = math.rad(90 * index - (long and 135 or 180))
			place(fan, x + math.cos(angle) * radius, y + math.sin(angle) * radius)
			fan.ImageTransparency = 1 - alpha
		end
		point.ImageTransparency = 1 - alpha
		just.ImageTransparency = early >= 0 and not long and 0 or 1
		if progress then
			local turned = 360 * math.clamp(early / math.max(0.001, note.duration), 0, 1)
			progress.Right.ImageLabel.UIGradient.Rotation = math.min(turned, 180)
			progress.Left.ImageLabel.UIGradient.Rotation = math.max(turned, 180)
		end
	end
	function view.held(down)
		for index, fan in ipairs(fans) do
			fan.ImageColor3 = down and WHITE or GREY
		end
	end
	function view.close()
		for _, fan in ipairs(fans) do
			giveImage(fan)
		end
		giveImage(point)
		giveImage(just)
		if progress then
			giveProgress(progress)
		end
	end
	return view
end

local BUILD = { tap = tapView, hold = holdView, slide = slideView, touch = touchView, touchhold = touchView }

---------------------------------------------------------------- 打中的反馈

local effects = {} -- { step(年龄) 返回 true 表示结束 }

local function effect(life, step, close)
	step(0)
	table.insert(effects, { born = os.clock(), life = life, step = step, close = close })
end

local function showGrade(name, x, y, angle, scale, life)
	local label = image(layers.texts, 1)
	local width, height = paint(label, "notes", name)
	place(label, x, y)
	label.Rotation = angle
	effect(life or 0.45, function(progress)
		local size = scale * (progress < 0.2 and 1.25 - progress * 1.25 or 1)
		resize(label, width * size, height * size)
		label.ImageTransparency = math.clamp((progress - 0.7) / 0.3, 0, 1)
	end, function()
		giveImage(label)
	end)
end

local takeBurst, giveBurst = pool(function()
	return (circle(layers.effects, WHITE, 4))
end)

local function burst(x, y, color, large)
	local frame = takeBurst()
	place(frame, x, y)
	frame.UIStroke.Color = color
	effect(large and 0.7 or 0.28, function(progress)
		local size = 0.24 + (large and 1.6 or 0.3) * math.sqrt(progress)
		resize(frame, size, size)
		frame.UIStroke.Thickness = math.max(1, pixels(14 * (1 - progress)))
		frame.UIStroke.Transparency = progress
	end, function()
		giveBurst(frame)
	end)
end

local function stepEffects()
	local clock = os.clock()
	for index = #effects, 1, -1 do
		local item = effects[index]
		local progress = (clock - item.born) / item.life
		if progress >= 1 then
			item.close()
			table.remove(effects, index)
		else
			item.step(progress)
		end
	end
end

---------------------------------------------------------------- 音乐和时间

local music = make("Sound", SoundService, { Name = "Music", SoundId = song.audio, Volume = 0.6, SoundGroup = group })
local cue = make("Sound", SoundService, { SoundId = "rbxasset://sounds/volume_slider.ogg", PlaybackSpeed = 1.5, Volume = 0.5, SoundGroup = group })

local state = "menu" -- menu playing paused result
local startedAt, chart, judge, queue, active, nextEntry, pausedAt, started

local function songTime()
	return os.clock() - startedAt
end

local function chartTime()
	return songTime() - settings.offset / 1000
end

-- 音乐实际走到哪跟时钟慢慢对齐，差太多才直接跳过去。
local function follow()
	if music.IsPlaying and music.TimePosition > 0 then
		local drift = songTime() - music.TimePosition
		startedAt = startedAt + (math.abs(drift) > 0.15 and drift or drift * 0.05)
	elseif not music.IsPlaying and songTime() >= 0 and not started then
		started = true
		music.TimePosition = 0
		music:Play()
	end
end

---------------------------------------------------------------- 操作

local fingers, keysDown, pressed = {}, {}, {}

local function report()
	local wanted, set = {}, {}
	for key in pairs(keysDown) do
		wanted[key] = true
	end
	for _, finger in pairs(fingers) do
		local key = Sensors.key(finger.x, finger.y)
		if key then
			wanted[key] = true
		end
		for area in pairs(Sensors.at(finger.x, finger.y, FINGER)) do
			set[area] = true
		end
	end
	local playing, now = state == "playing", chartTime and startedAt and chartTime()
	for key = 1, 8 do
		if wanted[key] and not pressed[key] then
			pressed[key] = true
			dots[key].BackgroundColor3 = YELLOW
			resize(dots[key], 0.07, 0.07)
			if playing then
				judge:press(key, now)
			end
		elseif pressed[key] and not wanted[key] then
			pressed[key] = nil
			dots[key].BackgroundColor3 = WHITE
			resize(dots[key], 0.035, 0.035)
			if playing then
				judge:release(key, now)
			end
		end
	end
	if playing then
		judge:areas(set, now)
	end
end

local function locate(input)
	local middle, radius = field.AbsolutePosition + field.AbsoluteSize / 2, field.AbsoluteSize.X / 2
	return { x = (input.Position.X - middle.X) / radius, y = (input.Position.Y - middle.Y) / radius }
end

back.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch then
		fingers[input] = locate(input)
		report()
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		fingers.mouse = locate(input)
		report()
	end
end)

UserInputService.InputChanged:Connect(function(input)
	local finger = input.UserInputType == Enum.UserInputType.MouseMovement and "mouse" or input
	if fingers[finger] then
		fingers[finger] = locate(input)
		report()
	end
end)

UserInputService.InputEnded:Connect(function(input)
	local finger = input.UserInputType == Enum.UserInputType.MouseButton1 and "mouse" or input
	local key = KEYS[input.KeyCode.Name]
	if fingers[finger] or key and keysDown[key] then
		fingers[finger] = nil
		if key then
			keysDown[key] = nil
		end
		report()
	end
end)

UserInputService.InputBegan:Connect(function(input)
	local key = KEYS[input.KeyCode.Name]
	if key then
		keysDown[key] = true
		report()
	end
end)

---------------------------------------------------------------- 一局

local pauseButton, pausePanel, menuPanel, resultPanel

local function clear()
	for _, view in pairs(views) do
		view.close()
	end
	views, active = {}, {}
	rise(-rising)
end

local function prepare()
	velocity = 107.25 / (71.4184491 * (settings.speed + 0.9975) ^ -0.985558604)
	touchLead = 3.209385682 * settings.speed ^ -0.9549621752
	chart = Chart.parse(settings.chart.text, song.first)
	judge = Judge.new(chart, Slides)
	queue, active, nextEntry = {}, {}, 1
	local entries, together = {}, {}
	for index, note in ipairs(chart.notes) do
		local lead = note.area and touchLead or note.kind == "slide" and 3.926913 / velocity or (EDGE - INNER + 1 / GROW) / velocity
		local entry = { note = note, order = #chart.notes - index + 1, at = note.time - lead }
		entries[note] = entry
		table.insert(queue, entry)
		if note.key and note.kind ~= "slide" then
			local moment = math.floor(note.time * 1000 + 0.5)
			together[moment] = together[moment] or {}
			table.insert(together[moment], entry)
		end
	end
	for _, note in ipairs(chart.notes) do
		local head = note.kind == "slide" and note.head and entries[note.head]
		if head then
			head.stars = (head.stars or 0) + 1
			head.spin = 180 / math.max(0.17, note.duration)
		end
	end
	for _, pair in pairs(together) do
		if #pair >= 2 and pair[1].note.key ~= pair[2].note.key then
			local a, b = pair[1].note.key, pair[2].note.key
			local span = (b - a) % 8
			if span > 4 then
				a, span = b, 8 - span
			end
			pair[1].arc = { span = span, angle = 45 * (a + span / 2) - 112.5 }
		end
	end
	table.sort(queue, function(a, b)
		return a.at < b.at
	end)
end

local kept = {} -- 服务器上记着的流速和偏移

local function begin()
	clear()
	if kept.speed ~= settings.speed or kept.offset ~= settings.offset then
		kept.speed, kept.offset = settings.speed, settings.offset
		task.spawn(pcall, function()
			library.Settings:InvokeServer(settings.speed, settings.offset)
		end)
	end
	prepare()
	music:Stop()
	started = false
	startedAt = os.clock() + LEAD
	comboLabel.Text, rateLabel.Text = "", ""
	menuPanel.Visible, resultPanel.Visible, pausePanel.Visible, pauseButton.Visible = false, false, false, true
	layers.center.Visible = true
	state = "playing"
end

local function leave()
	clear()
	music:Stop()
	comboLabel.Text, rateLabel.Text = "", ""
	menuPanel.Visible, resultPanel.Visible, pausePanel.Visible, pauseButton.Visible = true, false, false, false
	state = "menu"
end

local function pause()
	if state == "playing" then
		state, pausedAt = "paused", songTime()
		music:Pause()
		riser:Stop()
		pausePanel.Visible, pauseButton.Visible, layers.center.Visible = true, false, false
	end
end

local function resume()
	pausePanel.Visible, layers.center.Visible = false, true
	local combo = comboLabel.Text
	for count = 3, 1, -1 do
		comboLabel.Text = tostring(count)
		cue:Play()
		task.wait(0.5)
		if state ~= "paused" or pausePanel.Visible then
			return
		end
	end
	comboLabel.Text = combo
	startedAt = os.clock() - pausedAt
	if started then
		music:Resume()
	end
	rise(0)
	pauseButton.Visible, state = true, "playing"
	report()
end

local function judged(event)
	local note = event.note
	local view = views[note]
	if view then
		view.close()
		views[note] = nil
	end
	local x, y, angle
	if note.kind == "slide" then
		local lanes = Slides.get(note.segments).lanes
		x, y = lanes[math.ceil(#lanes / 2)](1)
		angle = math.deg(math.atan2(y, x)) + 90
		local size = math.max(0.001, math.sqrt(x * x + y * y))
		x, y = x / size, y / size
	elseif note.area then
		x, y = spot(note.area)
		angle = note.area == "C" and 0 or math.deg(math.atan2(y, x)) + 90
	else
		x, y = direction(note.key)
		angle = 45 * note.key - 22.5
	end
	local inward = note.area and 0 or 0.26 -- 字往圆心挪一点，Touch 的字就写在原地
	showGrade(gradeSprite[event.grade], x * (1 - inward), y * (1 - inward), angle, 0.8)
	if event.offset and event.grade ~= "Critical" and event.grade ~= "Miss" then
		local turn = math.rad(angle - 90)
		showGrade(event.offset < 0 and "fast" or "late", x * (1 - inward) - math.cos(turn) * 0.13, y * (1 - inward) - math.sin(turn) * 0.13, angle, 0.55)
	end
	if event.grade ~= "Miss" then
		burst(x, y, gradeColor[event.grade], note.firework)
		if note.firework then
			sound("touch_hanabi")
		end
		if note.kind == "slide" then
			if note.isBreak and event.grade == "Critical" then
				sound("slide_break_slide")
				sound("break")
			end
		elseif note.kind == "touch" and not note.isBreak then
			sound("touch")
		else
			local long = note.duration ~= nil -- 长条的头已经响过 Break 和 EX 了
			hitSound(event.grade, note.isBreak and not long, note.isEx and not long)
		end
	end
	local result = judge:result()
	comboLabel.Text = result.combo > 1 and tostring(result.combo) or ""
	rateLabel.Text = string.format("%.4f%%", result.achievement)
end

local lines = {}

local function finish()
	state = "result"
	clear()
	music:Stop()
	comboLabel.Text, rateLabel.Text = "", ""
	pauseButton.Visible, resultPanel.Visible = false, true
	local result = judge:result()
	lines.title.Text = song.title .. "　" .. settings.chart.level
	lines.rate.Text = string.format("%.4f%%", result.achievement)
	for _, grade in ipairs(GRADES) do
		lines[grade[1]].Text = tostring(result.counts[grade[1]])
	end
	local average = math.floor(result.average * 1000 + 0.5)
	lines.more.Text = string.format("最大连击 %d　平均%s %d 毫秒", result.maxCombo, average < 0 and "早" or "晚", math.abs(average))
end

-- 自动打：player 上的 Auto 属性，检查谱面和画面时用。
local function auto(now)
	keysDown, fingers = {}, {}
	for entry in pairs(active) do
		local note = entry.note
		if note.area and now >= note.time then
			local x, y = spot(note.area)
			fingers[{}] = { x = x, y = y }
		elseif note.kind ~= "slide" and now >= note.time then
			keysDown[note.key] = true
		elseif note.kind == "slide" and now >= note.startTime then
			for lane, at in ipairs(Slides.get(note.segments).lanes) do
				local x, y = at(math.min(1, (now - note.startTime) / note.duration))
				fingers[{}] = { x = x, y = y }
			end
		end
	end
	report()
end

RunService.RenderStepped:Connect(function()
	stepEffects()
	if state ~= "playing" then
		return
	end
	follow()
	local now = chartTime()
	while queue[nextEntry] and queue[nextEntry].at <= now do
		local entry = queue[nextEntry]
		views[entry.note] = BUILD[entry.note.kind](entry)
		active[entry] = true
		nextEntry = nextEntry + 1
	end
	if player:GetAttribute("Auto") then
		auto(now)
	end
	for _, event in ipairs(judge:update(now)) do
		local view = views[event.note]
		if event.type == "judge" then
			judged(event)
		elseif event.type == "hold" then
			if view then
				view.held(event.held)
			end
			if event.note.kind == "touchhold" then
				rise(event.held and 1 or -1)
			elseif event.head then
				hitSound(event.head, event.note.isBreak, event.note.isEx)
			end
		elseif view and event.type == "slide" then
			view.passed(event.done)
		end
	end
	for entry in pairs(active) do
		local view = views[entry.note]
		if view then
			view.step(now)
		else
			active[entry] = nil
		end
	end
	playSounds()
	if now > chart.endTime + 1.5 then
		finish()
	end
end)

UserInputService.WindowFocusReleased:Connect(pause)
GuiService.MenuOpened:Connect(pause)

---------------------------------------------------------------- 界面

local function panel()
	return make("Frame", layers.menu, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false })
end

menuPanel = panel()
text(menuPanel, 0.25, 0.075, WHITE, { Text = song.title })
text(menuPanel, 0.325, 0.036, GREY, { Text = song.artist, Font = Enum.Font.GothamMedium })
local levels = {}
local function choose(choice)
	settings.chart = choice
	for other, object in pairs(levels) do
		object.BackgroundColor3 = other == choice and PINK or Color3.fromRGB(56, 56, 78)
	end
end
for index, choice in ipairs(song.charts) do
	levels[choice] = button(menuPanel, 0.5 + (index - (#song.charts + 1) / 2) * 0.27, 0.42, 0.25, 0.06, choice.level, PINK, function()
		choose(choice)
	end)
end
choose(settings.chart)

local shows = {}
local function stepper(y, caption, show, change)
	text(menuPanel, y, 0.038, GREY, { Text = caption, Size = UDim2.fromScale(0.16, 0.038), Position = UDim2.fromScale(0.27, y), Font = Enum.Font.GothamMedium })
	local value = text(menuPanel, y, 0.045, WHITE, { Size = UDim2.fromScale(0.18, 0.045), Position = UDim2.fromScale(0.57, y), Text = show() })
	table.insert(shows, function()
		value.Text = show()
	end)
	for _, side in ipairs({ { 0.43, "−", -1 }, { 0.71, "+", 1 } }) do
		local object = button(menuPanel, side[1], y, 0.075, 0.075, side[2], Color3.fromRGB(56, 56, 78), function()
			change(side[3])
			value.Text = show()
		end)
		object.TextLabel.Size = UDim2.fromScale(0.7, 0.7)
	end
end

stepper(0.525, "流速", function()
	return string.format("%.1f", settings.speed)
end, function(side)
	settings.speed = math.clamp(settings.speed + side * 0.5, 3, 12)
end)
stepper(0.62, "偏移", function()
	return string.format("%+d 毫秒", settings.offset)
end, function(side)
	settings.offset = math.clamp(settings.offset + side * 5, -200, 200)
end)
local startButton = button(menuPanel, 0.5, 0.74, 0.3, 0.085, "载入中", GREY, function()
	if state == "menu" and music.IsLoaded then
		begin()
	end
end)

pausePanel = panel()
make("UICorner", pausePanel, { CornerRadius = UDim.new(1, 0) })
pausePanel.BackgroundColor3, pausePanel.BackgroundTransparency = DARK, 0.15
button(pausePanel, 0.5, 0.38, 0.32, 0.085, "继续", PINK, function()
	resume()
end)
button(pausePanel, 0.5, 0.5, 0.32, 0.085, "重来", Color3.fromRGB(56, 56, 78), begin)
button(pausePanel, 0.5, 0.62, 0.32, 0.085, "退出", Color3.fromRGB(56, 56, 78), leave)

resultPanel = panel()
lines.title = text(resultPanel, 0.2, 0.036, GREY, { Font = Enum.Font.GothamMedium })
lines.rate = text(resultPanel, 0.3, 0.1, WHITE)
for index, grade in ipairs(GRADES) do
	local y = 0.36 + index * 0.05
	text(resultPanel, y, 0.036, grade[3], { Text = grade[1], Size = UDim2.fromScale(0.22, 0.036), Position = UDim2.fromScale(0.4, y), TextXAlignment = Enum.TextXAlignment.Left })
	lines[grade[1]] = text(resultPanel, y, 0.036, WHITE, { Size = UDim2.fromScale(0.14, 0.036), Position = UDim2.fromScale(0.64, y), TextXAlignment = Enum.TextXAlignment.Right })
end
lines.more = text(resultPanel, 0.68, 0.032, GREY, { Font = Enum.Font.GothamMedium })
button(resultPanel, 0.36, 0.78, 0.25, 0.075, "再来一次", PINK, begin)
button(resultPanel, 0.64, 0.78, 0.25, 0.075, "返回", Color3.fromRGB(56, 56, 78), leave)

-- 左上角，躲开 Roblox 自己的图标。
pauseButton = make("TextButton", back, {
	Size = UDim2.fromOffset(44, 44), BackgroundColor3 = Color3.fromRGB(56, 56, 78), Text = "", Visible = false, ZIndex = 5,
})
make("UICorner", pauseButton, { CornerRadius = UDim.new(1, 0) })
for _, x in ipairs({ 0.4, 0.6 }) do
	make("Frame", pauseButton, { AnchorPoint = CENTER, Position = UDim2.fromScale(x, 0.5), Size = UDim2.fromScale(0.09, 0.36), BackgroundColor3 = WHITE, BorderSizePixel = 0 })
end
pauseButton.Activated:Connect(pause)

local function arrange()
	local inset = GuiService.TopbarInset
	pauseButton.Position = UDim2.fromOffset(inset.Min.X + 12, math.max(8, inset.Min.Y + (inset.Height - 44) / 2))
	outlineStroke.Thickness = math.max(1.5, pixels(4))
end
GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(arrange)
field:GetPropertyChangedSignal("AbsoluteSize"):Connect(arrange)
arrange()

menuPanel.Visible = true
-- 读不到以前的设置就用默认的，不耽误打。
local ok, saved = pcall(function()
	return library:WaitForChild("Settings", 10):InvokeServer()
end)
if ok and saved then
	kept = saved
	settings.speed, settings.offset = saved.speed, saved.offset
	for _, show in ipairs(shows) do
		show()
	end
end
local assets = { music, SHEETS.notes, SHEETS.wifi }
for _, voice in pairs(voices) do
	table.insert(assets, voice[1])
end
ContentProvider:PreloadAsync(assets)
if not music.IsLoaded then
	music.Loaded:Wait()
end
startButton.BackgroundColor3, startButton.TextLabel.Text = PINK, "开始"
