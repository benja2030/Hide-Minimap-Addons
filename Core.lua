--[[
    Minimap Addon Organizer - Core
    Finds every addon button around the minimap and lets one toggle button
    collapse them into itself (or fan them back out) with a smooth animation.
]]

local ADDON_NAME, ns = ...

local MAO = CreateFrame("Frame")
ns.MAO = MAO
_G.MinimapAddonOrganizer = MAO

local pairs, ipairs, type, pcall, unpack = pairs, ipairs, type, pcall, unpack
local min, max, abs, floor = math.min, math.max, math.abs, math.floor
local sin, cos, rad, deg = math.sin, math.cos, math.rad, math.deg
local atan2 = math.atan2
local tinsert, tsort = table.insert, table.sort
local PI2 = math.pi * 2

MAO.ICON_COLLAPSED = "Interface\\Icons\\INV_Scroll_03"   -- rolled parchment
MAO.ICON_EXPANDED  = "Interface\\Icons\\INV_Misc_Note_01" -- unrolled parchment
MAO.BACKDROP_TEMPLATE = BackdropTemplateMixin and "BackdropTemplate" or nil

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

local DEFAULTS = {
    angle        = 210,      -- position of the toggle button around the minimap (degrees)
    radiusOffset = 10,       -- distance from the minimap edge
    locked       = false,    -- toggle button can't be dragged
    layout       = "ARC_CW",
    spacing      = 4,        -- pixels between buttons
    perRow       = 0,        -- wrap rows/columns after N buttons (0 = never)
    duration     = 0.35,     -- seconds each button takes to travel
    stagger      = 0.04,     -- seconds between each button starting
    easing       = "smooth",
    fade         = true,
    grow         = true,
    expanded     = false,
    order        = {},       -- button names, in display order
    excluded     = {},       -- [name] = true -> left alone
    custom       = {},       -- [name] = true -> manually added frames
}

local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end

MAO.EASINGS = {
    { key = "linear", label = "Linear",
      fn = function(t) return t end },
    { key = "smooth", label = "Smooth",
      fn = function(t) local u = 1 - t; return 1 - u * u * u end },
    { key = "silky", label = "Silky (in & out)",
      fn = function(t)
          if t < 0.5 then return 4 * t * t * t end
          local u = -2 * t + 2
          return 1 - u * u * u / 2
      end },
    { key = "glide", label = "Long glide",
      fn = function(t) local u = 1 - t; return 1 - u * u * u * u * u end },
    { key = "springy", label = "Springy",
      fn = function(t)
          local c1 = 1.70158
          local c3 = c1 + 1
          local u = t - 1
          return 1 + c3 * u * u * u + c1 * u * u
      end },
}

MAO.LAYOUTS = {
    { key = "ARC_CW",  label = "Around minimap (clockwise)" },
    { key = "ARC_CCW", label = "Around minimap (counter-clockwise)" },
    { key = "LEFT",    label = "Row to the left" },
    { key = "RIGHT",   label = "Row to the right" },
    { key = "UP",      label = "Column upwards" },
    { key = "DOWN",    label = "Column downwards" },
}

local LINE_DIRS = {
    LEFT  = { -1, 0 },
    RIGHT = { 1, 0 },
    UP    = { 0, 1 },
    DOWN  = { 0, -1 },
}

function MAO:GetEaseFn()
    for _, e in ipairs(self.EASINGS) do
        if e.key == self.db.easing then return e.fn end
    end
    return self.EASINGS[2].fn
end

---------------------------------------------------------------------------
-- Which frames count as "minimap addon buttons"
---------------------------------------------------------------------------

