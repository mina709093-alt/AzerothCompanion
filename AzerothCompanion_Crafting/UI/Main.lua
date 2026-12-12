-- 제작 비서 창 (1단계 기본형 → 고도화 5단계 탭 구조)
--   창 위: 제목, 탭 4개 [현황][레시피][계획][수급], 오른쪽 [전문기술 >](누를 때마다 다음 전문기술).
--   탭 화면 = home(UI/Home.lua) · recipes · plan · supply(계획 화면의 재료·동선·체크). 상세 화면(recipe·source·check)은
--   탭 안에서 줄을 눌러 열고, [← 뒤로](UI.Back)는 연 곳으로 돌아갑니다(뒤로 기록이 없으면 현황).
--   모양은 코어 Skin(KQuestGuide Skin.lua 값). 이름 없는 프레임만 씁니다(전역 프레임 없음).
-- (0.22.0) 통합 메인 창(코어 0.4.1+, 2단계): 탭 4개를 메인 창 [제작] 메뉴의 페이지 현황·레시피·계획·수급으로 등록합니다.
--   이 창(frame)을 그대로 보이는 페이지 안에 붙여(Dock) 화면 패널은 한 벌만 씁니다. 붙어 있을 때는 제목·닫기·탭 줄·바탕을
--   숨기고 [전문기술 >]만 메인 창 탭 줄 오른쪽에 둡니다. 예전 창 스위치(/비서 옛창 설정)가 켜져 있으면 예전처럼 독립 창.
local _, ns = ...
if not ns.AC then return end
local Safe = ns.Safe

local UI = {}
ns.UI = UI

local W, H = 420, 352 -- (고도화 5단계) 탭 줄 22px만큼 높임
UI.TOP = -56          -- 화면 패널이 시작하는 높이(제목 34 + 탭 줄 22)
local frame

local SOURCE_KO = { window = "전문기술 창" }
local function SourceText(s)
  if type(s) ~= "string" then return "" end
  if SOURCE_KO[s] then return SOURCE_KO[s] end
  if s:find("^core:") then return "캐릭터 기록" end
  return s
end
UI.SourceText = SourceText

local function Skin() return ns.Service("Skin") end

local function Color(fs, c)
  if fs and c then fs:SetTextColor(c[1], c[2], c[3]) end
end

local function NewText(parent, bold, size, color)
  local S = Skin()
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  if S then
    S.SetFont(fs, bold, size, "")
    Color(fs, color or S.INK.text)
  end
  fs:SetJustifyH("LEFT")
  return fs
end

-- 막대: bar = { track, fill }, 기본 너비 w
local function SetBar(bar, rank, max, w0)
  local w = bar.track:GetWidth()
  if not w or w <= 0 then w = w0 or 120 end
  local ratio = 0
  if type(rank) == "number" and type(max) == "number" and max > 0 then ratio = math.min(1, math.max(0, rank / max)) end
  bar.fill:SetWidth(math.max(1, w * ratio))
  bar.fill:SetShown(ratio > 0)
end
UI.SetBar = SetBar

-- 탭 ---------------------------------------------------------------------------------
UI.TABS = { { "home", "현황" }, { "recipes", "레시피" }, { "plan", "계획" }, { "supply", "수급" } }
-- 화면 → 탭 (상세 화면은 연 탭)
UI.TAB_OF = { home = "home", recipes = "recipes", recipe = "recipes", plan = "plan", supply = "supply",
  source = "supply", check = "supply" }

local function Build()
  local S = Skin()
  local f = CreateFrame("Frame", nil, UIParent)
  f:SetSize(W, H)
  f:SetFrameStrata("MEDIUM")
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
  f.title:SetText("제작 비서")
  if S then S.Title(f.title, 15) end

  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetSize(22, 22)
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
  if S then S.FlatButton(close, "×") end
  close:SetScript("OnClick", function() f:Hide() end)
  f.close = close

  -- 탭 줄
  f.tabs = {}
  for i, t in ipairs(UI.TABS) do
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(56, 18)
    b:SetPoint("TOPLEFT", f, "TOPLEFT", 12 + (i - 1) * 60, -34)
    b:SetText(t[2])
    if S then S.FlatButton(b) end
    b.tab = t[1]
    b:SetScript("OnClick", function(self) Safe("탭 바꾸기", UI.Tab, self.tab) end)
    f.tabs[i] = b
  end
  local pb = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  pb:SetSize(140, 18)
  pb:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -34)
  if S then S.FlatButton(pb) end
  pb:SetScript("OnClick", function() Safe("전문기술 바꾸기", UI.NextProf) end)
  f.profBtn = pb

  f:SetScript("OnShow", function() Safe("창 갱신", UI.Refresh) end)

  f:Hide()
  f.embedded = true -- 아래 Dock(nil)이 독립 창 자리로 놓도록
  return f
end

