
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local TweenService     = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local StarterGui       = game:GetService("StarterGui")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	return warn("[KYZEN] This script must be executed on the client.")
end

local PlayerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
if not PlayerGui then
	PlayerGui = LocalPlayer:WaitForChild("PlayerGui", 15)
end
if not PlayerGui then
	return warn("[KYZEN] PlayerGui is unavailable.")
end

-- Kill any previous instance of this experience (safe re-execution).
local ENV = _G
do
	local ok, g = pcall(getgenv)
	if ok and type(g) == "table" then
		ENV = g
	end
end
if type(ENV.KYZEN_DESTROY) == "function" then
	pcall(ENV.KYZEN_DESTROY)
end

--═══════════════════════════════════════════════════════════════════════════════
--  2 · CONFIGURATION
--═══════════════════════════════════════════════════════════════════════════════

local PRESETS = {
	Low = {
		label = "LOW",
		pool        = 230,
		treeCount   = 175,
		stars       = 55,
		nebula      = 4,
		garland     = 46,
		streams     = 16,
		dust        = 45,
		ringSegments= 56,
		sparkle2D   = 10,
		twinkle     = true,
	},
	Medium = {
		label = "MEDIUM",
		pool        = 430,
		treeCount   = 330,
		stars       = 105,
		nebula      = 6,
		garland     = 68,
		streams     = 26,
		dust        = 80,
		ringSegments= 72,
		sparkle2D   = 18,
		twinkle     = true,
	},
	High = {
		label = "HIGH",
		pool        = 650,
		treeCount   = 500,
		stars       = 165,
		nebula      = 9,
		garland     = 92,
		streams     = 38,
		dust        = 120,
		ringSegments= 88,
		sparkle2D   = 26,
		twinkle     = true,
	},
}

local CONFIG = {
	AutoPlay       = true,
	Quality        = "Auto",          -- "Auto" | "Low" | "Medium" | "High"
	AutoHideDelay  = 4.0,             -- seconds before controls fade out
	CameraFOV      = 55,
	TreeBaseY      = -8.0,
	TreeHeight     = 16.5,
	TreeBaseRadius = 5.6,
}

--═══════════════════════════════════════════════════════════════════════════════
--  3 · PALETTE
--═══════════════════════════════════════════════════════════════════════════════

local C = {
	black   = Color3.fromRGB(0, 0, 0),
	deep    = Color3.fromRGB(9, 2, 18),
	ink     = Color3.fromRGB(16, 5, 30),
	pink    = Color3.fromRGB(255, 92, 205),
	rose    = Color3.fromRGB(255, 150, 225),
	magenta = Color3.fromRGB(214, 62, 255),
	purple  = Color3.fromRGB(142, 62, 255),
	violet  = Color3.fromRGB(96, 40, 210),
	cyan    = Color3.fromRGB(92, 226, 255),
	ice     = Color3.fromRGB(180, 240, 255),
	white   = Color3.fromRGB(255, 255, 255),
}

local function rnd(a, b)
	return a + math.random() * (b - a)
end

local function clamp01(x)
	if x < 0 then return 0 elseif x > 1 then return 1 end
	return x
end

local function lerp(a, b, t)
	return a + (b - a) * t
end

local function pick(list)
	return list[math.random(1, #list)]
end

--═══════════════════════════════════════════════════════════════════════════════
--  4 · EASING / TWEEN CORE  (cancellable, frame-accurate)
--═══════════════════════════════════════════════════════════════════════════════

local Ease = {}
Ease.linear      = function(t) return t end
Ease.inQuad      = function(t) return t * t end
Ease.outQuad     = function(t) return 1 - (1 - t) * (1 - t) end
Ease.inCubic     = function(t) return t * t * t end
Ease.outCubic    = function(t) return 1 - (1 - t) ^ 3 end
Ease.outQuart    = function(t) return 1 - (1 - t) ^ 4 end
Ease.outQuint    = function(t) return 1 - (1 - t) ^ 5 end
Ease.inOutSine   = function(t) return -(math.cos(math.pi * t) - 1) * 0.5 end
Ease.outSine     = function(t) return math.sin((t * math.pi) * 0.5) end
Ease.inOutCubic  = function(t)
	if t < 0.5 then return 4 * t * t * t end
	return 1 - ((-2 * t + 2) ^ 3) / 2
end
Ease.outExpo     = function(t)
	if t >= 1 then return 1 end
	return 1 - 2 ^ (-10 * t)
end
Ease.outBack     = function(t)
	local c = 1.70158
	return 1 + (c + 1) * (t - 1) ^ 3 + c * (t - 1) ^ 2
end
Ease.outElastic  = function(t)
	if t <= 0 then return 0 elseif t >= 1 then return 1 end
	local c = (2 * math.pi) / 3
	return 2 ^ (-10 * t) * math.sin((t * 10 - 0.75) * c) + 1
end

local runId     = 0
local destroyed = false

local function alive(id)
	return (not destroyed) and id == runId
end

-- Global scene clock, advanced by the master render loop.
local T = 0
-- Master brightness multiplier for the tree particles (used to push the
-- tree back into the shadows during the brand reveal).
local treeDim = 1

-- Frame-driven tween. Returns false if the run was cancelled mid-way.
local function tw(id, duration, easeFn, fn)
	duration = math.max(duration, 0.0001)
	easeFn = easeFn or Ease.linear
	local t0 = os.clock()
	local a = 0
	fn(easeFn(0), 0)
	while a < 1 do
		if not alive(id) then return false end
		RunService.RenderStepped:Wait()
		if not alive(id) then return false end
		a = clamp01((os.clock() - t0) / duration)
		fn(easeFn(a), a)
	end
	return true
end

local function waitT(id, duration)
	local t0 = os.clock()
	while os.clock() - t0 < duration do
		if not alive(id) then return false end
		RunService.RenderStepped:Wait()
	end
	return alive(id)
end

--═══════════════════════════════════════════════════════════════════════════════
--  5 · GUI CONSTRUCTION
--═══════════════════════════════════════════════════════════════════════════════

local function trySet(obj, prop, value)
	pcall(function() obj[prop] = value end)
end

local function setFont(label, weight, fallback)
	local ok = pcall(function()
		label.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", weight, Enum.FontStyle.Normal)
	end)
	if not ok then
		label.Font = fallback or Enum.Font.GothamBold
	end
end

local screen = Instance.new("ScreenGui")
screen.Name = "KYZEN_FULLSCREEN_CINEMATIC"
screen.IgnoreGuiInset = true
screen.ResetOnSpawn = false
screen.DisplayOrder = 999999
screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
trySet(screen, "ClipToDeviceSafeArea", false)
screen.Parent = PlayerGui

-- Root: opaque black plate that hides the entire game world.
local root = Instance.new("Frame")
root.Name = "Root"
root.Size = UDim2.fromScale(1, 1)
root.Position = UDim2.fromScale(0, 0)
root.BackgroundColor3 = C.black
root.BackgroundTransparency = 0
root.BorderSizePixel = 0
root.ClipsDescendants = false
root.ZIndex = 1
root.Parent = screen

--───────────────────────────────────────────────────────────────────────────────
--  5.1 · NEBULA LAYER
--───────────────────────────────────────────────────────────────────────────────

local nebulaLayer = Instance.new("Frame")
nebulaLayer.Name = "NebulaLayer"
nebulaLayer.Size = UDim2.fromScale(1, 1)
nebulaLayer.BackgroundTransparency = 1
nebulaLayer.BorderSizePixel = 0
nebulaLayer.ClipsDescendants = false
nebulaLayer.ZIndex = 2
nebulaLayer.Parent = root

local SMOKE_TEX   = "rbxasset://textures/particles/smoke_main.dds"
local SPARKLE_TEX = "rbxasset://textures/particles/sparkles_main.dds"

local nebulaList = {}

local function buildNebula(count)
	for i = 1, count do
		local lbl = Instance.new("ImageLabel")
		lbl.Name = "Nebula" .. i
		lbl.Image = SMOKE_TEX
		lbl.BackgroundTransparency = 1
		lbl.BorderSizePixel = 0
		lbl.Size = UDim2.fromScale(rnd(0.75, 1.55), rnd(0.55, 1.15))
		lbl.Position = UDim2.fromScale(rnd(-0.15, 1.0), rnd(-0.10, 0.92))
		lbl.AnchorPoint = Vector2.new(0.5, 0.5)
		lbl.ImageColor3 = pick({ C.purple, C.cyan, C.pink, C.violet, C.magenta })
		lbl.ImageTransparency = 1
		lbl.Rotation = rnd(0, 360)
		lbl.ZIndex = 2
		lbl.Parent = nebulaLayer
		nebulaList[i] = {
			label = lbl,
			base = rnd(0.80, 0.93),
			delay = math.random() * 0.9,
			drift = rnd(-2.5, 2.5),
			ph = rnd(0, 6.28),
			spin = rnd(-1.6, 1.6),
			rot0 = lbl.Rotation,
		}
	end
end

-- Big soft halo behind the 3D scene (fake bloom).
local coreGlow = Instance.new("ImageLabel")
coreGlow.Name = "CoreGlow"
coreGlow.Image = SMOKE_TEX
coreGlow.BackgroundTransparency = 1
coreGlow.BorderSizePixel = 0
coreGlow.Size = UDim2.fromScale(1.9, 1.9)
coreGlow.Position = UDim2.fromScale(0.5, 0.55)
coreGlow.AnchorPoint = Vector2.new(0.5, 0.5)
coreGlow.ImageColor3 = C.pink
coreGlow.ImageTransparency = 1
coreGlow.ZIndex = 4
coreGlow.Parent = root

local cyanGlow = coreGlow:Clone()
cyanGlow.Name = "CyanGlow"
cyanGlow.ImageColor3 = C.cyan
cyanGlow.Size = UDim2.fromScale(1.4, 1.4)
cyanGlow.Position = UDim2.fromScale(0.32, 0.30)
cyanGlow.Parent = root

--───────────────────────────────────────────────────────────────────────────────
--  5.2 · STAR LAYER
--───────────────────────────────────────────────────────────────────────────────

local starLayer = Instance.new("Frame")
starLayer.Name = "StarLayer"
starLayer.Size = UDim2.fromScale(1, 1)
starLayer.BackgroundTransparency = 1
starLayer.BorderSizePixel = 0
starLayer.ZIndex = 3
starLayer.Parent = root

local starList = {}

local function buildStars(count)
	for i = 1, count do
		local s = rnd(2, 7)
		local lbl = Instance.new("ImageLabel")
		lbl.Name = "Star" .. i
		lbl.Image = SPARKLE_TEX
		lbl.BackgroundTransparency = 1
		lbl.BorderSizePixel = 0
		lbl.Size = UDim2.fromOffset(s, s)
		lbl.Position = UDim2.fromScale(math.random(), math.random())
		lbl.AnchorPoint = Vector2.new(0.5, 0.5)
		lbl.ImageColor3 = pick({ C.white, C.white, C.ice, C.rose, C.cyan })
		lbl.ImageTransparency = 1
		lbl.Rotation = rnd(0, 90)
		lbl.ZIndex = 3
		lbl.Parent = starLayer
		starList[i] = {
			label = lbl,
			base = rnd(0.15, 0.78),
			delay = math.random() * 0.85,
			tw = rnd(0.5, 2.2),
			ph = rnd(0, 6.28),
			size = s,
		}
	end
end

--───────────────────────────────────────────────────────────────────────────────
--  5.3 · VIEWPORT 3D STAGE
--───────────────────────────────────────────────────────────────────────────────

local vpf = Instance.new("ViewportFrame")
vpf.Name = "Cinema"
vpf.Size = UDim2.fromScale(1, 1)
vpf.Position = UDim2.fromScale(0, 0)
vpf.BackgroundTransparency = 1
vpf.BackgroundColor3 = C.black
vpf.Ambient = Color3.fromRGB(78, 66, 104)
vpf.LightColor = Color3.fromRGB(255, 245, 255)
vpf.LightDirection = Vector3.new(-0.35, -1, -0.45)
vpf.ZIndex = 5
trySet(vpf, "ImageTransparency", 0)
trySet(vpf, "ImageColor3", Color3.new(1, 1, 1))
vpf.Parent = root

local world = Instance.new("WorldModel")
world.Name = "KYZENWorld"
world.Parent = vpf

local cam = Instance.new("Camera")
cam.Name = "CinemaCamera"
cam.FieldOfView = CONFIG.CameraFOV
cam.CFrame = CFrame.lookAt(Vector3.new(0, 2.4, 46), Vector3.new(0, 2, 0))
cam.Parent = vpf
vpf.CurrentCamera = cam

--───────────────────────────────────────────────────────────────────────────────
--  5.4 · VIGNETTE / FLASH / ATMOSPHERE OVERLAYS
--───────────────────────────────────────────────────────────────────────────────

local function vignetteEdge(rotation, size, position, anchor)
	local f = Instance.new("Frame")
	f.BackgroundColor3 = C.black
	f.BorderSizePixel = 0
	f.Size = size
	f.Position = position
	f.AnchorPoint = anchor
	f.ZIndex = 20
	f.Parent = root
	local g = Instance.new("UIGradient")
	g.Rotation = rotation
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.00, 0.10),
		NumberSequenceKeypoint.new(0.45, 0.62),
		NumberSequenceKeypoint.new(1.00, 1.00),
	})
	g.Parent = f
	return f
