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
local ButtonsDocked, PlaceButtons, PaintFly
local TabRailOpen
local Fly = {}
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

local function Below()
    return ns.BelowQuests and ns.BelowQuests()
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
        local ok, err = pcall(function()
            if PaintFly then PaintFly() end
            if PlaceButtons and ButtonsDocked() and not InCombatLockdown() then PlaceButtons() end
        end)
        if not ok and not ns.heard then
            ns.heard = true
            print("|cff66ccffDaylight Polestar|r: " .. tostring(err))
        end
        if API.GetSetting(ns.name, "tabsHover") ~= true then return end
        local rail = view.rail
        if rail and not rail:IsShown() and not refreshing and TabRailOpen() then ns.Refresh(false) end
    end)

    local fade = DUI.Fade
    local frames = function() return { view } end
    local over = function()
        if view:IsMouseOver() then return true end
        local rail = view.rail
        if rail and rail:IsShown() and rail:IsMouseOver() then return true end
        if Fly.tab and Fly.tab:IsShown() and Fly.tab:IsMouseOver() then return true end
        return Fly.panel and Fly.panel:IsShown() and Fly.panel:IsMouseOver() and true or false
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
    if rail and rail:IsShown() and rail:IsMouseOver() then return true end
    if Fly.tab and Fly.tab:IsShown() and Fly.tab:IsMouseOver() then return true end
    return Fly.panel and Fly.panel:IsShown() and Fly.panel:IsMouseOver() and true or false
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
    local boxed = Setting("box") == true
    if boxed then pcall(API.Skin, rail, { look = "Quests", panel = true }) end
    if rail.GetChildren then
        for _, child in ipairs({ rail:GetChildren() }) do
            if child.bg then child:SetShown(boxed) end
        end
    end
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

local BUTTONS = {
    "PolestarQuestItemButton",
    "PolestarHearthButton",
    "PolestarTargetButton",
    "PolestarRareButton",
    "PolestarBagButton",
}

local function SkinButton(btn, on)
    if not btn then return end
    if on then
        pcall(API.Skin, btn, { borderPx = 2, noBevel = true })
        if btn.Bg and btn.Bg.Hide then btn.Bg:Hide() end
    elseif btn.Bg and btn.Bg.Show then
        btn.Bg:Show()
    end
    if btn.GetChildren then
        for _, child in ipairs({ btn:GetChildren() }) do
            if child.bg then child:SetShown(on) end
        end
    end
end

function ButtonsDocked()
    return adapter and adapter.docked and view and view:IsShown() and not Folded()
end

local function SkinButtons()
    local docked = ButtonsDocked()
    for _, name in ipairs(BUTTONS) do
        SkinButton(_G[name], docked)
    end
    for i = 1, 8 do
        SkinButton(_G["PolestarTargetRow" .. i], docked)
    end
end

local function ButtonHolder()
    for _, name in ipairs(BUTTONS) do
        local btn = _G[name]
        if btn and btn.GetPoint then
            local _, rel = btn:GetPoint(1)
            if rel and rel ~= UIParent and rel ~= WorldFrame and rel ~= btn then return rel end
        end
    end
    local target = _G.PolestarTargetButton
    local label = target and target.Label
    if label and label.GetPoint then
        local _, rel = label:GetPoint(1)
        if rel and rel ~= target and rel ~= UIParent and rel ~= WorldFrame then return rel end
    end
end

local function FlyHasContent()
    for _, name in ipairs(BUTTONS) do
        local btn = _G[name]
        if btn and btn.IsShown and (btn:IsShown() or (name == "PolestarBagButton" and Fly.bagHeld)) then return true end
    end
    for i = 1, 8 do
        local row = _G["PolestarTargetRow" .. i]
        if row and row.IsShown and row:IsShown() then return true end
    end
    local mark = _G.PolestarTargetAnchor
    return mark and mark.IsShown and mark:IsShown() and true or false