-- (0.22.0) 메인 창 안에 붙이기(page = 페이지 프레임) / 독립 창으로 되돌리기(page = nil). 코어 AC.DockWindow를 씀
local function Dock(page)
  local f = frame
  local embed = page ~= nil
  local chrome = { f.bg, f.title, f.close }
  for _, b in ipairs(f.tabs) do chrome[#chrome + 1] = b end
  if embed then
    if f.host == page and f.embedded then return end
    -- 화면 패널은 창 위에서 UI.TOP(-56)부터 시작하므로, 그만큼 위로 올려 페이지 맨 위에 맞춤
    ns.AC.DockWindow(f, page, -UI.TOP, chrome)
    f.profBtn:ClearAllPoints()
    f.profBtn:SetSize(140, 22)
    f.profBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -19) -- 메인 창 탭 줄 높이에 맞춤
  else
    if not f.embedded then return end
    if type(ns.AC.DockWindow) == "function" then ns.AC.DockWindow(f, nil, 0, chrome) end
    f:SetParent(UIParent)
    f:ClearAllPoints()
    f:SetSize(W, H)
    pcall(f.SetFrameStrata, f, "MEDIUM")
    f:EnableMouse(true)
    for _, r in ipairs(chrome) do r:Show() end
    local p = ns.db and type(ns.db.ui) == "table" and ns.db.ui.pos
    if type(p) == "table" and p[1] then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 60) end
    f.profBtn:ClearAllPoints()
    f.profBtn:SetSize(140, 18)
    f.profBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -34)
  end
  f.embedded, f.host = embed, page
end

-- 메인 창 안에 띄울지: 코어가 0.4.1 이상이고 예전 창 스위치가 꺼져 있을 때
local function Embedded()
  local AC = ns.AC
  return type(AC.UsesMainWindow) == "function" and type(AC.MainState) == "function"
    and type(AC.RegisterPage) == "function" and AC.UsesMainWindow() == true
end
UI.Embedded = Embedded
local syncing = false -- 이 파일이 메인 창 탭을 맞추는 중(페이지 onShow가 다시 탭을 열지 않게)

-- 다른 화면(views) ------------------------------------------------------------------
-- UI/Home.lua 등이 UI.views[이름] = { Build = fn(창) → 패널, Refresh = fn(패널, 인자), detail = 상세 화면인지 }를 넣습니다.
UI.views = {}
UI.W, UI.H = W, H
UI.NewText, UI.Color, UI.Skin = NewText, Color, Skin
local current, currentArg
local history = {}