end

local vigTop    = vignetteEdge(90,  UDim2.fromScale(1, 0.30), UDim2.fromScale(0, 0), Vector2.new(0, 0))
local vigBottom = vignetteEdge(270, UDim2.fromScale(1, 0.30), UDim2.fromScale(0, 1), Vector2.new(0, 1))
vignetteEdge(0,   UDim2.fromScale(0.24, 1), UDim2.fromScale(0, 0), Vector2.new(0, 0))
vignetteEdge(180, UDim2.fromScale(0.24, 1), UDim2.fromScale(1, 0), Vector2.new(1, 0))

local flash = Instance.new("Frame")
flash.Name = "Flash"
flash.Size = UDim2.fromScale(1, 1)
flash.BackgroundColor3 = C.white
flash.BackgroundTransparency = 1
flash.BorderSizePixel = 0
flash.ZIndex = 45
flash.Parent = root

local shockRing = Instance.new("Frame")
shockRing.Name = "ShockRing"
shockRing.Size = UDim2.fromScale(0.05, 0.05)
shockRing.Position = UDim2.fromScale(0.5, 0.52)
shockRing.AnchorPoint = Vector2.new(0.5, 0.5)
shockRing.BackgroundTransparency = 1
shockRing.BorderSizePixel = 0
shockRing.ZIndex = 44
shockRing.Parent = root

local shockCorner = Instance.new("UICorner")
shockCorner.CornerRadius = UDim.new(1, 0)
shockCorner.Parent = shockRing

local shockStroke = Instance.new("UIStroke")
shockStroke.Color = C.pink
shockStroke.Thickness = 3
shockStroke.Transparency = 1
shockStroke.Parent = shockRing

--───────────────────────────────────────────────────────────────────────────────
--  5.5 · KYZEN LOGO (premium typography, per-letter animation)
--───────────────────────────────────────────────────────────────────────────────

local logoLayer = Instance.new("Frame")
logoLayer.Name = "LogoLayer"
logoLayer.Size = UDim2.fromScale(1, 1)
logoLayer.BackgroundTransparency = 1
logoLayer.BorderSizePixel = 0
logoLayer.ZIndex = 30
logoLayer.Parent = root

-- soft dark cloud behind the typography so the wordmark always reads
local logoShade = Instance.new("ImageLabel")
logoShade.Name = "LogoShade"
logoShade.Image = SMOKE_TEX
logoShade.BackgroundTransparency = 1
logoShade.BorderSizePixel = 0
logoShade.Size = UDim2.fromScale(1.75, 0.68)
logoShade.Position = UDim2.fromScale(0.5, 0.46)
logoShade.AnchorPoint = Vector2.new(0.5, 0.5)
logoShade.ImageColor3 = Color3.new(0, 0, 0)
logoShade.ImageTransparency = 1
logoShade.ZIndex = 28
logoShade.Parent = logoLayer

local logoGlow = Instance.new("ImageLabel")
logoGlow.Name = "LogoGlow"
logoGlow.Image = SMOKE_TEX
logoGlow.BackgroundTransparency = 1
logoGlow.BorderSizePixel = 0
logoGlow.Size = UDim2.fromScale(1.5, 0.55)
logoGlow.Position = UDim2.fromScale(0.5, 0.46)
logoGlow.AnchorPoint = Vector2.new(0.5, 0.5)
logoGlow.ImageColor3 = C.magenta
logoGlow.ImageTransparency = 1
logoGlow.ZIndex = 29
logoGlow.Parent = logoLayer

local logoStreak = Instance.new("Frame")
logoStreak.Name = "Streak"
logoStreak.Size = UDim2.fromScale(0, 0.0022)
logoStreak.Position = UDim2.fromScale(0.5, 0.46)
logoStreak.AnchorPoint = Vector2.new(0.5, 0.5)
logoStreak.BackgroundColor3 = C.white
logoStreak.BorderSizePixel = 0
logoStreak.BackgroundTransparency = 1
logoStreak.ZIndex = 30
logoStreak.Parent = logoLayer

local streakGrad = Instance.new("UIGradient")
streakGrad.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.5, 0.15),
	NumberSequenceKeypoint.new(1, 1),
})
streakGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, C.cyan),
	ColorSequenceKeypoint.new(0.5, C.white),
	ColorSequenceKeypoint.new(1, C.pink),
})
streakGrad.Parent = logoStreak

local LOGO_TEXT = { "K", "Y", "Z", "E", "N" }
local logoLetters = {}

for i = 1, #LOGO_TEXT do
	local glowBack = Instance.new("TextLabel")
	glowBack.Name = "Glow" .. i
	glowBack.BackgroundTransparency = 1
	glowBack.BorderSizePixel = 0
	glowBack.Text = LOGO_TEXT[i]
	glowBack.TextColor3 = C.magenta
	glowBack.TextTransparency = 1
	glowBack.TextXAlignment = Enum.TextXAlignment.Center
	glowBack.TextYAlignment = Enum.TextYAlignment.Center
	glowBack.ZIndex = 30
	glowBack.Parent = logoLayer
	setFont(glowBack, Enum.FontWeight.Heavy, Enum.Font.GothamBlack)

	local glowSoft = glowBack:Clone()
	glowSoft.Name = "GlowSoft" .. i
	glowSoft.TextColor3 = C.cyan
	glowSoft.TextTransparency = 1
	glowSoft.ZIndex = 31
	glowSoft.Parent = logoLayer

	local label = Instance.new("TextLabel")
	label.Name = "Letter" .. i
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Text = LOGO_TEXT[i]
	label.TextColor3 = C.white
	label.TextTransparency = 1
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.ZIndex = 33
	label.Parent = logoLayer
	setFont(label, Enum.FontWeight.Heavy, Enum.Font.GothamBlack)

	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0.0, C.white),
		ColorSequenceKeypoint.new(0.45, C.rose),
		ColorSequenceKeypoint.new(1.0, C.cyan),
	})
	grad.Rotation = 90
	grad.Parent = label

	local stroke = Instance.new("UIStroke")
	stroke.Color = C.pink
	stroke.Thickness = 1.6
	stroke.Transparency = 1
	stroke.Parent = label

	logoLetters[i] = {
		label = label,
		glowBack = glowBack,
		glowSoft = glowSoft,
		stroke = stroke,
		baseX = 0,
		baseY = 0,
		width = 0,
		height = 0,
	}
end

local tagline = Instance.new("TextLabel")
tagline.Name = "Tagline"
tagline.BackgroundTransparency = 1
tagline.BorderSizePixel = 0
tagline.Text = "L U X U R Y   R E D E F I N E D"
tagline.TextColor3 = C.ice
tagline.TextTransparency = 1
tagline.TextXAlignment = Enum.TextXAlignment.Center
tagline.TextYAlignment = Enum.TextYAlignment.Center
tagline.ZIndex = 33
tagline.Parent = logoLayer
setFont(tagline, Enum.FontWeight.Medium, Enum.Font.GothamMedium)

local function layoutLogo()
	local vp = root.AbsoluteSize
	if vp.X < 10 or vp.Y < 10 then return end
	local ts = math.floor(math.min(vp.Y * 0.118, vp.X * 0.175))
	ts = math.max(ts, 16)
	local lw = ts * 0.80
	local total = lw * #logoLetters
	local startX = -total * 0.5
	local baseY = -ts * 0.62

	for i, l in ipairs(logoLetters) do
		l.baseX = startX + (i - 1) * lw
		l.baseY = baseY
		l.width = lw
		l.height = ts * 1.32

		l.label.Size = UDim2.fromOffset(lw, ts * 1.32)
		l.label.TextSize = ts
		l.label.Position = UDim2.new(0.5, l.baseX, 0.46, l.baseY)

		l.glowBack.Size = UDim2.fromOffset(lw + 4, ts * 1.32 + 4)
		l.glowBack.TextSize = ts + 2
		l.glowBack.Position = UDim2.new(0.5, l.baseX - 2, 0.46, l.baseY - 2)

		l.glowSoft.Size = UDim2.fromOffset(lw + 12, ts * 1.32 + 12)
		l.glowSoft.TextSize = ts + 7
		l.glowSoft.Position = UDim2.new(0.5, l.baseX - 6, 0.46, l.baseY - 6)

		l.stroke.Thickness = math.max(1, ts * 0.018)
	end

	tagline.Size = UDim2.fromOffset(vp.X, ts * 0.9)
	tagline.TextSize = math.max(9, math.floor(ts * 0.155))
	tagline.Position = UDim2.new(0.5, 0, 0.46, baseY + ts * 1.02)
