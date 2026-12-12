-- 상황 비서 창
--   창 위: 제목, 화면 탭 줄([지금 할 일](0.2.0) [숨은 퀘스트](0.3.0) [장비]), 닫기. 마지막으로 본 화면은 db.ui.view(없으면 지금 할 일).
--   화면은 UI.views[이름] = { Build = fn(창) → 패널, Refresh = fn(패널) }로 UI/Gear.lua 등이 넣습니다.
--   모양은 코어 Skin(KQuestGuide Skin.lua 값). 이름 없는 프레임만 씁니다(전역 프레임 없음).
--   전투 중에는 창을 새로 열지 않고, 열린 창의 갱신도 전투가 끝난 뒤로 미룹니다.
-- (0.8.0) 통합 메인 창(코어 0.4.1+, 2단계): 화면 3개를 메인 창 페이지로 등록합니다(research/main_ui/02 매핑).
--   지금 할 일 = 홈 › 지금 할 일, 숨은 퀘스트 = 모험 › 숨은 퀘스트, 장비 = 아이템 › 업그레이드.
--   이 창을 보이는 페이지에 붙여(AC.DockWindow) 씁니다. 페이지는 secure = true(전투 중엔 코어가 전투 뒤에 엶).
--   예전 창 스위치(설정 › 화면)가 켜져 있으면 예전처럼 독립 창.
local _, ns = ...
if not ns.AC then return end
local Safe = ns.Safe

local UI = {}
ns.UI = UI

local W, H = 600, 420
UI.W, UI.H = W, H
UI.TOP = -56 -- 화면 패널이 시작하는 높이(제목 34 + 탭 줄 22)
UI.TABS = { { "now", "지금 할 일" }, { "hidden", "숨은 퀘스트" }, { "gear", "장비" } } -- (0.2.0) [지금 할 일], (0.3.0) [숨은 퀘스트]
UI.views = {}
-- (0.8.0) 화면 → 메인 창 메뉴·페이지
UI.PAGES = {
  now = { cat = "home", id = "now", title = "지금 할 일", order = 20 },
  hidden = { cat = "adventure", id = "hidden", title = "숨은 퀘스트", order = 50 },
  gear = { cat = "item", id = "upgrade", title = "업그레이드", order = 20, part = "target", partTitle = "칸별 목표", partOrder = 10 },
}
-- (0.8.1) 장비는 아이템 › 업그레이드 페이지의 작은 탭 [칸별 목표] (코어 0.4.2 RegisterPagePart, 승인 A2).
--   성장 비서 [레벨 순]·길잡이 [퀘스트 보상]과 한 페이지. 코어가 0.4.1이면 예전처럼 업그레이드 페이지 하나
local function HasParts() return type(ns.AC.RegisterPagePart) == "function" end
-- (0.9.0) 코어 공통 페이지 틀(0.5.0+, Get("Kit"))이 있으면 카드 페이지로 새로 그리는 화면(이 창을 붙이지 않음, AGENTS.md 0-0절)
UI.NATIVE = { now = true, hidden = true, gear = true } -- (0.9.2) now
function UI.Kit()
  if type(ns.AC.Get) ~= "function" then return nil end
  local ok, k = pcall(ns.AC.Get, "Kit")
  return ok and type(k) == "table" and k or nil
end

local function SamePage(pg, cat, id, part)
  return pg ~= nil and cat == pg.cat and id == pg.id and (not (pg.part and HasParts()) or part == pg.part)
end

local frame, current
local NativeShown -- (0.9.0) 아래 UI.IsShown 앞에서 채움

local function Skin() return ns.Service("Skin") end
UI.Skin = Skin

local function Color(fs, c)
  if fs and c then fs:SetTextColor(c[1], c[2], c[3]) end
end
UI.Color = Color

function UI.NewText(parent, bold, size, color)
  local S = Skin()
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  if S then
    S.SetFont(fs, bold, size, "")
    Color(fs, color or S.INK.text)
  end
  fs:SetJustifyH("LEFT")
  return fs
end

function UI.NewButton(parent, text, w, h)
  local S = Skin()
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w or 70, h or 18)
  b:SetText(text or "")
  if S then S.FlatButton(b) end
  return b
end