-- Blizzard's own minimap elements, never touched.
local BLACKLIST = {}
for _, n in ipairs({
    "Minimap", "MinimapCluster", "MinimapBackdrop", "MinimapBorder", "MinimapBorderTop",
    "MinimapZoomIn", "MinimapZoomOut", "MinimapZoneTextButton", "MinimapToggleButton",
    "MinimapNorthTag", "MinimapCompassTexture", "MinimapPing", "MiniMapPing",
    "MiniMapTracking", "MiniMapTrackingFrame", "MiniMapTrackingButton", "MiniMapTrackingDropDown",
    "MiniMapMailFrame", "MiniMapBattlefieldFrame", "MiniMapWorldMapButton",
    "MiniMapLFGFrame", "LFGMinimapFrame", "MiniMapMeetingStoneFrame", "MiniMapVoiceChatFrame",
    "MiniMapInstanceDifficulty", "GuildInstanceDifficulty", "MiniMapChallengeMode",
    "MiniMapRecordingButton", "GameTimeFrame", "TimeManagerClockButton",
    "QueueStatusMinimapButton", "QueueStatusButton", "ExpansionLandingPageMinimapButton",
    "GarrisonLandingPageMinimapButton", "AddonCompartmentFrame", "MinimapAddonOrganizerButton",
}) do BLACKLIST[n] = true end

-- Map pins / nodes drawn on the minimap by gathering & quest addons.
local PATTERN_BLACKLIST = {
    "^GatherMatePin", "^GatherNote", "^Gatherer", "^HandyNotesPin", "^HereBeDragonsPin",
    "^QuestieFrame", "^QuestieNote", "^TTMinimap", "^TomTomMinimap", "^Cartographer",
    "^ZGVMarker", "^RecipeRadar", "^Archy", "^LibMapPin", "Pin%d+$", "Node%d+$",
}

local function SafeCall(f, method, ...)
    local fn = f[method]
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, f, ...)
    if ok then return a, b end
end

local function HasClickHandler(f)
    for _, script in ipairs({ "OnClick", "OnMouseUp", "OnMouseDown" }) do
        if SafeCall(f, "HasScript", script) and SafeCall(f, "GetScript", script) then
            return true
        end
    end
    return false
end

function MAO:IsCandidate(f, name)
    if type(f) ~= "table" or type(f.GetObjectType) ~= "function" then return false end
    if f == self.toggle then return false end
    if SafeCall(f, "IsForbidden") then return false end
    if SafeCall(f, "IsProtected") then return false end
    if self.db.custom[name] then return true end
    if BLACKLIST[name] then return false end
    for _, pat in ipairs(PATTERN_BLACKLIST) do
        if name:find(pat) then return false end
    end
    if name:find("^LibDBIcon10_") then return true end
    if not (SafeCall(f, "IsObjectType", "Button") or HasClickHandler(f)) then return false end
    local w, h = SafeCall(f, "GetSize")
    if not w or not h then return false end
    if w < 16 or h < 16 or w > 52 or h > 52 then return false end
    if abs(w - h) > 8 then return false end
    return true
end

---------------------------------------------------------------------------
-- Taking control of a button (and giving it back)
---------------------------------------------------------------------------

MAO.buttons = {}  -- [name] = state table, buttons we currently manage
MAO.known   = {}  -- [name] = frame, every candidate ever seen (managed or excluded)

local HOOKED = { "Show", "Hide", "SetShown", "SetPoint", "ClearAllPoints", "SetAllPoints" }
local function Noop() end

