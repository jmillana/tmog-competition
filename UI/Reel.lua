-- TmogCompetition: spinner shared by the theme draw and the player draw. Two styles:
--
--   "reel"  (carousel) a vertical slot-machine reel. Three rows are visible: the selected
--           item in the highlighted middle row, plus one above and one below.
--   "wheel" a round wheel with one coloured slice per item and a pointer at the top.
--
-- Both styles share the spin logic. The position `pos` counts items: the item under the
-- pointer / in the middle row is item round(pos) (wrapping around the list).
--
-- Spin flow: StartSpin(items) spins freely, Land(pick, onDone, jitter) slows down and stops
-- on `pick`, then the result is held for a few seconds before the spinner goes idle again.
local ADDON, ns = ...
local TC, S = ns.TC, ns.Style
local C = S.C

local Reel = {}
Reel.__index = Reel
ns.Reel = Reel

Reel.STYLES = { "reel", "wheel" }

-- Reel (carousel)
local ROW_H = 56          -- height of one reel row
local VISIBLE = 3         -- rows shown: above, selected, below
local DRAWN = VISIBLE + 2 -- extra rows so items slide in and out smoothly
local SPEED = 16          -- free spin speed (items per second)
local MIN_LAND = 18       -- at least this many items scroll by while slowing down

-- Wheel
local WHEEL_D = 256        -- wheel diameter: the size of the textures, so they are drawn 1:1
local WHEEL_TURNS = 1.25   -- free spin speed (turns per second)
local WHEEL_LAND = 1.5     -- at least this many turns while slowing down
local MAX_LABELS = 16      -- more slices than this: no names on the wheel (the result text still shows them)
local MEDIA = "Interface\\AddOns\\TmogCompetition\\Media\\"
local CIRCLE = MEDIA .. "WheelCircle"   -- anti-aliased circle
local HALF = MEDIA .. "WheelHalf"       -- right half of that circle, turned to cut the slices
local POINTER = MEDIA .. "WheelPointer" -- triangle pointing down

local RAMP = 0.5          -- seconds to reach full speed
local HOLD = 4            -- seconds the result stays before the spinner goes idle
local TIMEOUT = 15        -- stop a free spin if the leader's result never arrives

local HEIGHTS = { reel = ROW_H * VISIBLE + 8, wheel = WHEEL_D + 24 } -- the wheel leaves room for the pointer

-- Height of the spinner box for a style (windows lay out their controls below it).
function Reel.Height(style)
    return HEIGHTS[style] or HEIGHTS.reel
end

local function Sound(kit)
    if SOUNDKIT and SOUNDKIT[kit] then PlaySound(SOUNDKIT[kit]) end
end

local function Copy(list)
    local out = {}
    for i, v in ipairs(list) do out[i] = v end
    return out
end
Reel.Copy = Copy

-- Item j (any integer) shows segment (j mod n) + 1.
local function SegmentAt(j, n)
    return j % n + 1
end

