-- (0.2.0) 비서 창(허브): /비서 한 창에서 모든 상수팩 기능을 봅니다. 비서 미니맵 단추도 여기서 만듭니다.
--   왼쪽 = 메뉴(맨 위 "한눈에", 그다음 비서에 붙은 모듈 순서), 오른쪽 = 고른 모듈의 카드
--   카드: 이름·주축/옵션·버전·켬끔, 그 모듈의 /비서 상태 줄, [열기](모듈이 준 open)·[설정]·[켬/끔] 단추, 명령 안내
--   (0.2.1) 모듈이 준 단추 하나(action, 예: 길잡이 [안내 정지]/[안내 시작]). 보이는 단추만 차례로 놓음
--   각 애드온의 창·저장·명령은 그대로입니다. 허브는 그 창을 열어 주기만 합니다(2026-12-11 사용자 결정: 화면 먼저 하나로).
--   로드 때는 아무것도 만들지 않습니다. 창은 처음 열 때, 미니맵 단추는 접속(PLAYER_LOGIN) 때 만듭니다.
--   (0.3.0) C안 카드 대시보드: 창 껍데기 Skin.Window(금색 위 선·HIGH 층), 왼쪽 메뉴 bg2 + 선택 보라 막대,
--     한눈에 = 모듈 카드 격자(이름·상태 배지·종류·버전·첫 상태 줄·[열기]), 모듈 = 예전과 같은 상태 줄과 단추(열기는 금색 주 단추)
--   저장: AzerothCompanionDB.hub = { pos, last, minimapAngle, minimapHide, oldMinimap }
--   (0.4.0) /비서·미니맵 단추는 통합 메인 창(MainWindow.lua)을 엽니다. 이 창은 /비서 옛창, 또는 설정 › 화면의
--     "예전 비서 창으로 열기"를 켜면 예전처럼 열립니다(되돌리기 스위치). 창 자체는 바꾸지 않았습니다.
local _, ns = ...
local AC = ns.AC
local Safe = ns.Safe
local Print = ns.Print

local W, H = 680, 480
local NAV_W = 156
local NAV_H = 28
local TOP = 48
local PAD = 16
local MAX_LINES = 24        -- 카드에 보이는 상태 줄 수 (넘치면 "/비서 상태"로 전체)
local REFRESH = 2           -- 열려 있는 동안 상태 줄 새로 그리는 간격(초)
local OVERVIEW = "__overview"
-- (0.3.0) 한눈에 카드 격자: 2열, 카드 높이 96, 사이 8. 넘치면 휠로 넘김
local CARD_COLS, CARD_H, CARD_GAP = 2, 96, 8
local GRID_H = 3 * CARD_H + 2 * CARD_GAP  -- 카드 칸 높이(고정값으로 계산: 창을 그리기 전에도 같은 수)

local KIND_KO = { pillar = "주축", option = "옵션" }
-- 등록 때 slash를 주지 않은 옛 모듈의 명령 안내 (그 애드온을 고치지 않고 보여 주기만)
local SLASH_HINT = { ReagentSource = "/획득처 (아이템 툴팁·F12 창·월드맵 검색)", DungeonAssist = "/던전 (Forever Dungeon Routes 지도 위에 붙음)" }
local WHY_KO = {
  off = "꺼진 모듈이라 열지 않았습니다. [켬]을 누르면 열 수 있습니다.",
  combat = "전투 중에는 이 창을 열 수 없습니다. 전투가 끝나면 다시 눌러 주세요.",
  none = "따로 여는 창이 없는 모듈입니다.",
  error = "창을 여는 중 오류가 났습니다. /비서 상태 맨 아래에 기록됩니다.",
}

local win
local navRows = {}
local cards = {}
local cardOff = 0
local selected = OVERVIEW

local function Skin() return ns.Skin end

local function HubDB()
  local db = ns.db
  if not db then return nil end
  if type(db.hub) ~= "table" then db.hub = {} end
  return db.hub
end

local function Ink(fs, key)
  local S = Skin()
  if S and fs and fs.SetTextColor then
    local c = S.INK[key] or S.INK.text
    fs:SetTextColor(c[1], c[2], c[3])
  end