function MAO:Manage(f, name, instant)
    if self.buttons[name] then return end

    local b = { frame = f, name = name, raw = {}, points = {} }
    for _, k in ipairs(HOOKED) do b.raw[k] = rawget(f, k) end
    b.Show, b.Hide = f.Show, f.Hide
    b.SetPoint, b.ClearAllPoints = f.SetPoint, f.ClearAllPoints

    for i = 1, (f:GetNumPoints() or 0) do b.points[i] = { f:GetPoint(i) } end
    b.parent = f:GetParent()
    b.scale  = f:GetScale() or 1
    b.alpha  = f:GetAlpha() or 1
    b.level  = f:GetFrameLevel()
    b.wanted = f:IsShown() and true or false

    local expanded = self.db.expanded
    b.target = expanded and 1 or 0
    b.p      = (instant and expanded) and 1 or 0
    b.delay  = 0

    -- The owning addon can still show/hide its button; we just remember it.
    f.Show = function(frame)
        if b.wanted then return end
        b.wanted = true
        MAO:OnVisibilityChanged(b)
    end
    f.Hide = function(frame)
        b.wanted = false
        b.p = 0
        b.Hide(frame)
        MAO:OnVisibilityChanged(b)
    end
    f.SetShown = function(frame, shown)
        if shown then frame:Show() else frame:Hide() end
    end
    -- Positioning is ours while managed (stops addons/LibDBIcon from moving it).
    f.SetPoint, f.ClearAllPoints, f.SetAllPoints = Noop, Noop, Noop

    f:SetParent(Minimap)
    if self.toggle then f:SetFrameLevel(max(1, self.toggle:GetFrameLevel() - 2)) end
    if b.p <= 0 then b.Hide(f) end

    self.buttons[name] = b
end

function MAO:Unmanage(name)
    local b = self.buttons[name]
    if not b then return end
    self.buttons[name] = nil

    local f = b.frame
    for _, k in ipairs(HOOKED) do f[k] = b.raw[k] end
    f:SetParent(b.parent or Minimap)
    f:SetScale(b.scale)
    f:SetAlpha(b.alpha)
    if b.level then f:SetFrameLevel(b.level) end
    f:ClearAllPoints()
    for _, pt in ipairs(b.points) do pcall(f.SetPoint, f, unpack(pt)) end
    if b.wanted then f:Show() else f:Hide() end
end

function MAO:OnVisibilityChanged(b)
    if b.wanted and self.db.expanded then
        b.target, b.delay = 1, 0
    end
    self:Relayout()
end

---------------------------------------------------------------------------
-- Scanning
---------------------------------------------------------------------------

function MAO:CollectCandidates()
    local found = {}
    local function consider(f)
        if type(f) ~= "table" then return end
        local name = SafeCall(f, "GetName")
        if not name or found[name] then return end
        if self.buttons[name] or self:IsCandidate(f, name) then found[name] = f end
    end
    local function scanChildren(parent)
        if type(parent) == "table" and parent.GetChildren then
            for _, child in ipairs({ parent:GetChildren() }) do consider(child) end
        end
    end

    scanChildren(Minimap)
    scanChildren(MinimapBackdrop)
    scanChildren(MinimapCluster)

    local lib = LibStub and LibStub("LibDBIcon-1.0", true)
    if lib and type(lib.objects) == "table" then
        for _, button in pairs(lib.objects) do consider(button) end
    end

    for name in pairs(self.db.custom) do
        local f = _G[name]
        if type(f) == "table" and f.GetObjectType and f ~= self.toggle then found[name] = f end
    end
    return found
end

