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
local ButtonsDocked, PlaceButtons, PaintFly, PlaceSpfJourney, PlaceNotice
local TabRailOpen, GuideEdge, OverFlyCorner
local FlyFree, PlaceFlyAnchor, FlyOpensRight, ArmFlyDrag, FlyPlaceSig, FlyoutHostsButtons
local StartFlyDrag, StopFlyDrag, WatchFlyMove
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
local itemsSyncWrapped = false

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

-- Daylight shows a quest item button only when the game reports one. A provided
-- use item the log leaves out, such as Discipline's Executor's Motivator, still
-- gets that button while it is in the bags.
local ITEM_FALLBACK_ICON = 134400

local function PlainNumber(v)
    v = ns.Plain(v)
    if type(v) == "number" then return v end
end

local itemAsked = {}

local function ItemIcon(id)
    if id and not itemAsked[id] and C_Item and C_Item.RequestLoadItemDataByID then
        itemAsked[id] = true
        pcall(C_Item.RequestLoadItemDataByID, id)
    end
    local icon
    if C_Item and C_Item.GetItemIconByID then
        local ok, tex = pcall(C_Item.GetItemIconByID, id)
        icon = ok and ns.Plain(tex) or nil
    end
    if not icon and GetItemIcon then
        local ok, tex = pcall(GetItemIcon, id)
        icon = ok and ns.Plain(tex) or nil
    end
    if type(icon) ~= "number" and type(icon) ~= "string" then icon = ITEM_FALLBACK_ICON end
    return icon
end

local bagRows, bagDirty = nil, true

local function BagRows()
    if bagRows and not bagDirty then return bagRows end
    bagDirty = false
    local rows, counts = {}, {}
    local bags = C_Container
    if not (bags and bags.GetContainerNumSlots) then
        bagRows = { rows = rows, counts = counts }
        return bagRows
    end
    local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
    for bag = 0, last do
        local okSlots, slots = pcall(bags.GetContainerNumSlots, bag)
        slots = okSlots and PlainNumber(slots) or 0
        for slot = 1, slots do
            local id
            if bags.GetContainerItemID then
                local ok, got = pcall(bags.GetContainerItemID, bag, slot)
                id = ok and PlainNumber(got) or nil
            end
            local stack = 1
            if bags.GetContainerItemInfo then
                local ok, info = pcall(bags.GetContainerItemInfo, bag, slot)
                if ok and type(info) == "table" then
                    id = id or PlainNumber(info.itemID)
                    stack = PlainNumber(info.stackCount) or 1
                end
            end
            if id then
                if not counts[id] then rows[#rows + 1] = id end
                counts[id] = (counts[id] or 0) + stack
            end
        end
    end
    bagRows = { rows = rows, counts = counts }
    return bagRows
end

local function BagCount(itemID)
    if not itemID then return end
    local total = BagRows().counts[itemID]
    if total and total > 0 then return total end
end

local function HeldItem(id, stack)
    id = PlainNumber(id)
    if not id or id <= 0 then return end
    local count = PlainNumber(stack) or BagCount(id)
    if not count then
        local n
        if C_Item and C_Item.GetItemCount then
            local ok, got = pcall(C_Item.GetItemCount, id, false, true)
            n = ok and PlainNumber(got) or nil
        end
        if not n and GetItemCount then
            local ok, got = pcall(GetItemCount, id, false, true)
            n = ok and PlainNumber(got) or nil
        end
        if n and n > 0 then count = n end
    end
    if not count or count < 1 then return end
    return id, ItemIcon(id), count
end

local function StepUseItem(questID)
    local QoL = _G.Polestar and _G.Polestar.QoL
    if not (questID and QoL and type(QoL.CurrentStep) == "function") then return end
    local ok, view = pcall(QoL.CurrentStep)
    if not ok or type(view) ~= "table" or type(view.goals) ~= "table" then return end
    for i = 1, #view.goals do
        local goal = view.goals[i]
        if type(goal) == "table" and goal.t == "use" and goal.quest == questID and goal.status ~= "done" and goal.status ~= "skipped" then
            local id, icon, count = HeldItem(goal.item)
            if id then return id, icon, count end
        end
    end
end

local function QuestUseItem(questID)
    local id, icon, count = StepUseItem(questID)
    if id then return id, icon, count end
    local Q = _G.Polestar and _G.Polestar.QuestDB
    if not (questID and Q and type(Q.UsesOnly) == "function") then return end
    if Q.IsLoaded and not Q.IsLoaded() and type(Q.Load) == "function" then pcall(Q.Load) end
    if not (Q.IsLoaded and Q.IsLoaded()) then return end
    local snap = BagRows()
    for i = 1, #snap.rows do
        local itemID = snap.rows[i]
        local ok, uses = pcall(Q.UsesOnly, questID, itemID)
        if ok and uses then return HeldItem(itemID, snap.counts[itemID]) end
    end
end

local function FillMissingQuestItems(blocks)
    if type(blocks) ~= "table" then return false end
    local filled = false
    for _, block in ipairs(blocks) do
        local q = block and block.kind == "quest" and block.quest
        if q and q.state == "active" and q.id then
            if q.item and (not q.item.icon or q.item.icon == ITEM_FALLBACK_ICON) then
                local id = type(q.item.link) == "string" and tonumber(q.item.link:match("item:(%d+)"))
                local icon = id and ItemIcon(id)
                if icon and icon ~= q.item.icon then
                    q.item.icon = icon
                    filled = true
                end
            elseif not q.item then
                local ok, id, icon, count = pcall(QuestUseItem, q.id)
                if ok and id then
                    q.item = { link = "item:" .. id, icon = icon, charges = count }
                    filled = true
                end
            end
        end
    end
    return filled
end

local function QuestItemsNeedFill(blocks)
    if type(blocks) ~= "table" then return false end
    for _, block in ipairs(blocks) do
        local q = block and block.kind == "quest" and block.quest
        if q and q.state == "active" and q.id then
            if not q.item or not q.item.icon or q.item.icon == ITEM_FALLBACK_ICON then return true end
        end
    end
    return false
end

local function PaintMissingQuestItems()
    local parts = Quests()
    local items = parts and parts.Items
    if not (items and type(items.blocks) == "table") then return end
    if not bagDirty and not QuestItemsNeedFill(items.blocks) then return end
    if not FillMissingQuestItems(items.blocks) then return end
    if InCombatLockdown() then pending = true; return end
    if items.Sync then items.Sync(items.blocks, items.frames) end
end

local function WatchQuestList(parts, tracker)
    local items = parts and parts.Items
    if items and not itemsSyncWrapped then
        local wrapped = me.Wrap(items, "Sync", function(original, blocks, frames, ...)
            FillMissingQuestItems(blocks)
            return original(blocks, frames, ...)
        end)
        if wrapped then itemsSyncWrapped = true end
    end
    PaintMissingQuestItems()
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
    { key = "skip", file = "skip", tip = ns.L["Skip this step"] },
    { key = "guide", file = "guides", tip = ns.L["Choose guide"] },
    { key = "menu", file = "menu", tip = ns.L["Menu"] },
}

local function GrowUp()
    return Setting("growUp") == true
end

local function Below()
    return ns.BelowQuests and ns.BelowQuests()
end