-- 지금 고른 전문기술 (이 접속 동안만 기억, 처음엔 목록 첫 전문기술)
local function Profs()
  local out = {}
  for _, e in ipairs(ns.Scan and ns.Scan.List() or {}) do out[#out + 1] = e end
  return out
end
UI.Profs = Profs

function UI.Prof()
  local list = Profs()
  for _, e in ipairs(list) do if e.key == UI.prof then return UI.prof end end
  UI.prof = list[1] and list[1].key or nil
  return UI.prof
end

local function KeyOf(arg)
  if type(arg) == "table" then return arg.key end
  return arg
end

-- (0.23.0) 공통 틀 카드 페이지(UI/KitPages.lua)를 쓰는지: 틀이 있고 메인 창 안에 띄울 때
local function Native() return ns.KitPages ~= nil and ns.KitPages.Active() and Embedded() end
UI.Native = Native

local function Show(name, arg)
  if Native() then
    current, currentArg = name, arg
    ns.KitPages.Go(name, arg)
    return
  end
  local v = UI.views[name]
  frame = frame or Build()
  if current and UI.views[current] and UI.views[current].panel then UI.views[current].panel:Hide() end
  v.panel = v.panel or v.Build(frame)
  current, currentArg = name, arg
  local key = KeyOf(arg)
  if key ~= nil then UI.prof = key end
  v.panel:Show()
  if Embedded() then
    -- 메인 창 [제작] 메뉴의 그 탭으로 (이미 그 탭이 보이면 다시 그리기만)
    local tab = UI.TAB_OF[name] or "home"
    local shown, cat, id = ns.AC.MainState()
    if shown and cat == "craft" and id == tab and frame.embedded and frame:IsShown() then
      UI.Refresh()
    else
      syncing = true
      local ok = pcall(ns.AC.OpenMain, "craft", tab)
      syncing = false
      if not ok then return end
      UI.Refresh()
    end
    return
  end
  if frame.embedded then
    frame:Hide()
    Dock(nil)
  end
  if not frame:IsShown() then frame:Show() else UI.Refresh() end
end

-- 화면 열기. 상세 화면이면 지금 화면을 뒤로 기록에 넣고, 탭 화면이면 기록을 비웁니다
function UI.Open(name, arg)
  local v = UI.views[name]
  if not v then return false end
  if v.detail and current and (current ~= name or currentArg ~= arg) then
    history[#history + 1] = { current, currentArg }
  elseif not v.detail then
    history = {}
  end
  Show(name, arg)
  return true
end

-- 탭 누르기: 그 탭 화면을 지금 고른 전문기술로
function UI.Tab(name)
  if name == "home" then return UI.Open("home") end
  local key = UI.Prof()
  if key == nil then return UI.Open("home") end
  return UI.Open(name, key)
end

-- [← 뒤로]: 연 곳으로. 기록이 없으면 현황
function UI.Back()
  local last = table.remove(history)
  if last and UI.views[last[1]] then
    Show(last[1], last[2])
  else
    history = {}
    Show("home")
  end
end

-- [전문기술 >]: 다음 전문기술로 바꾸고, 지금 탭 화면을 그 전문기술로 다시 엶
function UI.NextProf()
  local list = Profs()
  if #list == 0 then return end
  local cur, idx = UI.Prof(), 1
  for i, e in ipairs(list) do if e.key == cur then idx = i end end
  UI.prof = list[(idx % #list) + 1].key
  UI.Tab(UI.TAB_OF[current or "home"] or "home")
end

function UI.Current() return current, currentArg end

local function ProfLabel()
  local key = UI.Prof()
  local e = key ~= nil and ns.Char().profs[key]
  local name = type(e) == "table" and e.name or "전문기술 없음"
  if #Profs() > 1 then name = name .. " >" end
  return name
end

local function RefreshTabs()
  local S = Skin()
  local tab = UI.TAB_OF[current or "home"]
  for _, b in ipairs(frame.tabs) do
    local fs = b.GetFontString and b:GetFontString()
    if fs and S then Color(fs, b.tab == tab and S.INK.title or S.INK.off) end
  end
  frame.profBtn:SetText(ProfLabel())
end

function UI.Refresh()
  if not (frame and frame:IsShown()) then return end
  if not current then
    -- 창을 처음 열면 현황
    local v = UI.views.home
    if not v then return end
    v.panel = v.panel or v.Build(frame)
    current, currentArg = "home", nil
    v.panel:Show()
  end
  RefreshTabs()
  local v = UI.views[current]
  if v and v.panel then v.Refresh(v.panel, currentArg) end
end

function UI.Toggle()
  if Native() then
    if UI.IsShown() then ns.AC.CloseMain() return end
    if current and UI.views[current] then Show(current, currentArg) else UI.Open("home") end
    return
  end
  frame = frame or Build()
  if Embedded() then
    if UI.IsShown() then ns.AC.CloseMain() return end
    if current and UI.views[current] then Show(current, currentArg) else UI.Open("home") end
    return
  end
  if frame.embedded then
    frame:Hide()
    Dock(nil)
  end
  if frame:IsShown() then frame:Hide() else frame:Show() end
end

-- 보이는지: 독립 창이면 창, 메인 창 안이면 메인 창이 열려 있고 [제작]의 탭 페이지가 보일 때
function UI.IsShown()
  if Native() then
    local shown, cat, id = ns.AC.MainState()
    return shown and cat == "craft" and UI.TAB_OF[id] == id or false -- [바로 가기] 탭은 아님
  end
  if not (frame and frame:IsShown()) then return false end
  if not frame.embedded then return true end
  local AC = ns.AC
  if type(AC.MainState) ~= "function" then return false end
  local shown, cat = AC.MainState()
  return shown and cat == "craft"
end
function UI.Frame() return frame end

-- (0.22.0) 메인 창 [제작] 페이지 등록: 현황·레시피·계획·수급 (바로 가기 탭은 코어가 따로 붙임)
-- (0.23.0) 공통 틀이 있으면 UI/KitPages.lua가 카드 페이지로 등록(이 창을 붙이지 않음)
local function KitReady()
  if type(ns.AC.Get) ~= "function" then return false end
  local ok, k = pcall(ns.AC.Get, "Kit")
  return ok and type(k) == "table"
end
if type(ns.AC.RegisterPage) == "function" and not KitReady() then
  for i, t in ipairs(UI.TABS) do
    ns.AC.RegisterPage("craft", t[1], {
      title = t[2],
      order = i * 10,
      module = ns.MODULE_ID,
      build = function() end, -- 페이지는 빈 틀. 보일 때 이 창을 붙임
      onShow = function(pg)
        frame = frame or Build()
        Dock(pg.frame)
        frame:Show()
        if not syncing then Safe("탭 바꾸기", UI.Tab, pg.id) end
      end,
      onHide = function()
        if frame and frame.embedded then frame:Hide() end
      end,
    })
  end
end

ns.listeners = ns.listeners or {}
ns.listeners[#ns.listeners + 1] = function() UI.Refresh() end
ns.onDisable[#ns.onDisable + 1] = function() if frame then frame:Hide() end end