-- Creates a spinner anchored at the top of `parent`, `y` pixels down.
-- opts:
--   style              "reel" (default) or "wheel"
--   label(item)        text shown for an item (default: the item itself)
--   color(seg, n, item) slice / swatch color { r, g, b }
--   emptyKey           locale key shown when there are no items
--   onTick(item)       a new item reached the pointer while spinning
--   onFinish(pick)     the spinner stopped on `pick`
--   onIdle()           the hold time after a result is over
function Reel:Create(parent, width, y, opts)
    local r = setmetatable({ opts = opts, items = {}, pos = 0, style = opts.style or "reel" }, Reel)

    local frame = S:Panel(parent, C.bg, C.border)
    frame:SetPoint("TOP", 0, y)
    frame:SetSize(width, Reel.Height(r.style))
    r.frame = frame

    if r.style == "wheel" then r:BuildWheel() else r:BuildReel(width) end

    r.empty = S:Text(r.overlay, 13, C.muted, "CENTER")
    r.empty:SetPoint("CENTER", frame)
    if opts.emptyKey then S:Static(r.empty, opts.emptyKey) end

    -- The window can be closed mid-spin, which stops OnUpdate: settle right away so
    -- the result (and the leader's follow-up action) still happens.
    frame:SetScript("OnHide", function()
        if r.state == "landing" then
            r:Draw(r.landing.start + r.landing.distance)
            r:Finish()
        elseif r.state == "spinning" then
            r:Abort()
        end
    end)
    return r
end

------------------------------------------------------------------------
-- Reel (carousel) style
------------------------------------------------------------------------
function Reel:BuildReel(width)
    local frame = self.frame

    -- Clipping viewport the rows slide through.
    local view = CreateFrame("Frame", nil, frame)
    view:SetPoint("TOPLEFT", 4, -4)
    view:SetPoint("BOTTOMRIGHT", -4, 4)
    view:SetClipsChildren(true)
    self.view = view

    self.rows = {}
    for i = 1, DRAWN do
        local row = S:Panel(view, C.panel, C.border)
        row:SetSize(width - 8, ROW_H - 6)
        row.swatch = row:CreateTexture(nil, "ARTWORK")
        row.swatch:SetPoint("TOPLEFT", 1, -1)
        row.swatch:SetPoint("BOTTOMLEFT", 1, 1)
        row.swatch:SetWidth(5)
        row.text = S:Text(row, 16, C.text, "CENTER")
        row.text:SetPoint("LEFT", 14, 0)
        row.text:SetPoint("RIGHT", -14, 0)
        self.rows[i] = row
    end

    -- Overlay: fades at the top/bottom and the highlight frame on the middle row.
    local overlay = CreateFrame("Frame", nil, view)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(view:GetFrameLevel() + 10)
    self.overlay = overlay
    local bg = C.bg
    local top = overlay:CreateTexture(nil, "OVERLAY")
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    top:SetHeight(ROW_H)
    top:SetColorTexture(1, 1, 1, 1)
    top:SetGradient("VERTICAL", CreateColor(bg[1], bg[2], bg[3], 0), CreateColor(bg[1], bg[2], bg[3], 0.85))
    local bottom = overlay:CreateTexture(nil, "OVERLAY")
    bottom:SetPoint("BOTTOMLEFT")
    bottom:SetPoint("BOTTOMRIGHT")
    bottom:SetHeight(ROW_H)
    bottom:SetColorTexture(1, 1, 1, 1)
    bottom:SetGradient("VERTICAL", CreateColor(bg[1], bg[2], bg[3], 0.85), CreateColor(bg[1], bg[2], bg[3], 0))

    local highlight = S:Panel(overlay, { 0, 0, 0, 0 }, C.accent)
    highlight:SetPoint("LEFT", -2, 0)
    highlight:SetPoint("RIGHT", 2, 0)
    highlight:SetHeight(ROW_H - 2)
    self.highlight = highlight

    -- Pointer arrows on both sides of the middle row.
    for _, side in ipairs({ { "LEFT", -7 }, { "RIGHT", 7 } }) do
        local arrow = frame:CreateTexture(nil, "OVERLAY")
        arrow:SetSize(10, 10)
        arrow:SetPoint("CENTER", frame, side[1], side[2], 0)
        arrow:SetColorTexture(unpack(C.accent))
        arrow:SetRotation(math.pi / 4)
    end
end

function Reel:DrawReel(pos, n)
    local base = math.floor(pos)
    local half = math.floor(DRAWN / 2)
    local holding = self.state == "holding"
    for i, row in ipairs(self.rows) do
        local j = base - half + i
        local seg = SegmentAt(j, n)
        local item = self.items[seg]
        row:ClearAllPoints()
        row:SetPoint("CENTER", self.view, "CENTER", 0, (j - pos) * ROW_H) -- rows above the middle are positive
        row.text:SetText(self:Label(item))
        local c = self.opts.color(seg, n, item)
        row.swatch:SetColorTexture(c[1], c[2], c[3], 1)
        if math.abs(j - pos) < 0.5 then
            row.text:SetTextColor(unpack(holding and C.gold or C.text))
            row:SetBackdropColor(unpack(C.panelHi))
        else
            row.text:SetTextColor(unpack(C.muted))
            row:SetBackdropColor(unpack(C.panel))
        end
        row:Show()
    end
end

function Reel:HideReel()
    for _, row in ipairs(self.rows) do row:Hide() end
end

------------------------------------------------------------------------
-- Wheel style
------------------------------------------------------------------------
-- Slice s (1..n) spans the screen angles centred on pi/2 + ((s - 1) - pos) * w, with
-- w = 2pi / n: the item under the top pointer is round(pos), and the wheel turns
-- clockwise as pos grows.
--
-- Every shape comes from anti-aliased textures drawn at their native size (Media/Wheel*.tga),
-- so the edges stay smooth: a slice is a flat colour cut by two half-circle masks turned to
-- its two edges (their overlap is exactly the slice).
function Reel:BuildWheel()
    local frame = self.frame
    local radius = WHEEL_D / 2
    self.radius = radius

    -- Accent rim: a slightly bigger circle behind the wheel.
    local rim = frame:CreateTexture(nil, "ARTWORK")
    rim:SetSize(WHEEL_D + 6, WHEEL_D + 6)
    rim:SetPoint("CENTER")
    rim:SetTexture(CIRCLE)
    rim:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.8)

    local disc = CreateFrame("Frame", nil, frame)
    disc:SetSize(WHEEL_D, WHEEL_D)
    disc:SetPoint("CENTER")
    self.disc = disc

    -- Dark face: shows through as a thin line where two slices meet.
    local back = disc:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetTexture(CIRCLE)
    back:SetVertexColor(unpack(C.bg))

    self.slices, self.labels = {}, {}

    local overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(disc:GetFrameLevel() + 10)
    self.overlay = overlay

    local hubRing = overlay:CreateTexture(nil, "ARTWORK", nil, 1)
    hubRing:SetSize(38, 38)
    hubRing:SetPoint("CENTER", disc)
    hubRing:SetTexture(CIRCLE)
    hubRing:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.8)
    local hub = overlay:CreateTexture(nil, "ARTWORK", nil, 2)
    hub:SetSize(32, 32)
    hub:SetPoint("CENTER", disc)
    hub:SetTexture(CIRCLE)
    hub:SetVertexColor(unpack(C.bg))
    local hubDot = overlay:CreateTexture(nil, "ARTWORK", nil, 3)
    hubDot:SetSize(8, 8)
    hubDot:SetPoint("CENTER", disc)
    hubDot:SetTexture(CIRCLE)
    hubDot:SetVertexColor(unpack(C.accent))
    self.hub = { hubRing, hub, hubDot }

    -- Pointer at the top, pointing down into the wheel (32x32 texture shown at its own size).
    local pointer = overlay:CreateTexture(nil, "OVERLAY")
    pointer:SetSize(32, 32)
    pointer:SetPoint("TOP", disc, "TOP", 0, 14)
    pointer:SetTexture(POINTER)
    pointer:SetVertexColor(unpack(C.accentHi))
    self.pointer = { pointer }