end

local function EachFlyFrame(add)
    for _, name in ipairs(BUTTONS) do add(_G[name]) end
    for i = 1, 8 do add(_G["PolestarTargetRow" .. i]) end
    add(_G.PolestarTargetAnchor)
    for _, name in ipairs(BUTTONS) do
        local btn = _G[name]
        if btn and btn.Label then add(btn.Label) end
    end
end

local function FlyBounds()
    local left, bottom, right, top
    local bag = Fly.hosted and _G.PolestarBagButton
    EachFlyFrame(function(frame)
        if bag and (frame == bag or frame == bag.Label) then return end
        if not (frame and frame.IsShown and frame:IsShown() and frame.GetLeft and frame:GetLeft()) then return end
        local scale = frame.GetEffectiveScale and frame:GetEffectiveScale() or 1
        local l, b = frame:GetLeft() * scale, frame:GetBottom() * scale
        local r = (frame.GetRight and frame:GetRight() or frame:GetLeft()) * scale
        local t = (frame.GetTop and frame:GetTop() or frame:GetBottom()) * scale
        left = left and math.min(left, l) or l
        bottom = bottom and math.min(bottom, b) or b
        right = right and math.max(right, r) or r
        top = top and math.max(top, t) or t
    end)
    return left, bottom, right, top
end

local function GuideEdge()
    local edge = view
    local _, tracker = Quests()
    local panel = tracker and tracker.box
    if panel and panel.IsShown and panel:IsShown() then
        local top, ours = panel:GetTop(), view:GetTop()
        if top and ours and top + 2 >= ours then edge = panel end
    end
    if edge == view and box and box:IsShown() then edge = box end
    return edge
end

local TAB_GREY = { 0.55, 0.55, 0.58 }

local function PaintTabIcon(hover)
    local tab = Fly.tab
    if not (tab and tab.icon) then return end
    if hover and API.Accent then
        tab.icon:SetVertexColor(API.Accent())
    else
        tab.icon:SetVertexColor(TAB_GREY[1], TAB_GREY[2], TAB_GREY[3])
    end
end

-- Daylight's fold tab: 14 by 34, tucked on the edge, click folds or opens, chevron toward the dock while open.
local function FlyTab()
    if Fly.tab then return Fly.tab end
    local tab = CreateFrame("Button", nil, UIParent)
    tab:SetSize(17, 34)
    tab:RegisterForClicks("LeftButtonUp")
    tab.icon = tab:CreateTexture(nil, "OVERLAY")
    tab.icon:SetTexture(API.Media and API.Media("ui-chevron.png") or "Interface\\AddOns\\DaylightUI\\Media\\ui-chevron.png")
    tab.icon:SetSize(12, 12)
    tab.icon:SetPoint("CENTER", tab, "CENTER", -1, 0)
    tab:SetScript("OnClick", function()
        if InCombatLockdown() then pending = true; return end
        Fly.folded = not Fly.folded
        if PaintFly then PaintFly() end
        if PlaceButtons then PlaceButtons() end
    end)
    tab:SetScript("OnEnter", function(self)
        PaintTabIcon(true)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(Fly.folded and "Show targets" or "Fold targets away", 1, 1, 1)
        GameTooltip:Show()
    end)
    tab:SetScript("OnLeave", function()
        PaintTabIcon(false)
        GameTooltip:Hide()
    end)
    tab:Hide()
    Fly.tab = tab
    local clip = CreateFrame("Frame", nil, UIParent)
    clip:SetSize(40, 40)
    clip:SetClipsChildren(true)
    clip:Hide()
    Fly.clip = clip
    local panel = CreateFrame("Frame", nil, clip)
    panel:SetSize(40, 40)
    panel:EnableMouse(false)
    panel:SetPoint("BOTTOMRIGHT", clip, "BOTTOMRIGHT")
    Fly.panel = panel
    Fly.slide = 0
    return tab
end