end

--───────────────────────────────────────────────────────────────────────────────
--  5.6 · CONTROL BAR
--───────────────────────────────────────────────────────────────────────────────

local bar = Instance.new("Frame")
bar.Name = "Controls"
bar.AnchorPoint = Vector2.new(0.5, 1)
bar.Position = UDim2.new(0.5, 0, 1, -22)
bar.Size = UDim2.new(0.98, 0, 0, 46)
bar.BackgroundTransparency = 1
bar.BorderSizePixel = 0
bar.ZIndex = 60
bar.Parent = root

local barLayout = Instance.new("UIListLayout")
barLayout.FillDirection = Enum.FillDirection.Horizontal
barLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
barLayout.VerticalAlignment = Enum.VerticalAlignment.Center
barLayout.Padding = UDim.new(0, 8)
barLayout.SortOrder = Enum.SortOrder.LayoutOrder
barLayout.Parent = bar

local barPad = Instance.new("UIPadding")
barPad.PaddingTop = UDim.new(0, 4)
barPad.PaddingBottom = UDim.new(0, 4)
barPad.Parent = bar

local API = {}   -- forward-declared actions

local function makeButton(text, order, accent, width)
	local b = Instance.new("TextButton")
	b.Name = text
	b.Size = UDim2.fromOffset(width or 78, 34)
	b.BackgroundColor3 = Color3.fromRGB(20, 10, 30)
	b.BackgroundTransparency = 0.42
	b.BorderSizePixel = 0
	b.AutoButtonColor = true
	b.Text = text
	b.TextColor3 = Color3.fromRGB(255, 226, 250)
	b.TextSize = 11
	b.ZIndex = 61
	b.LayoutOrder = order
	b.Parent = bar
	setFont(b, Enum.FontWeight.Bold, Enum.Font.GothamBold)

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 9)
	corner.Parent = b

	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = 1
	stroke.Transparency = 0.45
	stroke.Parent = b

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 2)
	pad.PaddingRight = UDim.new(0, 2)
	pad.Parent = b

	return b
end

local btnStart   = makeButton("START",   1, C.pink,    62)
local btnReplay  = makeButton("REPLAY",  2, C.magenta, 70)
local btnSkip    = makeButton("SKIP",    3, C.cyan,    56)
local btnExit    = makeButton("EXIT",    4, C.white,   54)
local btnQuality = makeButton("QUALITY", 5, C.purple,  86)

btnStart.Activated:Connect(function()
	if API.start then API.start() end
end)
btnReplay.Activated:Connect(function()
	if API.replay then API.replay() end
end)
btnSkip.Activated:Connect(function()
	if API.skip then API.skip() end
end)
btnExit.Activated:Connect(function()
	if API.exit then API.exit() end
end)
btnQuality.Activated:Connect(function()
	if API.cycleQuality then API.cycleQuality() end
end)

--───────────────────────────────────────────────────────────────────────────────
--  5.7 · QUALITY BADGE
--───────────────────────────────────────────────────────────────────────────────

local badge = Instance.new("TextLabel")
badge.Name = "Badge"
badge.AnchorPoint = Vector2.new(0, 0)
badge.Position = UDim2.new(0, 18, 0, 16)
badge.Size = UDim2.fromOffset(190, 20)
badge.BackgroundTransparency = 1
badge.Text = "KYZEN · CINEMATIC"
badge.TextColor3 = C.rose
badge.TextTransparency = 0.35
badge.TextSize = 11
badge.TextXAlignment = Enum.TextXAlignment.Left
badge.ZIndex = 60
badge.Parent = root
setFont(badge, Enum.FontWeight.Bold, Enum.Font.GothamBold)

--═══════════════════════════════════════════════════════════════════════════════
--  6 · PARTICLE ENGINE (pooled, mode driven)
--═══════════════════════════════════════════════════════════════════════════════

local M_HIDDEN   = 0
local M_DUST     = 1
local M_ORBIT    = 2
local M_GATHER   = 3
local M_TREE     = 4
local M_BURST    = 5
local M_CHARGE   = 6
local M_FLOAT    = 7

local POOL = {}

local particleFolder = Instance.new("Folder")
particleFolder.Name = "Particles"
particleFolder.Parent = world

local garlandFolder = Instance.new("Folder")
garlandFolder.Name = "Garland"
garlandFolder.Parent = world

local fxFolder = Instance.new("Folder")
fxFolder.Name = "FX"
fxFolder.Parent = world

local function makeParticlePart()
	local p = Instance.new("Part")
	p.Name = "P"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.Material = Enum.Material.Neon
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Color = C.white
	p.Transparency = 1
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = particleFolder
	return p
end

local function newRecord(part)
	return {
		part = part,
		mode = M_HIDDEN,
		pos = Vector3.new(0, 0, 0),
		vel = Vector3.new(0, 0, 0),
		alpha = 0,
		lastAlpha = -1,
		size = 0.2,
		lastSize = -1,
		color = C.white,
		colorSet = false,
		shown = false,
		phase = 0,
		-- orbit
		center = Vector3.new(0, 0, 0),
		u = Vector3.new(1, 0, 0),
		v = Vector3.new(0, 0, 1),
		ang = 0,
		rad = 0,
		spd = 1,
		yoff = 0,
		radAmp = 0,
		pulse = 1,
		-- gather
		from = Vector3.new(0, 0, 0),
		home = Vector3.new(0, 0, 0),
		t = 0,
		dur = 1,
		delay = 0,
		arc = 1,
		treeU = 0,
		-- tree
		amp = 0.05,
		-- burst
		life = 0,
		maxLife = 1,
		drag = 1,
		-- charge
		chargeT = 0,
		chargeDur = 1,
		chargeFrom = Vector3.new(0, 0, 0),
		-- streak
		streak = false,
		dir = nil,
	}
end

local function buildPool(total)
	for i = #POOL, 1, -1 do
		local s = POOL[i]
		if s and s.part then
			s.part:Destroy()
		end
		POOL[i] = nil
	end
	POOL = {}
	local made = 0
	for i = 1, total do
		POOL[i] = newRecord(makeParticlePart())
		made += 1
		if made % 48 == 0 then
			RunService.Heartbeat:Wait()
		end
	end
end

local function applyParticle(s)
	local p = s.part
	if s.alpha > 1 then
		s.alpha = 1
	elseif s.alpha < 0 then
		s.alpha = 0
	end
	if s.alpha <= 0.012 then
		if s.shown then
			p.Transparency = 1
			s.shown = false
		end
		return
	end
	s.shown = true

	if s.streak then
		local d = s.dir
		if d and d.Magnitude > 0.0001 then
			p.CFrame = CFrame.lookAt(s.pos, s.pos + d.Unit)
		else
			p.CFrame = CFrame.new(s.pos)
		end
	else
		p.CFrame = CFrame.new(s.pos)
	end

	if math.abs(s.lastAlpha - s.alpha) > 0.012 then
		p.Transparency = 1 - s.alpha
		s.lastAlpha = s.alpha
	end

	if math.abs(s.lastSize - s.size) > 0.002 then
		if s.streak then
			p.Size = Vector3.new(s.size * 0.45, s.size * 0.45, s.size * 7)
		else
			p.Size = Vector3.new(s.size, s.size, s.size)
		end
		s.lastSize = s.size
	end

	if not s.colorSet then
		p.Color = s.color
		s.colorSet = true
	end
end

--───────────────────────────────────────────────────────────────────────────────
--  6.1 · RING (vortex ring + shockwave)
--───────────────────────────────────────────────────────────────────────────────

local ringParts = {}
local ring = {
	radius = 0,
	alpha = 0,
	tilt = math.rad(16),
	spin = 0,
	thickness = 0.22,
	cy = 1.0,
	segLen = 0,
}

local function buildRing(segments)
	for i = #ringParts, 1, -1 do
		ringParts[i]:Destroy()
		ringParts[i] = nil
	end
	ringParts = {}
	for i = 1, segments do
		local p = Instance.new("Part")
		p.Name = "RingSeg"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Massless = true
		p.Material = Enum.Material.Neon
		p.Size = Vector3.new(0.22, 0.22, 1)
		p.Color = C.pink
		p.Transparency = 1
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = fxFolder
		ringParts[i] = p
	end
end

local function stepRing()
	local n = #ringParts
	if n == 0 then return end
	if ring.alpha <= 0.012 then
		for i = 1, n do
			if ringParts[i].Transparency ~= 1 then
				ringParts[i].Transparency = 1
			end
		end
		return
	end
	local r = ring.radius
	local tiltCos = math.cos(ring.tilt)
	local tiltSin = math.sin(ring.tilt)
	local segLen = (2 * math.pi * r) / n * 1.35
	local thick = ring.thickness
	local trans = 1 - ring.alpha

	for i = 1, n do
		local a = ((i - 1) / n) * math.pi * 2 + ring.spin
		local ca, sa = math.cos(a), math.sin(a)
		local x = ca * r
		local yLocal = sa * r
		local y = ring.cy + yLocal * tiltCos
		local z = yLocal * tiltSin
		local pos = Vector3.new(x, y, z)
		local tangent = Vector3.new(-sa * r, ca * r * tiltCos, ca * r * tiltSin)
		local p = ringParts[i]
		if tangent.Magnitude > 0.0001 then
			p.CFrame = CFrame.lookAt(pos, pos + tangent.Unit)
		else
			p.CFrame = CFrame.new(pos)
		end
		p.Size = Vector3.new(thick, thick, segLen)
		p.Transparency = trans
	end
end

--───────────────────────────────────────────────────────────────────────────────
--  6.2 · GARLAND / TOPPER / ENERGY CORE
--───────────────────────────────────────────────────────────────────────────────

local garlandParts = {}
local garland = { angle = 0, alpha = 0, base = {} }