-- 아이템 툴팁 (번호만으로)
function UI.ItemTip(owner, id)
  if not (id and GameTooltip) then return end
  pcall(function()
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. tostring(id))
    GameTooltip:Show()
  end)
end
function UI.HideTip() if GameTooltip then pcall(GameTooltip.Hide, GameTooltip) end end

-- (0.3.0) 줄 툴팁 끝에 이유·누르면 열 곳을 덧붙임. 아이템 줄이면 아이템 툴팁 아래에, 아니면 글만
function UI.LineTip(owner, itemID, lines, go)
  local GT = rawget(_G, "GameTooltip")
  if not GT then return end
  pcall(function()
    if itemID then
      UI.ItemTip(owner, itemID)
    else
      GT:SetOwner(owner, "ANCHOR_RIGHT")
    end
    local first = not itemID
    for i = 1, 6 do
      local t = type(lines) == "table" and lines[i] or nil
      if type(t) == "string" and t ~= "" then
        if first then GT:SetText(t, 1, 1, 1) first = false else GT:AddLine(t, 0.8, 0.8, 0.8, true) end
      end
    end
    if type(go) == "table" and type(go.label) == "string" then
      if first then GT:SetText("누르면: " .. go.label, 0.5, 0.8, 1) else GT:AddLine("누르면: " .. go.label, 0.5, 0.8, 1) end
    end
    GT:Show()
  end)
end

-- (0.3.0) 줄을 누르면 그 창을 엶. 안내는 시작하지 않습니다.
--   go = { view = 상황 비서 화면 } | { kqg = "/kqg 하위 명령", frame = "열려 있으면 부르지 않을 KQG 창 이름" } | { slash = SlashCmdList 키, msg }
--   다른 애드온 창은 전투가 끝난 뒤에 엽니다(전투 중 여러 줄을 누르면 마지막 것만). 명령 오류는 /상황 상태의 오류 수에 셈.
--   결과: true(열었거나 미룸) / false, 이유
local function RunSlash(key, msg)
  local list = rawget(_G, "SlashCmdList")
  local fn = type(list) == "table" and list[key] or nil
  if type(fn) ~= "function" then return false end
  local ok, err = pcall(fn, msg or "")
  if not ok then
    ns.errors = (ns.errors or 0) + 1
    ns.lastError = "창 열기 " .. tostring(key) .. ": " .. tostring(err)
  end
  return ok
end
function UI.Go(go)
  if type(go) ~= "table" then return false, "none" end
  if go.view then return UI.Open(go.view) end
  local key, msg = go.slash, go.msg
  if go.kqg then key, msg = "KQG", go.kqg end
  local list = rawget(_G, "SlashCmdList")
  if not (key and type(list) == "table" and type(list[key]) == "function") then
    ns.Print((go.kqg and "퀘스트 길잡이" or "그 애드온") .. "가 켜져 있지 않아 열 수 없습니다.")
    return false, "missing"
  end
  local f = go.frame and rawget(_G, go.frame)
  if type(f) == "table" and f.IsShown and f:IsShown() then return true, "open" end
  ns.AfterCombat("창 열기", function()
    local f2 = go.frame and rawget(_G, go.frame)
    if type(f2) == "table" and f2.IsShown and f2:IsShown() then return end
    RunSlash(key, msg)
  end)
  return true, "run"
end

local function Build()
  local S = Skin()
  local f = CreateFrame("Frame", nil, UIParent)
  f:SetSize(W, H)
  -- (시각 QA 2026-12-11) MEDIUM이면 유닛 프레임·행동 단추·버프 아이콘이 창 위에 그려져서 HIGH + 맨 앞으로
  f:SetFrameStrata("HIGH")
  pcall(f.SetToplevel, f, true)
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    if ns.db and type(ns.db.ui) == "table" then ns.db.ui.pos = { p, rp, x, y } end
  end)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  f.bg = bg
  if S then
    if S.T then S.Solid(bg, S.T.bg0, 0.97) else S.Solid(bg, S.BG, 0.95) S.TopLine(f) end
  end

  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -12)
  f.title:SetText("상황 비서")
  if S then S.Title(f.title, 15) end

  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetSize(22, 22)
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
  if S then S.FlatButton(close, "×") end
  close:SetScript("OnClick", function() f:Hide() end)
  f.close = close

  f.tabs = {}
  for i, t in ipairs(UI.TABS) do
    local b = UI.NewButton(f, t[2], 84, 18) -- (0.3.0) 72 → 84: "숨은 퀘스트"가 들어가게
    b:SetPoint("TOPLEFT", f, "TOPLEFT", 12 + (i - 1) * 88, -34)
    b.tab = t[1]
    b:SetScript("OnClick", function(self) Safe("탭 바꾸기", UI.Open, self.tab) end)
    f.tabs[i] = b
  end

  f:SetScript("OnShow", function() Safe("창 갱신", UI.Refresh) end)
  f:SetScript("OnHide", function() UI.HideTip() end)

  f:Hide()
  f.embedded = true -- 아래 Dock(nil)이 독립 창 자리로 놓도록
  return f