local function PaintQuestBack(frame)
    if not frame.back then
        frame.back = frame:CreateTexture(nil, "BACKGROUND")
        frame.back:SetAllPoints()
    end
    if frame.GetChildren then
        for _, child in ipairs({ frame:GetChildren() }) do
            if child.bg then child:Hide() end
        end
    end
    local boxed = Setting("box") == true
    frame.back:SetShown(boxed)
    if not boxed then return end
    local style = DUI.Style
    local color = style and style.BackColor and style.BackColor("Quests") or { 0.05, 0.05, 0.06 }
    local alpha = style and style.BackAlpha and style.BackAlpha("Quests") or 0.85
    frame.back:SetColorTexture(color[1], color[2], color[3], alpha)
end

local function Smooth(t)
    return t * t * (3 - 2 * t)
end

local function SlideFly(goal)
    if Fly.slideGoal == goal and (Fly.slideT or Fly.slide == goal) then return end
    if InCombatLockdown() or not (API.MotionOn and API.MotionOn()) or Fly.slide == nil then
        Fly.slide, Fly.slideGoal, Fly.slideT = goal, goal, nil
        return
    end
    Fly.slideFrom, Fly.slideGoal, Fly.slideT = Fly.slide or 0, goal, 0
    if Fly.slider then Fly.slider:Show(); return end
    local slider = CreateFrame("Frame")
    Fly.slider = slider
    slider:SetScript("OnUpdate", function(self, dt)
        if not Fly.slideT then self:Hide(); return end
        Fly.slideT = math.min(1, Fly.slideT + (dt or 0) / 0.3)
        Fly.slide = Fly.slideFrom + (Fly.slideGoal - Fly.slideFrom) * Smooth(Fly.slideT)
        if Fly.slideT >= 1 then
            Fly.slide, Fly.slideT = Fly.slideGoal, nil
            self:Hide()
        end
        if PaintFly then PaintFly() end
        if PlaceButtons and not InCombatLockdown() then PlaceButtons() end
    end)
end

local function PointerOnFly()
    if Fly.tab and Fly.tab:IsShown() and Fly.tab:IsMouseOver() then return true end
    if Fly.panel and Fly.panel:IsShown() and Fly.panel:IsMouseOver() then return true end
    local hit = false
    EachFlyFrame(function(frame)
        if hit or not (frame and frame.GetObjectType and frame.IsShown and frame:IsShown() and frame.IsMouseOver) then return end
        local kind = frame:GetObjectType()
        if kind ~= "Button" and kind ~= "Frame" then return end
        if frame:IsMouseOver() then hit = true end
    end)
    return hit
end

local function FlyTabOpen()
    if not ButtonsDocked() or not FlyHasContent() then
        Fly.away, Fly.seen = nil, nil
        return false
    end
    if API.GetSetting(ns.name, "buttonsHover") ~= true then
        Fly.away, Fly.seen = nil, nil
        return true
    end
    local now, _, faded, opacity
    if DUI.Fade and DUI.Fade.State then
        now, _, faded, opacity = DUI.Fade.State("Quests.tracker.polestar")
    end
    local floor = type(faded) == "number" and faded or 0
    local full = type(opacity) == "number" and opacity or 1
    local awake = type(now) ~= "number" or now > floor + 0.04
    if not awake and not view:IsMouseOver() and not PointerOnFly() then
        Fly.away = nil
        return false
    end
    if PointerOnGuide() then
        Fly.away, Fly.seen = nil, true
        return true
    end
    if not Fly.seen then return false end
    if type(now) == "number" and now < full - 0.04 then return true end
    if not Fly.away then Fly.away = GetTime() end
    return GetTime() - Fly.away < FadeDelay()
end

local function FlyPanelOpen()
    if not FlyTabOpen() then return false end
    if InCombatLockdown() then return Fly.open == true end
    return Fly.folded ~= true
end