local function buildGarland(count)
	for i = #garlandParts, 1, -1 do
		garlandParts[i]:Destroy()
		garlandParts[i] = nil
	end
	garlandParts = {}
	garland.base = {}
	local turns = 4.6
	for i = 1, count do
		local f = (i - 1) / math.max(1, count - 1)
		local y = CONFIG.TreeBaseY + f * CONFIG.TreeHeight
		local r = CONFIG.TreeBaseRadius * (1 - f) * 1.03 + 0.18
		local a = f * math.pi * 2 * turns
		garland.base[i] = Vector3.new(math.cos(a) * r, y, math.sin(a) * r)

		local p = Instance.new("Part")
		p.Name = "GarlandSeg"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Massless = true
		p.Material = Enum.Material.Neon
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.new(0.3, 0.3, 0.3)
		p.Color = (i % 5 == 0) and C.cyan or C.white
		p.Transparency = 1
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = garlandFolder
		garlandParts[i] = p
	end
end

local function stepGarland()
	local n = #garlandParts
	if n == 0 then return end
	if garland.alpha <= 0.012 then
		for i = 1, n do
			if garlandParts[i].Transparency ~= 1 then
				garlandParts[i].Transparency = 1
			end
		end
		return
	end
	local ca, sa = math.cos(garland.angle), math.sin(garland.angle)
	local trans = 1 - garland.alpha
	for i = 1, n do
		local b = garland.base[i]
		local x = b.X * ca - b.Z * sa
		local z = b.X * sa + b.Z * ca
		local pulse = 1 + math.sin(T * 3.2 + i * 0.5) * 0.18
		local p = garlandParts[i]
		p.CFrame = CFrame.new(x, b.Y, z) * CFrame.Angles(0, garland.angle, 0)
		p.Size = Vector3.new(0.3 * pulse, 0.3 * pulse, 0.3 * pulse)
		p.Transparency = trans
	end
end

local topper = { parts = {}, alpha = 0, scale = 1, y = 0 }
local energyCore = nil

local function buildTopper()
	local y = CONFIG.TreeBaseY + CONFIG.TreeHeight + 0.75
	topper.y = y

	local core = Instance.new("Part")
	core.Name = "TopperCore"
	core.Anchored = true
	core.CanCollide = false
	core.CanQuery = false
	core.CanTouch = false
	core.CastShadow = false
	core.Massless = true
	core.Material = Enum.Material.Neon
	core.Shape = Enum.PartType.Ball
	core.Size = Vector3.new(0.9, 0.9, 0.9)
	core.Color = C.white
	core.Transparency = 1
	core.Parent = fxFolder
	table.insert(topper.parts, { part = core, kind = "core", len = 0.9 })

	for i = 1, 6 do
		local blade = Instance.new("Part")
		blade.Name = "TopperBlade" .. i
		blade.Anchored = true
		blade.CanCollide = false
		blade.CanQuery = false
		blade.CanTouch = false
		blade.CastShadow = false
		blade.Massless = true
		blade.Material = Enum.Material.Neon
		blade.Size = Vector3.new(0.12, 0.12, 1.9)
		blade.Color = (i % 2 == 0) and C.cyan or C.white
		blade.Transparency = 1
		blade.Parent = fxFolder
		table.insert(topper.parts, { part = blade, kind = "blade", angle = (i / 6) * math.pi * 2, len = 1.9 })
	end

	local halo = Instance.new("Part")
	halo.Name = "TopperHalo"
	halo.Anchored = true
	halo.CanCollide = false
	halo.CanQuery = false
	halo.CanTouch = false
	halo.CastShadow = false
	halo.Massless = true
	halo.Material = Enum.Material.Neon
	halo.Shape = Enum.PartType.Ball
	halo.Size = Vector3.new(4.5, 4.5, 4.5)
	halo.Color = C.pink
	halo.Transparency = 1
	halo.Parent = fxFolder
	table.insert(topper.parts, { part = halo, kind = "halo", len = 4.5 })

	energyCore = Instance.new("Part")
	energyCore.Name = "EnergyCore"
	energyCore.Anchored = true
	energyCore.CanCollide = false
	energyCore.CanQuery = false
	energyCore.CanTouch = false
	energyCore.CastShadow = false
	energyCore.Massless = true
	energyCore.Material = Enum.Material.Neon
	energyCore.Shape = Enum.PartType.Ball
	energyCore.Size = Vector3.new(1, 1, 1)
	energyCore.Color = C.white
	energyCore.Transparency = 1
	energyCore.Parent = fxFolder
end

local function stepTopper()
	local a = topper.alpha
	if a <= 0.012 then
		for i = 1, #topper.parts do
			local e = topper.parts[i]
			if e.part.Transparency ~= 1 then e.part.Transparency = 1 end
		end
		return
	end
	local sc = topper.scale
	local pulse = 1 + math.sin(T * 4.1) * 0.09
	for i = 1, #topper.parts do
		local e = topper.parts[i]
		local p = e.part
		if e.kind == "core" then
			local s = e.len * sc * pulse
			p.Size = Vector3.new(s, s, s)
			p.CFrame = CFrame.new(0, topper.y, 0)
			p.Transparency = 1 - a
		elseif e.kind == "blade" then
			local ang = e.angle + T * 0.55
			local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
			p.Size = Vector3.new(0.12 * sc, 0.12 * sc, e.len * sc)
			p.CFrame = CFrame.lookAt(Vector3.new(0, topper.y, 0), Vector3.new(0, topper.y, 0) + dir)
			p.Transparency = 1 - a * 0.92
		else
			local s = e.len * sc * (1 + math.sin(T * 2.3) * 0.06)
			p.Size = Vector3.new(s, s, s)
			p.CFrame = CFrame.new(0, topper.y, 0)
			p.Transparency = 1 - a * 0.16
		end
	end
end

--───────────────────────────────────────────────────────────────────────────────
--  6.3 · PARTICLE UPDATE
--───────────────────────────────────────────────────────────────────────────────

local LOGO_CENTER = Vector3.new(0, 3.6, 0)

local function stepParticles(dt)
	local n = #POOL
	for i = 1, n do
		local s = POOL[i]
		local m = s.mode
		if m ~= M_HIDDEN then
			if m == M_DUST then
				s.pos = s.pos + s.vel * dt
				if s.pos.Z > 55 then
					s.pos = Vector3.new(rnd(-26, 26), rnd(-16, 16), -32)
				elseif s.pos.Z < -34 then
					s.pos = Vector3.new(rnd(-26, 26), rnd(-16, 16), 52)
				end
				if math.abs(s.pos.X) > 30 then s.vel = Vector3.new(-s.vel.X, s.vel.Y, s.vel.Z) end
				if math.abs(s.pos.Y) > 20 then s.vel = Vector3.new(s.vel.X, -s.vel.Y, s.vel.Z) end

			elseif m == M_ORBIT then
				s.ang = s.ang + s.spd * dt
				local ca, sa = math.cos(s.ang), math.sin(s.ang)
				local r = s.rad + math.sin(T * s.pulse + s.phase) * s.radAmp
				s.pos = s.center + s.u * (ca * r) + s.v * (sa * r) + Vector3.new(0, s.yoff + math.sin(T * 1.4 + s.phase) * 0.35, 0)
				if s.streak then
					s.dir = s.u * (-sa * r) + s.v * (ca * r)
				end

			elseif m == M_GATHER then
				if s.delay > 0 then
					s.delay -= dt
					-- drift slightly while waiting
					s.pos = s.pos + s.vel * dt * 0.25
				else
					s.t += dt / s.dur
					local a = clamp01(s.t)
					local e = 1 - (1 - a) ^ 3
					local arc = math.sin(a * math.pi) * s.arc
					local swirl = Vector3.new(
						math.sin(s.phase + a * 6.0) * arc,
						math.cos(s.phase + a * 5.0) * arc * 0.6,
						math.cos(s.phase + a * 6.0) * arc
					)
					s.pos = s.from:Lerp(s.home, e) + swirl * (1 - e)
					if a >= 1 then
						s.mode = M_TREE
					end
				end

			elseif m == M_TREE then
				local ph = s.phase
				s.pos = s.home + Vector3.new(
					math.sin(T * 1.9 + ph) * s.amp,
					math.sin(T * 2.6 + ph * 1.7) * s.amp * 1.2,
					math.cos(T * 1.7 + ph) * s.amp
				)
				s.alpha = (s.baseAlpha + math.sin(T * 2.2 + ph) * 0.16) * treeDim

			elseif m == M_FLOAT then
				s.pos = s.home + Vector3.new(
					math.sin(T * 0.9 + s.phase) * 0.8,
					math.sin(T * 1.3 + s.phase * 1.3) * 0.6,
					math.cos(T * 1.1 + s.phase) * 0.8
				)

			elseif m == M_CHARGE then
				s.chargeT += dt / s.chargeDur
				local a = clamp01(s.chargeT)
				local e = a * a
				local target = LOGO_CENTER
				local base = s.chargeFrom:Lerp(target, e)
				local spinA = a * 7.0 + s.phase
				local radius = (1 - e) * 3.2
				s.pos = base + Vector3.new(math.cos(spinA) * radius, math.sin(spinA) * radius * 0.6, math.sin(spinA) * radius)
				s.alpha = s.baseAlpha * (1 - e * 0.55)

			elseif m == M_BURST then
				s.life -= dt
				if s.life <= 0 then
					s.mode = M_HIDDEN
					s.alpha = 0
				else
					s.pos = s.pos + s.vel * dt
					s.vel = s.vel * (1 - math.min(0.95, s.drag * dt))
					local k = s.life / s.maxLife
					s.alpha = s.baseAlpha * (k ^ 0.42)
					s.size = s.baseSize * (0.35 + 0.65 * k)
				end
			end

			applyParticle(s)
		end
	end
end

local function resetParticles()
	for i = 1, #POOL do
		local s = POOL[i]
		s.mode = M_HIDDEN
		s.alpha = 0
		s.streak = false
		s.colorSet = false
		s.lastAlpha = -1
		s.lastSize = -1
		if s.shown then
			s.part.Transparency = 1
			s.shown = false
		end
	end
end

--───────────────────────────────────────────────────────────────────────────────
--  6.4 · TREE GEOMETRY HELPERS
--───────────────────────────────────────────────────────────────────────────────

local function treeHome()
	local u = 1 - math.sqrt(math.random())
	local y = CONFIG.TreeBaseY + u * CONFIG.TreeHeight
	local rMax = CONFIG.TreeBaseRadius * (1 - u) ^ 1.05
	local shell = 0.58 + 0.42 * math.random()
	local r = rMax * shell
	local a = math.random() * math.pi * 2 + u * 9.0
	local jy = (math.random() - 0.5) * 0.35
	return Vector3.new(math.cos(a) * r, y + jy, math.sin(a) * r), u