function MAO:Scan(instant)
    if not self.db then return end
    local newNames = {}
    for name, f in pairs(self:CollectCandidates()) do
        if not self.known[name] then
            self.known[name] = f
            newNames[#newNames + 1] = name
        end
    end
    if #newNames == 0 then return end
    tsort(newNames)

    local inOrder = {}
    for _, n in ipairs(self.db.order) do inOrder[n] = true end
    for _, name in ipairs(newNames) do
        if not inOrder[name] then tinsert(self.db.order, name) end
        if not self.db.excluded[name] then self:Manage(self.known[name], name, instant) end
    end

    self:Relayout()
    if self.RefreshOptions then self:RefreshOptions() end
end

function MAO:SetExcluded(name, excluded)
    self.db.excluded[name] = excluded or nil
    if excluded then
        self:Unmanage(name)
    elseif self.known[name] then
        self:Manage(self.known[name], name, false)
    end
    self:Relayout()
end

function MAO:AddCustom(name)
    local f = _G[name]
    if type(f) ~= "table" or not f.GetObjectType then return false end
    self.db.custom[name] = true
    self.db.excluded[name] = nil
    self:Scan(false)
    return true
end

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------

function MAO:GetRadius()
    return (Minimap:GetWidth() / 2) + self.db.radiusOffset
end

-- Which quadrants of the minimap are rounded, per shape reported by
-- GetMinimapShape() (minimap skin addons set this). Quadrants: 1 = bottom-right,
-- 2 = bottom-left, 3 = top-right, 4 = top-left.
local MINIMAP_SHAPES = {
    ["ROUND"]                 = { true,  true,  true,  true  },
    ["SQUARE"]                = { false, false, false, false },
    ["CORNER-TOPLEFT"]        = { false, false, false, true  },
    ["CORNER-TOPRIGHT"]       = { false, false, true,  false },
    ["CORNER-BOTTOMLEFT"]     = { false, true,  false, false },
    ["CORNER-BOTTOMRIGHT"]    = { true,  false, false, false },
    ["SIDE-LEFT"]             = { false, true,  false, true  },
    ["SIDE-RIGHT"]            = { true,  false, true,  false },
    ["SIDE-TOP"]              = { false, false, true,  true  },
    ["SIDE-BOTTOM"]           = { true,  true,  false, false },
    ["TRICORNER-TOPLEFT"]     = { false, true,  true,  true  },
    ["TRICORNER-TOPRIGHT"]    = { true,  false, true,  true  },
    ["TRICORNER-BOTTOMLEFT"]  = { true,  true,  false, true  },
    ["TRICORNER-BOTTOMRIGHT"] = { true,  true,  true,  false },
}

-- Point on the minimap's outline (pushed out to `radius`) at the given angle.
function MAO:PolarToXY(degrees, radius)
    local a = rad(degrees)
    local x, y = cos(a), sin(a)
    local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
    local quads = MINIMAP_SHAPES[shape] or MINIMAP_SHAPES.ROUND
    local q = 1
    if x < 0 then q = q + 1 end
    if y > 0 then q = q + 2 end
    if quads[q] then
        return x * radius, y * radius
    end
    -- Square corner: follow the straight edges.
    local diag = math.sqrt(2 * radius * radius) - 10
    return max(-radius, min(radius, x * diag)), max(-radius, min(radius, y * diag))
end

-- Walk along the outline from `off` (degrees from the toggle) until the point
-- is at least `need` pixels from (px, py). Works for any minimap shape.
function MAO:AdvanceAlongShape(off, dir, radius, px, py, need)
    local base = self.db.angle
    local need2 = need * need
    while true do
        off = off + dir * 0.5
        if abs(off) >= 360 then return nil end
        local x, y = self:PolarToXY(base + off, radius)
        local dx, dy = x - px, y - py
        if dx * dx + dy * dy >= need2 then return off, x, y end
    end
end

-- Buttons in display order that are currently meant to be visible.
function MAO:GetOrderedVisible()
    local list = {}
    for _, name in ipairs(self.db.order) do
        local b = self.buttons[name]
        if b and b.wanted then list[#list + 1] = b end
    end
    return list
end

local function SlotSize(b)
    return max(20, (b.frame:GetWidth() or 31) * b.scale)
end

function MAO:Relayout()
    if not self.toggle then return end
    local db = self.db

    local tx, ty = self:PolarToXY(db.angle, self:GetRadius())
    self.toggleX, self.toggleY = tx, ty
    self.toggle:ClearAllPoints()
    self.toggle:SetPoint("CENTER", Minimap, "CENTER", tx, ty)

    local list = self:GetOrderedVisible()
    local spacing = db.spacing
    local half0 = self.toggle:GetWidth() / 2

    if db.layout == "ARC_CW" or db.layout == "ARC_CCW" then
        -- Slots are stored as (angle offset from the toggle, distance from the
        -- centre) so the animation can travel along the minimap's outline.
        local dir = (db.layout == "ARC_CW") and -1 or 1
        local cell = 0
        for _, b in ipairs(list) do cell = max(cell, SlotSize(b)) end
        local ringR = self:GetRadius()
        local startHalf = half0              -- whatever sits at offset 0 of this ring
        local off, prevHalf = 0, half0
        local px, py = tx, ty
        for _, b in ipairs(list) do
            local half = SlotSize(b) / 2
            local newOff, x, y = self:AdvanceAlongShape(off, dir, ringR, px, py, prevHalf + spacing + half)
            local wrap = not newOff
            if newOff and abs(newOff) > 180 then
                -- Coming back round: don't run into the start of the ring.
                local sx, sy = self:PolarToXY(db.angle, ringR)
                local dx, dy = x - sx, y - sy
                local gap = startHalf + spacing + half
                wrap = dx * dx + dy * dy < gap * gap
            end
            if wrap then
                -- Out of room on this ring: start a new one further out.
                ringR = ringR + cell + spacing
                newOff = 0
                x, y = self:PolarToXY(db.angle, ringR)
                startHalf = half
            end
            b.slotMode, b.slotA, b.slotB = "arc", newOff, ringR
            off, prevHalf, px, py = newOff, half, x, y
        end
    else
        local v = LINE_DIRS[db.layout] or LINE_DIRS.LEFT
        local cell = 0
        for _, b in ipairs(list) do cell = max(cell, SlotSize(b)) end
        local step = cell + spacing
        -- Extra rows grow toward the minimap's centre line so they stay on screen.
        local px, py
        if v[1] ~= 0 then px, py = 0, (ty > 0) and -1 or 1
        else px, py = (tx > 0) and -1 or 1, 0 end
        local perRow = db.perRow > 0 and db.perRow or 1e9
        local first = half0 + spacing + cell / 2
        for i, b in ipairs(list) do
            local col = (i - 1) % perRow
            local row = floor((i - 1) / perRow)
            local dist = first + col * step
            b.slotMode = "line"
            b.slotA = tx + v[1] * dist + px * row * step
            b.slotB = ty + v[2] * dist + py * row * step
        end
    end

    for _, b in pairs(self.buttons) do
        if b.slotA and (not b.curA or b.p <= 0 or b.curMode ~= b.slotMode) then
            b.curMode, b.curA, b.curB = b.slotMode, b.slotA, b.slotB
        end
    end
    self:Run()
end

---------------------------------------------------------------------------
-- Animation
---------------------------------------------------------------------------

local anim = CreateFrame("Frame")
anim:Hide()
MAO.anim = anim

function MAO:Run() anim:Show() end

function MAO:Render(b, ease)
    local f = b.frame
    if not b.wanted or b.p <= 0 or not b.curA then
        if f:IsShown() then b.Hide(f) end
        return
    end
    if not f:IsShown() then b.Show(f) end

    local e = ease(b.p)
    local x, y
    if b.curMode == "arc" then
        -- Slide along the minimap's outline (and outward for outer rings).
        local baseR = self:GetRadius()
        x, y = self:PolarToXY(self.db.angle + b.curA * e, baseR + (b.curB - baseR) * e)
    else
        local tx, ty = self.toggleX, self.toggleY
        x = tx + (b.curA - tx) * e
        y = ty + (b.curB - ty) * e
    end

    local s = 1
    if self.db.grow then s = 0.35 + 0.65 * max(0, min(1.15, e)) end
    local scale = b.scale * s
    f:SetScale(scale)
    b.ClearAllPoints(f)
    b.SetPoint(f, "CENTER", Minimap, "CENTER", x / scale, y / scale)

    if self.db.fade then
        local a = b.p
        f:SetAlpha(b.alpha * a * a * (3 - 2 * a))
    else
        f:SetAlpha(b.alpha)
    end
end

anim:SetScript("OnUpdate", function(self, elapsed)
    if elapsed > 0.1 then elapsed = 0.1 end
    local db = MAO.db
    local ease = MAO:GetEaseFn()
    local busy = false
    local follow = min(1, elapsed * 14)

    for _, b in pairs(MAO.buttons) do
        if b.p ~= b.target then
            busy = true
            if b.delay > 0 then
                b.delay = b.delay - elapsed
            elseif db.duration <= 0 then
                b.p = b.target
            elseif b.target > b.p then
                b.p = min(b.target, b.p + elapsed / db.duration)
            else
                b.p = max(b.target, b.p - elapsed / db.duration)
            end
        end
        -- Slots glide to new positions (reordering, spacing changes, dragging).
        if b.slotA and b.curA then
            local da, db_ = b.slotA - b.curA, b.slotB - b.curB
            if abs(da) > 0.05 or abs(db_) > 0.05 then
                b.curA, b.curB = b.curA + da * follow, b.curB + db_ * follow
                busy = true
            else
                b.curA, b.curB = b.slotA, b.slotB
            end
        end
        MAO:Render(b, ease)
    end

    if not busy then self:Hide() end
end)

function MAO:SetExpanded(expanded)
    self.db.expanded = expanded
    local list = self:GetOrderedVisible()
    local n = #list
    for i, b in ipairs(list) do
        local target = expanded and 1 or 0
        if b.p ~= target then
            b.target = target
            -- Expanding: nearest first. Collapsing: farthest first (reels in).
            local idx = expanded and (i - 1) or (n - i)
            local moving = b.p > 0 and b.p < 1
            b.delay = moving and 0 or idx * self.db.stagger
        end
    end
    for _, b in pairs(self.buttons) do
        if not b.wanted then b.target, b.p = expanded and 1 or 0, 0 end
    end
    self:UpdateToggleLook()
    self:Relayout()
end

function MAO:Toggle()
    self:SetExpanded(not self.db.expanded)
end

-- Collapse/expand and come back, to try out animation settings.
function MAO:Preview()
    local n = #self:GetOrderedVisible()
    self:Toggle()
    self.previewAt = GetTime() + self.db.duration + n * self.db.stagger + 0.35
end

---------------------------------------------------------------------------
-- The toggle button
---------------------------------------------------------------------------

function MAO:UpdateToggleLook()
    if not self.toggle then return end
    self.toggle.icon:SetTexture(self.db.expanded and self.ICON_EXPANDED or self.ICON_COLLAPSED)
end

function MAO:CreateToggle()
    local t = CreateFrame("Button", "MinimapAddonOrganizerButton", Minimap)
    self.toggle = t
    t:SetSize(31, 31)
    t:SetFrameStrata("MEDIUM")
    t:SetFrameLevel(Minimap:GetFrameLevel() + 12)
    t:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    t:RegisterForDrag("LeftButton")
    t:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local overlay = t:CreateTexture(nil, "OVERLAY")
    overlay:SetSize(53, 53)
    overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    overlay:SetPoint("TOPLEFT")

    local bg = t:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetPoint("TOPLEFT", 7, -5)

    local icon = t:CreateTexture(nil, "ARTWORK")
    icon:SetSize(17, 17)
    icon:SetTexture(self.ICON_COLLAPSED)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon:SetPoint("TOPLEFT", 7, -6)
    t.icon = icon

    t:SetScript("OnMouseDown", function() icon:SetPoint("TOPLEFT", 8, -7) end)
    t:SetScript("OnMouseUp", function() icon:SetPoint("TOPLEFT", 7, -6) end)

    t:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            MAO:ToggleOptions()
        else
            MAO:Toggle()
        end
    end)

    t:SetScript("OnDragStart", function(btn)
        if MAO.db.locked then return end
        btn.dragging = true
        GameTooltip:Hide()
        btn:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            MAO.db.angle = deg(atan2(cy / scale - my, cx / scale - mx)) % 360
            MAO:Relayout()
        end)
    end)
    t:SetScript("OnDragStop", function(btn)
        btn.dragging = false
        btn:SetScript("OnUpdate", nil)
        icon:SetPoint("TOPLEFT", 7, -6)
    end)

    t:SetScript("OnEnter", function(btn)
        if btn.dragging then return end
        GameTooltip:SetOwner(btn, "ANCHOR_LEFT")
        GameTooltip:AddLine("Minimap Addon Organizer")
        local count = #MAO:GetOrderedVisible()
        GameTooltip:AddLine(count .. " button" .. (count == 1 and "" or "s") .. " managed", 0.8, 0.8, 0.8)
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Left-click", MAO.db.expanded and "Collapse" or "Expand", 1, 1, 1, 1, 0.82, 0)
        GameTooltip:AddDoubleLine("Right-click", "Options", 1, 1, 1, 1, 0.82, 0)
        if not MAO.db.locked then
            GameTooltip:AddDoubleLine("Drag", "Move around the minimap", 1, 1, 1, 1, 0.82, 0)
        end
        GameTooltip:Show()
    end)
    t:SetScript("OnLeave", function() GameTooltip:Hide() end)

    self:UpdateToggleLook()