end

-- (0.8.0) 메인 창 안에 붙이기 / 독립 창으로 되돌리기 ------------------------------------
local function Chrome(f)
  local out = { f.bg, f.title, f.close }
  for _, b in ipairs(f.tabs) do out[#out + 1] = b end
  return out
end

local function Dock(page)
  local f = frame
  if page then
    if f.host == page and f.embedded then return end
    ns.AC.DockWindow(f, page, -UI.TOP, Chrome(f)) -- 화면 패널(UI.TOP)이 페이지 맨 위에 오도록
  else
    if not f.embedded then return end
    if type(ns.AC.DockWindow) == "function" then ns.AC.DockWindow(f, nil, 0, Chrome(f)) end
    f:SetParent(UIParent)
    f:ClearAllPoints()
    f:SetSize(W, H)
    pcall(f.SetFrameStrata, f, "HIGH")
    f:EnableMouse(true)
    for _, r in ipairs(Chrome(f)) do r:Show() end
    local p = ns.db and type(ns.db.ui) == "table" and ns.db.ui.pos
    if type(p) == "table" and p[1] then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 40) end
  end
  f.embedded, f.host = page ~= nil, page
end

-- 메인 창 안에 띄울지: 코어가 0.4.1 이상이고 예전 창 스위치가 꺼져 있을 때
local function Embedded()
  local AC = ns.AC
  return type(AC.UsesMainWindow) == "function" and type(AC.MainState) == "function"
    and type(AC.DockWindow) == "function" and AC.UsesMainWindow() == true
end
UI.Embedded = Embedded
local syncing = false

-- 화면 패널 바꾸기(창은 건드리지 않음)
local function SetView(name, save)
  local v = UI.views[name]
  if not v then return false end
  frame = frame or Build()
  if current and current ~= name and UI.views[current] and UI.views[current].panel then UI.views[current].panel:Hide() end
  v.panel = v.panel or v.Build(frame)
  current = name
  if save and ns.db and type(ns.db.ui) == "table" then ns.db.ui.view = name end
  v.panel:Show()
  return true
end

local function DefaultView()
  local name = ns.db and type(ns.db.ui) == "table" and ns.db.ui.view
  if not UI.views[name] then name = UI.views.now and "now" or "gear" end
  return name
end

-- 메인 창의 그 페이지로 (이미 보이면 다시 그리기만)
local function ShowInMain(name)
  local pg = UI.PAGES[name]
  local shown, cat, id, part = ns.AC.MainState()
  if shown and SamePage(pg, cat, id, part) and frame.embedded and frame:IsShown() then
    UI.Refresh()
    return
  end
  syncing = true
  pcall(ns.AC.OpenMain, pg.cat, pg.id, HasParts() and pg.part or nil)
  syncing = false
end

local function Standalone()
  if frame.embedded then
    frame:Hide()
    Dock(nil)
  end
end

function UI.Open(name)
  if not SetView(name, true) then return false end
  if Embedded() and UI.PAGES[name] then
    ShowInMain(name)
    return true
  end
  Standalone()
  if not frame:IsShown() then frame:Show() else UI.Refresh() end
  return true
end

