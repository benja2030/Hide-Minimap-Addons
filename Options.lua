--[[
    Minimap Addon Organizer - Options menu (opened by right-clicking the minimap button)
    Built from plain frames so it works on every client version.
]]

local _, ns = ...
local MAO = ns.MAO

local floor, max, min = math.floor, math.max, math.min
local tinsert = table.insert

local WIDTH, HEIGHT = 340, 680
local ROWS, ROW_HEIGHT = 7, 24
local SLIDER_WIDTH = 280

local function ApplyBackdrop(f, bd)
    if f.SetBackdrop then f:SetBackdrop(bd) end
end

local function Round(v, step)
    return floor(v / step + 0.5) * step
end

---------------------------------------------------------------------------
-- Small widgets
---------------------------------------------------------------------------

local function Header(parent, text, y)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    fs:SetPoint("TOPLEFT", 24, y)
    fs:SetText(text)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("LEFT", fs, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", parent, "RIGHT", -24, 0)
    line:SetTexture("Interface\\Buttons\\WHITE8X8")
    line:SetVertexColor(1, 0.82, 0, 0.35)
    return fs
end

-- opts: label, min, max, step, format(v), get(), set(v)
local function Slider(parent, y, opts)
    local label = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", 30, y)
    label:SetText(opts.label)

    local value = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    value:SetPoint("TOPRIGHT", -30, y)

    local s = CreateFrame("Slider", nil, parent, MAO.BACKDROP_TEMPLATE)
    s:SetOrientation("HORIZONTAL")
    s:SetSize(SLIDER_WIDTH, 17)
    s:SetPoint("TOPLEFT", 30, y - 14)
    s:SetHitRectInsets(0, 0, -6, -6)
    ApplyBackdrop(s, {
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        tile = true, tileSize = 8, edgeSize = 8,
        insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    s:SetMinMaxValues(opts.min, opts.max)
    s:SetValueStep(opts.step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end

    s:SetScript("OnValueChanged", function(self, v)
        v = Round(v, opts.step)
        value:SetText(opts.format(v))
        if not self.refreshing then opts.set(v) end
    end)
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, delta)
        local v = self:GetValue() + delta * opts.step
        self:SetValue(max(opts.min, min(opts.max, v)))
    end)

    function s:Refresh()
        self.refreshing = true
        local v = opts.get()
        self:SetValue(v)
        value:SetText(opts.format(v))
        self.refreshing = false
    end
    return s
end

-- A "< value >" selector. opts: label, choices = {{key,label}}, get(), set(key)
local function Cycler(parent, y, opts)
    local label = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", 30, y)
    label:SetText(opts.label)

    local holder = CreateFrame("Frame", nil, parent, MAO.BACKDROP_TEMPLATE)
    holder:SetSize(SLIDER_WIDTH, 24)
    holder:SetPoint("TOPLEFT", 30, y - 14)
    ApplyBackdrop(holder, {
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    if holder.SetBackdropColor then
        holder:SetBackdropColor(0, 0, 0, 0.5)
        holder:SetBackdropBorderColor(0.6, 0.6, 0.6, 0.8)
    end

    local text = holder:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("CENTER")

    local function step(dir)
        local current, idx = opts.get(), 1
        for i, c in ipairs(opts.choices) do
            if c.key == current then idx = i end
        end
        idx = ((idx - 1 + dir) % #opts.choices) + 1
        opts.set(opts.choices[idx].key)
        holder:Refresh()
    end

    local function Arrow(dir, tex, point, x)
        local b = CreateFrame("Button", nil, holder)
        b:SetSize(24, 24)
        b:SetPoint(point, x, 0)
        b:SetNormalTexture(tex .. "-Up")
        b:SetPushedTexture(tex .. "-Down")
        b:SetDisabledTexture(tex .. "-Disabled")
        b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        b:SetScript("OnClick", function() step(dir) end)
    end
    Arrow(-1, "Interface\\Buttons\\UI-SpellbookIcon-PrevPage", "LEFT", 0)
    Arrow(1, "Interface\\Buttons\\UI-SpellbookIcon-NextPage", "RIGHT", 0)

    holder:EnableMouseWheel(true)
    holder:SetScript("OnMouseWheel", function(_, delta) step(-delta) end)

    function holder:Refresh()
        local current = opts.get()
        for _, c in ipairs(opts.choices) do
            if c.key == current then text:SetText(c.label) end
        end
    end
    return holder
end

local function Check(parent, x, y, labelText, get, set)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", x, y)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", cb, "RIGHT", 2, 1)
    fs:SetText(labelText)
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    function cb:Refresh() self:SetChecked(get()) end
    return cb
end

local function PushButton(parent, text, width)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    return b
end

---------------------------------------------------------------------------
-- Button list helpers
---------------------------------------------------------------------------

local function DisplayName(name)
    local n = name:gsub("^LibDBIcon10_", "")
    n = n:gsub("_?[Mm]ini[Mm]ap_?[Bb]utton$", ""):gsub("_?[Mm]inimap[Ii]con$", "")
    if n == "" then n = name end
    return n
end

local SKIP_TEXTURES = { "TrackingBorder", "Minimap%-Background", "Highlight", "Border" }

local function FindIcon(f)
    if type(f.icon) == "table" and f.icon.GetTexture then
        local tex = f.icon:GetTexture()
        if tex then return tex end
    end
    for _, region in ipairs({ f:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" then
            local tex = region:GetTexture()
            if tex then
                local skip = false
                if type(tex) == "string" then
                    for _, pat in ipairs(SKIP_TEXTURES) do
                        if tex:find(pat) then skip = true end
                    end
                end
                if not skip then return tex end
            end
        end
    end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- Names to show in the list: everything known, in saved order.
local function ListEntries()
    local entries = {}
    for _, name in ipairs(MAO.db.order) do
        if MAO.known[name] then entries[#entries + 1] = name end
    end
    return entries
end

local function MoveInOrder(name, dir)
    local entries = ListEntries()
    local pos
    for i, n in ipairs(entries) do if n == name then pos = i end end
    if not pos then return end
    local other = entries[pos + dir]
    if not other then return end

    local order, a, b = MAO.db.order, nil, nil
    for i, n in ipairs(order) do
        if n == name then a = i elseif n == other then b = i end
    end
    if a and b then order[a], order[b] = order[b], order[a] end
    MAO:Relayout()
end

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------

local panel

local function BuildPanel()
    panel = CreateFrame("Frame", "MinimapAddonOrganizerOptions", UIParent, MAO.BACKDROP_TEMPLATE)
    panel:Hide()
    panel:SetSize(WIDTH, HEIGHT)
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self:StartMoving(); self.userMoved = true end)
    panel:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    ApplyBackdrop(panel, {
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    tinsert(UISpecialFrames, "MinimapAddonOrganizerOptions") -- Escape closes it

    -- Title plate sitting on the top border; sized to its text so it always fits.
    local titleBox = CreateFrame("Frame", nil, panel, MAO.BACKDROP_TEMPLATE)
    titleBox:SetFrameLevel(panel:GetFrameLevel() + 5)
    ApplyBackdrop(titleBox, {
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    local title = titleBox:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("CENTER", 0, 0)
    title:SetText("Minimap Addon Organizer")
    titleBox:SetSize(title:GetStringWidth() + 40, 30)
    titleBox:SetPoint("TOP", 0, 12)

    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)

    local widgets = {}
    local db = MAO.db
    local function Changed() MAO:Relayout() end

    -- Layout ---------------------------------------------------------------
    local y = -30
    Header(panel, "Layout", y)
    y = y - 20
    tinsert(widgets, Cycler(panel, y, {
        label = "Arrangement",
        choices = MAO.LAYOUTS,
        get = function() return db.layout end,
        set = function(v) db.layout = v; Changed() end,
    }))
    y = y - 46
    tinsert(widgets, Slider(panel, y, {
        label = "Spacing between buttons", min = 0, max = 24, step = 1,
        format = function(v) return v .. " px" end,
        get = function() return db.spacing end,
        set = function(v) db.spacing = v; Changed() end,
    }))
    y = y - 40
    tinsert(widgets, Slider(panel, y, {
        label = "Distance from minimap edge", min = -20, max = 40, step = 1,
        format = function(v) return v .. " px" end,
        get = function() return db.radiusOffset end,
        set = function(v) db.radiusOffset = v; Changed() end,
    }))
    y = y - 40
    tinsert(widgets, Slider(panel, y, {
        label = "Buttons per row (rows/columns only)", min = 0, max = 20, step = 1,
        format = function(v) return v == 0 and "No wrap" or tostring(v) end,
        get = function() return db.perRow end,
        set = function(v) db.perRow = v; Changed() end,
    }))

    -- Animation ------------------------------------------------------------
    y = y - 50
    Header(panel, "Animation", y)
    y = y - 20
    tinsert(widgets, Slider(panel, y, {
        label = "Duration (lower = faster)", min = 0, max = 1.5, step = 0.05,
        format = function(v) return v == 0 and "Instant" or string.format("%.2f s", v) end,
        get = function() return db.duration end,
        set = function(v) db.duration = v end,
    }))
    y = y - 40
    tinsert(widgets, Slider(panel, y, {
        label = "Cascade delay between buttons", min = 0, max = 0.2, step = 0.01,
        format = function(v) return v == 0 and "All at once" or string.format("%.2f s", v) end,
        get = function() return db.stagger end,
        set = function(v) db.stagger = v end,
    }))
    y = y - 40
    tinsert(widgets, Cycler(panel, y, {
        label = "Smoothness (motion curve)",
        choices = MAO.EASINGS,
        get = function() return db.easing end,
        set = function(v) db.easing = v end,
    }))
    y = y - 44
    tinsert(widgets, Check(panel, 26, y, "Fade", function() return db.fade end,
        function(v) db.fade = v; MAO:Run() end))
    tinsert(widgets, Check(panel, 96, y, "Grow", function() return db.grow end,
        function(v) db.grow = v; MAO:Run() end))
    local preview = PushButton(panel, "Preview", 90)
    preview:SetPoint("TOPRIGHT", -28, y)
    preview:SetScript("OnClick", function() MAO:Preview() end)

    -- Buttons --------------------------------------------------------------
    y = y - 38
    Header(panel, "Buttons (order & visibility)", y)
    y = y - 18

    local list = CreateFrame("Frame", nil, panel, MAO.BACKDROP_TEMPLATE)
    list:SetPoint("TOPLEFT", 24, y)
    list:SetSize(WIDTH - 48, ROWS * ROW_HEIGHT + 8)
    ApplyBackdrop(list, {
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    if list.SetBackdropColor then
        list:SetBackdropColor(0, 0, 0, 0.5)
        list:SetBackdropBorderColor(0.6, 0.6, 0.6, 0.8)
    end

    local empty = list:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    empty:SetPoint("CENTER")
    empty:SetText("No minimap addon buttons found yet.")

    local offset = 0
    local rows = {}

    local function UpdateList()
        local entries = ListEntries()
        local maxOffset = max(0, #entries - ROWS)
        offset = max(0, min(offset, maxOffset))
        if #entries == 0 then empty:Show() else empty:Hide() end

        for i, row in ipairs(rows) do
            local name = entries[i + offset]
            if name then
                local f = MAO.known[name]
                local managed = MAO.buttons[name]
                local included = not db.excluded[name]
                row.name = name
                row.check:SetChecked(included)
                row.icon:SetTexture(FindIcon(f))
                row.icon:SetDesaturated(not included)
                local label = DisplayName(name)
                if managed and not managed.wanted then
                    label = label .. " |cff808080(hidden by its addon)|r"
                end
                row.text:SetText(label)
                if included then row.text:SetTextColor(1, 1, 1) else row.text:SetTextColor(0.5, 0.5, 0.5) end
                local pos = i + offset
                if pos > 1 then row.up:Enable() else row.up:Disable() end
                if pos < #entries then row.down:Enable() else row.down:Disable() end
                row:Show()
            else
                row.name = nil
                row:Hide()
            end
        end

        if #entries > ROWS then
            list.scrollText:SetText(string.format("%d-%d of %d  (scroll)", offset + 1, offset + ROWS, #entries))
        else
            list.scrollText:SetText(#entries > 0 and (#entries .. " found") or "")
        end
    end
    panel.UpdateList = UpdateList

    for i = 1, ROWS do
        local row = CreateFrame("Frame", nil, list)
        row:SetSize(WIDTH - 56, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_HEIGHT)

        local hl = row:CreateTexture(nil, "BACKGROUND")
        hl:SetAllPoints()
        hl:SetTexture("Interface\\Buttons\\WHITE8X8")
        hl:SetVertexColor(1, 1, 1, (i % 2 == 0) and 0.04 or 0)

        row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        row.check:SetSize(22, 22)
        row.check:SetPoint("LEFT", 0, 0)
        row.check:SetScript("OnClick", function(self)
            if row.name then
                MAO:SetExcluded(row.name, not self:GetChecked())
                UpdateList()
            end
        end)
        row.check:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Include in the collapsible group")
            GameTooltip:AddLine("Unchecked buttons are left where their addon put them.", 0.8, 0.8, 0.8, true)
            GameTooltip:Show()
        end)
        row.check:SetScript("OnLeave", function() GameTooltip:Hide() end)

        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(18, 18)
        row.icon:SetPoint("LEFT", row.check, "RIGHT", 2, 0)
        row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

        row.down = CreateFrame("Button", nil, row)
        row.down:SetSize(22, 22)
        row.down:SetPoint("RIGHT", 0, 0)
        row.down:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
        row.down:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Down")
        row.down:SetDisabledTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Disabled")
        row.down:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        row.down:SetScript("OnClick", function()
            if row.name then MoveInOrder(row.name, 1); UpdateList() end
        end)

        row.up = CreateFrame("Button", nil, row)
        row.up:SetSize(22, 22)
        row.up:SetPoint("RIGHT", row.down, "LEFT", 0, 0)
        row.up:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-Up")
        row.up:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-Down")
        row.up:SetDisabledTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-Disabled")
        row.up:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        row.up:SetScript("OnClick", function()
            if row.name then MoveInOrder(row.name, -1); UpdateList() end
        end)

        row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.text:SetPoint("RIGHT", row.up, "LEFT", -4, 0)
        row.text:SetJustifyH("LEFT")
        if row.text.SetWordWrap then row.text:SetWordWrap(false) end

        rows[i] = row
    end

    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        offset = offset - delta
        UpdateList()
    end)

    list.scrollText = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    list.scrollText:SetPoint("TOPRIGHT", list, "BOTTOMRIGHT", -2, -3)

    -- Footer ---------------------------------------------------------------
    local rescan = PushButton(panel, "Rescan", 90)
    rescan:SetPoint("BOTTOMLEFT", 24, 20)
    rescan:SetScript("OnClick", function() MAO:Scan(false); UpdateList() end)

    local sortAZ = PushButton(panel, "Sort A-Z", 90)
    sortAZ:SetPoint("LEFT", rescan, "RIGHT", 6, 0)
    sortAZ:SetScript("OnClick", function()
        table.sort(db.order, function(a, b) return DisplayName(a):lower() < DisplayName(b):lower() end)
        MAO:Relayout()
        UpdateList()
    end)

    tinsert(widgets, Check(panel, WIDTH - 118, -(HEIGHT - 20 - 22), "Lock",
        function() return db.locked end,
        function(v) db.locked = v end))

    panel.widgets = widgets
    panel:SetScript("OnShow", function(self)
        for _, w in ipairs(self.widgets) do w:Refresh() end
        UpdateList()
    end)
end

---------------------------------------------------------------------------
-- Public
---------------------------------------------------------------------------

function MAO:ToggleOptions()
    if not panel then BuildPanel() end
    if panel:IsShown() then
        panel:Hide()
        return
    end
    if not panel.userMoved and self.toggle then
        panel:ClearAllPoints()
        local x = self.toggle:GetCenter()
        local onRight = x and x > (UIParent:GetWidth() / 2)
        if onRight then
            panel:SetPoint("TOPRIGHT", self.toggle, "BOTTOMLEFT", 0, 0)
        else
            panel:SetPoint("TOPLEFT", self.toggle, "BOTTOMRIGHT", 0, 0)
        end
    end
    panel:Show()
end

function MAO:RefreshOptions()
    if panel and panel:IsShown() then panel.UpdateList() end
end
