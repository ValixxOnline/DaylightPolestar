-- The tracker section.
--
-- A header in the quest tracker's look, and under it Polestar's own guide (Guide.lua).
-- With Daylight SPF the section is the window above the journey (DaylightSPF_Stack).
-- Without it, the quest list is pushed down by the same amount.

local _, ns = ...
if not ns.me then return end

local DUI, API, me = ns.DUI, ns.API, ns.me

local QUEST_MIN = 100
local FOLD = math.pi / 2

local view, header, body, box, adapter
local TabRailOpen
local refreshing = false
local pending = false
local reported = -1
local ownReady = false
local stackHooked = false
local Own = { offset = 0, reserve = 0 }

local function Char()
    DaylightPolestarCharDB = type(DaylightPolestarCharDB) == "table" and DaylightPolestarCharDB or {}
    return DaylightPolestarCharDB
end

local function Folded()
    return Char().folded == true
end

local listWatched = false

local function QuestsHidden()
    return ns.ShowQuests and not ns.ShowQuests()
end

local function HideFrame(f)
    if f and f.Hide then f:Hide() end
end

local function HideItemButtons(parts)
    if InCombatLockdown() then pending = true; return end
    local buttons = parts and parts.Items and parts.Items.buttons
    if type(buttons) ~= "table" then return end
    for _, btn in pairs(buttons) do
        if btn.Hide then btn:Hide() end
    end
end

-- The item holder, scroll bar and All/This zone controls sit outside the list view, so hiding the view leaves them.
local function HideQuestBits(parts, tracker)
    if InCombatLockdown() then pending = true; return end
    HideFrame(tracker.view)
    HideFrame(tracker.box)
    HideFrame(tracker.controls)
    local items = parts and parts.Items
    if items then HideFrame(items.holder) end
    local scroll = parts and parts.Scroll
    if scroll then HideFrame(scroll.bar) end
    HideItemButtons(parts)
end

local function Quests()
    local holder = API.GetFrame and API.GetFrame("questtracker")
    local mod = DUI:GetModule("Quests")
    if not (mod and mod.enabled and type(mod.ns) == "table") then return nil end
    local tracker = mod.ns.Tracker
    if type(tracker) ~= "table" or not tracker.built or not tracker.view then return nil end
    if holder then
        if tracker.holder and tracker.holder ~= holder then return nil end
    elseif not tracker.holder then
        return nil
    else
        holder = tracker.holder
    end
    if tracker.Wanted and not tracker.Wanted() then return nil end
    if tracker.holder ~= holder then tracker.holder = holder end
    return mod.ns, tracker
end

local function HideIfOff()
    if not QuestsHidden() then return end
    local parts, tracker = Quests()
    if parts and tracker then HideQuestBits(parts, tracker) end
end

local function WatchQuestList(parts, tracker)
    if listWatched or not (tracker.view and tracker.FitBox) then return end
    listWatched = true
    me.Hook(tracker, "FitBox", HideIfOff)
    me.Hook(tracker, "SetHeight", HideIfOff)
    me.Hook(tracker, "Render", HideIfOff)
    me.Hook(tracker, "Hovered", HideIfOff)
    me.Hook(tracker, "Follow", HideIfOff)
    me.Hook(tracker, "PlaceControls", HideIfOff)
    local items = parts and parts.Items
    if items then
        me.Hook(items, "Place", HideIfOff)
        me.Hook(items, "Follow", HideIfOff)
    end
    local scroll = parts and parts.Scroll
    if scroll then me.Hook(scroll, "Set", HideIfOff) end
end

local function ApplyQuestList(parts, tracker)
    if not (parts and tracker and tracker.view) then return end
    WatchQuestList(parts, tracker)
    if not QuestsHidden() then
        if InCombatLockdown() then pending = true; return end
        if not tracker.view:IsShown() then
            tracker.view:Show()
            if tracker.FitBox then tracker.FitBox(tracker.viewNow or tracker.contentHeight or 1) end
        end
        local items = parts.Items
        if items and items.holder and not items.holder:IsShown() then items.holder:Show() end
        local bar = parts.Scroll and parts.Scroll.bar
        if bar and not bar:IsShown() then bar:Show() end
        return
    end
    HideQuestBits(parts, tracker)
end

local function Stack()
    local s = rawget(_G, "DaylightSPF_Stack")
    if type(s) == "table" and type(s.SetOverGoal) == "function" and type(s.OverPlace) == "function" then return s end
end

local function Setting(path)
    return API.GetSetting("Quests", path)
end

local function Cap()
    return ns.MaxHeight and ns.MaxHeight() or 320
end

local ICON = "Interface\\AddOns\\Polestar\\Media\\UI\\"
local HEADER_ACTIONS = {
    { key = "skip", file = "skip", tip = "Skip this step" },
    { key = "guide", file = "guides", tip = "Choose guide" },
    { key = "menu", file = "menu", tip = "Menu" },
}

