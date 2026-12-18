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

local function HideItemButtons(parts)
    if InCombatLockdown() then pending = true; return end
    local buttons = parts and parts.Items and parts.Items.buttons
    if type(buttons) ~= "table" then return end
    for _, btn in pairs(buttons) do
        if btn.Hide then btn:Hide() end
    end
end

local function WatchQuestList(parts, tracker)
    if listWatched or not (tracker.view and tracker.view.Show) then return end
    listWatched = true
    hooksecurefunc(tracker.view, "Show", function(self)
        if ns.ShowQuests and not ns.ShowQuests() then self:Hide() end
    end)
    if tracker.box and tracker.box.Show then
        hooksecurefunc(tracker.box, "Show", function(self)
            if ns.ShowQuests and not ns.ShowQuests() then self:Hide() end
        end)
    end
    local items = parts and parts.Items
    if items and type(items.Place) == "function" then
        hooksecurefunc(items, "Place", function() HideItemButtons(parts) end)
    end
end

local function ApplyQuestList(parts, tracker)
    if not (parts and tracker and tracker.view) then return end
    WatchQuestList(parts, tracker)
    if not ns.ShowQuests or ns.ShowQuests() then
        if not tracker.view:IsShown() then
            tracker.view:Show()
            if tracker.FitBox then tracker.FitBox(tracker.viewNow or tracker.contentHeight or 1) end
        end
        return
    end
    tracker.view:Hide()
    if tracker.box then tracker.box:Hide() end
    HideItemButtons(parts)
end

local function Quests()
    local mod = DUI:GetModule("Quests")
    if not (mod and mod.enabled and type(mod.ns) == "table") then return nil end
    local tracker = mod.ns.Tracker
    if type(tracker) ~= "table" or not tracker.built or not tracker.holder or not tracker.view then return nil end
    if tracker.Wanted and not tracker.Wanted() then return nil end
    return mod.ns, tracker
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

    local fade = DUI.Fade
    local frames = function() return { view } end
    local over = function() return view:IsMouseOver() == true end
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

local function PaintHeader(parts, tracker, width)
    local look = tracker.Look and tracker.Look()
    local size = ns.Number(Setting("sizes.header")) or 12
    local m = Metrics(tracker, parts)
    local questsHeader = tracker.frames and tracker.frames["section:quests"]
    if questsHeader and questsHeader.label and questsHeader.label.GetFont then
        local font, _, flags = questsHeader.label:GetFont()
        if font then
            header.label:SetFont(font, size, flags or "")
            header.count:SetFont(font, size, flags or "")
        end
    else
        SetSize(header.label, size)
        SetSize(header.count, size)
    end

    local raw = Title()
    local shown = DUI.Style and DUI.Style.Upper and DUI.Style.Upper(raw) or string.upper(raw)
    if look and parts.Look and parts.Look.PaintText then
        parts.Look.PaintText(header.label, look, "header", shown)
    else
        header.label:SetText(shown)
    end
    header.label:SetWordWrap(false)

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
    header.label:ClearAllPoints()
    header.label:SetPoint("TOPLEFT", header, "TOPLEFT", 0, -m.headerTop)
    header.label:SetPoint("TOPRIGHT", leftOf, "TOPLEFT", -8, 0)

    if look and parts.Look and parts.Look.PaintTexture then
        parts.Look.PaintTexture(header.rule, look, "headerLine", 0.9)
    else
        header.rule:SetVertexColor(1, 1, 1, 0.9)
    end
    local textH = size + m.leading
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
        local units = StackUnits(tracker, pixels)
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
    local push = pixels > 0 and (pixels + m.padY) or 0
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
    elseif GrowUp() then
        point, rel, relPoint, x, y = "BOTTOMRIGHT", tracker.view, "TOPRIGHT", 0, m.padY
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

local function Room(s, tracker, headerH)
    local cap = Cap() - headerH
    if s and s.StackReady and s.StackReady() then
        local units = s.OverRoom(StackUnits(tracker, Cap())) + (s.OverSlack and s.OverSlack() or 0)
        local pixels = units
        local viewScale = view:GetEffectiveScale()
        local refScale = tracker.holder:GetEffectiveScale()
        if viewScale and refScale and viewScale > 0 then pixels = units * refScale / viewScale end
        cap = math.max(0, pixels - headerH)
    end
    return math.max(0, cap)
end

local laid = ""
local settleTries = 0

local function Release(parts, tracker, animate)
    if view then view:Hide() end
    if adapter and adapter.docked then pcall(adapter.Float, adapter) end
    laid = ""
    settleTries = 0
    if parts and tracker then Report(parts, tracker, 0, animate) end
end

local function Collapse(parts, tracker, animate)
    if view then view:Hide() end
    laid = ""
    settleTries = 0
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
        if adapter and not adapter.docked then adapter:Dock() end

        local headerH, m = PaintHeader(parts, tracker, width)
        local open = not Folded()
        local room = open and Room(stack, tracker, headerH) or 0
        local mode = (ns.CurrentOnly and ns.CurrentOnly() and "1" or "0") .. "|" .. ((ns.AutoHeight and ns.AutoHeight()) and "a" or string.format("%.0f", Cap()))
        local sig = string.format("%.0f|%s|%s|%s|%s|%s", width, open and "1" or "0", Title(), ns.TextSig and ns.TextSig() or "", mode, ns.SpfJourneyShown and ns.SpfJourneyShown() and "1" or "0")
        body:SetShown(open and adapter ~= nil and adapter.docked)
        if adapter and adapter.holding then body:Hide() end
        local bodyH = 0
        local waiting = open and adapter and adapter.docked and adapter.Ready and not adapter:Ready() and settleTries < 40
        if adapter and adapter.holding then
            -- The body stays hidden until the next frame shows it again.
        elseif open and adapter and adapter.docked and room > 1 and (animate or sig ~= laid or waiting) then
            adapter:SetRoom(room)
            pcall(adapter.Layout, adapter)
            if not waiting or adapter:Ready() then
                laid = sig
                settleTries = 40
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

local regen = CreateFrame("Frame")
regen:RegisterEvent("PLAYER_REGEN_ENABLED")
regen:SetScript("OnEvent", function()
    if not pending then return end
    pending = false
    ns.Refresh(true)
end)