-- The bag button is clamped to the screen, so parking the row off screen leaves it in the corner.
-- In the open flyout it is a fifth smaller. Closed, it stays hidden.
local BAG_FLY_SCALE = 0.8

local function FitBagButton(open)
    local bag = _G.PolestarBagButton
    if not bag then return end
    if open then
        if not bag.flyScale then bag.flyScale = bag:GetScale() or 1 end
        bag:SetScale(bag.flyScale * BAG_FLY_SCALE)
        if bag.SetClampedToScreen then bag:SetClampedToScreen(false) end
        bag:Show()
        Fly.bagHeld = true
        return
    end
    if bag.flyScale then
        bag:SetScale(bag.flyScale)
        bag.flyScale = nil
    end
    bag:Hide()
    Fly.bagHeld = true
end

local function FlyInset(panel, panelScale)
    local mark = _G.PolestarTargetAnchor
    local left = panel and panel.GetLeft and panel:GetLeft()
    if mark and mark.IsShown and mark:IsShown() and mark.GetLeft and mark:GetLeft() and left then
        local gap = mark:GetLeft() * (mark:GetEffectiveScale() or 1) - left * panelScale
        if gap > 0 then return gap end
    end
    return 4 * panelScale
end

local function PlaceBagCorner(panel, panelScale)
    local bag = _G.PolestarBagButton
    if not (bag and bag.IsShown and bag:IsShown() and panel:GetRight() and panel:GetTop()) then return end
    local scale = bag:GetEffectiveScale() or 1
    if scale <= 0 then return end
    local inset = FlyInset(panel, panelScale)
    bag:ClearAllPoints()
    bag:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", (panel:GetRight() * panelScale - inset) / scale, (panel:GetTop() * panelScale - inset) / scale)
end

local function WatchHolder(holder)
    if not holder or Fly.watched == holder or type(hooksecurefunc) ~= "function" then return end
    Fly.watched = holder
    hooksecurefunc(holder, "SetPoint", function()
        if Fly.placing or not Fly.hosted or InCombatLockdown() or not PlaceButtons then return end
        Fly.placing = true
        pcall(PlaceButtons)
        Fly.placing = nil
    end)
end

local function WatchButtons()
    local p = _G.Polestar
    local buttons = p and p.QoL and p.QoL.Buttons
    if not buttons or Fly.buttonsWatched or type(buttons.Refresh) ~= "function" or type(hooksecurefunc) ~= "function" then return end
    Fly.buttonsWatched = true
    hooksecurefunc(buttons, "Refresh", function()
        if Fly.placing or InCombatLockdown() or not PlaceButtons then return end
        pcall(PlaceButtons)
    end)
end

local function RestoreButtons()
    if not Fly.hosted then return end
    Fly.hosted = nil
    ns.flyButtons = nil
    Fly.folded = nil
    Fly.bagHeld = nil
    local bag = _G.PolestarBagButton
    if bag then
        if bag.flyScale then
            bag:SetScale(bag.flyScale)
            bag.flyScale = nil
        end
        if bag.SetClampedToScreen then bag:SetClampedToScreen(true) end
        bag:Show()
    end
    local holder = ButtonHolder()
    if holder and holder.SetClampedToScreen then holder:SetClampedToScreen(true) end
    local p = _G.Polestar
    local buttons = p and p.QoL and p.QoL.Buttons
    if buttons and buttons.Refresh then pcall(buttons.Refresh) end
end

-- The quest shadow sits outside the clip, so the slide does not cut it off.
-- Same skin as the tab column, shadow only: no border and no second background.
local function PaintShadow(key, anchor, alpha)
    local host = Fly[key]
    if not host then
        host = CreateFrame("Frame", nil, UIParent)
        host:EnableMouse(false)
        Fly[key] = host
    end
    if Setting("box") ~= true or (alpha or 0) <= 0 or not anchor:IsShown() then
        host:Hide()
        return
    end
    host:SetFrameStrata(anchor:GetFrameStrata())
    host:SetFrameLevel(math.max(1, anchor:GetFrameLevel()))
    host:ClearAllPoints()
    host:SetAllPoints(anchor)
    host:SetAlpha(alpha)
    host:Show()
    pcall(API.Skin, host, { look = "Quests", panel = true, noBorder = true, noBevel = true, noBackground = true })