local function GrowUp()
    return Setting("growUp") == true
end

local function Metrics(tracker, parts)
    local lay = parts and parts.Layout
    local rows = parts and parts.Rows
    local pad = tracker and tracker.BOX_PAD or { 8, 6 }
    return {
        leading = (lay and lay.LEADING) or 3,
        headerTop = (lay and lay.HEADER_TOP) or 2,
        headerPad = (lay and lay.HEADER_PAD) or 3,
        headerLine = (lay and lay.HEADER_LINE) or 2,
        headerGap = (lay and lay.HEADER_GAP) or 6,
        chevron = (rows and rows.CHEVRON) or 12,
        padX = pad[1] or 8,
        padY = pad[2] or 6,
    }
end

local function ListWidth(tracker)
    if tracker.Width then
        local w = ns.Number(tracker.Width())
        if w and w > 40 then return w end
    end
    return ns.Number(Setting("width")) or 226
end

local function Polestar()
    local p = _G.Polestar
    return type(p) == "table" and p or nil
end

local function GuideOn()
    local p = Polestar()
    if not p or not p.Get then return true end
    if p.Get("ui.shown") == false then return false end
    if p.Hidden and p.Hidden() then return false end
    return true
end

local function Title()
    local p = Polestar()
    local guide = p and p.Engine and p.Engine.GetGuide and p.Engine.GetGuide()
    local name = type(guide) == "table" and type(guide.title) == "string" and guide.title or "Polestar"
    local ui = p and p.UI
    if type(guide) == "table" and ui and type(ui.GuideRange) == "function" and not name:find("^%d") then
        local ok, range = pcall(ui.GuideRange, guide)
        if ok and type(range) == "string" and range ~= "" then name = range .. "  " .. name end
    end
    return name
end

local function StepCount()
    local p = Polestar()
    local e = p and p.Engine
    if not e then return "" end
    local i = e.GetLiveStep and ns.Number(e.GetLiveStep()) or e.GetStepIndex and ns.Number(e.GetStepIndex())
    local n = e.GetStepCount and ns.Number(e.GetStepCount())
    if i and n and i > 0 and n > 0 then return i .. "/" .. n end
    return ""
end

local function Text(parent, size, justify)
    local style = DUI.Style
    local parts = Quests()
    local font = parts and parts.MEDIA and parts.MEDIA.font
    if style and style.Text then return style.Text(parent, size, justify, font) end
    return API.Text(parent, "small", justify)
end

local function SetSize(fs, size)
    if DUI.Style and DUI.Style.SetTextSize then DUI.Style.SetTextSize(fs, size) end
end

local function TurnChevron(animate)
    local to = Folded() and FOLD or 0
    local from = header.angle or to
    header.angle = to
    local function set(v)
        header.angle = v
        header.chevron:SetRotation(v)
    end
    local motion = DUI.Motion
    if animate and motion and motion.Tween and from ~= to then
        motion.Tween(header.chevron, from, to, motion.NORMAL, set)
    else
        if motion and motion.Tween then motion.Tween(header.chevron, to, to, 0) end
        set(to)
    end
end

local function LightChevron(on)
    local parts = Quests()
    if parts and parts.Rows and parts.Rows.LightChevron then
        parts.Rows.LightChevron(header, on, true)
        return
    end
    if on and API.Accent then
        header.chevron:SetVertexColor(API.Accent())
    else
        header.chevron:SetVertexColor(0.6, 0.6, 0.63)
    end
end