end

-- One slice: a flat colour texture on the disc with two masks (created as needed).
function Reel:GetSlice(i)
    local slice = self.slices[i]
    if slice then return slice end
    local disc = self.disc
    slice = disc:CreateTexture(nil, "ARTWORK")
    slice:SetAllPoints()
    slice:SetColorTexture(1, 1, 1, 1)
    slice.masks = {}
    for k = 1, 2 do
        local mask = disc:CreateMaskTexture()
        mask:SetAllPoints()
        mask:SetTexture(HALF, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        slice:AddMaskTexture(mask)
        slice.masks[k] = mask
    end
    self.slices[i] = slice
    return slice
end

-- Colours the slices for the current items and sets their mask shapes.
function Reel:PaintWheel()
    local n = #self.items
    for i = 1, n do
        local slice = self:GetSlice(i)
        local c = self.opts.color(i, n, self.items[i])
        local shade = (n > 1 and i % 2 == 0) and 0.82 or 1 -- neighbours of the same colour stay apart
        slice:SetVertexColor(c[1] * shade, c[2] * shade, c[3] * shade, 1)
        -- One slice is the whole circle; two are half circles (one cut each); more need both cuts.
        slice.masks[1]:SetTexture(n == 1 and CIRCLE or HALF, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        slice.masks[2]:SetTexture(n <= 2 and CIRCLE or HALF, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    end
    for i = n + 1, #self.slices do self.slices[i]:Hide() end
    for i = #self.labels + 1, math.min(n, MAX_LABELS) do
        local text = S:Text(self.overlay, 11, C.text, "CENTER")
        text:SetWidth(self.radius * 0.62)
        text:SetWordWrap(false)
        text:SetShadowColor(0, 0, 0, 1)
        text:SetShadowOffset(1, -1)
        self.labels[i] = text
    end
end

function Reel:DrawWheel(pos, n)
    local disc, radius = self.disc, self.radius
    local w = 2 * math.pi / n
    local turn = math.pi / 2 - pos * w
    for s = 1, n do
        local slice = self.slices[s]
        -- The half-circle mask covers [r - pi/2, r + pi/2] when turned by r (counter-clockwise).
        local from = (s - 1.5) * w + turn -- start edge of the slice
        local to = from + w               -- end edge
        slice.masks[1]:SetRotation(from + math.pi / 2) -- covers [from, from + pi]
        slice.masks[2]:SetRotation(to - math.pi / 2)   -- covers [to - pi, to]
        slice:Show()
    end

    local selected = SegmentAt(math.floor(pos + 0.5), n)
    local holding = self.state == "holding"
    local showLabels = n <= MAX_LABELS
    for s, text in ipairs(self.labels) do
        if showLabels and s <= n then
            local a = (s - 1) * w + turn
            local r = n == 1 and 0 or radius * 0.6
            text:ClearAllPoints()
            -- Whole pixels keep the text sharp.
            text:SetPoint("CENTER", disc, "CENTER", math.floor(math.cos(a) * r + 0.5),
                math.floor(math.sin(a) * r + 0.5) + (n == 1 and 40 or 0))
            text:SetText(self:Label(self.items[s]))
            text:SetTextColor(unpack((holding and s == selected) and C.gold or C.text))
            text:Show()
        else
            text:Hide()
        end
    end
end

function Reel:HideWheel()
    for _, slice in ipairs(self.slices) do slice:Hide() end
    for _, text in ipairs(self.labels) do text:Hide() end
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------
function Reel:Label(item)
    return self.opts.label and self.opts.label(item) or item
end

function Reel:SetItems(list)
    self.items = list
    self.key = table.concat(list, "\n")
    self.centerItem = nil
    self.empty:SetShown(#list == 0)
    if self.style == "wheel" then
        self:PaintWheel()
        for _, t in ipairs(self.hub) do t:SetShown(#list > 0) end
        for _, t in ipairs(self.pointer) do t:SetShown(#list > 0) end
    else
        self.highlight:SetShown(#list > 0)
    end
end

-- Replaces the items when idle and the list changed, then redraws.
function Reel:SyncIdle(list)
    if self.state then return end
    if table.concat(list, "\n") ~= self.key then self:SetItems(Copy(list)) end
    self:Draw(self.pos)
end

function Reel:Draw(pos)
    self.pos = pos
    local n = #self.items
    local wheel = self.style == "wheel"
    if n == 0 then
        if wheel then self:HideWheel() else self:HideReel() end
        return
    end
    if wheel then self:DrawWheel(pos, n) else self:DrawReel(pos, n) end

    -- Tick when a new item reaches the pointer.
    local center = math.floor(pos + 0.5)
    if center ~= self.centerItem then
        self.centerItem = center
        if self:IsSpinning() then
            if self.opts.onTick then self.opts.onTick(self.items[SegmentAt(center, n)]) end
            local now = GetTime()
            if now - (self.lastTick or 0) > 0.06 then
                self.lastTick = now
                Sound("U_CHAT_SCROLL_BUTTON")
            end
        end
    end
end

------------------------------------------------------------------------
-- Spinning
------------------------------------------------------------------------
function Reel:IsSpinning()
    return self.state == "spinning" or self.state == "landing"
end

-- Free spin speed in items per second, and the minimum items to pass while landing.
function Reel:Speeds()
    if self.style == "wheel" then
        local n = math.max(1, #self.items)
        return n * WHEEL_TURNS, n * WHEEL_LAND
    end
    return SPEED, MIN_LAND
end

-- Phase 1: spin freely until the leader's result arrives.
function Reel:StartSpin(items)
    self:SetItems(items)
    self.state = "spinning"
    self.elapsed = 0
    self.speed = 0
    self.frame:SetScript("OnUpdate", function(_, elapsed) self:OnUpdate(elapsed) end)
end

-- Phase 2: slow down and stop with `pick` under the pointer. `jitter` (0..1) is where
-- inside the slice the wheel stops (the reel always stops centred). Returns false when
-- the spinner is not spinning (onDone is then not called).
function Reel:Land(pick, onDone, jitter)
    if not self:IsSpinning() then return false end
    local idx
    for i, item in ipairs(self.items) do
        if item:lower() == pick:lower() then idx = i break end
    end
    if not idx then
        -- Our list was out of date: add the pick so the spinner can still stop on it.
        local list = Copy(self.items)
        list[#list + 1] = pick
        self:SetItems(list)
        idx = #list
    end

    -- Find the first integer position >= pos + minLand whose item is the pick.
    local n = #self.items
    local maxSpeed, minLand = self:Speeds()
    local target = math.ceil(self.pos + minLand)
    target = target + ((idx - 1) - target % n) % n
    if self.style == "wheel" then
        target = target + ((jitter or math.random()) - 0.5) * 0.7 -- stays inside the slice
    end
    local distance = target - self.pos
    local speed = math.max(self.speed, maxSpeed * 0.5)
    -- Ease-out cubic starting at the current speed: duration = 3 * distance / speed.
    self.landing = { start = self.pos, distance = distance, duration = 3 * distance / speed, t = 0 }
    self.pick = pick
    self.onDone = onDone
    self.state = "landing"
    return true
end

function Reel:OnUpdate(elapsed)
    self.elapsed = self.elapsed + elapsed
    if self.state == "spinning" then
        local maxSpeed = self:Speeds()
        self.speed = maxSpeed * math.min(1, self.elapsed / RAMP)
        self:Draw(self.pos + self.speed * elapsed)
        if self.elapsed > TIMEOUT then self:Abort() end
    elseif self.state == "landing" then
        local l = self.landing
        l.t = l.t + elapsed
        local p = math.min(1, l.t / l.duration)
        self:Draw(l.start + l.distance * (1 - (1 - p) ^ 3))
        if p >= 1 then self:Finish() end
    end
end

function Reel:Finish()
    self.frame:SetScript("OnUpdate", nil)
    self.state = "holding"
    if self.style == "reel" then self.pos = math.floor(self.pos + 0.5) end -- the wheel keeps its resting angle
    if self.frame:IsVisible() then self:Draw(self.pos) end
    if self.opts.onFinish then self.opts.onFinish(self.pick) end
    Sound("UI_EPICLOOT_TOAST")
    local done = self.onDone
    self.onDone = nil
    if done then done() end
    local token = {}
    self.holdToken = token
    C_Timer.After(HOLD, function()
        if self.state == "holding" and self.holdToken == token then
            self.state = nil
            if self.opts.onIdle then self.opts.onIdle() end
            TC:Refresh()
        end
    end)
    TC:Refresh()
end

function Reel:Abort()
    self.frame:SetScript("OnUpdate", nil)
    self.state = nil
    if self.style == "reel" then self.pos = math.floor((self.pos or 0) + 0.5) end
    TC:Refresh()
end