end

local function PaintFlyShadow()
    local tab, clip = Fly.tab, Fly.clip
    if not (tab and clip) then return end
    PaintShadow("tabShadow", tab, tab:GetAlpha() or 0)
    local panelAlpha = (Fly.panel and Fly.panel:GetAlpha()) or 0
    PaintShadow("clipShadow", clip, panelAlpha)
end

function PaintFly()
    local tab = FlyTab()
    local show = FlyTabOpen()
    tab:SetShown(show)
    if not show then
        if Fly.panel then Fly.panel:Hide() end
        if Fly.clip then Fly.clip:Hide() end
        if Fly.tabShadow then Fly.tabShadow:Hide() end
        if Fly.clipShadow then Fly.clipShadow:Hide() end
        Fly.open = false
        return
    end
    local edge = GuideEdge()
    local strata = view:GetFrameStrata()
    local level = view:GetFrameLevel() + 40
    tab:SetFrameStrata(strata)
    tab:SetFrameLevel(level)
    tab:ClearAllPoints()
    tab:SetPoint("BOTTOMRIGHT", edge, "BOTTOMLEFT", -1, 0)
    PaintQuestBack(tab)
    local alpha = view:GetAlpha() or 1
    if API.GetSetting(ns.name, "buttonsHover") == true and not PointerOnGuide() then alpha = 0 end
    tab:SetAlpha(alpha)
    PaintTabIcon(tab:IsMouseOver())
    local open = FlyPanelOpen()
    Fly.open = open
    SlideFly(open and 1 or 0)
    local p = Fly.slide or 0
    -- Open, the chevron points back at the guide. Folded, it points out.
    tab.icon:SetRotation(p > 0.5 and math.pi / 2 or -math.pi / 2)
    local clip, panel = Fly.clip, Fly.panel
    clip:SetFrameStrata(strata)
    clip:SetFrameLevel(math.max(1, level - 2))
    panel:SetFrameLevel(clip:GetFrameLevel())
    PaintQuestBack(panel)
    local fullW = math.max(40, panel:GetWidth() or 40)
    local fullH = math.max(32, panel:GetHeight() or 32)
    clip:ClearAllPoints()
    clip:SetPoint("BOTTOMRIGHT", tab, "BOTTOMLEFT", -1, 0)
    clip:SetSize(math.max(0.01, p * fullW), fullH)
    panel:SetAlpha((view:GetAlpha() or 1) * p)
    clip:SetShown(p > 0)
    panel:Show()
    PaintFlyShadow()
end