function UI.Refresh()
  if not (frame and frame:IsShown()) then return end
  if not current then
    local name = ns.db and ns.db.ui and ns.db.ui.view
    if not UI.views[name] then name = UI.views.now and "now" or "gear" end
    local v = UI.views[name]
    if not v then return end
    v.panel = v.panel or v.Build(frame)
    current = name
    v.panel:Show()
  end
  local S = Skin()
  for _, b in ipairs(frame.tabs) do
    local fs = b.GetFontString and b:GetFontString()
    if fs and S then Color(fs, b.tab == current and S.INK.title or S.INK.off) end
  end
  local v = UI.views[current]
  if v and v.panel then v.Refresh(v.panel) end
end

-- 바깥에서 갱신을 부탁할 때(전투 중이면 끝난 뒤)
function UI.Queue()
  if UI.IsShown() then ns.AfterCombat("창 갱신", UI.Refresh) end
end

function UI.Toggle()
  if UI.IsShown() then
    if frame.embedded or NativeShown() then ns.AC.CloseMain() else frame:Hide() end
    return
  end
  if InCombatLockdown and InCombatLockdown() then
    ns.Print("전투 중이라 전투가 끝나면 창을 엽니다.")
  end
  ns.AfterCombat("창 열기", function()
    frame = frame or Build()
    if Embedded() then
      local name = current or DefaultView()
      if SetView(name) and UI.PAGES[name] then ShowInMain(name) end
      return
    end
    Standalone()
    if not frame:IsShown() then frame:Show() end
  end)
end

function UI.Hide() if frame then frame:Hide() end end

-- 보이는지: 독립 창이면 창, 메인 창 안이면 메인 창이 열려 있고 이 애드온 페이지가 보일 때
-- (0.9.0) 카드 페이지 화면(UI.NATIVE)은 이 창이 아니라 메인 창의 그 페이지가 보이는지
-- 카드 페이지가 보일 때 부름: 지금 화면으로 기억(/상황 = 기억한 화면)
function UI.NoteNative(name)
  if not UI.NATIVE[name] then return end
  current = name
  -- (0.9.2) 기본 화면(지금 할 일)을 처음 연 것만으로는 저장하지 않음(예전 창과 같은 규칙)
  if ns.db and type(ns.db.ui) == "table" and (name ~= "now" or ns.db.ui.view ~= nil) then ns.db.ui.view = name end
end
NativeShown = function()
  local pg = current and UI.NATIVE[current] and UI.Kit() and Embedded() and UI.PAGES[current]
  if not pg then return nil end
  local shown, cat, id, part = ns.AC.MainState()
  return shown and cat == pg.cat and id == pg.id and (not pg.part or part == pg.part) or false
end
function UI.IsShown()
  local nat = NativeShown()
  if nat ~= nil then return nat end
  if not (frame and frame:IsShown()) then return false end
  if not frame.embedded then return true end
  local shown, cat, id, part = ns.AC.MainState()
  local pg = current and UI.PAGES[current]
  return shown and SamePage(pg, cat, id, part)
end
function UI.Frame() return frame end

-- (0.8.0) 메인 창 페이지 등록. 화면(UI.views)은 UI/Now.lua 등이 나중에 넣지만, 페이지가 보일 때 찾으므로 괜찮음
if type(ns.AC.RegisterPage) == "function" then
  for _, name in ipairs({ "now", "hidden", "gear" }) do
    local def = UI.PAGES[name]
    if UI.NATIVE[name] and UI.Kit() and (not def.part or HasParts()) then def = nil end -- 카드 페이지(UI/Hidden.lua 등)가 등록
    if def then
      local usePart = def.part and HasParts()
      local reg = {
        title = usePart and def.partTitle or def.title,
        order = usePart and def.partOrder or def.order,
        pageTitle = def.title,
        pageOrder = def.order,
        module = ns.MODULE_ID,
        secure = true, -- 전투 중에는 열지 않음(예전 창과 같은 규칙)
        build = function() end, -- 빈 틀. 보일 때 이 창을 붙임
        onShow = function(pg)
          frame = frame or Build()
          Dock(pg.frame)
          if not syncing then SetView(name, true) end
          if frame:IsShown() then UI.Refresh() else frame:Show() end
        end,
        onHide = function()
          if frame and frame.embedded then frame:Hide() end
        end,
      }
      if usePart then
        ns.AC.RegisterPagePart(def.cat, def.id, def.part, reg)
      else
        ns.AC.RegisterPage(def.cat, def.id, reg)
      end
    end
  end
end