local function Build()
    if view then return end
    view = CreateFrame("Frame", "DaylightPolestarGuide", UIParent)
    view:SetFrameStrata("LOW")
    view:SetSize(226, 24)
    view:SetClampedToScreen(false)
    view:Hide()

    box = CreateFrame("Frame", nil, view)
    box:EnableMouse(false)
    box:Hide()

    header = CreateFrame("Button", nil, view)
    header:RegisterForClicks("LeftButtonUp")
    header:SetFrameLevel(view:GetFrameLevel() + 3)
    header.label = Text(header, 12, "LEFT")
    header.count = Text(header, 12, "RIGHT")
    header.chevron = header:CreateTexture(nil, "ARTWORK")
    header.chevron:SetTexture("Interface\\AddOns\\DaylightUI\\Media\\ui-chevron.png")
    header.rule = header:CreateTexture(nil, "ARTWORK")
    header.rule:SetTexture("Interface\\Buttons\\WHITE8X8")
    header:SetScript("OnClick", function()
        local db = Char()
        db.folded = not Folded() or nil
        if DUI.Sound and DUI.Sound.Play then DUI.Sound.Play("click") end
        TurnChevron(true)
        ns.Refresh(true)
    end)
    header:SetScript("OnEnter", function()
        LightChevron(true)
        GameTooltip:SetOwner(header, "ANCHOR_RIGHT")
        GameTooltip:AddLine(Title(), 1, 1, 1)
        GameTooltip:AddLine(Folded() and "Click to open" or "Click to fold", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    header:SetScript("OnLeave", function()
        LightChevron(false)
        GameTooltip:Hide()
    end)

    header.actions = {}
    for _, spec in ipairs(HEADER_ACTIONS) do
        local action = spec
        local b = CreateFrame("Button", nil, header)
        b:RegisterForClicks("LeftButtonUp")
        b:SetFrameLevel(header:GetFrameLevel() + 1)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetTexture(ICON .. action.file)
        b.icon:SetPoint("CENTER")
        b.icon:SetVertexColor(0.85, 0.85, 0.88)
        b:SetScript("OnEnter", function(self)
            local r, g, b = 1, 0.82, 0
            if API.Accent then r, g, b = API.Accent() end
            self.icon:SetVertexColor(r, g, b)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(action.tip, 1, 1, 1)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function(self)
            self.icon:SetVertexColor(0.85, 0.85, 0.88)
            GameTooltip:Hide()
        end)
        b:SetScript("OnClick", function(self)
            local ui = _G.Polestar and _G.Polestar.UI
            local guide = ui and ui.GuideFrame
            if action.key == "skip" and guide and guide.SkipStep then guide.SkipStep()
            elseif action.key == "guide" and ui and ui.ShowPicker then ui.ShowPicker()
            elseif action.key == "menu" and guide and guide.OpenMenu then guide.OpenMenu(self) end
        end)
        header.actions[action.key] = b
    end

    body = CreateFrame("Frame", nil, view)
    body:SetFrameLevel(view:GetFrameLevel() + 2)
    body:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    body:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, 0)

    view:SetScript("OnUpdate", function()
        if API.GetSetting(ns.name, "tabsHover") ~= true then return end
        local rail = view.rail
        if rail and not rail:IsShown() and not refreshing and TabRailOpen() then ns.Refresh(false) end
    end)

    local fade = DUI.Fade
    local frames = function() return { view } end
    local over = function()
        if view:IsMouseOver() then return true end
        local rail = view.rail
        return rail and rail:IsShown() and rail:IsMouseOver() and true or false
    end
    if fade and fade.Register then
        pcall(fade.Register, { key = "Quests.tracker.polestar", scope = "Quests", path = "fade", frames = frames, over = over })
    else
        me.RegisterFade({ key = "tracker", scope = "Quests", path = "fade", frames = frames, over = over })
    end
end

local function MatchScale(tracker)
    local parent = UIParent:GetEffectiveScale()
    local ref = tracker.holder:GetEffectiveScale()
    if not parent or not ref or parent <= 0 or ref <= 0 then return end
    local want = ref / parent
    if math.abs((view:GetScale() or 1) - want) > 0.01 then view:SetScale(want) end
end

local function StackUnits(tracker, pixels)
    local viewScale = view:GetEffectiveScale()
    local refScale = tracker.holder:GetEffectiveScale()
    if not viewScale or not refScale or refScale <= 0 then return pixels end
    return pixels * viewScale / refScale
end

local function Media(name)
    local theme = _G.Polestar and _G.Polestar.Theme
    if type(name) ~= "string" or name == "" or not (theme and theme.Media) then return nil end
    local path = theme.Media(name)
    if type(path) == "string" and path ~= "" then return path end
end

local function TabTexture(ui, tab)
    local glyph = ui and ui.GuideGlyph and ui.GuideGlyph(tab.guideId)
    if not glyph and ui and ui.CategoryIcon then glyph = ui.CategoryIcon(tab.category or "Leveling", true) end
    return Media(glyph) or (ICON .. "guides")
end

local function AccentColor()
    if API.Accent then return API.Accent() end
    return 1, 0.82, 0
end

local function GuideFrame()
    local ui = _G.Polestar and _G.Polestar.UI
    return ui and ui.GuideFrame
end

local function ProgressBar()
    local bar = API.GetSetting(ns.name, "progressBar")
    if bar ~= "off" and bar ~= "row" and bar ~= "bottom" then return bar == false and "off" or "row" end
    return bar
end

-- Atlas hides Polestar's progress bar. After a reload Polestar can lay the
-- window out again before the dock wrap is back, and the bar stays gone
-- until a setting forces our layout.
local function DockLookStale()
    local gf = GuideFrame()
    if not (adapter and adapter.docked and gf) then return false end
    local foot = gf.parts and gf.parts.foot
    local want = ProgressBar() == "bottom" and (not gf.On or gf.On("progress"))
    if want then
        if not (foot and foot.IsShown and foot:IsShown()) then return true end
        if body and foot.GetBottom and body.GetBottom then
            local fb, bb = ns.Plain(foot:GetBottom()), ns.Plain(body:GetBottom())
            local fs, bs = ns.Plain(foot:GetEffectiveScale()), ns.Plain(body:GetEffectiveScale())
            if fb and bb and fs and bs and fb * fs < bb * bs - 2 then return true end
        end
        return false
    end
    if ProgressBar() ~= "bottom" and foot and foot.IsShown and foot:IsShown() then return true end
    return false
end

local function Rail()
    if view.rail then return view.rail end
    local rail = CreateFrame("Frame", nil, view)
    rail:SetFrameLevel(view:GetFrameLevel() + 5)
    view.rail = rail
    return rail
end

local function TabButton(i)
    local rail = Rail()
    rail.tabs = rail.tabs or {}
    local b = rail.tabs[i]
    if b then return b end
    b = CreateFrame("Button", nil, rail)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    b:SetFrameLevel(rail:GetFrameLevel() + 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(13, 13)
    b.icon:SetPoint("CENTER")
    b.bar = b:CreateTexture(nil, "OVERLAY")
    b.bar:SetTexture("Interface\\Buttons\\WHITE8X8")
    b.bar:SetWidth(2)
    b.bar:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -4)
    b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 4)
    b.psStyle = "strip"
    b:SetScript("OnClick", function(self, button)
        local guide = GuideFrame()
        if guide and guide.TabClick then return guide.TabClick(self, button) end
        local engine = _G.Polestar and _G.Polestar.Engine
        if engine and engine.SelectTab and button == "LeftButton" and self.psIndex ~= self.psActive then
            engine.SelectTab(self.psIndex)
        end
    end)
    b:SetScript("OnEnter", function(self)
        local guide = GuideFrame()
        if guide and guide.TabTip then guide.TabTip(self, "ANCHOR_LEFT") end
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    rail.tabs[i] = b
    return b
end

local function AddButton()
    local rail = Rail()
    if rail.add then return rail.add end
    local b = CreateFrame("Button", nil, rail)
    b:RegisterForClicks("LeftButtonUp")
    b:SetFrameLevel(rail:GetFrameLevel() + 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(11, 11)
    b.icon:SetPoint("CENTER")
    b.icon:SetTexture(Media("plus") or (ICON .. "plus"))
    b:SetScript("OnClick", function()
        local ui = _G.Polestar and _G.Polestar.UI
        if ui and ui.ShowPicker then ui.ShowPicker({ newTab = true }) end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.psFull and "Six tabs is the limit" or "Open a guide in a new tab", 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rail.add = b
    return b
end

-- The column uses the quest tracker's panel and sits one pixel off its left edge.
local HangRail

local tabAway, tabSeen

local function FadeDelay()
    local s = API.GetSetting("Quests", "fade")
    if type(s) == "table" and type(s.delay) == "number" then return math.max(0, s.delay) end
    return 4.5
end

local function PointerOnGuide()
    if not view or not view:IsShown() then return false end
    if view:IsMouseOver() then return true end
    local rail = view.rail
    return rail and rail:IsShown() and rail:IsMouseOver() and true or false
end

-- Tabs on mouseover follow the quest tracker's fade: up while the pointer is there,
-- held for its delay, and gone once the tracker itself has faded out.
function TabRailOpen()
    if API.GetSetting(ns.name, "tabsHover") ~= true then
        tabAway, tabSeen = nil, nil
        return true
    end
    if not view or not view:IsShown() or Folded() then return false end
    local now, _, faded, opacity
    if DUI.Fade and DUI.Fade.State then
        now, _, faded, opacity = DUI.Fade.State("Quests.tracker.polestar")
    end
    local floor = type(faded) == "number" and faded or 0
    local full = type(opacity) == "number" and opacity or 1
    local awake = type(now) ~= "number" or now > floor + 0.04
    if not awake and not view:IsMouseOver() then
        tabAway = nil
        return false
    end
    if PointerOnGuide() then
        tabAway, tabSeen = nil, true
        return true
    end
    if not tabSeen then return false end
    if type(now) == "number" and now < full - 0.04 then return true end
    if not tabAway then tabAway = GetTime() end
    return GetTime() - tabAway < FadeDelay()
end

-- Atlas keeps the open guides as a column on the window's left, the active one marked, and + under them.
local function PaintTabs(m)
    local rail = Rail()
    local p = _G.Polestar
    local ui = p and p.UI
    local engine = p and p.Engine
    local guide = GuideFrame()
    local tabs, active
    if engine and engine.GetTabs then
        local ok, list, index = pcall(engine.GetTabs)
        if ok and type(list) == "table" then tabs, active = list, index end
    end
    local n = tabs and #tabs or 0
    local show = engine ~= nil and not Folded() and TabRailOpen()
    rail:SetShown(show)
    if body then
        body:ClearAllPoints()
        body:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
        body:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, 0)
    end
    if not show then
        if rail.tabs then for _, b in ipairs(rail.tabs) do b:Hide() end end
        if rail.add then rail.add:Hide() end
        return 0
    end
    local btn, gap, pad = 22, 2, 4
    local y = 0
    for i = 1, n do
        local b = TabButton(i)
        local tab = tabs[i]
        b.psIndex, b.psActive = i, i == active
        b.psTitle = tab.title or tab.guideId
        if guide and guide.TabFacts then guide.TabFacts(b, tab) end
        b.icon:SetTexture(TabTexture(ui, tab))
        b:SetSize(btn, btn)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", rail, "TOPLEFT", pad, -(pad + y))
        local on = i == active
        b.bar:SetShown(on)
        local red, green, blue = 0.55, 0.55, 0.58
        if on then red, green, blue = AccentColor() end
        b.bar:SetVertexColor(red, green, blue)
        b.icon:SetVertexColor(red, green, blue)
        b:Show()
        y = y + btn + gap
    end
    if rail.tabs then
        for i = n + 1, #rail.tabs do rail.tabs[i]:Hide() end
    end
    local add = AddButton()
    local limit = engine.MAX_TABS or 6
    local full = n >= limit
    add.psFull = full
    add:SetEnabled(not full)
    add:SetSize(btn, btn)
    add:ClearAllPoints()
    add:SetPoint("TOPLEFT", rail, "TOPLEFT", pad, -(pad + y))
    add.icon:SetVertexColor(0.75, 0.75, 0.78, full and 0.35 or 1)
    add:Show()
    y = y + btn
    rail:SetSize(btn + pad * 2, y + pad * 2)
    HangRail()
    return 0
end

function HangRail()
    local rail = view and view.rail
    if not (rail and rail:IsShown()) then return end
    local edge = view
    local _, tracker = Quests()
    local panel = tracker and tracker.box
    if panel and panel.IsShown and panel:IsShown() then
        local top, ours = panel:GetTop(), view:GetTop()
        if top and ours and top + 2 >= ours then edge = panel end
    end
    if edge == view and box and box:IsShown() then edge = box end
    rail:ClearAllPoints()
    rail:SetPoint("TOPRIGHT", edge, "TOPLEFT", -1, 0)
    pcall(API.Skin, rail, { look = "Quests", panel = true })
    local level = rail:GetFrameLevel() + 12
    if rail.tabs then
        for _, b in ipairs(rail.tabs) do b:SetFrameLevel(level) end
    end
    if rail.add then rail.add:SetFrameLevel(level) end
end

local TITLE_MAX_LINES = 2

local function TitleChars(text)
    local chars = {}
    for ch in string.gmatch(text, "[%z\1-\127\194-\244][\128-\191]*") do
        chars[#chars + 1] = ch
    end
    return chars
end

local function TitleHeight(fs, fallback)
    local h = ns.Number(fs:GetStringHeight())
    if h and h > 0 then return h end
    return fallback
end

local function TitleLineHeight(fs, size)
    local h = ns.Number(fs.GetLineHeight and fs:GetLineHeight())
    if h and h > 0 then return h end
    return size
end

-- Two lines keep a long guide name readable without pushing the step down the tracker.
local function FitHeaderTitle(fs, text, size)
    fs:SetWordWrap(true)
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(0) end
    -- A previous two-line height would clip GetStringHeight and hide the overflow.
    fs:SetHeight(math.max(size * 8, 80))
    fs:SetText(text)
    local lineH = TitleLineHeight(fs, size)
    local maxH = lineH * TITLE_MAX_LINES + 1
    local fullH = TitleHeight(fs, size)
    if fullH <= maxH then
        if fs.SetMaxLines then fs:SetMaxLines(TITLE_MAX_LINES) end
        fs:SetHeight(math.max(size, fullH))
        return
    end
    local chars = TitleChars(text)
    local lo, hi, best = 0, #chars, "..."
    while lo <= hi do
        local mid = math.floor((lo + hi) / 2)
        local piece = table.concat(chars, "", 1, mid):gsub("%s+$", "")
        local candidate = piece .. "..."
        fs:SetText(candidate)
        if TitleHeight(fs, size) <= maxH then
            best = candidate
            lo = mid + 1
        else
            hi = mid - 1
        end
    end
    fs:SetText(best)
    if fs.SetMaxLines then fs:SetMaxLines(TITLE_MAX_LINES) end
    fs:SetHeight(math.max(size, TitleHeight(fs, size)))
end

local function PaintHeader(parts, tracker, width)
    local look = tracker.Look and tracker.Look()
    local file, _, _, flags, shadow = ns.TextLook()
    local size = tonumber(API.GetSetting(ns.name, "headerSize")) or 12
    if size < 9 then size = 9 elseif size > 22 then size = 22 end
    local m = Metrics(tracker, parts)
    local raw = Title()
    local theme = _G.Polestar and _G.Polestar.Theme
    local script = theme and theme.ScriptFont and theme.ScriptFont(raw)
    if type(script) == "string" and script ~= "" then file = script end
    if type(file) == "string" and script then
        header.label:SetFont(file, size, flags or "")
        header.count:SetFont(file, size, flags or "")
    elseif type(file) == "string" and DUI.Style and DUI.Style.SetFace then
        DUI.Style.SetFace(header.label, file, size, flags or "", shadow or 0)
        DUI.Style.SetFace(header.count, file, size, flags or "", shadow or 0)
    else
        SetSize(header.label, size)
        SetSize(header.count, size)
    end

    local shown = DUI.Style and DUI.Style.Upper and DUI.Style.Upper(raw) or string.upper(raw)
    if look and parts.Look and parts.Look.PaintText then
        parts.Look.PaintText(header.label, look, "header", shown)
    else
        header.label:SetText(shown)
    end

    local count = StepCount()
    header.count:SetText(count)
    if look and parts.Look and parts.Look.Color then
        header.count:SetTextColor(parts.Look.Color(look, "done"))
    end

    header:ClearAllPoints()
    header:SetPoint("TOPLEFT", view, "TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", view, "TOPRIGHT", 0, 0)

    header.chevron:SetSize(m.chevron, m.chevron)
    header.chevron:ClearAllPoints()
    header.chevron:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, -1 - m.headerTop)
    LightChevron(header:IsMouseOver() == true)
    if header.angle == nil then TurnChevron(false) end

    header.count:ClearAllPoints()
    header.count:SetPoint("TOPRIGHT", header, "TOPRIGHT", -(m.chevron + 4), -m.headerTop)
    local ui = _G.Polestar and _G.Polestar.UI
    local guide = ui and ui.GuideFrame
    local nav = guide and guide.parts and guide.parts.nav
    local navOn = nav and nav.IsShown and nav:IsShown() and (nav:GetHeight() or 0) > 8
    header.count:SetShown(not navOn)
    local leftOf = navOn and header.chevron or header.count
    local bsize = math.max(size, m.chevron)
    for _, spec in ipairs(HEADER_ACTIONS) do
        local b = header.actions and header.actions[spec.key]
        if b then
            b:SetShown(not navOn)
            if not navOn then
                b:SetSize(bsize, bsize)
                b.icon:SetSize(bsize - 2, bsize - 2)
                b:ClearAllPoints()
                b:SetPoint("TOPRIGHT", leftOf, "TOPLEFT", -2, 0)
                leftOf = b
            end
        end
    end
    PaintTabs(m)
    header.label:ClearAllPoints()
    header.label:SetPoint("TOPLEFT", header, "TOPLEFT", 0, -m.headerTop)
    header.label:SetPoint("RIGHT", leftOf, "LEFT", -8, 0)
    local labelW = ns.Number(header.label:GetWidth())
    if not labelW or labelW < 40 then
        header.label:SetWidth(math.max(40, (width or 226) - m.chevron - 8))
    end
    FitHeaderTitle(header.label, shown, size)

    if look and parts.Look and parts.Look.PaintTexture then
        parts.Look.PaintTexture(header.rule, look, "headerLine", 0.9)
    else
        header.rule:SetVertexColor(1, 1, 1, 0.9)
    end
    local textH = TitleHeight(header.label, size)
    if textH < size then textH = size end
    textH = textH + m.leading
    local ruleY = m.headerTop + textH + m.headerPad
    header.rule:ClearAllPoints()
    header.rule:SetPoint("TOPLEFT", header, "TOPLEFT", 0, -ruleY)
    header.rule:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, -ruleY)
    header.rule:SetHeight(m.headerLine)

    local h = ruleY + m.headerLine + m.headerGap
    header:SetHeight(h)
    return h, m
end

local function PaintBox(m, on)
    local show = on and Setting("box") == true and view:IsShown()
    box:SetShown(show)
    if not show then return end
    pcall(API.Skin, box, { look = "Quests", panel = true })
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", view, "TOPLEFT", -m.padX, m.padY)
    box:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", m.padX, -m.padY)
    box:SetFrameLevel(view:GetFrameLevel() + 1)
end

local function InstallOwn(parts, tracker)
    if ownReady or Stack() then return end
    local scroll = parts.Scroll
    if not (scroll and type(tracker.Anchor) == "function") then return end
    ownReady = true
    me.Wrap(scroll, "Set", function(original, h, max, ...)
        local limit = max
        if type(max) == "number" and Own.reserve > 0 then
            limit = math.max(math.min(max, QUEST_MIN), max - Own.reserve)
        end
        return original(h, limit, ...)
    end)
    me.Wrap(tracker, "Anchor", function(original, ...)
        local r = { original(...) }
        if not GrowUp() and Own.offset > 0 and tracker.view and tracker.holder then
            tracker.view:SetPoint("TOPRIGHT", tracker.holder, "TOPRIGHT", 0, -Own.offset)
        end
        return unpack(r)
    end)
end

local function ItemsHeld(parts)
    if not InCombatLockdown() then return false end
    local items = parts and parts.Items
    return items and items.Any and items.Any() == true
end

local function Report(parts, tracker, pixels, animate)
    local s = Stack()
    if s and s.StackReady and s.StackReady() then
        if not stackHooked then
            stackHooked = true
            s.SetOverPlacer(function() ns.Place() end)
            s.SetOverListener(function()
                if not refreshing then ns.Refresh(false) end
            end)
        end
        if s.Held and s.Held() then pending = true; return end
        local gap = ns.BoxGap and ns.BoxGap() or 0
        local units = StackUnits(tracker, pixels > 0 and (pixels + gap) or 0)
        if math.abs(units - reported) < 0.5 then return end
        reported = units
        s.OverRoom(StackUnits(tracker, Cap()))
        s.SetOverGoal(units, animate)
        s.SetOverNow(units)
        return
    end
    if s then return end
    InstallOwn(parts, tracker)
    if not ownReady then return end
    if ItemsHeld(parts) and not GrowUp() then pending = true; return end
    local m = Metrics(tracker, parts)
    local gap = ns.BoxGap and ns.BoxGap() or 0
    local push = pixels > 0 and (pixels + m.padY + gap) or 0
    if math.abs(push - Own.offset) < 0.5 then return end
    Own.offset, Own.reserve = push, push
    reported = push
    if type(tracker.SetHeight) == "function" and type(tracker.contentHeight) == "number" then
        tracker.SetHeight(tracker.contentHeight, animate == true)
    end
    if not GrowUp() and tracker.view and tracker.holder then
        tracker.view:SetPoint("TOPRIGHT", tracker.holder, "TOPRIGHT", 0, -Own.offset)
        if parts.Items and parts.Items.Follow then parts.Items.Follow() end
    end
end

function ns.Place()
    local parts, tracker = Quests()
    if not (view and tracker) then return end
    local s = Stack()
    local m = Metrics(tracker, parts)
    local point, rel, relPoint, x, y
    if s and s.StackReady and s.StackReady() and s.Docked and s.Docked() then
        point, rel, relPoint, x, y = s.OverPlace()
        if not point then return end
        local ref = tracker.holder:GetEffectiveScale()
        local mine = view:GetEffectiveScale()
        local r = (mine and ref and ref > 0) and (mine / ref) or 1
        x, y = (x or 0) / r, (y or 0) / r
        if GrowUp() then y = (y or 0) + (ns.BoxGap and ns.BoxGap() or 0) end
    elseif GrowUp() then
        point, rel, relPoint, x, y = "BOTTOMRIGHT", tracker.view, "TOPRIGHT", 0, m.padY + (ns.BoxGap and ns.BoxGap() or 0)
    else
        point, rel, relPoint, x, y = "TOPRIGHT", tracker.holder, "TOPRIGHT", 0, m.padY
    end
    if view.psPoint == point and view.psRel == rel and view.psRelPoint == relPoint
        and view.psX and math.abs(view.psX - x) < 0.25 and math.abs(view.psY - (y or 0)) < 0.25 then
        return
    end
    view.psPoint, view.psRel, view.psRelPoint, view.psX, view.psY = point, rel, relPoint, x, y or 0
    view:ClearAllPoints()
    view:SetPoint(point, rel, relPoint, x, y or 0)
end

local QUEST_MIN = 100

local function Room(s, tracker, headerH)
    local cap = Cap() - headerH
    if s and s.StackReady and s.StackReady() then
        local units = s.OverRoom(StackUnits(tracker, Cap())) + (s.OverSlack and s.OverSlack() or 0)
        local pixels = units
        local viewScale = view:GetEffectiveScale()
        local refScale = tracker.holder:GetEffectiveScale()
        if viewScale and refScale and viewScale > 0 then pixels = units * refScale / viewScale end
        cap = math.max(0, pixels - headerH)
    else
        local limit = ns.Number(Setting("maxHeight")) or 560
        cap = math.min(cap, math.max(120, limit - QUEST_MIN - headerH))
    end
    return math.max(0, cap)
end

local laid = ""
local settleTries = 0
local staleTries = 0

local function Release(parts, tracker, animate)
    if view then view:Hide() end
    if adapter and adapter.docked then pcall(adapter.Float, adapter) end
    laid = ""
    settleTries = 0
    staleTries = 0
    if parts and tracker then Report(parts, tracker, 0, animate) end
end

local function Collapse(parts, tracker, animate)
    if view then view:Hide() end
    laid = ""
    settleTries = 0
    staleTries = 0
    if parts and tracker then Report(parts, tracker, 0, animate) end
end

function ns.Refresh(animate)
    if refreshing then return end
    refreshing = true
    local ok, err = pcall(function()
        Build()
        local parts, tracker = Quests()
        local stack = Stack()
        if stack and stack.StackReady and not stack.StackReady() then return end
        if not ns.Shown() then
            Release(parts, tracker, animate)
            ApplyQuestList(parts, tracker)
            return
        end
        if not parts or not GuideOn() then
            Collapse(parts, tracker, animate)
            ApplyQuestList(parts, tracker)
            return
        end
        local width = ListWidth(tracker)
        MatchScale(tracker)
        view:SetFrameStrata(tracker.holder:GetFrameStrata())
        view:SetFrameLevel(tracker.holder:GetFrameLevel() + 20)
        view:SetWidth(width)
        view:Show()

        if not adapter then adapter = ns.Attach(body) end
        if not adapter and ns.TellMissing then ns.TellMissing() end
        if adapter and not adapter.docked then adapter:Dock() end

        local headerH, m = PaintHeader(parts, tracker, width)
        local open = not Folded()
        local room = open and Room(stack, tracker, headerH) or 0
        local mode = (ns.CurrentOnly and ns.CurrentOnly() and "1" or "0") .. "|" .. ((ns.AutoHeight and ns.AutoHeight()) and "a" or string.format("%.0f", Cap()))
        local bar = ProgressBar()
        local accent = (ns.MatchAccent and ns.MatchAccent()) and "1" or "0"
        local gap = ns.BoxGap and ns.BoxGap() or 0
        local sig = string.format("%.0f|%s|%s|%s|%s|%s|%s|%s|%.0f", width, open and "1" or "0", Title(), ns.TextSig and ns.TextSig() or "", mode, ns.SpfJourneyShown and ns.SpfJourneyShown() and "1" or "0", bar, accent, gap)
        body:SetShown(open and adapter ~= nil and adapter.docked)
        if adapter and adapter.holding then body:Hide() end
        local bodyH = 0
        local waiting = open and adapter and adapter.docked and adapter.Ready and not adapter:Ready() and settleTries < 40
        local stale = open and adapter and adapter.docked and DockLookStale() and staleTries < 20
        if not DockLookStale() then staleTries = 0 end
        if adapter and adapter.holding then
            -- The body stays hidden until the next frame shows it again.
        elseif open and adapter and adapter.docked and room > 1 and (animate or sig ~= laid or waiting or stale) then
            adapter:SetRoom(room)
            local laidOk = pcall(adapter.Layout, adapter)
            if stale then staleTries = staleTries + 1 end
            if laidOk and (not waiting or adapter:Ready()) and not DockLookStale() then
                laid = sig
                settleTries = 40
                staleTries = 0
            else
                local p = _G.Polestar
                if p and p.IsLoggedIn and p.IsLoggedIn() then
                    settleTries = settleTries + 1
                    if settleTries >= 40 then laid = sig end
                end
            end
        elseif open and adapter and adapter.docked and adapter.Measure then
            adapter:Measure()
        end
        if open and adapter and adapter.docked then bodyH = adapter:Height() or 0 end
        body:SetHeight(math.max(bodyH, 0.1))
        if open and adapter and adapter.Blink then adapter:Blink() end
        if adapter and adapter.holding then body:Hide() end
        view:SetHeight(math.max(1, headerH + (open and bodyH or 0)))
        PaintBox(m, true)
        ns.Place()
        HangRail()
        Report(parts, tracker, headerH + (open and bodyH or 0), animate)
        ApplyQuestList(parts, tracker)
    end)
    refreshing = false
    if not ok and not ns.heard then
        ns.heard = true
        print("|cff66ccffDaylight Polestar|r: " .. tostring(err))
    end
end

local ticker
local function Start()
    if ticker then return end
    Build()
    ticker = C_Timer.NewTicker(0.2, function()
        if pending and not InCombatLockdown() then pending = false end
        DUI.SafeCall(ns.Refresh, false)
    end)
end

me.On("Login", Start)
me.On("SettingChanged", function(scope, path)
    if scope == ns.name or scope == "Quests" or scope == "InfoPanel" or scope == "general" then
        ns.Refresh(false)
    end
end)
me.On("StyleChanged", function()
    ns.Refresh(false)
end)

-- Addon fonts finish loading behind the loading screen. Strings set before that stay blank until the text is set again.
local loader = CreateFrame("Frame")
loader:RegisterEvent("LOADING_SCREEN_DISABLED")
loader:SetScript("OnEvent", function()
    laid = ""
    settleTries = 0
    staleTries = 0
    if adapter then adapter.blinked = nil end
    local function again()
        if ns.RetextDocked then ns.RetextDocked() end
        ns.Refresh(true)
    end
    again()
    C_Timer.After(1, again)
    C_Timer.After(3, again)
end)

local regen = CreateFrame("Frame")
regen:RegisterEvent("PLAYER_REGEN_ENABLED")
regen:SetScript("OnEvent", function()
    if not pending then return end
    pending = false
    ns.Refresh(true)
end)