end

-- (0.3.0) C안 단추. 예전처럼 SetText/GetText로 글을 바꿉니다
local function MakeButton(parent, text, w, kind)
  local S = Skin()
  local b
  if S and S.NewButton then
    b = S.NewButton(parent, text, kind or "secondary", w or 64, 24)
    b.SetText = function(self, s) self.cText:SetText(s or "") end
    b.GetText = function(self) return self.cText:GetText() end
  else
    b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w or 64, 22)
    b:SetText(text)
  end
  return b
end

local function FindModule(id)
  for _, m in ipairs(AC.Modules()) do
    if m.id == id then return m end
  end
  return nil
end

-- 오른쪽 카드 -----------------------------------------------------------------

local function SetLines(lines)
  local shown, n = {}, #lines
  for i = 1, math.min(n, MAX_LINES) do shown[i] = lines[i] end
  if n > MAX_LINES then shown[#shown + 1] = string.format("… 외 %d줄 (/비서 상태로 전체 보기)", n - MAX_LINES) end
  win.body:SetText(#shown > 0 and table.concat(shown, "\n") or "")
end

local function StateOf(m)
  local S = Skin()
  local T = S and S.T
  if m.toggle == false then return "항상 켬", T and T.gold end
  if m.enabled then return "켬", T and T.success end
  return "꺼짐", T and T.muted
end

-- (0.3.0) 한눈에 카드 하나 (처음 쓸 때 만듦)
local function Card(i)
  local c = cards[i]
  if c then return c end
  local S = Skin()
  local T = S.T
  local cw = math.floor((W - NAV_W - PAD * 2 - CARD_GAP * (CARD_COLS - 1)) / CARD_COLS)
  c = S.Card(win.grid, cw, CARD_H)
  c:EnableMouse(true)
  c.title = S.Text(c, true, S.TYPE.titleM, T.text)
  c.title:SetPoint("TOPLEFT", c, "TOPLEFT", 12, -12)
  c.title:SetPoint("RIGHT", c, "RIGHT", -70, 0)
  pcall(c.title.SetWordWrap, c.title, false)
  c.pill = S.Pill(c)
  c.pill:SetPoint("TOPRIGHT", c, "TOPRIGHT", -10, -10)
  c.meta = S.Text(c, false, S.TYPE.caption, T.muted)
  c.meta:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -4)
  c.line = S.Text(c, false, S.TYPE.bodyS, T.text2)
  c.line:SetPoint("TOPLEFT", c.meta, "BOTTOMLEFT", 0, -6)
  c.line:SetPoint("RIGHT", c, "RIGHT", -12, 0)
  pcall(c.line.SetWordWrap, c.line, false)
  c.open = MakeButton(c, "열기", 56)
  c.open:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -10, 8)
  c.open:SetScript("OnClick", function(self)
    Safe("비서 창 열기", function()
      local ok, why = AC.OpenModule(self:GetParent().id)
      if not ok and WHY_KO[why] then Print(WHY_KO[why]) end
    end)
  end)
  c:SetScript("OnMouseUp", function(self)
    Safe("비서 창 카드", function()
      selected = self.id
      local d = HubDB()
      if d then d.last = self.id end
      ns.RefreshHub()
    end)
  end)
  c:SetScript("OnEnter", function(self) self.cEdge:Color(T.lineStrong) end)
  c:SetScript("OnLeave", function(self) self.cEdge:Color(T.line) end)
  cards[i] = c
  return c
end