-- Polestar places its action buttons on the guide frame. Docked, they live in the flyout.
function PlaceButtons()
    if not ButtonsDocked() or not FlyHasContent() then
        RestoreButtons()
        return
    end
    if InCombatLockdown() then pending = true; return end
    WatchButtons()
    local bagOpen = Fly.open and (Fly.slide or 0) >= 1
    FitBagButton(bagOpen)
    local holder = ButtonHolder()
    if not holder or holder == UIParent or holder == WorldFrame then return end
    if not holder.SetPoint or not holder.ClearAllPoints then return end
    local holderScale = holder:GetEffectiveScale()
    if not holderScale or holderScale <= 0 then return end
    WatchHolder(holder)
    Fly.hosted = true
    ns.flyButtons = true
    Fly.placing = true
    if holder.SetClampedToScreen then holder:SetClampedToScreen(false) end
    local function park()
        holder:ClearAllPoints()
        holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", -8000, 0)
        FitBagButton(false)
        Fly.placing = nil
    end
    local tabReady = Fly.tab and Fly.tab:IsShown() and Fly.tab:GetLeft()
    local panel = Fly.panel
    if not bagOpen or not tabReady or not (panel and panel:GetLeft()) then
        park()
        return
    end
    holder:ClearAllPoints()
    local panelScale = panel:GetEffectiveScale() or holderScale
    local pad = 4
    holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", panel:GetLeft() * panelScale / holderScale, panel:GetBottom() * panelScale / holderScale)
    local left, bottom, right, top = FlyBounds()
    if not left then park(); return end
    local _, _, _, x, y = holder:GetPoint(1)
    local wantL = panel:GetLeft() * panelScale + pad * panelScale
    local wantB = panel:GetBottom() * panelScale + pad * panelScale
    holder:ClearAllPoints()
    holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", (x or 0) + (wantL - left) / holderScale, (y or 0) + (wantB - bottom) / holderScale)
    left, bottom, right, top = FlyBounds()
    if not left then park(); return end
    local width = math.max(40, (right - left) / panelScale + pad * 2)
    local height = math.max(32, (top - bottom) / panelScale + pad * 2)
    local bag = _G.PolestarBagButton
    if bag and bag:IsShown() then
        local bagScale = bag:GetEffectiveScale() or panelScale
        width = math.max(width, ((bag:GetWidth() or 0) * bagScale) / panelScale + pad * 2 + 22)
        height = math.max(height, ((bag:GetHeight() or 0) * bagScale) / panelScale + pad * 2)
    end
    panel:SetSize(width, height)
    left, bottom = FlyBounds()
    if left then
        _, _, _, x, y = holder:GetPoint(1)
        wantL = panel:GetLeft() * panelScale + pad * panelScale
        wantB = panel:GetBottom() * panelScale + pad * panelScale
        holder:ClearAllPoints()
        holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", (x or 0) + (wantL - left) / holderScale, (y or 0) + (wantB - bottom) / holderScale)
    end
    FitBagButton(true)
    PlaceBagCorner(panel, panelScale)
    Fly.placing = nil
    PaintFlyShadow()
end

local function ItemsHeld(parts)
    if not InCombatLockdown() then return false end
    local items = parts and parts.Items
    return items and items.Any and items.Any() == true
end

local function Report(parts, tracker, pixels, animate)
    if Below() then pixels = 0 end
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
    if Below() then
        local gap = ns.BoxGap and ns.BoxGap() or 0
        local drop = m.padY + m.padY + gap
        local list = ns.ShowQuests and ns.ShowQuests() and tracker.view
        if list then
            point, rel, relPoint, x, y = "TOPRIGHT", list, "BOTTOMRIGHT", 0, -drop
        else
            point, rel, relPoint, x, y = "TOPRIGHT", tracker.holder, "BOTTOMRIGHT", 0, -drop
        end
    elseif s and s.StackReady and s.StackReady() and s.Docked and s.Docked() then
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
    if Below() then
        return math.max(0, cap)
    end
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
    SkinButtons()
    PaintFly()
    PlaceButtons()
    if parts and tracker then Report(parts, tracker, 0, animate) end
end

local function Collapse(parts, tracker, animate)
    if view then view:Hide() end
    laid = ""
    settleTries = 0
    staleTries = 0
    SkinButtons()
    PaintFly()
    PlaceButtons()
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
        ns.flyButtons = (ButtonsDocked() and FlyHasContent()) or nil
        local sig = string.format("%.0f|%s|%s|%s|%s|%s|%s|%s|%.0f|%s|%s", width, open and "1" or "0", Title(), ns.TextSig and ns.TextSig() or "", mode, ns.SpfJourneyShown and ns.SpfJourneyShown() and "1" or "0", bar, accent, gap, Below() and "b" or "a", ns.flyButtons and "f" or "0")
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
        SkinButtons()
        PaintFly()
        PlaceButtons()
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