end

---------------------------------------------------------------------------
-- Timers (rescans + preview)
---------------------------------------------------------------------------

local ticker = CreateFrame("Frame")
local sinceScan, pendingScanAt = 0, nil

function MAO:ScheduleScan(delay)
    local at = GetTime() + (delay or 0)
    if not pendingScanAt or at < pendingScanAt then pendingScanAt = at end
end

ticker:SetScript("OnUpdate", function(_, elapsed)
    if not MAO.db then return end
    local now = GetTime()
    sinceScan = sinceScan + elapsed
    if (pendingScanAt and now >= pendingScanAt) or sinceScan >= 5 then
        pendingScanAt, sinceScan = nil, 0
        MAO:Scan(false)
    end
    if MAO.previewAt and now >= MAO.previewAt then
        MAO.previewAt = nil
        MAO:Toggle()
    end
end)

---------------------------------------------------------------------------
-- Startup
---------------------------------------------------------------------------

MAO:RegisterEvent("ADDON_LOADED")
MAO:RegisterEvent("PLAYER_LOGIN")
MAO:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        MinimapAddonOrganizerDB = CopyDefaults(DEFAULTS, MinimapAddonOrganizerDB or {})
        self.db = MinimapAddonOrganizerDB
        self:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_LOGIN" then
        self:CreateToggle()
        self:Scan(true)
        self:Relayout()
        -- Some addons create their buttons late; catch them quietly.
        self:ScheduleScan(1)

        local lib = LibStub and LibStub("LibDBIcon-1.0", true)
        if lib and lib.RegisterCallback then
            pcall(lib.RegisterCallback, self, "LibDBIcon_IconCreated", function()
                MAO:ScheduleScan(0.1)
            end)
        end
    end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Minimap Addon Organizer:|r " .. msg)
end
MAO.Print = Print

SLASH_MINIMAPADDONORGANIZER1 = "/mao"
SLASH_MINIMAPADDONORGANIZER2 = "/minimapaddonorganizer"
SlashCmdList.MINIMAPADDONORGANIZER = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    if cmd == "" or cmd == "options" or cmd == "config" then
        MAO:ToggleOptions()
    elseif cmd == "toggle" then
        MAO:Toggle()
    elseif cmd == "rescan" then
        MAO:Scan(false)
        Print("rescanned the minimap.")
    elseif cmd == "add" and rest ~= "" then
        if MAO:AddCustom(rest) then
            Print("now managing |cffffd100" .. rest .. "|r.")
        else
            Print("no frame named |cffffd100" .. rest .. "|r exists.")
        end
    elseif cmd == "reset" then
        MAO.db.angle = DEFAULTS.angle
        MAO:Relayout()
        Print("button position reset.")
    else
        Print("commands:")
        Print("  /mao - open the options")
        Print("  /mao toggle - collapse / expand")
        Print("  /mao rescan - look for new minimap buttons")
        Print("  /mao add <FrameName> - manage a button that wasn't detected")
        Print("  /mao reset - move the button back to its default spot")
    end
end