local function DrawCards()
  local S = Skin()
  local list = AC.Modules()
  local fit = math.max(1, math.floor((GRID_H + CARD_GAP) / (CARD_H + CARD_GAP))) * CARD_COLS
  local maxOff = math.max(0, math.ceil((#list - fit) / CARD_COLS) * CARD_COLS)
  if cardOff > maxOff then cardOff = maxOff end
  if cardOff < 0 then cardOff = 0 end
  local n = 0
  for i = 1, #list do
    local m = list[i]
    local slot = i - cardOff
    if slot >= 1 and slot <= fit then
      n = n + 1
      local c = Card(n)
      local col, row = (slot - 1) % CARD_COLS, math.floor((slot - 1) / CARD_COLS)
      c:ClearAllPoints()
      c:SetPoint("TOPLEFT", win.grid, "TOPLEFT", col * (c:GetWidth() + CARD_GAP), -row * (CARD_H + CARD_GAP))
      c.id = m.id
      c.title:SetText(m.title)
      local st, col2 = StateOf(m)
      S.SetPill(c.pill, st, col2)
      c.meta:SetText(string.format("%s · %s", KIND_KO[m.kind] or m.kind or "", m.version and ("v" .. m.version) or "버전 모름"))
      local lines = AC.ModuleStatus(m.id)
      c.line:SetText(lines[1] or (m.hasOpen and "상태 줄 없음" or "창 없이 게임 화면에 붙는 기능"))
      c.open:SetShown(m.hasOpen and true or false)
      c:Show()
    end
  end
  for i = n + 1, #cards do cards[i]:Hide(); cards[i].id = nil end
  win.more:SetText(#list > fit and string.format("모듈 %d개 중 %d~%d · 휠로 넘기기", #list, cardOff + 1, math.min(#list, cardOff + fit)) or "")
end

local function ShowOverview()
  win.head:SetText("한눈에")
  win.sub:SetText(string.format("비서 %s · 모듈 %d개 · 카드를 누르면 자세히, [열기]는 그 창", AC.addonVersion, #AC.Modules()))
  win.body:SetText("")
  win.body:Hide()
  win.open:Hide()
  win.set:Hide()
  win.tog:Hide()
  win.act:Hide()
  win.mods:Show()
  win.old:Show()
  win.old:SetText(AC.OldMinimapHidden() and "옛 미니맵 단추: 숨김" or "옛 미니맵 단추: 보임")
  win.hint:SetText("옛 미니맵 단추 = 길잡이·전리품·매크로·버프. 숨기면 비서 단추 하나만 남습니다(각 애드온 설정은 그대로).")
  win.grid:Show()
  DrawCards()
end

local function ShowModule(m)
  win.grid:Hide()
  win.more:SetText("")
  win.body:Show()
  win.head:SetText(m.title)
  local state = m.toggle == false and "항상 켬" or (m.enabled and "켬" or "꺼짐")
  win.sub:SetText(string.format("%s · %s · %s", KIND_KO[m.kind] or m.kind, m.version and ("v" .. m.version) or "버전 모름", state))
  local lines = AC.ModuleStatus(m.id)
  if #lines == 0 then lines = { "이 모듈은 아직 상태 줄을 보내지 않았습니다." } end
  SetLines(lines)
  win.mods:Hide()
  win.old:Hide()
  win.open:SetShown(m.hasOpen and true or false)
  win.set:SetShown(m.hasSettings and true or false)
  win.tog:SetShown(m.toggle ~= false)
  win.tog:SetText(m.enabled and "끄기" or "켜기")
  -- (0.2.1) 모듈 단추: 글이 있을 때만. 보이는 단추만 왼쪽부터 차례로 놓습니다(빈칸 없이)
  local label = m.hasAction and AC.ModuleActionLabel(m.id) or nil
  win.act:SetShown(label ~= nil)
  if label then win.act:SetText(label) end
  local prev
  for _, b in ipairs({ win.open, win.set, win.tog, win.act }) do
    if b:IsShown() then
      b:ClearAllPoints()
      if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", win.sub, "BOTTOMLEFT", 0, -10) end
      prev = b
    end
  end
  local hint = {}
  local slash = m.slash or SLASH_HINT[m.id]
  if slash then hint[#hint + 1] = "명령: " .. slash end
  if not m.hasOpen then hint[#hint + 1] = "따로 여는 창이 없습니다. 기능은 게임 화면(툴팁·지도 등)에 붙어 있습니다." end
  win.hint:SetText(table.concat(hint, "\n"))
end

local function Refresh()
  if not win then return end
  local list = AC.Modules()
  local items = { { id = OVERVIEW, title = "한눈에" } }
  for _, m in ipairs(list) do items[#items + 1] = m end
  local S = Skin()
  local T = S and S.T
  for i, it in ipairs(items) do
    local r = navRows[i]
    if not r then
      r = CreateFrame("Button", nil, win)
      r:SetSize(NAV_W, NAV_H)
      r:SetPoint("TOPLEFT", win, "TOPLEFT", 1, -(TOP - 8 + (i - 1) * NAV_H))
      r.bg = r:CreateTexture(nil, "BACKGROUND")
      r.bg:SetAllPoints(r)
      r.bar = r:CreateTexture(nil, "ARTWORK")
      r.bar:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
      r.bar:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
      r.bar:SetWidth(3)
      r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      r.text:SetPoint("LEFT", r, "LEFT", 14, 0)
      r.text:SetPoint("RIGHT", r, "RIGHT", -6, 0)
      r.text:SetJustifyH("LEFT")
      r.text:SetWordWrap(false)
      if S then S.Font(r.text, false, S.TYPE.body, "") end
      r:SetScript("OnClick", function(self)
        Safe("비서 창 메뉴", function()
          selected = self.id
          local d = HubDB()
          if d then d.last = self.id end
          Refresh()
        end)
      end)
      navRows[i] = r
    end
    r.id = it.id
    r.text:SetText(it.title)
    local on = it.id == selected
    if S then
      S.Solid(r.bg, T.hubTint, on and 1 or 0)
      S.Solid(r.bar, T.hub, on and 1 or 0)
      S.Ink(r.text, (it.id ~= OVERVIEW and it.enabled == false) and T.disabled or (on and T.text or T.text2))
    end
    r:Show()
  end
  for i = #items + 1, #navRows do navRows[i]:Hide(); navRows[i].id = nil end

  local m = selected ~= OVERVIEW and FindModule(selected) or nil
  if not m then selected = OVERVIEW end
  if m then ShowModule(m) else ShowOverview() end
end
ns.RefreshHub = Refresh -- 시험용
ns.HubCards = function() return cards end -- 시험용

local function Build()
  local S = Skin()
  local T = S.T
  local f = CreateFrame("Frame", nil, UIParent) -- 전역 이름 없음(코어는 전역 프레임 이름을 만들지 않음)
  f:SetSize(W, H)
  -- (0.3.0) C안 창 껍데기: bg1·금색 위 선·제목·× (HIGH 층 맨 앞)
  S.Window(f, {
    title = "아제로스 비서",
    onMoved = function(p, rp, x, y)
      local d = HubDB()
      if d then d.pos = { p, rp, x, y } end
    end,
  })
  f.title = f.cTitle
  local nav = f:CreateTexture(nil, "BORDER")
  nav:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -39)
  nav:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
  nav:SetWidth(NAV_W)
  S.Solid(nav, T.bg2, 1)
  local navLine = f:CreateTexture(nil, "BORDER")
  navLine:SetPoint("TOPLEFT", nav, "TOPRIGHT", 0, 0)
  navLine:SetPoint("BOTTOMLEFT", nav, "BOTTOMRIGHT", 0, 0)
  navLine:SetWidth(1)
  S.Solid(navLine, T.line, 1)

  local X = NAV_W + PAD
  f.head = S.Text(f, true, S.TYPE.titleM, T.text)
  f.head:SetPoint("TOPLEFT", f, "TOPLEFT", X, -(TOP + 2))

  f.sub = S.Text(f, false, S.TYPE.caption, T.text2)
  f.sub:SetPoint("TOPLEFT", f.head, "BOTTOMLEFT", 0, -4)
  f.sub:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)

  -- 단추 줄 (모듈: 열기·설정·켬끔 / 한눈에: 모듈 켬·끔 창·옛 미니맵 단추)
  f.open = MakeButton(f, "열기", 64, "primary")
  f.open:SetPoint("TOPLEFT", f.sub, "BOTTOMLEFT", 0, -10)
  f.open:SetScript("OnClick", function()
    Safe("비서 창 열기", function()
      local ok, why = AC.OpenModule(selected)
      if not ok and WHY_KO[why] then Print(WHY_KO[why]) end
    end)
  end)
  f.set = MakeButton(f, "설정", 56)
  f.set:SetPoint("LEFT", f.open, "RIGHT", 6, 0)
  f.set:SetScript("OnClick", function() Safe("비서 창 설정", AC.OpenModuleSettings, selected) end)
  f.tog = MakeButton(f, "끄기", 56)
  f.tog:SetPoint("LEFT", f.set, "RIGHT", 6, 0)
  f.tog:SetScript("OnClick", function()
    Safe("비서 창 켬·끔", function() AC.SetEnabled(selected, not AC.IsEnabled(selected)) end)
  end)
  f.act = MakeButton(f, "", 84) -- (0.2.1) 모듈이 준 단추
  f.act:SetPoint("LEFT", f.tog, "RIGHT", 6, 0)
  f.act:SetScript("OnClick", function()
    Safe("비서 창 모듈 단추", function()
      local ok, why = AC.RunModuleAction(selected)
      if not ok and WHY_KO[why] then Print(WHY_KO[why]) end
      if ns.RefreshHub then ns.RefreshHub() end
    end)
  end)
  f.mods = MakeButton(f, "모듈 켬·끔 창", 110)
  f.mods:SetPoint("TOPLEFT", f.sub, "BOTTOMLEFT", 0, -10)
  f.mods:SetScript("OnClick", function() if ns.OpenSettings then Safe("설정 창", ns.OpenSettings) end end)
  f.old = MakeButton(f, "옛 미니맵 단추: 숨김", 150)
  f.old:SetPoint("LEFT", f.mods, "RIGHT", 6, 0)
  f.old:SetScript("OnClick", function()
    Safe("옛 미니맵 단추", function() AC.SetOldMinimapHidden(not AC.OldMinimapHidden()) end)
  end)

  -- (0.3.0) 한눈에 카드 격자
  f.grid = CreateFrame("Frame", nil, f)
  f.grid:SetPoint("TOPLEFT", f.sub, "BOTTOMLEFT", 0, -46)
  f.grid:SetSize(W - NAV_W - PAD * 2, GRID_H)
  f.grid:EnableMouseWheel(true)
  f.grid:SetScript("OnMouseWheel", function(_, d)
    cardOff = cardOff - (d > 0 and CARD_COLS or -CARD_COLS)
    Safe("비서 창 카드 넘기기", DrawCards)
  end)
  f.more = S.Text(f, false, S.TYPE.caption, T.muted)
  f.more:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -(TOP + 4))
  f.more:SetJustifyH("RIGHT")

  f.body = S.Text(f, false, S.TYPE.bodyS, T.text)
  f.body:SetPoint("TOPLEFT", f.sub, "BOTTOMLEFT", 0, -46)
  f.body:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
  f.body:SetJustifyV("TOP")
  if f.body.SetSpacing then f.body:SetSpacing(2) end

  f.hint = S.Text(f, false, S.TYPE.caption, T.muted)
  f.hint:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", X, 12)
  f.hint:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, 12)

  local d = HubDB()
  local p = d and d.pos
  f:ClearAllPoints()
  if type(p) == "table" and p[1] then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 60) end
  if d and type(d.last) == "string" then selected = d.last end
  f.elapsed = 0
  f:SetScript("OnShow", function(self) self.elapsed = 0; Safe("비서 창 새로 그리기", Refresh) end)
  f:SetScript("OnUpdate", function(self, dt)
    self.elapsed = (self.elapsed or 0) + (tonumber(dt) or 0)
    if self.elapsed < REFRESH then return end
    self.elapsed = 0
    Safe("비서 창 새로 그리기", Refresh)
  end)
  f:Hide()
  return f
end

function ns.OpenHub(id)
  if not win then win = Build() end
  if type(id) == "string" then selected = id end
  if win:IsShown() and id == nil then win:Hide() return end
  win:Show()
  Refresh()
end
ns.HubFrame = function() return win end -- 시험용

-- 다른 모듈이 허브의 자기 카드를 열 때 (예: 나중에 각 애드온 명령에서)
--   (0.4.0) 예전 창 스위치가 꺼져 있으면 통합 메인 창에서 그 모듈이 든 메뉴의 [바로 가기]를 엽니다
function AC.OpenHub(id)
  local d = ns.MainDB and ns.MainDB()
  if ns.OpenMain and not (d and d.legacy) then
    local cat = type(id) == "string" and AC.ModuleCategory and AC.ModuleCategory(id) or nil
    Safe("비서 창", ns.OpenMain, cat or (type(id) == "string" and "settings") or nil, type(id) == "string" and (cat and "launch" or "modules") or nil)
    return
  end
  Safe("비서 창", ns.OpenHub, id)
end

AC.Subscribe("MODULE_CHANGED", function()
  if win and win:IsShown() then Refresh() end
end)
AC.Subscribe("OLD_MINIMAP_CHANGED", function()
  if win and win:IsShown() then Refresh() end
end)

-- 비서 미니맵 단추 ------------------------------------------------------------
--   왼쪽 클릭 = 비서 창, 오른쪽 클릭 = 모듈 켬·끔 창, 끌기 = 위치 옮기기(각도 저장). /비서 미니맵으로 숨김

local mm
local atan2 = math.atan2 or math.atan

local function PlaceMinimap()
  local d = HubDB()
  if not (mm and Minimap) then return end
  local angle = math.rad((d and tonumber(d.minimapAngle)) or 225)
  local radius = (Minimap:GetWidth() / 2) + 5
  mm:ClearAllPoints()
  mm:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function BuildMinimap()
  if mm or not Minimap then return end
  local b = CreateFrame("Button", nil, Minimap)
  b:SetSize(31, 31)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  pcall(b.RegisterForClicks, b, "LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  local icon = b:CreateTexture(nil, "BACKGROUND")
  icon:SetSize(20, 20)
  icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
  icon:SetPoint("CENTER", b, "CENTER", 0, 1)
  local border = b:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  b:SetScript("OnClick", function(_, btn)
    local d = ns.MainDB and ns.MainDB()
    local legacy = not ns.OpenMain or (d and d.legacy)
    if btn == "RightButton" then
      -- (0.4.0) 통합 메인 창의 설정 › 모듈 (예전 창 스위치가 켜져 있으면 예전 모듈 켬·끔 창)
      if legacy then
        if ns.OpenSettings then Safe("설정 창", ns.OpenSettings) end
      else
        Safe("비서 창", ns.OpenMain, "settings", "modules")
      end
    elseif legacy then
      Safe("비서 창", ns.OpenHub)
    else
      Safe("비서 창", ns.OpenMain)
    end
  end)
  b:SetScript("OnDragStart", function(self) self.dragging = true; if GameTooltip then GameTooltip:Hide() end end)
  b:SetScript("OnDragStop", function(self) self.dragging = false end)
  b:SetScript("OnUpdate", function(self)
    if not self.dragging then return end
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    local d = HubDB()
    if d and mx and cx then d.minimapAngle = math.deg(atan2(cy / scale - my, cx / scale - mx)) end
    PlaceMinimap()
  end)
  b:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("아제로스 비서", 1, 1, 1)
    GameTooltip:AddLine("왼쪽 클릭: 비서 창 (모든 기능)", 0.8, 0.8, 0.8)
    GameTooltip:AddLine("오른쪽 클릭: 모듈 켬·끔 (설정)", 0.8, 0.8, 0.8)
    GameTooltip:AddLine("드래그: 위치 이동", 0.8, 0.8, 0.8)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  mm = b
  PlaceMinimap()
  local d = HubDB()
  if d and d.minimapHide then b:Hide() else b:Show() end
end
ns.MinimapButton = function() return mm end -- 시험용

function ns.ToggleMinimap()
  local d = HubDB()
  if not d then return end
  d.minimapHide = not d.minimapHide
  if mm then mm:SetShown(not d.minimapHide) end
  Print(d.minimapHide and "비서 미니맵 단추를 숨겼습니다. /비서 미니맵 으로 다시 보입니다." or "비서 미니맵 단추를 보입니다.")
end

ns.onLogin[#ns.onLogin + 1] = BuildMinimap