function ns.IsFolded()
    return Folded()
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
        Fly.placeDirty = true
        if adapter and adapter.SyncFoldPause then adapter:SyncFoldPause() end
        if not Folded() then
            local p = _G.Polestar
            if p and p.Fire then p.Fire("POLESTAR_PAUSED", "dock", "dock") end
        end
        ns.Refresh(true)
    end)
    header:SetScript("OnEnter", function()
        LightChevron(true)
        GameTooltip:SetOwner(header, "ANCHOR_RIGHT")
        GameTooltip:AddLine(Title(), 1, 1, 1)
        GameTooltip:AddLine(Folded() and ns.L["Click to open"] or ns.L["Click to fold"], 0.7, 0.7, 0.7)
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
        local alpha = ns.Plain(view:GetAlpha()) or 1
        local mouse = view:IsMouseOver() and true or false
        if not mouse and view.rail and view.rail:IsShown() and view.rail:IsMouseOver() then mouse = true end
        if not mouse and Fly.tab and Fly.tab:IsShown() and Fly.tab:IsMouseOver() then mouse = true end
        if not mouse and Fly.panel and Fly.panel:IsShown() and Fly.panel:IsMouseOver() then mouse = true end
        local moved = Fly.placedOpen and Fly.placedSig and FlyPlaceSig and Fly.placedSig ~= FlyPlaceSig()
        if WatchFlyMove then WatchFlyMove() end
        if Fly.slideT or Fly.dragging or moved or Fly.flyAlpha ~= alpha or Fly.flyMouse ~= mouse then
            Fly.flyAlpha, Fly.flyMouse = alpha, mouse
            local ok, err = pcall(function()
                if PaintFly then PaintFly() end
                if PlaceButtons and FlyoutHostsButtons() and not InCombatLockdown() then PlaceButtons() end
            end)
            if not ok and not ns.heard then
                ns.heard = true
                print("|cff66ccffDaylight Polestar|r: " .. tostring(err))
            end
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

local function Shown(frame)
    if not (frame and frame.IsShown) then return false end
    local ok, shown = pcall(frame.IsShown, frame)
    return ok and ns.Plain(shown) == true
end

local function Over(frame)
    if not Shown(frame) then return false end
    if type(frame.IsMouseOver) == "function" then
        local ok, hit = pcall(frame.IsMouseOver, frame)
        if ok and ns.Plain(hit) == true then return true end
    end
    if type(frame.GetLeft) ~= "function" or type(frame.GetRight) ~= "function" or type(frame.GetTop) ~= "function" or type(frame.GetBottom) ~= "function" then
        return false
    end
    local left, right = ns.Plain(frame:GetLeft()), ns.Plain(frame:GetRight())
    local top, bottom = ns.Plain(frame:GetTop()), ns.Plain(frame:GetBottom())
    local scale = ns.Plain(frame.GetEffectiveScale and frame:GetEffectiveScale())
    if type(left) ~= "number" or type(right) ~= "number" or type(top) ~= "number" or type(bottom) ~= "number" then return false end
    if type(scale) ~= "number" or scale <= 0 then return false end
    local x, y = GetCursorPosition()
    if type(x) ~= "number" or type(y) ~= "number" then return false end
    x, y = x / scale, y / scale
    return x >= left and x <= right and y >= bottom and y <= top
end

local function PointerOnGuide()
    if not Shown(view) then return false end
    if Over(view) or Over(box) then return true end
    if Over(view.rail) then return true end
    if Over(Fly.tab) or Over(Fly.panel) then return true end
    local _, tracker = Quests()
    if tracker and (Over(tracker.view) or Over(tracker.box)) then return true end
    return OverFlyCorner and OverFlyCorner() or false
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
    -- Below the quest list the quest panel sits above the guide, so its top is not the guide's edge.
    if not Below() and panel and panel.IsShown and panel:IsShown() then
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

local buttonsSkinned

local function SkinButton(btn, on)
    if not btn then return end
    if on then
        pcall(API.Skin, btn, { borderPx = 2, noBevel = true })
        if btn.Bg and btn.Bg.Hide then btn.Bg:Hide() end
    elseif btn.Bg and btn.Bg.Show then
        btn.Bg:Show()
    end
    local shell = DUI.Style and DUI.Style.GetShell and DUI.Style.GetShell(btn)
    if shell and DUI.Style.HideShell then DUI.Style.HideShell(shell, not on) end
    if btn.GetChildren then
        for _, child in ipairs({ btn:GetChildren() }) do
            if child.bg then child:SetShown(on) end
        end
    end
end

-- Daylight's 2px shell is a dark box around Polestar's name rows; the rows keep Polestar's own ground.
local function UnskinTargetRow(row)
    if not row then return end
    if row.GetChildren then
        for _, child in ipairs({ row:GetChildren() }) do
            if child.bg then child:Hide() end
        end
    end
    local p = _G.Polestar
    local backing = p and type(p.Get) == "function" and p.Get("buttons.backing")
    if not row.Bg then return end
    if backing == "none" then
        if row.Bg.Hide then row.Bg:Hide() end
    elseif row.Bg.Show then
        row.Bg:Show()
    end
end

function ButtonsDocked()
    return adapter and adapter.docked and view and view:IsShown() and not Folded()
end

local function SkinButtons()
    -- Flyout off: Daylight leaves the buttons as Polestar drew them.
    local skin = API.GetSetting(ns.name, "flyout") ~= false and ButtonsDocked()
    if buttonsSkinned == skin and not Fly.skinDirty then return end
    buttonsSkinned = skin
    Fly.skinDirty = nil
    for _, name in ipairs(BUTTONS) do
        SkinButton(_G[name], skin)
    end
    if not skin then return end
    for i = 1, 8 do
        UnskinTargetRow(_G["PolestarTargetRow" .. i])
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

local function BagWanted()
    local bag = _G.PolestarBagButton
    return bag and (bag.spare or bag.junk) and true or false
end

local function FlyHasContent()
    for _, name in ipairs(BUTTONS) do
        local btn = _G[name]
        if name == "PolestarBagButton" then
            if BagWanted() and (Shown(btn) or Fly.bagHeld or Fly.hosted) then return true end
        elseif Shown(btn) then
            return true
        end
    end
    for i = 1, 8 do
        if Shown(_G["PolestarTargetRow" .. i]) then return true end
    end
    local mark = _G.PolestarTargetAnchor
    return Shown(mark) or (mark and mark.wanted == true) or false
end

-- A button refresh can hide the row for a frame. The tab stays through that gap.
local function FlyContentReady()
    if FlyHasContent() then
        Fly.contentAt = GetTime()
        return true
    end
    return FlyoutHostsButtons() and type(Fly.contentAt) == "number" and GetTime() - Fly.contentAt < 0.6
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

local function FlyLabel(frame)
    if type(frame.GetObjectType) ~= "function" then return false end
    local ok, kind = pcall(frame.GetObjectType, frame)
    return ok and kind == "FontString"
end

local function FlyBounds()
    local left, bottom, right, top
    local bag = Fly.hosted and _G.PolestarBagButton
    EachFlyFrame(function(frame)
        if bag and (frame == bag or frame == bag.Label) then return end
        if not Shown(frame) or type(frame.GetLeft) ~= "function" then return end
        -- Buttons carry GetText too. An icon button's text is empty, and that must still count.
        if FlyLabel(frame) then
            local ok, text = pcall(frame.GetText, frame)
            text = ok and ns.Plain(text) or nil
            if type(text) ~= "string" or text == "" then return end
        end
        local scale = ns.Plain(frame.GetEffectiveScale and frame:GetEffectiveScale()) or 1
        local l, b = ns.Plain(frame:GetLeft()), ns.Plain(frame.GetBottom and frame:GetBottom())
        local r, t = ns.Plain(frame.GetRight and frame:GetRight()), ns.Plain(frame.GetTop and frame:GetTop())
        if type(l) ~= "number" or type(b) ~= "number" or type(scale) ~= "number" then return end
        r = type(r) == "number" and r or l
        t = type(t) == "number" and t or b
        l, b, r, t = l * scale, b * scale, r * scale, t * scale
        left = left and math.min(left, l) or l
        bottom = bottom and math.min(bottom, b) or b
        right = right and math.max(right, r) or r
        top = top and math.max(top, t) or t
    end)
    return left, bottom, right, top
end

-- Dock to Window lays the buttons in a row. Off, they stay a column.
local function FlyHorizontal()
    local p = _G.Polestar
    return p and p.Get and p.Get("qol.buttonDock") == true
end

local function FlyRows()
    local rows = {}
    for i = 1, 8 do
        local row = _G["PolestarTargetRow" .. i]
        if row then rows[#rows + 1] = row end
    end
    return rows
end

local function QuietFlyLabels()
    local dock = FlyHorizontal()
    for _, name in ipairs(BUTTONS) do
        local label = _G[name] and _G[name].Label
        if label and label.Hide and label.GetText then
            local ok, text = pcall(label.GetText, label)
            text = ok and ns.Plain(text) or nil
            if dock or type(text) ~= "string" or text == "" then label:Hide() end
        end
    end
end

-- Shown buttons sit next to each other. Hidden slots and the dock row's gap stay out.
local function PackFlyButtons(holder)
    if not (holder and holder.GetWidth) then return end
    local row = FlyHorizontal()
    local gap = 6
    local x, y = 0, 0
    local function place(btn)
        if not (btn and btn.ClearAllPoints and btn.SetPoint) then return end
        local w = ns.Plain(btn:GetWidth()) or 28
        local h = ns.Plain(btn:GetHeight()) or 28
        btn:ClearAllPoints()
        if row then
            btn:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", x, 0)
            x = x + w + gap
        else
            btn:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -y)
            y = y + h + gap
        end
    end
    local target, anchor = _G.PolestarTargetButton, _G.PolestarTargetAnchor
    if Shown(anchor) or Shown(target) then place(target or anchor) end
    place(Shown(_G.PolestarRareButton) and _G.PolestarRareButton or nil)
    place(Shown(_G.PolestarQuestItemButton) and _G.PolestarQuestItemButton or nil)
    place(Shown(_G.PolestarHearthButton) and _G.PolestarHearthButton or nil)
    local buttons = _G.Polestar and _G.Polestar.QoL and _G.Polestar.QoL.Buttons
    if buttons and type(buttons.PlaceList) == "function" and target then
        local side = row and "below" or "right"
        pcall(buttons.PlaceList, target, anchor, FlyRows(), nil, side)
    end
    QuietFlyLabels()
end

function GuideEdge()
    local edge = view
    local _, tracker = Quests()
    local panel = tracker and tracker.box
    if not Below() and Shown(panel) then
        local top, ours = ns.Plain(panel:GetTop()), ns.Plain(view and view:GetTop())
        if type(top) == "number" and type(ours) == "number" and top + 2 >= ours then edge = panel end
    end
    if edge == view and Shown(box) then edge = box end
    return edge
end

function OverFlyCorner()
    local edge = GuideEdge()
    if not (edge and edge.GetLeft and edge.GetBottom) then return false end
    local left, bottom = ns.Plain(edge:GetLeft()), ns.Plain(edge:GetBottom())
    local scale = ns.Plain(edge:GetEffectiveScale())
    if type(left) ~= "number" or type(bottom) ~= "number" or type(scale) ~= "number" or scale <= 0 then return false end
    local x, y = GetCursorPosition()
    if type(x) ~= "number" or type(y) ~= "number" then return false end
    x, y = x / scale, y / scale
    return x >= left - 20 and x <= left + 2 and y >= bottom - 2 and y <= bottom + 36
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
    tab:SetClampedToScreen(false)
    tab:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    tab:RegisterForDrag("LeftButton")
    tab.icon = tab:CreateTexture(nil, "OVERLAY")
    tab.icon:SetTexture(API.Media and API.Media("ui-chevron.png") or "Interface\\AddOns\\DaylightUI\\Media\\ui-chevron.png")
    tab.icon:SetSize(12, 12)
    tab.icon:SetPoint("CENTER", tab, "CENTER", -1, 0)
    tab:SetScript("OnMouseDown", function()
        Fly.dragged = nil
    end)
    tab:SetScript("OnClick", function(_, button)
        if Fly.dragged then Fly.dragged = nil; return end
        if InCombatLockdown() then pending = true; return end
        if button == "RightButton" then
            if not (FlyFree and FlyFree()) then return end
            if ns.ResetFlyout then ns.ResetFlyout() end
            return
        end
        if Fly.folded == nil then Fly.folded = true end
        Fly.folded = not Fly.folded
        if PaintFly then PaintFly() end
        if PlaceButtons then PlaceButtons() end
    end)
    tab:SetScript("OnEnter", function(self)
        PaintTabIcon(true)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(Fly.folded and "Show targets" or "Fold targets away", 1, 1, 1)
        if FlyFree and FlyFree() then
            GameTooltip:AddLine("Drag the box or this tab to move", 1, 1, 1)
            GameTooltip:AddLine("Right-click to put it back on the guide", 1, 1, 1)
        end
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
    panel:RegisterForDrag("LeftButton")
    panel:SetPoint("BOTTOMRIGHT", clip, "BOTTOMRIGHT")
    Fly.panel = panel
    Fly.slide = 0
    if ArmFlyDrag then ArmFlyDrag(tab, panel) end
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
    local boxed = Setting("box") == true and API.GetSetting(ns.name, "hideFlyoutBack") ~= true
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
    if Over(Fly.tab) or Over(Fly.panel) then return true end
    local hit = false
    EachFlyFrame(function(frame)
        if hit or not frame or type(frame.GetObjectType) ~= "function" then return end
        local ok, kind = pcall(frame.GetObjectType, frame)
        if not ok or (kind ~= "Button" and kind ~= "Frame") then return end
        if Over(frame) then hit = true end
    end)
    return hit
end

local function FlyoutOn()
    return API.GetSetting(ns.name, "flyout") ~= false
end

-- The flyout only hosts Polestar's buttons when they are docked to the guide window.
FlyoutHostsButtons = function()
    return FlyoutOn() and FlyHorizontal() and ButtonsDocked()
end

FlyFree = function()
    return FlyoutOn() and API.GetSetting(ns.name, "flyoutFree") == true
end

local function FlySaved()
    local pos = Char().flyoutPos
    if type(pos) ~= "table" then return nil end
    local x, y = tonumber(pos.x), tonumber(pos.y)
    if type(x) ~= "number" or type(y) ~= "number" then return nil end
    return x, y
end

local function FlyScreen()
    local scale = ns.Plain(UIParent:GetEffectiveScale())
    if type(scale) ~= "number" or scale <= 0 then return nil end
    local width, height = ns.Plain(UIParent:GetWidth()), ns.Plain(UIParent:GetHeight())
    if type(width) ~= "number" or type(height) ~= "number" then return nil end
    return scale, width, height
end

local function ClampFly(x, y, tab)
    local _, width, height = FlyScreen()
    local w = ns.Plain(tab:GetWidth()) or 17
    local h = ns.Plain(tab:GetHeight()) or 34
    if type(width) ~= "number" or type(height) ~= "number" then return x, y end
    if type(x) ~= "number" or type(y) ~= "number" then return x, y end
    if x < 0 then x = 0 end
    if y < 0 then y = 0 end
    if x > width - w then x = width - w end
    if y > height - h then y = height - h end
    return x, y
end

local function SaveFlyPos(tab)
    local scale, ui = ns.Plain(tab:GetEffectiveScale()), ns.Plain(UIParent:GetEffectiveScale())
    local left, bottom = ns.Plain(tab:GetLeft()), ns.Plain(tab:GetBottom())
    if type(scale) ~= "number" or type(ui) ~= "number" or ui <= 0 then return end
    if type(left) ~= "number" or type(bottom) ~= "number" then return end
    local x, y = ClampFly(left * scale / ui, bottom * scale / ui, tab)
    Char().flyoutPos = { x = x, y = y }
end

local function TabUnderGuide(tab)
    local edge = GuideEdge()
    if not (tab and edge and edge.GetLeft) then return false end
    local left, right = ns.Plain(tab:GetLeft()), ns.Plain(tab:GetRight())
    local bottom, top = ns.Plain(tab:GetBottom()), ns.Plain(tab:GetTop())
    local el, er = ns.Plain(edge:GetLeft()), ns.Plain(edge:GetRight())
    local eb, et = ns.Plain(edge:GetBottom()), ns.Plain(edge:GetTop())
    if type(left) ~= "number" or type(right) ~= "number" or type(el) ~= "number" or type(er) ~= "number" then return false end
    if type(bottom) ~= "number" or type(top) ~= "number" or type(eb) ~= "number" or type(et) ~= "number" then return false end
    return left < er and right > el and bottom < et and top > eb
end

-- Docked at the guide until a drag stores a spot. That dock is also the fallback.
PlaceFlyAnchor = function(tab)
    if Fly.dragging then return end
    tab:ClearAllPoints()
    local x, y
    if FlyFree() then x, y = FlySaved() end
    if x and y then
        x, y = ClampFly(x, y, tab)
        tab:SetClampedToScreen(true)
        tab:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
        -- A saved spot under the tracker hides the chevron and the shadow.
        if not TabUnderGuide(tab) then return end
        tab:ClearAllPoints()
    end
    tab:SetClampedToScreen(false)
    local edge = GuideEdge()
    tab:SetPoint("BOTTOMRIGHT", edge, "BOTTOMLEFT", -1, 0)
end

FlyOpensRight = function()
    if not (FlyFree() and FlySaved() and Fly.tab) then return false end
    local left = ns.Plain(Fly.tab:GetLeft())
    local panelW = Fly.panel and ns.Plain(Fly.panel:GetWidth()) or 40
    if type(left) ~= "number" or type(panelW) ~= "number" then return false end
    return left - panelW - 1 < 0
end

StopFlyDrag = function()
    if not Fly.dragging then return end
    Fly.dragging = nil
    if Fly.dragger then Fly.dragger:Hide() end
    local tab = Fly.tab
    if tab and FlyFree() then SaveFlyPos(tab) end
    if PaintFly then PaintFly() end
    if PlaceButtons and not InCombatLockdown() then PlaceButtons() end
end

local function FlyAnchorPos()
    local tab = Fly.tab
    local left = tab and ns.Plain(tab:GetLeft())
    local bottom = tab and ns.Plain(tab:GetBottom())
    if type(left) == "number" and type(bottom) == "number" then return left, bottom end
    local panel = Fly.panel
    left = panel and ns.Plain(panel:GetLeft())
    bottom = panel and ns.Plain(panel:GetBottom())
    if type(left) ~= "number" or type(bottom) ~= "number" then return nil end
    local width = panel and ns.Plain(panel:GetWidth()) or 0
    if FlyOpensRight and FlyOpensRight() then return left - 18, bottom end
    return left + (width or 0) + 1, bottom
end

StartFlyDrag = function()
    if not FlyFree() or InCombatLockdown() or not Fly.tab then return end
    local scale = FlyScreen()
    local left, bottom = FlyAnchorPos()
    local cx, cy = GetCursorPosition()
    if type(scale) ~= "number" or type(left) ~= "number" or type(bottom) ~= "number" then return end
    if type(cx) ~= "number" or type(cy) ~= "number" then return end
    Fly.dragging = true
    Fly.dragged = true
    Fly.dragDX = cx / scale - left
    Fly.dragDY = cy / scale - bottom
    GameTooltip:Hide()
    if not Fly.dragger then
        local dragger = CreateFrame("Frame")
        Fly.dragger = dragger
        dragger:SetScript("OnUpdate", function()
            if not Fly.dragging or not Fly.tab then return end
            if InCombatLockdown() then StopFlyDrag(); pending = true; return end
            local ui = FlyScreen()
            local x, y = GetCursorPosition()
            if type(ui) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then return end
            x, y = ClampFly(x / ui - (Fly.dragDX or 0), y / ui - (Fly.dragDY or 0), Fly.tab)
            Fly.tab:ClearAllPoints()
            Fly.tab:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
            if PaintFly then PaintFly() end
            if PlaceButtons then PlaceButtons() end
        end)
    end
    Fly.dragger:Show()
end

ArmFlyDrag = function(tab, panel)
    local function dragStart()
        StartFlyDrag()
    end
    local function dragStop()
        StopFlyDrag()
    end
    tab:SetScript("OnDragStart", dragStart)
    tab:SetScript("OnDragStop", dragStop)
    panel:SetScript("OnDragStart", dragStart)
    panel:SetScript("OnDragStop", dragStop)
end

-- Buttons sit above the flyout box, so a drag on the box has to start on them.
local function ArmFlyButtonDrag(frame)
    if not frame or frame.dpFlyDrag or InCombatLockdown() or type(frame.HookScript) ~= "function" then return end
    local hooked = pcall(frame.HookScript, frame, "OnDragStart", function()
        if FlyFree and FlyFree() and FlyoutHostsButtons and FlyoutHostsButtons() then StartFlyDrag() end
    end)
    if not hooked then return end
    frame.dpFlyDrag = true
    pcall(frame.HookScript, frame, "OnDragStop", function()
        if Fly.dragging then StopFlyDrag() end
    end)
end

local function ArmFlyContentDrag()
    if not (FlyFree and FlyFree()) then return end
    for _, name in ipairs(BUTTONS) do ArmFlyButtonDrag(_G[name]) end
    for i = 1, 8 do ArmFlyButtonDrag(_G["PolestarTargetRow" .. i]) end
    ArmFlyButtonDrag(_G.PolestarTargetAnchor)
end

local function FlyPointerOnBox()
    if Over(Fly.tab) or Over(Fly.panel) or Over(Fly.clip) then return true end
    for _, name in ipairs(BUTTONS) do
        if Over(_G[name]) then return true end
    end
    for i = 1, 8 do
        if Over(_G["PolestarTargetRow" .. i]) then return true end
    end
    return Over(_G.PolestarTargetAnchor)
end

WatchFlyMove = function()
    if not (FlyFree and FlyFree() and FlyoutHostsButtons and FlyoutHostsButtons()) or InCombatLockdown() then
        if not Fly.dragging then Fly.press = nil end
        return
    end
    local down = IsMouseButtonDown and IsMouseButtonDown("LeftButton")
    if Fly.dragging then
        if not down and StopFlyDrag then StopFlyDrag() end
        return
    end
    if not down then
        Fly.press = nil
        return
    end
    local cx, cy = GetCursorPosition()
    if not Fly.press then
        if FlyPointerOnBox() then Fly.press = { x = cx, y = cy } end
        return
    end
    if type(cx) == "number" and type(Fly.press.x) == "number" and math.abs(cx - Fly.press.x) + math.abs(cy - Fly.press.y) > 6 and StartFlyDrag then
        StartFlyDrag()
    end
end

local function FlyTabOpen()
    if Fly.dragging then return true end
    if not FlyoutHostsButtons() or not FlyContentReady() then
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
    now, faded, opacity = ns.Plain(now), ns.Plain(faded), ns.Plain(opacity)
    local floor = type(faded) == "number" and faded or 0
    local full = type(opacity) == "number" and opacity or 1
    local awake = type(now) ~= "number" or now > floor + 0.04
    if not awake and not Over(view) and not PointerOnFly() then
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
    -- Closed until the tab is clicked. Mouseover only shows the tab.
    if Fly.folded == nil then Fly.folded = true end
    return Fly.folded ~= true
end

-- The bag button is clamped to the screen, so parking the row off screen leaves it in the corner.
-- In the open flyout it is a fifth smaller. Closed, it stays hidden.
-- Polestar shows it only at qol.bagsLow free slots or fewer, 2 by default.
local BAG_FLY_SCALE = 0.8

local function FitBagButton(open)
    local bag = _G.PolestarBagButton
    if not bag then return end
    if open and BagWanted() then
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
        Fly.placeDirty = true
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
        Fly.skinDirty = true
        Fly.placeDirty = true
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
    Fly.placed, Fly.parked, Fly.placedOpen = nil, nil, nil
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
    if Setting("box") ~= true or API.GetSetting(ns.name, "hideFlyoutBack") == true or (alpha or 0) <= 0 or not anchor:IsShown() then
        host:Hide()
        return
    end
    host:SetFrameStrata(anchor:GetFrameStrata())
    host:SetFrameLevel(math.max(1, (anchor:GetFrameLevel() or 1) - 1))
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

local function RaiseFlyFrame(frame, strata, level)
    if not frame or InCombatLockdown() then return end
    if frame.SetFrameStrata then frame:SetFrameStrata(strata) end
    if frame.SetFrameLevel then frame:SetFrameLevel(level) end
    if not frame.GetChildren then return end
    for _, child in ipairs({ frame:GetChildren() }) do
        if child.SetFrameStrata then child:SetFrameStrata(strata) end
        if child.SetFrameLevel then child:SetFrameLevel(level + 1) end
    end
end

-- Polestar docks these buttons onto the guide's strata. The flyout panel sits higher on that strata, so the background covers them until they are raised.
local function RaiseFlyContent()
    local panel = Fly.panel
    if not (panel and Fly.open) or InCombatLockdown() then return end
    local strata = panel:GetFrameStrata()
    local level = (panel:GetFrameLevel() or 1) + 6
    for _, name in ipairs(BUTTONS) do RaiseFlyFrame(_G[name], strata, level) end
    for i = 1, 8 do RaiseFlyFrame(_G["PolestarTargetRow" .. i], strata, level) end
    RaiseFlyFrame(_G.PolestarTargetAnchor, strata, level + 1)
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
    local strata = FlyFree() and "HIGH" or view:GetFrameStrata()
    local level = view:GetFrameLevel() + 56
    tab:SetFrameStrata(strata)
    tab:SetFrameLevel(level)
    tab:Show()
    if FlyFree() then tab:RegisterForDrag("LeftButton") else tab:RegisterForDrag() end
    PlaceFlyAnchor(tab)
    PaintQuestBack(tab)
    if FlyFree() and tab.back then
        local style = DUI.Style
        local color = style and style.BackColor and style.BackColor("Quests") or { 0.05, 0.05, 0.06 }
        local alpha = style and style.BackAlpha and style.BackAlpha("Quests") or 0.85
        if type(alpha) ~= "number" or alpha < 0.85 then alpha = 0.9 end
        tab.back:SetColorTexture(color[1], color[2], color[3], alpha)
        tab.back:Show()
    end
    tab:SetAlpha(ns.Plain(view:GetAlpha()) or 1)
    if tab.icon then tab.icon:Show() end
    PaintTabIcon(Over(tab))
    local open = FlyPanelOpen()
    Fly.open = open
    SlideFly(open and 1 or 0)
    local p = Fly.slide or 0
    local opensRight = FlyOpensRight()
    -- Open, the chevron points back at the guide. Folded, it points out.
    local turn = opensRight and -1 or 1
    tab.icon:SetRotation((p > 0.5 and math.pi / 2 or -math.pi / 2) * turn)
    local clip, panel = Fly.clip, Fly.panel
    panel:EnableMouse(FlyFree())
    clip:SetFrameStrata(strata)
    clip:SetFrameLevel(math.max(1, level - 2))
    panel:SetFrameLevel(clip:GetFrameLevel())
    PaintQuestBack(panel)
    local fullW = math.max(40, panel:GetWidth() or 40)
    local fullH = math.max(32, panel:GetHeight() or 32)
    clip:ClearAllPoints()
    panel:ClearAllPoints()
    if opensRight then
        clip:SetPoint("BOTTOMLEFT", tab, "BOTTOMRIGHT", 1, 0)
        panel:SetPoint("BOTTOMLEFT", clip, "BOTTOMLEFT")
    else
        clip:SetPoint("BOTTOMRIGHT", tab, "BOTTOMLEFT", -1, 0)
        panel:SetPoint("BOTTOMRIGHT", clip, "BOTTOMRIGHT")
    end
    clip:SetSize(math.max(0.01, p * fullW), fullH)
    panel:SetAlpha((view:GetAlpha() or 1) * p)
    clip:SetShown(p > 0)
    panel:Show()
    PaintFlyShadow()
    RaiseFlyContent()
    if ArmFlyContentDrag then ArmFlyContentDrag() end
    tab:SetFrameLevel((panel:GetFrameLevel() or 1) + 12)
    if tab.icon then tab.icon:Show() end
    PaintFlyShadow()
end

FlyPlaceSig = function()
    local bits = {}
    local function add(frame)
        if not Shown(frame) then return end
        local left = ns.Plain(frame.GetLeft and frame:GetLeft())
        local bottom = ns.Plain(frame.GetBottom and frame:GetBottom())
        bits[#bits + 1] = string.format("%.0f:%.0f", left or -1, bottom or -1)
    end
    for _, name in ipairs(BUTTONS) do add(_G[name]) end
    for i = 1, 8 do add(_G["PolestarTargetRow" .. i]) end
    add(_G.PolestarTargetAnchor)
    return table.concat(bits, "|")
end

-- Polestar places its action buttons on the guide frame. With Dock to Window on, they live in the flyout.
function PlaceButtons()
    if adapter and adapter.docked and view and view:IsShown() and Folded() then
        if InCombatLockdown() then pending = true; return end
        local holder = ButtonHolder()
        if holder and holder ~= UIParent and holder ~= WorldFrame and holder.ClearAllPoints and holder.SetPoint then
            if holder.SetClampedToScreen then holder:SetClampedToScreen(false) end
            holder:ClearAllPoints()
            holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", -8000, 0)
            FitBagButton(false)
            Fly.hosted = true
            Fly.parked, Fly.placed, Fly.placedOpen = true, true, false
        end
        for _, name in ipairs(BUTTONS) do
            local btn = _G[name]
            if btn and btn.Hide and btn:IsShown() then btn:Hide() end
        end
        for i = 1, 8 do
            local row = _G["PolestarTargetRow" .. i]
            if row and row.Hide and row:IsShown() then row:Hide() end
        end
        return
    end
    if not FlyoutHostsButtons() or not FlyContentReady() then
        RestoreButtons()
        return
    end
    if not Fly.placeDirty and Fly.placed and not Fly.slideT and not Fly.dragging then
        local panel = Fly.panel
        local left = panel and ns.Plain(panel.GetLeft and panel:GetLeft())
        local bottom = panel and ns.Plain(panel.GetBottom and panel:GetBottom())
        local open = Fly.open and (Fly.slide or 0) >= 1
        if open and left == Fly.placedLeft and bottom == Fly.placedBottom and Fly.placedOpen and Fly.placedBag == BagWanted() and Fly.placedSig == FlyPlaceSig() then
            RaiseFlyContent()
            return
        end
        if not open and Fly.parked then return end
    end
    Fly.placeDirty = nil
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
    local tabLeft = Fly.tab and Shown(Fly.tab) and ns.Plain(Fly.tab:GetLeft())
    local panel = Fly.panel
    local panelLeft = panel and ns.Plain(panel.GetLeft and panel:GetLeft())
    local panelBottom = panel and ns.Plain(panel.GetBottom and panel:GetBottom())
    if not bagOpen or type(tabLeft) ~= "number" or type(panelLeft) ~= "number" or type(panelBottom) ~= "number" then
        park()
        Fly.parked, Fly.placed, Fly.placedOpen = true, true, false
        return
    end
    Fly.parked = nil
    holder:ClearAllPoints()
    local panelScale = ns.Plain(panel:GetEffectiveScale()) or holderScale
    local pad = 4
    holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", panelLeft * panelScale / holderScale, panelBottom * panelScale / holderScale)
    PackFlyButtons(holder)
    local left, bottom, right, top = FlyBounds()
    if not left then park(); Fly.placed, Fly.parked = nil, nil; return end
    local _, _, _, x, y = holder:GetPoint(1)
    x, y = ns.Plain(x), ns.Plain(y)
    local wantL = panelLeft * panelScale + pad * panelScale
    local wantB = panelBottom * panelScale + pad * panelScale
    holder:ClearAllPoints()
    holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", (x or 0) + (wantL - left) / holderScale, (y or 0) + (wantB - bottom) / holderScale)
    left, bottom, right, top = FlyBounds()
    if not left then park(); Fly.placed, Fly.parked = nil, nil; return end
    local width = math.max(28, (right - left) / panelScale + pad * 2)
    local height = math.max(28, (top - bottom) / panelScale + pad * 2)
    local bag = _G.PolestarBagButton
    if bag and Shown(bag) then
        local bagScale = ns.Plain(bag:GetEffectiveScale()) or panelScale
        width = math.max(width, ((ns.Plain(bag:GetWidth()) or 0) * bagScale) / panelScale + pad * 2 + 22)
        height = math.max(height, ((ns.Plain(bag:GetHeight()) or 0) * bagScale) / panelScale + pad * 2)
    end
    panel:SetSize(width, height)
    if Fly.clip then Fly.clip:SetSize(math.max(0.01, (Fly.slide or 0) * width), height) end
    panelLeft = ns.Plain(panel:GetLeft()) or panelLeft
    panelBottom = ns.Plain(panel:GetBottom()) or panelBottom
    left, bottom = FlyBounds()
    if left then
        _, _, _, x, y = holder:GetPoint(1)
        x, y = ns.Plain(x), ns.Plain(y)
        wantL = panelLeft * panelScale + pad * panelScale
        wantB = panelBottom * panelScale + pad * panelScale
        holder:ClearAllPoints()
        holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", (x or 0) + (wantL - left) / holderScale, (y or 0) + (wantB - bottom) / holderScale)
    end
    FitBagButton(true)
    PlaceBagCorner(panel, panelScale)
    Fly.placed = true
    Fly.placedOpen = true
    Fly.placedBag = BagWanted()
    Fly.placedLeft = ns.Plain(panel:GetLeft())
    Fly.placedBottom = ns.Plain(panel:GetBottom())
    Fly.placedSig = FlyPlaceSig()
    Fly.placing = nil
    PaintFlyShadow()
    RaiseFlyContent()
end

-- Polestar's heads-up card sits on the guide. Docked, that guide is on the right, so the
-- card lands there. Center keeps it as its own window in the middle, in the tracker's look.
-- Polestar's setting leaves Where it shows to Polestar.
local noticeHold = false
local noticePlacing = false
local noticeHooked = false
local noticeReserved = false

local function NoticeCard()
    local card = _G.PolestarClassToast
    if card and card.SetPoint then return card end
end

local function NoticeCentered()
    return adapter and adapter.docked and API.GetSetting(ns.name, "noticePlace") ~= "polestar"
end

local function NoticeFree()
    return NoticeCentered() and API.GetSetting(ns.name, "noticeFree") == true
end

local function NoticeScale()
    local n = tonumber(API.GetSetting(ns.name, "noticeScale")) or 1
    if n < 0.5 then n = 0.5 end
    if n > 2 then n = 2 end
    return n
end

local function NoticeSaved()
    local pos = Char().noticePos
    if type(pos) ~= "table" then return nil end
    local x, y = tonumber(pos.x), tonumber(pos.y)
    if type(x) ~= "number" or type(y) ~= "number" then return nil end
    return x, y
end

local function ApplyNoticeScale(card)
    local want = NoticeScale()
    local now = ns.Plain(card:GetScale()) or 1
    if card.dpNoticeScale and math.abs(now - card.dpNoticeScale) < 0.001 then
        card.dpNoticeBase = now / card.dpNoticeScale
    else
        card.dpNoticeBase = now
    end
    local base = card.dpNoticeBase or 1
    if base <= 0 then base = 1 end
    card:SetScale(base * want)
    card.dpNoticeScale = base * want
end

local function RestoreNoticeScale(card)
    if not card then return end
    if type(card.dpNoticeBase) == "number" and card.dpNoticeBase > 0 then card:SetScale(card.dpNoticeBase) end
    card.dpNoticeBase, card.dpNoticeScale = nil, nil
end

local function ClampNotice(card, x, y)
    local ui = ns.Plain(UIParent:GetEffectiveScale())
    local cs = ns.Plain(card:GetEffectiveScale())
    local w, h = ns.Plain(card:GetWidth()), ns.Plain(card:GetHeight())
    local sw, sh = ns.Plain(UIParent:GetWidth()), ns.Plain(UIParent:GetHeight())
    if type(ui) ~= "number" or ui <= 0 or type(cs) ~= "number" then return x, y end
    if type(w) ~= "number" or type(h) ~= "number" or type(sw) ~= "number" or type(sh) ~= "number" then return x, y end
    w, h = w * cs / ui, h * cs / ui
    local maxX = math.max(0, (sw - w) / 2)
    local maxY = math.max(0, (sh - h) / 2)
    if x < -maxX then x = -maxX end
    if x > maxX then x = maxX end
    if y < -maxY then y = -maxY end
    if y > maxY then y = maxY end
    return x, y
end

local function SaveNoticePos(card)
    local ui = ns.Plain(UIParent:GetEffectiveScale())
    local cs = ns.Plain(card:GetEffectiveScale())
    local cx, cy = card:GetCenter()
    local ux, uy = UIParent:GetCenter()
    cx, cy, ux, uy = ns.Plain(cx), ns.Plain(cy), ns.Plain(ux), ns.Plain(uy)
    if type(ui) ~= "number" or ui <= 0 or type(cs) ~= "number" then return end
    if type(cx) ~= "number" or type(cy) ~= "number" or type(ux) ~= "number" or type(uy) ~= "number" then return end
    local x, y = ClampNotice(card, cx * cs / ui - ux, cy * cs / ui - uy)
    Char().noticePos = { x = x, y = y }
end

local function HidePolestarGround(card, hide)
    local skin = card.psSkin
    if type(skin) == "table" and skin.bg and skin.bg.SetShown then skin.bg:SetShown(not hide) end
    local border = card.psBorder
    if type(border) == "table" then
        for i = 1, 4 do
            if border[i] and border[i].SetShown then border[i]:SetShown(not hide) end
        end
    end
    if card.psShadow and card.psShadow.SetShown then card.psShadow:SetShown(not hide) end
end

local function SkinNoticeButtons(card, on)
    for _, key in ipairs({ "Close", "Later", "Act", "More", "Off", "Extra" }) do
        local btn = card[key]
        if btn then
            if on then pcall(API.Skin, btn, { borderPx = 2, noBevel = true, shadowAlpha = 0.15 }) end
            if btn.GetChildren then
                for _, child in ipairs({ btn:GetChildren() }) do
                    if child.bg then child:SetShown(on) end
                end
            end
        end
    end
end

local function SkinNotice(card, on)
    if not card then return end
    local sig = on and ((ns.TextSig and ns.TextSig() or "") .. (NoticeCentered() and "c" or "p") .. (Setting("box") == true and "b" or "")) or "off"
    if card.dpSkin == sig then return end
    card.dpSkin = sig
    local boxed = on and (NoticeCentered() or Setting("box") == true)
    HidePolestarGround(card, on)
    if boxed then
        pcall(API.Skin, card, { look = "Quests", panel = true })
    end
    if card.GetChildren then
        for _, child in ipairs({ card:GetChildren() }) do
            if child.bg then child:SetShown(boxed) end
        end
    end
    SkinNoticeButtons(card, on)
    if on and ns.TextLook then
        local file, body, title, flags, shadow = ns.TextLook()
        local function paint(fs, size)
            if not (fs and fs.SetFont and file and size) then return end
            fs:SetFont(file, size, flags or "")
            if fs.SetShadowOffset then fs:SetShadowOffset(shadow or 0, -(shadow or 0)) end
        end
        paint(card.Title, title)
        paint(card.Head, body)
        paint(card.Giver, body)
        paint(card.Route, body)
        paint(card.SpellMore, body)
    end
    if not on then
        local theme = _G.Polestar and _G.Polestar.Theme
        if theme and theme.Repaint then pcall(theme.Repaint, card) end
    end
end

local function RestoreNotice()
    noticeHold = false
    local card = NoticeCard()
    if not card then return end
    RestoreNoticeScale(card)
    SkinNotice(card, false)
    local toast = _G.Polestar and _G.Polestar.UI and _G.Polestar.UI.ClassToast
    if toast and toast.current and type(toast.Place) == "function" then pcall(toast.Place, false) end
end

local function StopNoticeDrag()
    if not Fly.noticeDrag then return end
    Fly.noticeDrag = nil
    if Fly.noticeDragger then Fly.noticeDragger:Hide() end
    local card = NoticeCard()
    if card and NoticeFree() then SaveNoticePos(card) end
    if PlaceNotice then PlaceNotice() end
end

local function StartNoticeDrag()
    local card = NoticeCard()
    if not (NoticeFree() and card and card:IsShown()) then return end
    local ui = ns.Plain(UIParent:GetEffectiveScale())
    local cs = ns.Plain(card:GetEffectiveScale())
    local cx, cy = card:GetCenter()
    cx, cy = ns.Plain(cx), ns.Plain(cy)
    local mx, my = GetCursorPosition()
    if type(ui) ~= "number" or ui <= 0 or type(cs) ~= "number" then return end
    if type(cx) ~= "number" or type(cy) ~= "number" or type(mx) ~= "number" or type(my) ~= "number" then return end
    Fly.noticeDrag = true
    Fly.noticeDX = mx / ui - cx * cs / ui
    Fly.noticeDY = my / ui - cy * cs / ui
    if not Fly.noticeDragger then
        local dragger = CreateFrame("Frame")
        Fly.noticeDragger = dragger
        dragger:SetScript("OnUpdate", function()
            local held = NoticeCard()
            if not Fly.noticeDrag or not held then return end
            local scale = ns.Plain(UIParent:GetEffectiveScale())
            local x, y = GetCursorPosition()
            local ux, uy = UIParent:GetCenter()
            ux, uy = ns.Plain(ux), ns.Plain(uy)
            if type(scale) ~= "number" or scale <= 0 or type(x) ~= "number" or type(y) ~= "number" then return end
            if type(ux) ~= "number" or type(uy) ~= "number" then return end
            x = x / scale - (Fly.noticeDX or 0) - ux
            y = y / scale - (Fly.noticeDY or 0) - uy
            x, y = ClampNotice(held, x, y)
            noticePlacing = true
            held:ClearAllPoints()
            held:SetPoint("CENTER", UIParent, "CENTER", x, y)
            noticePlacing = false
        end)
    end
    Fly.noticeDragger:Show()
end

local function ArmNoticeDrag(card)
    if not card or card.dpNoticeDrag then return end
    card.dpNoticeDrag = true
    card.dpDragStart = card:GetScript("OnDragStart")
    card.dpDragStop = card:GetScript("OnDragStop")
    card:SetMovable(true)
    card:RegisterForDrag("LeftButton")
    card:SetScript("OnDragStart", function(...)
        if NoticeFree() then StartNoticeDrag(); return end
        if card.dpDragStart then card.dpDragStart(...) end
    end)
    card:SetScript("OnDragStop", function(...)
        if Fly.noticeDrag or NoticeFree() then StopNoticeDrag(); return end
        if card.dpDragStop then card.dpDragStop(...) end
    end)
end

PlaceNotice = function()
    if noticePlacing or Fly.noticeDrag then return end
    local card = NoticeCard()
    if not (adapter and adapter.docked) then
        if noticeHold then RestoreNotice() end
        return
    end
    if not card then return end
    SkinNotice(card, true)
    ArmNoticeDrag(card)
    if not NoticeCentered() or not card:IsShown() then
        if noticeHold then RestoreNoticeScale(card) end
        noticeHold = false
        return
    end
    noticeHold = true
    noticePlacing = true
    ApplyNoticeScale(card)
    card:SetClampedToScreen(true)
    card:SetFrameStrata("HIGH")
    card:ClearAllPoints()
    local x, y = 0, 0
    if NoticeFree() then
        local sx, sy = NoticeSaved()
        if sx then x, y = sx, sy end
    end
    x, y = ClampNotice(card, x, y)
    card:SetPoint("CENTER", UIParent, "CENTER", x, y)
    noticePlacing = false
end

function ns.ResetNotice()
    Char().noticePos = nil
    if PlaceNotice then PlaceNotice() end
end

local hintCard

local HINT_ON = "Turn on Dock to window in Polestar. The fold tab then holds targeting and the action buttons. Move the target flyout lets you drag the box or that tab."
local HINT_OFF = "Turn Target flyout off. Polestar places targeting and the action buttons, and Daylight does not move or skin them."

local function PaintHintText(card)
    local file, body, title, flags, shadow = ns.TextLook()
    if not (file and card) then return end
    local ink = DUI.Style and DUI.Style.INK
    local function paint(fs, size, color)
        if not (fs and fs.SetFont) then return end
        fs:SetFont(file, size, flags or "")
        if fs.SetShadowOffset then fs:SetShadowOffset(shadow or 0, -(shadow or 0)) end
        if color and fs.SetTextColor then fs:SetTextColor(color[1], color[2], color[3]) end
    end
    paint(card.brand, title or 13, ink and ink.TITLE)
    paint(card.plugin, body or 11, ink and ink.LABEL)
    paint(card.onTitle, title or 12, ink and ink.TITLE)
    paint(card.offTitle, title or 12, ink and ink.TITLE)
    paint(card.onBody, body or 12, ink and ink.TEXT)
    paint(card.offBody, body or 12, ink and ink.TEXT)
    paint(card.close.label, body or 12, ink and ink.TEXT)
end

local function PaintHintBack(card)
    if not card.back then
        card.back = card:CreateTexture(nil, "BACKGROUND")
        card.back:SetAllPoints()
    end
    local style = DUI.Style
    local color = style and style.BackColor and style.BackColor("Quests") or { 0.05, 0.05, 0.06 }
    local alpha = style and style.BackAlpha and style.BackAlpha("Quests") or 0.92
    if type(alpha) ~= "number" or alpha < 0.85 then alpha = 0.92 end
    card.back:SetColorTexture(color[1], color[2], color[3], alpha)
    card.back:Show()
    pcall(API.Skin, card, { look = "Quests", panel = true, bgAlpha = alpha })
end

local function HintLine(card, size)
    local fs = Text(card, size, "LEFT")
    fs:SetPoint("RIGHT", card, "RIGHT", -12, 0)
    fs:SetJustifyV("TOP")
    if fs.SetWordWrap then fs:SetWordWrap(true) end
    return fs
end

local function HintFrame()
    if hintCard then return hintCard end
    local card = CreateFrame("Frame", "DaylightPolestarFlyoutHint", UIParent)
    card:SetSize(360, 220)
    card:SetFrameStrata("FULLSCREEN_DIALOG")
    card:SetClampedToScreen(true)
    card:EnableMouse(true)
    card:Hide()
    PaintHintBack(card)

    card.brand = Text(card, 13, "LEFT")
    card.brand:SetPoint("TOPLEFT", 12, -12)
    card.brand:SetPoint("RIGHT", card, "RIGHT", -12, 0)
    card.brand:SetText("Daylight Polestar")

    card.plugin = Text(card, 11, "LEFT")
    card.plugin:SetPoint("TOPLEFT", card.brand, "BOTTOMLEFT", 0, -2)
    card.plugin:SetPoint("RIGHT", card, "RIGHT", -12, 0)
    card.plugin:SetText("DaylightUI Plugin")

    card.onTitle = HintLine(card, 12)
    card.onTitle:SetPoint("TOPLEFT", card.plugin, "BOTTOMLEFT", 0, -12)
    card.onTitle:SetText("Target flyout on")

    card.onBody = HintLine(card, 12)
    card.onBody:SetPoint("TOPLEFT", card.onTitle, "BOTTOMLEFT", 0, -4)
    card.onBody:SetText(HINT_ON)

    card.offTitle = HintLine(card, 12)
    card.offTitle:SetPoint("TOPLEFT", card.onBody, "BOTTOMLEFT", 0, -10)
    card.offTitle:SetText("Target flyout off")

    card.offBody = HintLine(card, 12)
    card.offBody:SetPoint("TOPLEFT", card.offTitle, "BOTTOMLEFT", 0, -4)
    card.offBody:SetText(HINT_OFF)

    local close = CreateFrame("Button", nil, card)
    close:SetSize(72, 22)
    close:SetPoint("BOTTOMRIGHT", -12, 10)
    close:RegisterForClicks("LeftButtonUp")
    close.label = Text(close, 12, "CENTER")
    close.label:SetPoint("CENTER")
    close.label:SetText("Close")
    pcall(API.Skin, close, { borderPx = 2, noBevel = true })
    close:SetScript("OnClick", function() card:Hide() end)
    card.close = close
    hintCard = card
    return card
end

function ns.ShowFlyoutHint()
    local card = HintFrame()
    PaintHintText(card)
    card.onBody:SetText(HINT_ON)
    card.offBody:SetText(HINT_OFF)
    local onH = card.onBody:GetStringHeight() or 36
    local offH = card.offBody:GetStringHeight() or 36
    card:SetHeight(math.max(200, 118 + onH + offH + 36))
    PaintHintBack(card)
    card:ClearAllPoints()
    card:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    card:Show()
end

local function WatchNotice()
    local toast = _G.Polestar and _G.Polestar.UI and _G.Polestar.UI.ClassToast
    if toast and not noticeReserved and type(toast.Reserved) == "function" then
        noticeReserved = true
        local reserved = toast.Reserved
        toast.Reserved = function(...)
            if NoticeCentered() then return 0 end
            return reserved(...)
        end
    end
    local card = NoticeCard()
    if not card or noticeHooked or type(hooksecurefunc) ~= "function" then return end
    noticeHooked = true
    if toast and type(toast.Place) == "function" then
        hooksecurefunc(toast, "Place", function()
            PlaceNotice()
        end)
    end
    hooksecurefunc(card, "SetPoint", function()
        if noticeHold and not noticePlacing then PlaceNotice() end
    end)
    local theme = _G.Polestar and _G.Polestar.Theme
    if theme and type(theme.Repaint) == "function" then
        hooksecurefunc(theme, "Repaint", function(frame)
            if frame == card and adapter and adapter.docked then
                card.dpSkin = nil
                SkinNotice(card, true)
            end
        end)
    end
end

-- Daylight SPF places its own journey and reads Gap between boxes. With that addon off,
-- Shortest Path Forever's column sits under Blizzard's hidden tracker, so the gap stays
-- where that tracker ends. Put the column under the visible stack and use the same gap.
local journeyPlacing = false
local journeyHooked = false

local function ScreenBottom(frame)
    if not (frame and frame.IsShown and frame:IsShown() and frame.GetBottom and frame:GetBottom()) then return end
    return frame:GetBottom() * (frame:GetEffectiveScale() or 1)
end

local function ScreenLeft(frame)
    if not (frame and frame.GetLeft and frame:GetLeft()) then return end
    return frame:GetLeft() * (frame:GetEffectiveScale() or 1)
end

local function StackEdge(tracker)
    local edge, bottom
    if tracker and ns.ShowQuests and ns.ShowQuests() then
        edge = tracker.box and tracker.box:IsShown() and tracker.box or tracker.view
        bottom = ScreenBottom(edge)
    end
    if view and view:IsShown() then
        local guide = box and box:IsShown() and box or view
        local guideBottom = ScreenBottom(guide)
        if guideBottom and (not bottom or guideBottom < bottom) then
            edge, bottom = guide, guideBottom
        end
    end
    return edge
end

PlaceSpfJourney = function(tracker)
    if journeyPlacing or Stack() then return end
    if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("DaylightSPF") then return end
    local host = _G.ForeverTrackerCompanion
    local section = _G.ShortestPathForeverObjectiveTracker
    if not (host and host.IsShown and host:IsShown() and section and section.IsShown and section:IsShown()) then return end
    if not journeyHooked and type(hooksecurefunc) == "function" then
        journeyHooked = true
        hooksecurefunc(host, "SetPoint", function()
            if journeyPlacing or refreshing then return end
            local _, quests = Quests()
            PlaceSpfJourney(quests)
        end)
    end
    if InCombatLockdown() then pending = true; return end
    local edge = StackEdge(tracker)
    local align = edge
    if tracker and ns.ShowQuests and ns.ShowQuests() then
        align = tracker.box and tracker.box:IsShown() and tracker.box or tracker.view or edge
    end
    if not (edge and align and align.GetBottom and align:GetBottom() and align:GetLeft()) then return end
    local hostScale = host:GetEffectiveScale() or 1
    local alignScale = align:GetEffectiveScale() or 1
    if hostScale <= 0 then return end
    local gap = ns.BoxGap and ns.BoxGap() or 0
    local edgeBottom = ScreenBottom(edge) or ScreenBottom(align)
    local alignBottom = ScreenBottom(align)
    local extra = 0
    if edgeBottom and alignBottom and edgeBottom < alignBottom then
        extra = (alignBottom - edgeBottom) / hostScale
    end
    local y = -gap * alignScale / hostScale - extra
    local face = section:GetLeft() and section or host
    local point, rel, relPoint, _, oldY = host:GetPoint(1)
    local alignLeft, faceLeft = ScreenLeft(align), ScreenLeft(face)
    if point == "TOPLEFT" and rel == align and relPoint == "BOTTOMLEFT" and math.abs((oldY or 0) - y) < 0.1 and alignLeft and faceLeft and math.abs(alignLeft - faceLeft) < 0.5 then
        return
    end
    journeyPlacing = true
    host:ClearAllPoints()
    host:SetPoint("TOPLEFT", align, "BOTTOMLEFT", 0, y)
    alignLeft, faceLeft = ScreenLeft(align), ScreenLeft(face)
    if alignLeft and faceLeft then
        local dx = (alignLeft - faceLeft) / hostScale
        if math.abs(dx) > 0.05 then
            host:ClearAllPoints()
            host:SetPoint("TOPLEFT", align, "BOTTOMLEFT", dx, y)
        end
    end
    journeyPlacing = false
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
    RestoreNotice()
    if hintCard then hintCard:Hide() end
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
    RestoreNotice()
    if parts and tracker then Report(parts, tracker, 0, animate) end
end

function ns.ResetFlyout()
    Char().flyoutPos = nil
    if PaintFly then PaintFly() end
    if PlaceButtons and not InCombatLockdown() then PlaceButtons() end
    if InCombatLockdown() then pending = true end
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
        if adapter and adapter.SyncFoldPause then adapter:SyncFoldPause() end
        local room = open and Room(stack, tracker, headerH) or 0
        local mode = (ns.CurrentOnly and ns.CurrentOnly() and "1" or "0") .. "|" .. ((ns.AutoHeight and ns.AutoHeight()) and "a" or string.format("%.0f", Cap()))
        local bar = ProgressBar()
        local accent = (ns.MatchAccent and ns.MatchAccent()) and "1" or "0"
        local gap = ns.BoxGap and ns.BoxGap() or 0
        ns.flyButtons = (FlyoutHostsButtons() and FlyContentReady()) or nil
        local turnin = (ns.AutoTurninButton and ns.AutoTurninButton()) and "1" or "0"
        local sig = string.format("%.0f|%s|%s|%s|%s|%s|%s|%s|%.0f|%s|%s|%s", width, open and "1" or "0", Title(), ns.TextSig and ns.TextSig() or "", mode, ns.SpfJourneyShown and ns.SpfJourneyShown() and "1" or "0", bar, accent, gap, Below() and "b" or "a", ns.flyButtons and "f" or "0", turnin)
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
        WatchNotice()
        PlaceNotice()
        Report(parts, tracker, headerH + (open and bodyH or 0), animate)
        PlaceSpfJourney(tracker)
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

local itemWatch = CreateFrame("Frame")
itemWatch:RegisterEvent("BAG_UPDATE_DELAYED")
itemWatch:RegisterEvent("GET_ITEM_INFO_RECEIVED")
itemWatch:SetScript("OnEvent", function(_, event)
    if event == "BAG_UPDATE_DELAYED" then bagDirty = true end
    PaintMissingQuestItems()
end)