end

local function treeColor(u)
	local roll = math.random()
	if u > 0.88 then
		return C.white
	elseif u > 0.72 then
		return roll < 0.5 and C.ice or C.white
	elseif u > 0.46 then
		return roll < 0.55 and C.pink or C.rose
	else
		return roll < 0.62 and C.pink or (roll < 0.86 and C.magenta or C.violet)
	end
end

--───────────────────────────────────────────────────────────────────────────────
--  6.5 · SCENE BUILDERS
--───────────────────────────────────────────────────────────────────────────────

local function startDust(count, spread)
	for i = 1, math.min(count, #POOL) do
		local s = POOL[i]
		s.mode = M_DUST
		s.pos = Vector3.new(rnd(-spread, spread), rnd(-spread * 0.55, spread * 0.55), rnd(-24, 44))
		s.vel = Vector3.new(rnd(-0.55, 0.55), rnd(-0.28, 0.28), rnd(-1.4, 0.9))
		s.size = rnd(0.05, 0.20)
		s.color = pick({ C.white, C.cyan, C.pink, C.violet, C.ice })
		s.colorSet = false
		s.alpha = rnd(0.22, 0.80)
		s.baseAlpha = s.alpha
		s.phase = rnd(0, 6.28)
		applyParticle(s)
	end
end

local function startVortex(count, radius)
	for i = 1, math.min(count, #POOL) do
		local s = POOL[i]
		s.mode = M_ORBIT
		s.center = Vector3.new(0, 1.2, 0)
		local tilt = math.rad(rnd(-26, 26))
		local roll = math.rad(rnd(-14, 14))
		local ct, st = math.cos(tilt), math.sin(tilt)
		local cr, sr = math.cos(roll), math.sin(roll)
		-- orbit plane faces the camera (XY) and is tilted about X
		s.u = Vector3.new(cr, sr * ct, sr * st)
		s.v = Vector3.new(-sr, cr * ct, cr * st)
		s.ang = rnd(0, math.pi * 2)
		if math.random() < 0.62 then
			s.rad = radius * rnd(0.92, 1.10)
		else
			s.rad = radius * rnd(0.18, 0.92)
		end
		s.spd = rnd(0.45, 1.05) * (math.random() < 0.85 and 1 or -1)
		s.yoff = rnd(-1.6, 1.6)
		s.radAmp = rnd(0.05, 0.55)
		s.pulse = rnd(0.8, 2.4)
		s.size = rnd(0.12, 0.32)
		s.color = pick({ C.pink, C.magenta, C.pink, C.rose, C.cyan, C.purple })
		s.colorSet = false
		s.alpha = 0
		s.baseAlpha = rnd(0.55, 1)
		s.phase = rnd(0, 6.28)
		s.streak = false
		applyParticle(s)
	end
end

local function startStreams(count, radius)
	-- streams occupy the tail of the pool so they never fight tree particles
	local total = #POOL
	local startIdx = math.max(1, total - count + 1)
	for i = startIdx, total do
		local s = POOL[i]
		s.mode = M_ORBIT
		s.center = Vector3.new(0, 1.2, 0)
		local tilt = math.rad(rnd(-30, 30))
		s.u = Vector3.new(1, 0, 0)
		s.v = Vector3.new(0, math.cos(tilt), math.sin(tilt))
		s.ang = rnd(0, math.pi * 2)
		s.rad = radius * rnd(0.75, 1.35)
		s.spd = rnd(0.7, 1.5)
		s.yoff = rnd(-1.0, 1.0)
		s.radAmp = rnd(0.1, 0.9)
		s.pulse = rnd(1.0, 3.0)
		s.size = rnd(0.35, 0.75)
		s.color = pick({ C.cyan, C.pink, C.white, C.magenta })
		s.colorSet = false
		s.alpha = 0
		s.baseAlpha = rnd(0.35, 0.85)
		s.phase = rnd(0, 6.28)
		s.streak = true
		s.dir = Vector3.new(1, 0, 0)
		applyParticle(s)
	end
end

local function gatherTree(count)
	for i = 1, #POOL do
		local s = POOL[i]
		if i <= count then
			local home, u = treeHome()
			s.home = home
			s.treeU = u
			s.from = (s.mode == M_HIDDEN) and Vector3.new(rnd(-22, 22), rnd(-14, 18), rnd(-14, 14)) or s.pos
			s.vel = Vector3.new(0, 0, 0)
			s.mode = M_GATHER
			s.t = 0
			s.dur = rnd(0.85, 1.55)
			s.delay = (1 - u) * 0.80 + rnd(0, 0.55)
			s.size = rnd(0.13, 0.33)
			s.color = treeColor(u)
			s.colorSet = false
			s.alpha = rnd(0.72, 1)
			s.baseAlpha = s.alpha
			s.arc = rnd(0.4, 2.6)
			s.phase = rnd(0, 6.28)
			s.amp = rnd(0.03, 0.10)
			s.streak = false
		elseif s.mode == M_ORBIT then
			-- leftover orbit particles become ambient dust
			s.mode = M_DUST
			s.streak = false
			s.vel = Vector3.new(rnd(-0.4, 0.4), rnd(-0.2, 0.2), rnd(-0.6, 0.4))
			s.alpha = rnd(0.15, 0.5)
			s.baseAlpha = s.alpha
			s.size = rnd(0.06, 0.18)
		end
	end
end

local function instantTree(count)
	for i = 1, #POOL do
		local s = POOL[i]
		if i <= count then
			local home, u = treeHome()
			s.home = home
			s.treeU = u
			s.pos = home
			s.mode = M_TREE
			s.size = rnd(0.13, 0.33)
			s.color = treeColor(u)
			s.colorSet = false
			s.alpha = rnd(0.72, 1)
			s.baseAlpha = s.alpha
			s.phase = rnd(0, 6.28)
			s.amp = rnd(0.03, 0.10)
			s.streak = false
			applyParticle(s)
		end
	end
end

local function detachToLogo(count)
	local total = #POOL
	local startIdx = math.max(1, total - count + 1)
	for i = startIdx, total do
		local s = POOL[i]
		s.mode = M_ORBIT
		s.center = LOGO_CENTER
		local tilt = math.rad(rnd(-40, 40))
		local roll = rnd(0, math.pi * 2)
		local ct, st = math.cos(tilt), math.sin(tilt)
		local cr, sr = math.cos(roll), math.sin(roll)
		s.u = Vector3.new(cr, sr * ct, sr * st)
		s.v = Vector3.new(-sr, cr * ct, cr * st)
		s.ang = rnd(0, math.pi * 2)
		s.rad = rnd(3.2, 7.5)
		s.spd = rnd(0.25, 0.75)
		s.yoff = rnd(-1.2, 1.2)
		s.radAmp = rnd(0.1, 0.7)
		s.pulse = rnd(0.6, 2.0)
		s.size = rnd(0.08, 0.22)
		s.color = pick({ C.white, C.cyan, C.pink, C.rose })
		s.colorSet = false
		s.alpha = rnd(0.35, 0.9)
		s.baseAlpha = s.alpha
		s.phase = rnd(0, 6.28)
		s.streak = false
		applyParticle(s)
	end
end

local function explodeAll(power)
	for i = 1, #POOL do
		local s = POOL[i]
		if s.mode ~= M_HIDDEN then
			local dir = s.pos - LOGO_CENTER
			if dir.Magnitude < 0.05 then
				dir = Vector3.new(rnd(-1, 1), rnd(-1, 1), rnd(-1, 1))
			end
			dir = dir.Unit
			local speed = rnd(7, 30) * power
			s.mode = M_BURST
			-- bias the debris laterally so it fills the frame instead of flying past
			-- the camera (which sits far back on +Z during the recoil)
			local v0 = dir * speed + Vector3.new(0, rnd(-2, 5), 0)
			s.vel = Vector3.new(v0.X * 1.2, v0.Y * 1.2, v0.Z * 0.42)
			s.life = rnd(2.6, 5.0)
			s.maxLife = s.life
			s.drag = rnd(0.3, 0.85)
			s.baseSize = s.size * 2.4
			s.size = s.baseSize
			s.baseAlpha = math.max(s.alpha, 0.85)
			s.streak = false
		end
	end

	-- second pass: bright fast sparks drawn from every particle still parked in
	-- the pool, so the burst reads as a dense field of thousands of fragments
	local sparks = 0
	local sparkCap = math.floor(#POOL * 0.45)
	for i = 1, #POOL do
		if sparks >= sparkCap then
			break
		end
		local s = POOL[i]
		if s.mode == M_HIDDEN then
			local dir = Vector3.new(rnd(-1, 1), rnd(-1, 1), rnd(-1, 1))
			if dir.Magnitude < 0.05 then
				dir = Vector3.new(0, 1, 0)
			end
			dir = dir.Unit
			local speed = rnd(14, 46) * power
			s.mode = M_BURST
			s.pos = LOGO_CENTER + dir * rnd(0, 2.5)
			s.vel = Vector3.new(dir.X * speed * 1.25, dir.Y * speed * 1.25, dir.Z * speed * 0.45)
			s.life = rnd(1.3, 2.8)
			s.maxLife = s.life
			s.drag = rnd(0.22, 0.6)
			s.baseSize = rnd(0.22, 0.62)
			s.size = s.baseSize
			s.baseAlpha = rnd(0.75, 1.0)
			s.color = pick({ C.white, C.ice, C.rose, C.cyan, C.pink })
			s.colorSet = false
			s.streak = false
			sparks += 1
		end
	end
end

--═══════════════════════════════════════════════════════════════════════════════
--  7 · CAMERA CONTROLLER
--═══════════════════════════════════════════════════════════════════════════════

local camState = {
	pos = Vector3.new(0, 2.4, 46),
	look = Vector3.new(0, 2, 0),
	roll = 0,
	shake = 0,
	fov = CONFIG.CameraFOV,
}

local function applyCamera()
	local t = T
	local sh = camState.shake
	local sx = (math.sin(t * 7.3) + math.sin(t * 3.1) * 0.6) * sh
	local sy = (math.cos(t * 5.7) + math.sin(t * 2.3) * 0.4) * sh
	local pos = camState.pos + Vector3.new(sx, sy, 0)
	cam.CFrame = CFrame.lookAt(pos, camState.look) * CFrame.Angles(0, 0, camState.roll + math.sin(t * 0.7) * sh * 0.35)
	if math.abs(cam.FieldOfView - camState.fov) > 0.01 then
		cam.FieldOfView = camState.fov
	end
end

local function camTo(id, duration, posTo, lookTo, easeFn, fovTo)
	local p0, l0, f0 = camState.pos, camState.look, camState.fov
	return tw(id, duration, easeFn or Ease.inOutSine, function(a)
		camState.pos = p0:Lerp(posTo, a)
		camState.look = l0:Lerp(lookTo, a)
		if fovTo then
			camState.fov = lerp(f0, fovTo, a)
		end
	end)
end

--═══════════════════════════════════════════════════════════════════════════════
--  8 · 2D LAYER ANIMATION
--═══════════════════════════════════════════════════════════════════════════════

local starCursor = 1
local nebulaCursor = 1
local glowPulse = 1
local glowLevel = 0

local function step2D(dt)
	-- twinkle (round-robin to keep the budget tiny)
	local n = #starList
	if n > 0 then
		local slice = math.max(1, math.floor(n / 3))
		for k = 1, slice do
			local idx = ((starCursor + k - 2) % n) + 1
			local st = starList[idx]
			if st.label.ImageTransparency < 0.99 then
				local w = 0.5 + 0.5 * math.sin(T * st.tw + st.ph)
				st.label.ImageTransparency = st.base + (1 - st.base) * 0.42 * w
			end
		end
		starCursor = ((starCursor + slice - 1) % n) + 1
	end

	-- nebula drift
	local nb = #nebulaList
	if nb > 0 then
		for k = 1, math.min(2, nb) do
			local idx = ((nebulaCursor + k - 2) % nb) + 1
			local e = nebulaList[idx]
			if e.label.ImageTransparency < 0.99 then
				e.label.Rotation = e.rot0 + math.sin(T * 0.12 + e.ph) * e.spin * 4
				e.label.Position = UDim2.fromScale(
					e.label.Position.X.Scale,
					e.label.Position.Y.Scale + math.sin(T * 0.25 + e.ph) * 0.0006
				)
			end
		end
		nebulaCursor = ((nebulaCursor + 2 - 1) % nb) + 1
	end

	-- core halo breathing
	if glowLevel > 0.001 then
		local pulse = 1 + math.sin(T * 1.6) * 0.06
		coreGlow.Size = UDim2.fromScale(1.9 * glowPulse * pulse, 1.9 * glowPulse * pulse)
		cyanGlow.Position = UDim2.fromScale(0.32 + math.sin(T * 0.4) * 0.05, 0.30 + math.cos(T * 0.33) * 0.04)
	end
end

--═══════════════════════════════════════════════════════════════════════════════
--  9 · MASTER RENDER LOOP
--═══════════════════════════════════════════════════════════════════════════════

local connections = {}

local function track(conn)
	table.insert(connections, conn)
	return conn
end

track(RunService.RenderStepped:Connect(function(dt)
	if destroyed then return end
	dt = math.min(dt, 0.08)
	T += dt
	applyCamera()
	stepParticles(dt)
	stepRing()
	stepGarland()
	stepTopper()
	step2D(dt)
end))

--═══════════════════════════════════════════════════════════════════════════════
-- 10 · TIMELINE — SCENE 1 · DARK UNIVERSE
--═══════════════════════════════════════════════════════════════════════════════

local cfg = PRESETS.Medium

local function sceneUniverse(id)
	camState.pos = Vector3.new(0, 2.4, 46)
	camState.look = Vector3.new(0, 2, 0)
	camState.roll = 0
	camState.fov = CONFIG.CameraFOV
	camState.shake = 0.015

	-- stars fade in, staggered
	task.spawn(function()
		tw(id, 3.8, Ease.outQuad, function(a)
			for i = 1, #starList do
				local st = starList[i]
				local p = clamp01(a * 1.55 - st.delay)
				st.label.ImageTransparency = 1 - (1 - st.base) * p
			end
		end)
	end)

	-- nebula blooms in
	task.spawn(function()
		tw(id, 5.2, Ease.inOutSine, function(a)
			for i = 1, #nebulaList do
				local nb = nebulaList[i]
				local p = clamp01(a * 1.35 - nb.delay)
				nb.label.ImageTransparency = 1 - (1 - nb.base) * p
			end
		end)
	end)

	-- soft halo grows
	task.spawn(function()
		tw(id, 4.5, Ease.outCubic, function(a)
			glowLevel = a * 0.35
			coreGlow.ImageTransparency = 1 - 0.55 * a
			cyanGlow.ImageTransparency = 1 - 0.42 * a
			glowPulse = 1
		end)
	end)

	startDust(math.min(cfg.dust, #POOL), 26)

	-- slow forward push
	tw(id, 7.6, Ease.inOutSine, function(a)
		camState.pos = Vector3.new(
			math.sin(a * 1.35) * 1.1,
			2.4 + math.sin(a * 2.1) * 0.55,
			46 - 11 * a
		)
		camState.look = Vector3.new(math.sin(a * 0.85) * 0.7, 2.0 + math.sin(a * 1.7) * 0.45, 0)
		camState.roll = math.sin(a * 1.2) * 0.012
	end)
end

--═══════════════════════════════════════════════════════════════════════════════
-- 11 · TIMELINE — SCENE 2 · ENERGY VORTEX
--═══════════════════════════════════════════════════════════════════════════════

local function sceneVortex(id)
	ring.alpha = 0
	ring.radius = 0.5
	ring.tilt = math.rad(14)
	ring.spin = 0
	ring.thickness = 0.24
	ring.cy = 1.2

	-- ring grows with a punchy overshoot
	task.spawn(function()
		tw(id, 2.3, Ease.outBack, function(a)
			ring.radius = lerp(0.5, 9.6, a)
			ring.alpha = clamp01(a * 1.5)
		end)
	end)

	-- ring keeps spinning & tilting
	task.spawn(function()
		tw(id, 7.0, Ease.linear, function(a)
			ring.spin = a * math.pi * 1.4
			ring.tilt = math.rad(14 + math.sin(a * 5.2) * 7)
			ring.thickness = 0.24 + math.sin(a * 8.0) * 0.05
		end)
	end)

	-- orbiting particles fade in
	startVortex(math.min(cfg.pool - cfg.streams, #POOL), 9.6)
	task.spawn(function()
		tw(id, 2.6, Ease.outCubic, function(a)
			local lim = math.min(cfg.pool - cfg.streams, #POOL)
			for i = 1, lim do
				local s = POOL[i]
				if s.mode == M_ORBIT then
					s.alpha = s.baseAlpha * a
				end
			end
		end)
	end)

	-- energy streams
	startStreams(math.min(cfg.streams, #POOL), 11)
	task.spawn(function()
		tw(id, 3.0, Ease.outCubic, function(a)
			for i = 1, #POOL do
				local s = POOL[i]
				if s.streak and s.mode == M_ORBIT then
					s.alpha = s.baseAlpha * a
				end
			end
		end)
	end)

	-- halo intensifies
	task.spawn(function()
		tw(id, 3.5, Ease.inOutSine, function(a)
			glowLevel = lerp(0.35, 0.75, a)
			coreGlow.ImageTransparency = lerp(0.45, 0.72, a)
			coreGlow.ImageColor3 = C.magenta
		end)
	end)

	-- cinematic orbit
	tw(id, 7.2, Ease.inOutSine, function(a)
		local ang = math.rad(-32 + 64 * a)
		local dist = 37 - 6 * a
		camState.pos = Vector3.new(math.sin(ang) * dist, 3.0 + math.sin(a * math.pi) * 2.6, math.cos(ang) * dist)
		camState.look = Vector3.new(0, 1.3, 0)
		camState.roll = math.rad(-5 + 10 * a)
		camState.fov = 52 + 5 * a
		camState.shake = 0.02
	end)
end

--═══════════════════════════════════════════════════════════════════════════════
-- 12 · TIMELINE — SCENE 3 · CHRISTMAS TREE FORMATION
--═══════════════════════════════════════════════════════════════════════════════

local function sceneTree(id)
	-- vortex ring collapses into the core
	task.spawn(function()
		tw(id, 1.1, Ease.inCubic, function(a)
			ring.radius = lerp(9.6, 0.2, a)
			ring.alpha = 1 - a
		end)
	end)

	-- particles gather into the tree
	gatherTree(math.min(cfg.treeCount, #POOL))

	task.spawn(function()
		tw(id, 3.2, Ease.inOutSine, function(a)
			glowLevel = lerp(0.75, 0.9, a)
			coreGlow.ImageTransparency = lerp(0.72, 0.62, a)
			coreGlow.ImageColor3 = C.pink
			cyanGlow.ImageTransparency = lerp(0.58, 0.72, a)
		end)
	end)

	-- garland appears once the shell exists
	task.spawn(function()
		waitT(id, 1.9)
		garland.alpha = 0
		tw(id, 1.8, Ease.outCubic, function(a)
			garland.alpha = a
		end)
	end)

	task.spawn(function()
		tw(id, 9.0, Ease.linear, function(a)
			garland.angle = a * math.pi * 1.1
		end)
	end)

	-- topper pops
	task.spawn(function()
		waitT(id, 2.7)
		topper.alpha = 0
		topper.scale = 0.2
		tw(id, 1.2, Ease.outElastic, function(a)
			topper.alpha = clamp01(a * 1.6)
			topper.scale = lerp(0.2, 1, a)
		end)
	end)

	-- camera pulls back to reveal the whole tree
	tw(id, 7.4, Ease.inOutSine, function(a)
		local ang = math.rad(10 - 16 * a)
		local dist = 22 + 2 * a
		camState.pos = Vector3.new(math.sin(ang) * dist, 2.2 + 2.2 * a, math.cos(ang) * dist)
		camState.look = Vector3.new(0, 1.0 + 1.4 * a, 0)
		camState.roll = math.rad(2 - 4 * a)
		camState.fov = lerp(57, 54, a)
		camState.shake = 0.012
	end)
end

--═══════════════════════════════════════════════════════════════════════════════
-- 13 · TIMELINE — SCENE 4 · KYZEN BRAND REVEAL
--═══════════════════════════════════════════════════════════════════════════════

local function showLogo(id, duration)
	local n = #logoLetters
	tw(id, duration, Ease.outCubic, function(a)
		for i = 1, n do
			local l = logoLetters[i]
			local p = clamp01(a * 2.0 - (i - 1) * 0.17)
			local e = Ease.outCubic(p)
			l.label.TextTransparency = 1 - e
			l.label.Position = UDim2.new(0.5, l.baseX, 0.46, l.baseY + (1 - e) * 34)
			l.glowBack.TextTransparency = 1 - e * 0.62
			l.glowBack.Position = UDim2.new(0.5, l.baseX - 2, 0.46, l.baseY - 2 + (1 - e) * 34)
			l.glowSoft.TextTransparency = 1 - e * 0.34
			l.glowSoft.Position = UDim2.new(0.5, l.baseX - 6, 0.46, l.baseY - 6 + (1 - e) * 34)
			l.stroke.Transparency = 1 - e * 0.55
		end
		local tp = clamp01((a - 0.5) / 0.5)
		tagline.TextTransparency = 1 - tp * 0.55
		logoGlow.ImageTransparency = 1 - a * 0.62
		logoShade.ImageTransparency = 1 - a * 0.74
		logoStreak.BackgroundTransparency = 1 - a * 0.35
		logoStreak.Size = UDim2.fromScale(0.72 * a, 0.0022)
	end)
end

local function hideLogo(id, duration)
	local n = #logoLetters
	tw(id, duration, Ease.inQuad, function(a)
		for i = 1, n do
			local l = logoLetters[i]
			l.label.TextTransparency = a
			l.glowBack.TextTransparency = math.min(1, a * 1.2)
			l.glowSoft.TextTransparency = math.min(1, a * 1.2)
			l.stroke.Transparency = a
		end
		tagline.TextTransparency = a
		logoGlow.ImageTransparency = a
		logoShade.ImageTransparency = a
		logoStreak.BackgroundTransparency = a
	end)
end

local function sceneReveal(id)
	-- background darkens
	task.spawn(function()
		tw(id, 4.0, Ease.inOutSine, function(a)
			for i = 1, #nebulaList do
				local nb = nebulaList[i]
				nb.label.ImageTransparency = lerp(nb.base, math.min(0.98, nb.base + 0.10), a)
			end
			for i = 1, #starList do
				local st = starList[i]
				st.base = lerp(st.base, math.min(0.92, st.base + 0.25), a * 0.02)
			end
			vigTop.BackgroundTransparency = lerp(0, 0.25, a)
			vigBottom.BackgroundTransparency = lerp(0, 0.25, a)
		end)
	end)

	-- the tree recedes into shadow so the wordmark owns the frame
	task.spawn(function()
		tw(id, 2.6, Ease.inOutSine, function(a)
			treeDim = lerp(1, 0.42, a)
		end)
	end)

	-- camera pushes toward the tree
	task.spawn(function()
		camTo(id, 6.4, Vector3.new(0.6, 2.6, 20.5), Vector3.new(0, 1.8, 0), Ease.inOutSine, 50)
	end)

	-- some particles detach and orbit the logo
	task.spawn(function()
		waitT(id, 1.2)
		detachToLogo(math.min(70, math.floor(cfg.pool * 0.16)))
	end)

	-- logo reveal
	task.spawn(function()
		waitT(id, 1.6)
		showLogo(id, 2.6)
	end)

	-- subtle drift while logo holds
	waitT(id, 6.4)
	if not alive(id) then return end
	tw(id, 1.6, Ease.inOutSine, function(a)
		camState.pos = Vector3.new(lerp(0.6, -0.4, a), lerp(2.6, 2.9, a), lerp(20.5, 19.2, a))
		camState.look = Vector3.new(0, 1.8, 0)
		camState.shake = 0.008
	end)
end

--═══════════════════════════════════════════════════════════════════════════════
-- 14 · TIMELINE — SCENE 5 · FINAL EXPLOSION & GALAXY
--═══════════════════════════════════════════════════════════════════════════════

local function sceneFinale(id)
	-- 1 · energy accumulation ------------------------------------------------
	treeDim = 1
	camState.shake = 0.02
	for i = 1, #POOL do
		local s = POOL[i]
		if s.mode == M_TREE or s.mode == M_ORBIT or s.mode == M_GATHER or s.mode == M_DUST then
			s.mode = M_CHARGE
			s.chargeFrom = s.pos
			s.chargeT = 0
			s.chargeDur = rnd(0.55, 1.25)
			s.baseAlpha = math.max(s.alpha, 0.4)
			s.streak = false
		end
	end

	task.spawn(function()
		tw(id, 1.5, Ease.inQuad, function(a)
			glowLevel = lerp(0.9, 1.35, a)
			coreGlow.ImageTransparency = lerp(0.62, 0.25, a)
			coreGlow.ImageColor3 = C.white
			cyanGlow.ImageTransparency = lerp(0.72, 0.35, a)
			ring.radius = lerp(0.2, 3.2, a)
			ring.alpha = a * 0.9
			ring.thickness = lerp(0.2, 0.5, a)
			ring.tilt = math.rad(lerp(14, 30, a))
		end)
		tw(id, 1.5, Ease.linear, function(a)
			ring.spin = a * 9
		end)
		tw(id, 1.5, Ease.inQuad, function(a)
			garland.alpha = 1 - a
			topper.alpha = 1 - a * 0.6
			topper.scale = 1 + a * 0.4
			if energyCore then
				local s = lerp(0.2, 5.5, a)
				energyCore.Size = Vector3.new(s, s, s)
				energyCore.CFrame = CFrame.new(LOGO_CENTER)
				energyCore.Transparency = lerp(0.85, 0.35, a)
			end
		end)
		camTo(id, 1.5, Vector3.new(0, 3.6, 11.5), Vector3.new(0, 3.6, 0), Ease.inQuad, 42)
	end)

	waitT(id, 1.5)
	if not alive(id) then return end

	-- 2 · flash ---------------------------------------------------------------
	flash.BackgroundColor3 = C.white
	tw(id, 0.16, Ease.outQuad, function(a)
		flash.BackgroundTransparency = 1 - a * 0.92
	end)
	waitT(id, 0.10)
	if not alive(id) then return end

	-- 3 · explosion -----------------------------------------------------------
	explodeAll(1)
	if energyCore then
		energyCore.Transparency = 1
	end
	topper.alpha = 0
	garland.alpha = 0
	ring.alpha = 0

	task.spawn(function()
		hideLogo(id, 0.5)
	end)

	-- shockwave (3D ring)
	task.spawn(function()
		ring.alpha = 1
		ring.thickness = 0.6
		ring.tilt = math.rad(20)
		tw(id, 1.5, Ease.outQuart, function(a)
			ring.radius = lerp(0.5, 42, a)
			ring.alpha = 1 - a
			ring.thickness = lerp(0.6, 0.06, a)
		end)
	end)

	-- shockwave (2D ring)
	task.spawn(function()
		shockRing.Size = UDim2.fromScale(0.04, 0.04)
		shockStroke.Transparency = 0
		shockStroke.Thickness = 4
		tw(id, 1.35, Ease.outQuart, function(a)
			shockRing.Size = UDim2.fromScale(0.04 + 2.4 * a, 0.04 + 2.4 * a)
			shockStroke.Transparency = a
			shockStroke.Thickness = lerp(4, 1, a)
		end)
		shockStroke.Transparency = 1
	end)

	-- flash decay
	task.spawn(function()
		tw(id, 1.1, Ease.outCubic, function(a)
			flash.BackgroundTransparency = lerp(0.08, 1, a)
		end)
	end)

	-- camera recoil
	task.spawn(function()
		camState.shake = 0.35
		tw(id, 2.2, Ease.outCubic, function(a)
			camState.pos = Vector3.new(0, lerp(3.6, 6.0, a), lerp(11.5, 34, a))
			camState.look = Vector3.new(0, lerp(3.6, 2.0, a), 0)
			camState.fov = lerp(42, 58, a)
			camState.shake = lerp(0.35, 0.02, a)
		end)
	end)

	waitT(id, 1.9)
	if not alive(id) then return end

	-- 4 · galaxy aftermath ----------------------------------------------------
	task.spawn(function()
		tw(id, 3.2, Ease.inOutSine, function(a)
			for i = 1, #nebulaList do
				local nb = nebulaList[i]
				nb.label.ImageTransparency = lerp(nb.label.ImageTransparency, math.max(0.68, nb.base - 0.16), a * 0.35)
			end
			for i = 1, #starList do
				local st = starList[i]
				st.base = lerp(st.base, 0.18, a * 0.25)
			end
			coreGlow.ImageColor3 = C.purple
			coreGlow.ImageTransparency = lerp(0.9, 0.72, a)
			cyanGlow.ImageTransparency = lerp(0.9, 0.8, a)
			glowLevel = lerp(1.35, 1.0, a)
		end)
	end)

	-- gentle drifting dust for the final galaxy
	task.spawn(function()
		waitT(id, 0.6)
		for i = 1, math.min(60, #POOL) do
			local s = POOL[i]
			if s.mode == M_HIDDEN then
				s.mode = M_DUST
				s.pos = Vector3.new(rnd(-30, 30), rnd(-18, 18), rnd(-20, 30))
				s.vel = Vector3.new(rnd(-0.3, 0.3), rnd(-0.15, 0.15), rnd(-0.4, 0.2))
				s.size = rnd(0.05, 0.16)
				s.color = pick({ C.white, C.ice, C.rose, C.cyan })
				s.colorSet = false
				s.alpha = rnd(0.1, 0.45)
				s.baseAlpha = s.alpha
				s.phase = rnd(0, 6.28)
				applyParticle(s)
			end
		end
	end)

	-- slow final drift
	task.spawn(function()
		tw(id, 6.0, Ease.inOutSine, function(a)
			camState.pos = Vector3.new(math.sin(a * 1.2) * 2.2, lerp(6.0, 4.0, a), lerp(34, 31, a))
			camState.look = Vector3.new(math.sin(a * 0.9) * 1.2, 1.5, 0)
			camState.roll = math.sin(a * 1.1) * 0.02
		end)
	end)

	waitT(id, 2.6)
	if not alive(id) then return end

	-- faint brand watermark on the galaxy
	task.spawn(function()
		tw(id, 2.0, Ease.outCubic, function(a)
			for i = 1, #logoLetters do
				local l = logoLetters[i]
				l.label.TextTransparency = 1 - a * 0.45
				l.label.Position = UDim2.new(0.5, l.baseX, 0.46, l.baseY + 120)
				l.glowBack.TextTransparency = 1
				l.glowSoft.TextTransparency = 1
				l.stroke.Transparency = 1 - a * 0.25
			end
			tagline.TextTransparency = 1
		end)
	end)

	waitT(id, 4.0)
end

--═══════════════════════════════════════════════════════════════════════════════
-- 15 · SEQUENCER
--═══════════════════════════════════════════════════════════════════════════════

local function resetScene()
	runId += 1
	resetParticles()
	ring.alpha = 0
	ring.radius = 0.2
	garland.alpha = 0
	garland.angle = 0
	topper.alpha = 0
	topper.scale = 1
	if energyCore then
		energyCore.Transparency = 1
	end
	flash.BackgroundTransparency = 1
	shockStroke.Transparency = 1
	coreGlow.ImageTransparency = 1
	cyanGlow.ImageTransparency = 1
	coreGlow.ImageColor3 = C.pink
	glowLevel = 0
	glowPulse = 1
	treeDim = 1
	for i = 1, #starList do
		starList[i].label.ImageTransparency = 1
	end
	for i = 1, #nebulaList do
		nebulaList[i].label.ImageTransparency = 1
	end
	for i = 1, #logoLetters do
		local l = logoLetters[i]
		l.label.TextTransparency = 1
		l.glowBack.TextTransparency = 1
		l.glowSoft.TextTransparency = 1
		l.stroke.Transparency = 1
		l.label.Position = UDim2.new(0.5, l.baseX, 0.46, l.baseY)
	end
	tagline.TextTransparency = 1
	logoGlow.ImageTransparency = 1
	logoShade.ImageTransparency = 1
	logoStreak.BackgroundTransparency = 1
	logoStreak.Size = UDim2.fromScale(0, 0.0022)
	vigTop.BackgroundTransparency = 0
	vigBottom.BackgroundTransparency = 0
end

local function playFull()
	resetScene()
	local id = runId
	task.spawn(function()
		sceneUniverse(id)
		if not alive(id) then return end
		sceneVortex(id)
		if not alive(id) then return end
		sceneTree(id)
		if not alive(id) then return end
		sceneReveal(id)
		if not alive(id) then return end
		sceneFinale(id)
		if not alive(id) then return end
		if API.onFinish then API.onFinish() end
	end)
end

local function playFinale()
	resetScene()
	local id = runId
	task.spawn(function()
		-- instant universe + tree so the skip feels intentional
		for i = 1, #starList do
			starList[i].label.ImageTransparency = starList[i].base
		end
		for i = 1, #nebulaList do
			nebulaList[i].label.ImageTransparency = nebulaList[i].base
		end
		coreGlow.ImageTransparency = 0.6
		cyanGlow.ImageTransparency = 0.7
		glowLevel = 0.9
		instantTree(math.min(cfg.treeCount, #POOL))
		garland.alpha = 1
		topper.alpha = 1
		camState.pos = Vector3.new(0, 3.4, 16.5)
		camState.look = Vector3.new(0, 3.6, 0)
		camState.fov = 46
		camState.roll = 0
		camState.shake = 0.01
		showLogo(id, 0.8)
		waitT(id, 0.9)
		if not alive(id) then return end
		sceneFinale(id)
		if not alive(id) then return end
		if API.onFinish then API.onFinish() end
	end)
end

--═══════════════════════════════════════════════════════════════════════════════
-- 16 · CONTROLS / CORE GUI STATE
--═══════════════════════════════════════════════════════════════════════════════

local controlsVisible = true
local hideToken = 0

local function fadeControls(show)
	controlsVisible = show
	local target = show and 0.42 or 1
	local textTarget = show and 0 or 1
	if show then
		for _, child in ipairs(bar:GetChildren()) do
			if child:IsA("TextButton") then
				child.Visible = true
			end
		end
		badge.Visible = true
	end
	TweenService:Create(bar, TweenInfo.new(0.35, Enum.EasingStyle.Quad), {
		BackgroundTransparency = 1,
	}):Play()
	for _, child in ipairs(bar:GetChildren()) do
		if child:IsA("TextButton") then
			TweenService:Create(child, TweenInfo.new(0.35, Enum.EasingStyle.Quad), {
				BackgroundTransparency = target,
				TextTransparency = textTarget,
			}):Play()
			local stroke = child:FindFirstChildOfClass("UIStroke")
			if stroke then
				TweenService:Create(stroke, TweenInfo.new(0.35), { Transparency = show and 0.45 or 1 }):Play()
			end
		end
	end
	TweenService:Create(badge, TweenInfo.new(0.35), { TextTransparency = show and 0.35 or 1 }):Play()
	if not show then
		task.delay(0.42, function()
			if destroyed or controlsVisible then return end
			for _, child in ipairs(bar:GetChildren()) do
				if child:IsA("TextButton") then
					child.Visible = false
				end
			end
			badge.Visible = false
		end)
	end
end

local function scheduleHide()
	hideToken += 1
	local my = hideToken
	task.delay(CONFIG.AutoHideDelay, function()
		if destroyed then return end
		if my == hideToken then
			fadeControls(false)
		end
	end)
end

local function revealControls()
	fadeControls(true)
	scheduleHide()
end

API.start = function()
	playFull()
	revealControls()
end

API.replay = function()
	playFull()
	revealControls()
end

API.skip = function()
	playFinale()
	revealControls()
end

API.onFinish = function()
	revealControls()
end

API.exit = function()
	if ENV.KYZEN_DESTROY then
		ENV.KYZEN_DESTROY()
	end
end

local QUALITY_ORDER = { "Low", "Medium", "High" }

local function currentQualityName()
	for _, name in ipairs(QUALITY_ORDER) do
		if PRESETS[name] == cfg then
			return name
		end
	end
	return "Medium"
end

local function applyQuality(name)
	local preset = PRESETS[name]
	if not preset then return end
	cfg = preset
	btnQuality.Text = "Q: " .. preset.label
	buildPool(preset.pool)
	buildRing(preset.ringSegments)
	buildGarland(preset.garland)
	-- rebuild 2D layers to match the preset
	for i = #starList, 1, -1 do
		starList[i].label:Destroy()
		starList[i] = nil
	end
	starList = {}
	buildStars(preset.stars)
	for i = #nebulaList, 1, -1 do
		nebulaList[i].label:Destroy()
		nebulaList[i] = nil
	end
	nebulaList = {}
	buildNebula(preset.nebula)
	layoutLogo()
end

API.cycleQuality = function()
	local cur = currentQualityName()
	local idx = 1
	for i, name in ipairs(QUALITY_ORDER) do
		if name == cur then idx = i end
	end
	local nextName = QUALITY_ORDER[(idx % #QUALITY_ORDER) + 1]
	applyQuality(nextName)
	playFull()
	revealControls()
end

-- tap anywhere to reveal controls
track(UserInputService.InputBegan:Connect(function(input, processed)
	if destroyed then return end
	if input.UserInputType == Enum.UserInputType.Touch
		or input.UserInputType == Enum.UserInputType.MouseButton1 then
		if not controlsVisible then
			revealControls()
		else
			scheduleHide()
		end
	end
end))

-- keep the logo typography crisp on rotation / resize
track(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	layoutLogo()
end))

--═══════════════════════════════════════════════════════════════════════════════
-- 17 · HIDE / RESTORE ROBLOX INTERFACE
--═══════════════════════════════════════════════════════════════════════════════

local function setCoreGui(enabled)
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, enabled)
	end)
	pcall(function()
		StarterGui:SetCore("TopbarEnabled", enabled)
	end)
	pcall(function()
		UserInputService.MouseIconEnabled = enabled
	end)
end

setCoreGui(false)

--═══════════════════════════════════════════════════════════════════════════════
-- 18 · CLEANUP
--═══════════════════════════════════════════════════════════════════════════════

local function destroy()
	if destroyed then return end
	destroyed = true
	runId += 1

	for i = #connections, 1, -1 do
		pcall(function()
			connections[i]:Disconnect()
		end)
		connections[i] = nil
	end

	pcall(function()
		screen:Destroy()
	end)

	pcall(function()
		for i = #POOL, 1, -1 do
			if POOL[i] and POOL[i].part then
				POOL[i].part:Destroy()
			end
			POOL[i] = nil
		end
		for i = #ringParts, 1, -1 do
			ringParts[i]:Destroy()
			ringParts[i] = nil
		end
		for i = #garlandParts, 1, -1 do
			garlandParts[i]:Destroy()
			garlandParts[i] = nil
		end
		for i = 1, #topper.parts do
			topper.parts[i].part:Destroy()
		end
		if energyCore then energyCore:Destroy() end
		if world then world:Destroy() end
		if cam then cam:Destroy() end
	end)

	setCoreGui(true)

	ENV.KYZEN_DESTROY = nil
	ENV.KYZEN_ACTIVE = nil
end

ENV.KYZEN_DESTROY = destroy
ENV.KYZEN_ACTIVE = true

--═══════════════════════════════════════════════════════════════════════════════
-- 19 · BOOT
--═══════════════════════════════════════════════════════════════════════════════

-- auto quality detection
local function detectQuality()
	if CONFIG.Quality ~= "Auto" and PRESETS[CONFIG.Quality] then
		return CONFIG.Quality
	end
	if UserInputService.TouchEnabled then
		-- mobile: check available memory to decide Low vs Medium
		local ok, mem = pcall(function()
			return game:GetService("Stats"):GetTotalMemoryUsageMb()
		end)
		if ok and type(mem) == "number" and mem > 1400 then
			return "Low"
		end
		return "Medium"
	end
	return "High"
end

local bootQuality = detectQuality()
cfg = PRESETS[bootQuality]

buildStars(cfg.stars)
buildNebula(cfg.nebula)
buildPool(cfg.pool)
buildRing(cfg.ringSegments)
buildGarland(cfg.garland)
buildTopper()
layoutLogo()

btnQuality.Text = "Q: " .. cfg.label

-- initial camera pose (dark universe)
camState.pos = Vector3.new(0, 2.4, 46)
camState.look = Vector3.new(0, 2, 0)
camState.fov = CONFIG.CameraFOV
camState.shake = 0.015

layoutLogo()
fadeControls(true)
scheduleHide()

if CONFIG.AutoPlay then
	task.spawn(function()
		-- tiny beat so the first frame is clean, then the ad starts
		task.wait(0.25)
		if not destroyed then
			playFull()
		end
	end)
else
	-- idle state: show the dark universe so the screen is never empty
	task.spawn(function()
		local id = runId
		tw(id, 3.0, Ease.outQuad, function(a)
			for i = 1, #starList do
				local st = starList[i]
				local p = clamp01(a * 1.5 - st.delay)
				st.label.ImageTransparency = 1 - (1 - st.base) * p
			end
			for i = 1, #nebulaList do
				local nb = nebulaList[i]
				local p = clamp01(a * 1.3 - nb.delay)
				nb.label.ImageTransparency = 1 - (1 - nb.base) * p
			end
			coreGlow.ImageTransparency = 1 - a * 0.5
			cyanGlow.ImageTransparency = 1 - a * 0.4
			glowLevel = a * 0.3
		end)
		startDust(math.min(cfg.dust, #POOL), 26)
	end)
end

print("[KYZEN] Fullscreen cinematic ready · quality: " .. cfg.label)
