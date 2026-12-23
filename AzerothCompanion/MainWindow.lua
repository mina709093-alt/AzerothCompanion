-- (0.4.0) 통합 메인 창: 창 하나 안에서 6개 메뉴(홈·모험·아이템·전문기술·성장·설정)와 위쪽 탭으로 화면을 바꿉니다.
--   디자인: B안(모던 대시보드, 2026-12-11 사용자 확정). 색·크기는 Skin.lua의 S.T·S.SIZE만 씁니다.
--   설계: research/main_ui/03_MAIN_WINDOW_ARCHITECTURE.md (방식 3: 공통 틀 + 페이지 등록)
--   · 창은 처음 열 때 한 번만 만듭니다. 페이지는 처음 보일 때 한 번만 build하고, 그다음은 보이기·숨기기만 합니다.
--   · 페이지 프레임에는 이벤트를 걸지 않습니다. 데이터는 각 애드온이 갱신하고 AC.MarkPageDirty로 알립니다.
--     보이는 페이지만 0.2초 묶어서 refresh, 숨은 페이지는 표시만 해 두었다가 보일 때 한 번 refresh합니다.
--   · 창이 닫혀 있으면 OnUpdate가 돌지 않습니다(숨은 프레임은 OnUpdate 없음).
--   · secure = true 페이지는 전투 중에 열지 않고, 전투가 끝나면 한 번 다시 엽니다.
--   · ESC로 닫기: 전역 이름 AzerothCompanionMainFrame 하나만 씁니다(2026-12-11 사용자 승인 A3).
-- 공개 함수 (AzerothCompanion.*)
--   RegisterPage(cat, id, { title, order, build(parent, page), onShow(page), onHide(page), refresh(page), secure, module, tick })
--       (0.5.0) tick = false: 열려 있는 동안 2초마다 refresh하지 않음(자료가 바뀌면 MarkPageDirty로 다시 그림)
--       cat = "home"|"adventure"|"item"|"craft"|"growth"|"settings". 같은 cat·id로 다시 부르면 바꿈(build가 같으면 만든 프레임은 그대로, 0.4.2). 성공하면 true
--   Pages(cat)          → { { id, title, order }, ... } 순서대로
--   Categories()        → { { id, title }, ... }
--   OpenMain(cat, id, part)  창을 열고 그 메뉴·탭으로(part = 그 탭 안의 작은 탭, 0.4.2). 둘 다 없으면 열기·닫기
--   MarkPageDirty(cat, id)  그 페이지를 다시 그리라고 알림(보일 때만 그림)
--   ModuleCategory(id)  모듈이 들어가는 메뉴 (RegisterModule의 category 칸 → 기본 표 → nil)
--   UsesMainWindow()    (0.4.1) 모듈 화면을 메인 창 안에 띄울지(예전 창 스위치가 꺼져 있으면 true)
--   MainState()         (0.4.1) → 보이는지, cat, id, part(0.4.2: 작은 탭이 있는 페이지면 보이는 작은 탭)
--   RegisterPagePart(cat, id, part, def)  (0.4.2) 한 페이지 안의 작은 탭. MainParts.lua
--   CloseMain()         (0.4.1) 메인 창 닫기. 창이 닫히면 보이던 페이지의 onHide도 불립니다
--   DockWindow(f, page, top, chrome, opts)  (0.4.1) 모듈의 기존 창을 페이지 안에 붙이기 / page = nil이면 떼기
--       opts.fit(배율로 맞춤)·opts.clip(페이지 밖은 잘라 그림)·opts.center(0.4.2: fit일 때 좁은 창을 가운데에)
-- 저장: AzerothCompanionDB.main = { pos, w, h, scale, cat, pages = { [cat] = id }, legacy, startHome }
--   legacy = true면 /비서·미니맵 단추가 예전 비서 창(Hub.lua)을 엽니다(되돌리기 스위치, 승인 A8).
local _, ns = ...
local AC = ns.AC
local Safe = ns.Safe

local W0, H0 = 900, 580          -- 기본 크기(게임 단위)
local WMIN, HMIN = 760, 500      -- 가장 작은 크기
local NARROW = 820               -- 이보다 좁으면 왼쪽 메뉴는 아이콘만
local PAD = 18
local HEAD_Y = 16                -- 제목 글 위치
local TABS_Y = 52                -- 탭 줄 위치
local BODY_Y = 92                -- 페이지 영역 위쪽
local DIRTY_DELAY = 0.2          -- 다시 그리기 묶는 시간(초)
local TICK = 2                   -- 열려 있는 동안 보이는 페이지를 새로 그리는 간격(초)
local FRAME_NAME = "AzerothCompanionMainFrame"
ns.LOGO = "Interface\\AddOns\\AzerothCompanion\\media\\Logo.tga"
local SCALES = { 0.9, 1, 1.1 }
ns.MAIN = { W0 = W0, H0 = H0, WMIN = WMIN, HMIN = HMIN, NARROW = NARROW, PAD = PAD, BODY_Y = BODY_Y, SCALES = SCALES, FRAME_NAME = FRAME_NAME }

local CATS = {
  { id = "home", title = "홈", icon = "Interface\\Icons\\INV_Misc_Book_09" },
  { id = "adventure", title = "모험", icon = "Interface\\Icons\\INV_Misc_Map_01" },
  { id = "item", title = "아이템", icon = "Interface\\Icons\\INV_Chest_Plate06" },
  { id = "craft", title = "전문기술", icon = "Interface\\Icons\\Trade_BlackSmithing" },
  { id = "growth", title = "성장", icon = "Interface\\Icons\\Spell_Holy_SurgeOfLight" },
  { id = "settings", title = "설정", icon = "Interface\\Icons\\Trade_Engineering", gap = true },
}
local CAT = {}
for i, c in ipairs(CATS) do CAT[c.id] = c; c.index = i end

-- 모듈 → 메뉴 기본 표 (research/main_ui/02_CATEGORY_MAPPING.md). 모듈이 등록 때 category를 주면 그것이 먼저입니다.
local MODULE_CAT = {
  Advisor = "home",
  KQuestGuide = "adventure", DungeonAssist = "adventure", QuestNavigator = "adventure",
  LootAssist = "item", DisenchantHelper = "item",
  Crafting = "craft", ReagentSource = "craft",
  Growth = "growth", RotaKey = "growth",
  BuffAlert = "settings",
}
ns.MODULE_CAT = MODULE_CAT

local pages = {}
for _, c in ipairs(CATS) do pages[c.id] = {} end
local seq = 0

local win
local curCat, curPage
local pendingSecure      -- 전투 끝나면 열 { cat, id }
local dirtyQueued = false

local function S() return ns.Skin end

local function MainDB()
  local db = ns.db
  if not db then return nil end
  if type(db.main) ~= "table" then db.main = {} end
  local m = db.main
  if type(m.pages) ~= "table" then m.pages = {} end
  return m
end
ns.MainDB = MainDB

local function IsFn(f) return type(f) == "function" and f or nil end

-- 페이지 등록 --------------------------------------------------------------------

local function SortPages(list)
  table.sort(list, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.seq < b.seq
  end)
end

local function FindPage(cat, id)
  local list = pages[cat]
  if not list then return nil end
  for _, p in ipairs(list) do if p.id == id then return p end end
  return nil
end

function AC.RegisterPage(cat, id, def)
  if not CAT[cat] or type(id) ~= "string" or id == "" or type(def) ~= "table" or type(def.build) ~= "function" then
    return false
  end
  local pg = FindPage(cat, id)
  if not pg then
    seq = seq + 1
    pg = { id = id, cat = cat, seq = seq }
    local list = pages[cat]
    list[#list + 1] = pg
  elseif pg.frame and def.build ~= pg.build then
    -- 이미 만든 페이지를 바꿈: 옛 프레임은 숨겨 두고 다음에 보일 때 새로 만듭니다(프레임은 지울 수 없음)
    pg.frame:Hide()
    pg.frame = nil
  end
  pg.title = type(def.title) == "string" and def.title ~= "" and def.title or id
  pg.order = tonumber(def.order) or 100
  pg.build, pg.onShow, pg.onHide, pg.refresh = def.build, IsFn(def.onShow), IsFn(def.onHide), IsFn(def.refresh)
  pg.secure = def.secure and true or nil
  pg.tick = def.tick ~= false -- (0.5.0) false면 2초마다 다시 그리지 않고 MarkPageDirty로만 (계산이 무거운 카드 페이지)
  pg.module = type(def.module) == "string" and def.module or nil
  pg.failed = nil
  SortPages(pages[cat])
  if win and win:IsShown() and cat == curCat then ns.MainRelayout() end
  return true
end

function AC.Pages(cat)
  local out = {}
  for _, p in ipairs(pages[cat] or {}) do out[#out + 1] = { id = p.id, title = p.title, order = p.order } end
  return out
end

function AC.Categories()
  local out = {}
  for _, c in ipairs(CATS) do out[#out + 1] = { id = c.id, title = c.title } end
  return out
end

function AC.ModuleCategory(id)
  local c = MODULE_CAT[id]
  for _, m in ipairs(AC.Modules()) do
    if m.id == id and m.category then c = m.category end
  end
  return CAT[c or ""] and c or nil
end

-- 창 그리기 ----------------------------------------------------------------------

local function NavWidth()
  local d = MainDB()
  local w = (d and tonumber(d.w)) or W0
  local s = S()
  return w < NARROW and s.SIZE.navIcon or s.SIZE.nav
end

-- 페이지 영역 폭(프레임 크기를 읽지 못하는 때도 같은 값이 나오게 저장값으로 계산)
function ns.MainBodyWidth()
  local d = MainDB()
  local w = (d and tonumber(d.w)) or W0
  return w - NavWidth() - PAD * 2
end

function ns.MainBodyHeight()
  local d = MainDB()
  local h = (d and tonumber(d.h)) or H0
  return h - BODY_Y - S().SIZE.status - 12
end

local function StatusText()
  local on, all = 0, 0
  for _, m in ipairs(AC.Modules()) do
    all = all + 1
    if m.enabled then on = on + 1 end
  end
  return string.format("모듈 %d개 켜짐 · 전체 %d개", on, all), string.format("아제로스 비서 %s", tostring(AC.addonVersion))
end

local function DrawNav()
  local s = S()
  local T = s.T
  local narrow = NavWidth() == s.SIZE.navIcon
  win.navBg:SetWidth(NavWidth())
  win.brand:SetShown(not narrow)
  for _, b in ipairs(win.nav) do
    local on = b.cat == curCat
    b:SetWidth(NavWidth() - 20)
    s.Solid(b.bg, T.accentSel, on and 1 or 0)
    s.Ink(b.label, on and T.text or T.text2)
    b.icon:SetDesaturated(not on)
    b.icon:SetAlpha(on and 1 or 0.75)
    b.label:SetShown(not narrow)
  end
end

local function TabButton(i)
  local b = win.tabs[i]
  if b then return b end
  local s = S()
  b = s.NewButton(win, "", "secondary", 80, s.SIZE.tab)
  b:SetScript("OnClick", function(self)
    Safe("메인 창 탭", ns.MainShow, curCat, self.pageId)
  end)
  win.tabs[i] = b
  return b
end

local function DrawTabs()
  local list = pages[curCat] or {}
  local x = NavWidth() + PAD
  for i, p in ipairs(list) do
    local b = TabButton(i)
    b.pageId = p.id
    b:SetLabel(p.title)
    local w = b.cText.GetStringWidth and tonumber(b.cText:GetStringWidth()) or 0
    b:SetWidth(math.max(64, (w or 0) + 28))
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", win, "TOPLEFT", x, -TABS_Y)
    x = x + b:GetWidth() + 6
    b:SetKind(p.id == curPage and "selected" or "secondary")
    b:Show()
  end
  for i = #list + 1, #win.tabs do win.tabs[i]:Hide(); win.tabs[i].pageId = nil end
end

local function DrawStatus()
  local l, r = StatusText()
  win.statusL:SetText(l)
  win.statusR:SetText(r)
end

-- 크기·좁은 모드가 바뀌었을 때 틀을 다시 놓습니다
function ns.MainRelayout()
  if not win then return end
  local x = NavWidth() + PAD
  win.head:ClearAllPoints()
  win.head:SetPoint("TOPLEFT", win, "TOPLEFT", x, -HEAD_Y)
  win.body:ClearAllPoints()
  win.body:SetPoint("TOPLEFT", win, "TOPLEFT", x, -BODY_Y)
  win.body:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -PAD, S().SIZE.status + 12)
  DrawNav()
  DrawTabs()
  DrawStatus()
end

local function Notice(text)
  win.notice:SetText(text or "")
  win.notice:SetShown(text ~= nil)
end

local function RunRefresh(pg)
  if not (pg and pg.frame and pg.refresh) then return end
  pg.dirty = nil
  Safe("메인 창 페이지 " .. pg.cat .. "/" .. pg.id, pg.refresh, pg)
end

local function Build(pg)
  if pg.frame or pg.failed then return pg.frame end
  local f = CreateFrame("Frame", nil, win.body)
  f:SetAllPoints(win.body)
  f:Hide()
  pg.frame = f
  if not Safe("메인 창 페이지 만들기 " .. pg.cat .. "/" .. pg.id, pg.build, f, pg) then
    pg.failed = true
    pg.frame = nil
    return nil
  end
  pg.dirty = true
  return f
end

local function PickPage(cat, id)
  local list = pages[cat] or {}
  if id then
    local pg = FindPage(cat, id)
    if pg then return pg end
  end
  local d = MainDB()
  local saved = d and d.pages[cat]
  return (saved and FindPage(cat, saved)) or list[1]
end

-- 메뉴·탭 바꾸기 (창이 열려 있을 때)
function ns.MainShow(cat, id)
  if not win then return end
  if not CAT[cat] then cat = curCat or "home" end
  local pg = PickPage(cat, id)
  local old = curCat and curPage and FindPage(curCat, curPage)
  if old and old ~= pg and old.frame then
    old.frame:Hide()
    if old.onHide then Safe("메인 창 페이지 숨김", old.onHide, old) end
  end
  curCat, curPage = cat, pg and pg.id or nil
  local d = MainDB()
  if d then
    d.cat = cat
    if pg then d.pages[cat] = pg.id end
  end
  win.head:SetText(CAT[cat].title)
  Notice(nil)
  if not pg then
    Notice("이 메뉴에는 아직 화면이 없습니다.")
  elseif pg.secure and InCombatLockdown and InCombatLockdown() then
    pendingSecure = { cat, pg.id }
    win:RegisterEvent("PLAYER_REGEN_ENABLED")
    Notice("전투 중에는 이 화면을 열 수 없습니다. 전투가 끝나면 열립니다.")
  else
    local f = Build(pg)
    if not f then
      Notice("이 화면을 만드는 중 오류가 났습니다. /비서 상태 맨 아래에 기록됩니다.")
    else
      f:Show()
      if pg.onShow then Safe("메인 창 페이지 보임", pg.onShow, pg) end
      if pg.dirty then RunRefresh(pg) end
    end
  end
  DrawNav()
  DrawTabs()
  DrawStatus()
end

-- 다시 그리기 알림 (보이는 페이지만, 묶어서)
local function FlushDirty()
  dirtyQueued = false
  if not (win and win:IsShown()) then return end
  local pg = curCat and curPage and FindPage(curCat, curPage)
  if pg and pg.dirty then RunRefresh(pg) end
end

function AC.MarkPageDirty(cat, id)
  local pg = FindPage(cat, id)
  if not pg then return false end
  pg.dirty = true
  if win and win:IsShown() and cat == curCat and id == curPage and not dirtyQueued then
    dirtyQueued = true
    if C_Timer and C_Timer.After then
      C_Timer.After(DIRTY_DELAY, function() Safe("메인 창 다시 그리기", FlushDirty) end)
    else
      FlushDirty()
    end
  end
  return true
end

local function SavePos()
  local d = MainDB()
  if not d then return end
  local p, _, rp, x, y = win:GetPoint()
  if p then d.pos = { p, rp, x, y } end
end

local function SaveSize()
  local d = MainDB()
  if not d then return end
  local w, h = win:GetWidth(), win:GetHeight()
  w, h = tonumber(w), tonumber(h)
  if w and h then
    d.w = math.max(WMIN, math.floor(w + 0.5))
    d.h = math.max(HMIN, math.floor(h + 0.5))
  end
end

local function NavButton(parent, c, i)
  local s = S()
  local T = s.T
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(s.SIZE.nav - 20, s.SIZE.row)
  local y = 64 + (i - 1) * (s.SIZE.row + 2) + (c.gap and 17 or 0)
  b:SetPoint("TOPLEFT", parent, "TOPLEFT", 10, -y)
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints(b)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(18, 18)
  b.icon:SetPoint("LEFT", b, "LEFT", 9, 0)
  b.icon:SetTexture(c.icon)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.label = s.Text(b, false, s.TYPE.body, T.text2)
  b.label:SetPoint("LEFT", b.icon, "RIGHT", 10, 0)
  b.label:SetText(c.title)
  b.cat = c.id
  b:SetScript("OnClick", function(self) Safe("메인 창 메뉴", ns.MainShow, self.cat) end)
  b:SetScript("OnEnter", function(self)
    if self.cat ~= curCat then s.Solid(self.bg, T.bg3, 1) end
    if NavWidth() == s.SIZE.navIcon and GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(c.title)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self)
    s.Solid(self.bg, T.accentSel, self.cat == curCat and 1 or 0)
    if GameTooltip then GameTooltip:Hide() end
  end)
  if c.gap then
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", b, "TOPLEFT", 4, 8)
    line:SetPoint("BOTTOMRIGHT", b, "TOPRIGHT", -4, 8)
    s.Solid(line, T.line, 1)
  end
  return b
end

local function BuildWindow()
  local s = S()
  local T = s.T
  local d = MainDB()
  local f = CreateFrame("Frame", FRAME_NAME, UIParent)
  f:SetSize((d and tonumber(d.w)) or W0, (d and tonumber(d.h)) or H0)
  f:SetFrameStrata("HIGH")
  pcall(f.SetToplevel, f, true)
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  pcall(f.SetResizable, f, true)
  if f.SetResizeBounds then
    pcall(f.SetResizeBounds, f, WMIN, HMIN, 1600, 1000)
  elseif f.SetMinResize then
    pcall(f.SetMinResize, f, WMIN, HMIN)
  end
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    SavePos()
  end)
  pcall(f.SetScale, f, (d and tonumber(d.scale)) or 1)

  f.bg = f:CreateTexture(nil, "BACKGROUND")
  f.bg:SetAllPoints(f)
  s.Solid(f.bg, T.bg0, 1) -- (0.4.3) 불투명: 0.97이면 뒤의 이름표 글자가 비쳐 보였음(시각 QA)
  f.edge = s.Edge(f, T.lineStrong, 1)

  -- 왼쪽 메뉴
  f.navBg = f:CreateTexture(nil, "BORDER")
  f.navBg:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
  f.navBg:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, s.SIZE.status)
  f.navBg:SetWidth(s.SIZE.nav)
  s.Solid(f.navBg, T.bg1, 1)
  f.navLine = f:CreateTexture(nil, "ARTWORK")
  f.navLine:SetPoint("TOPLEFT", f.navBg, "TOPRIGHT", 0, 0)
  f.navLine:SetPoint("BOTTOMLEFT", f.navBg, "BOTTOMRIGHT", 0, 0)
  f.navLine:SetWidth(1)
  s.Solid(f.navLine, T.line, 1)
  f.brandMark = f:CreateTexture(nil, "ARTWORK")
  f.brandMark:SetSize(26, 26)
  f.brandMark:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -16)
  -- (0.4.3) 사용자 로고(붓글씨 "꾸", 64×64 TGA, 2026-12-11 사용자가 넣어 달라고 함)
  f.brandMark:SetTexture(ns.LOGO)
  f.brand = s.Text(f, true, s.TYPE.titleM, T.text)
  f.brand:SetPoint("LEFT", f.brandMark, "RIGHT", 8, 0)
  f.brand:SetText("아제로스 비서")
  f.nav = {}
  for i, c in ipairs(CATS) do f.nav[i] = NavButton(f, c, i) end

  -- 제목·닫기
  f.head = s.Text(f, true, s.TYPE.titleL, T.text)
  f.close = s.NewButton(f, "×", "secondary", 30, 30)
  f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -12)
  f.close:SetScript("OnClick", function() f:Hide() end)
  f.tabs = {}

  -- 페이지 영역
  f.body = CreateFrame("Frame", nil, f)
  f.notice = s.Text(f.body, false, s.TYPE.body, T.text2)
  f.notice:SetPoint("TOPLEFT", f.body, "TOPLEFT", 0, -4)
  f.notice:Hide()

  -- 아래 상태줄 + 크기 조절
  f.statusBg = f:CreateTexture(nil, "BORDER")
  f.statusBg:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
  f.statusBg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
  f.statusBg:SetHeight(s.SIZE.status - 1)
  s.Solid(f.statusBg, T.bg1, 1)
  f.statusLine = f:CreateTexture(nil, "ARTWORK")
  f.statusLine:SetPoint("BOTTOMLEFT", f.statusBg, "TOPLEFT", 0, 0)
  f.statusLine:SetPoint("BOTTOMRIGHT", f.statusBg, "TOPRIGHT", 0, 0)
  f.statusLine:SetHeight(1)
  s.Solid(f.statusLine, T.line, 1)
  f.statusL = s.Text(f, false, s.TYPE.caption, T.muted)
  f.statusL:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 6)
  f.statusR = s.Text(f, false, s.TYPE.caption, T.muted)
  f.statusR:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -30, 6)
  f.statusR:SetJustifyH("RIGHT")
  f.grip = CreateFrame("Button", nil, f)
  f.grip:SetSize(16, 16)
  f.grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 4)
  f.grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  f.grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  f.grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  f.grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
  f.grip:SetScript("OnMouseUp", function()
    f:StopMovingOrSizing()
    SaveSize()
    SavePos()
    Safe("메인 창 크기", ns.MainRelayout)
    local pg = curCat and curPage and FindPage(curCat, curPage)
    if pg then AC.MarkPageDirty(pg.cat, pg.id) end
  end)

  f:ClearAllPoints()
  local p = d and d.pos
  if type(p) == "table" and p[1] then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 40) end

  f.elapsed = 0
  f:SetScript("OnUpdate", function(self, dt)
    if not self:IsShown() then return end
    self.elapsed = (self.elapsed or 0) + (tonumber(dt) or 0)
    if self.elapsed < TICK then return end
    self.elapsed = 0
    Safe("메인 창 새로 그리기", function()
      DrawStatus()
      local pg = curCat and curPage and FindPage(curCat, curPage)
      if pg and pg.refresh and pg.frame and (pg.tick or pg.dirty) then RunRefresh(pg) end
    end)
  end)
  f:SetScript("OnEvent", function(self, event)
    if event ~= "PLAYER_REGEN_ENABLED" then return end
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    local want = pendingSecure
    pendingSecure = nil
    if want and self:IsShown() and curCat == want[1] and curPage == want[2] then
      Safe("메인 창 전투 끝", ns.MainShow, want[1], want[2])
    end
  end)
  -- (0.4.1) 창이 닫히면 보이던 페이지에도 숨김을 알림(다시 열면 onShow가 다시 불림)
  f:SetScript("OnHide", function()
    local pg = curCat and curPage and FindPage(curCat, curPage)
    if pg and pg.onHide then Safe("메인 창 페이지 숨김", pg.onHide, pg) end
  end)
  f:Hide()
  if UISpecialFrames then table.insert(UISpecialFrames, FRAME_NAME) end
  win = f
  ns.MainRelayout()
  return f
end

-- 열기 ------------------------------------------------------------------------

-- cat·id가 없으면 열기·닫기, 있으면 열고 그 화면으로
function ns.OpenMain(cat, id, part)
  if not win then BuildWindow() end
  if part ~= nil and cat and id and ns.WantPart then ns.WantPart(cat, id, part) end
  if cat == nil and id == nil and win:IsShown() then win:Hide() return end
  local d = MainDB()
  if not cat then
    cat = (d and not d.startHome and CAT[d.cat or ""] and d.cat) or "home"
  end
  win:Show()
  win.elapsed = 0
  ns.MainShow(cat, id)
end
ns.MainFrame = function() return win end -- 시험용
ns.MainCurrent = function() return curCat, curPage end -- 시험용
ns.MainPage = FindPage -- 시험용: 페이지 표(cards·rows 등 페이지가 넣은 칸)

function AC.OpenMain(cat, id, part)
  Safe("메인 창", ns.OpenMain, cat, id, part)
end

-- (0.4.1) 모듈용: 화면을 메인 창 안에 띄울지(예전 창 스위치가 꺼져 있으면 true)
function AC.UsesMainWindow()
  local d = MainDB()
  return not (d and d.legacy)
end

-- (0.4.1) 모듈용: 메인 창이 보이는지와 지금 메뉴·페이지
function AC.MainState()
  local part = ns.PartOf and curCat and curPage and ns.PartOf(curCat, curPage) or nil
  return (win ~= nil and win:IsShown()) and true or false, curCat, curPage, part
end

-- (0.4.1) 모듈용: 메인 창 닫기
function AC.CloseMain()
  if win and win:IsShown() then win:Hide() end
end

-- (0.4.1) 모듈용: 모듈의 기존 창 f를 메인 창 페이지 page 안에 붙이기(page = nil이면 떼기)
--   top = 위로 올릴 칸(기존 창의 제목·탭 줄 높이), chrome = 붙어 있는 동안 숨길 것들(제목·닫기·탭 단추·바탕, 표 안의 표도 됨)
--   opts.fit = true면 창 크기는 그대로 두고 왼쪽 위 한 점에 붙여, 페이지보다 크면 배율을 줄여 맞춤(페이지 크기가 바뀌면 다시)
--   opts.clip = true면 페이지가 자식을 잘라 그림(위로 올린 제목 줄이 탭 줄 위에 보이지 않게)
--   붙이면 창 바탕 마우스를 끕니다(위로 올린 자리가 메인 창 탭 줄을 가리지 않게). 떼면 UIParent로 돌리고
--   층·마우스·배율·원래 위치를 되돌립니다. 바뀌었으면 true
local function DockFit(f, page)
  local top = f.acTop or 0
  local pw, ph = tonumber(page:GetWidth()) or 0, tonumber(page:GetHeight()) or 0
  local fw, fh = tonumber(f:GetWidth()) or 0, (tonumber(f:GetHeight()) or 0) - top
  local sc = 1
  if pw > 0 and ph > 0 and fw > 0 and fh > 0 then sc = math.min(1, pw / fw, ph / fh) end
  pcall(f.SetScale, f, sc)
  f:ClearAllPoints()
  local x = 0
  if f.acCenter and fw > 0 and pw > fw * sc then x = (pw - fw * sc) / 2 / sc end
  f:SetPoint("TOPLEFT", page, "TOPLEFT", x, top)
  return sc
end
ns.DockFit = DockFit -- 시험용

local function ShowChrome(chrome, on)
  if type(chrome) ~= "table" then return end
  for _, r in pairs(chrome) do
    if type(r) == "table" then
      if r.SetShown then r:SetShown(on) else ShowChrome(r, on) end
    end
  end
end

function AC.DockWindow(f, page, top, chrome, opts)
  if type(f) ~= "table" or not f.SetParent then return false end
  opts = type(opts) == "table" and opts or {}
  if page then
    if f.acDocked == page then return false end
    if not f.acDocked then
      f.acStrata = f.GetFrameStrata and f:GetFrameStrata() or nil
      f.acScale = f.GetScale and f:GetScale() or nil
      f.acPoints = {}
      local n = f.GetNumPoints and f:GetNumPoints() or 0
      for i = 1, (tonumber(n) or 0) do f.acPoints[i] = { f:GetPoint(i) } end
    end
    f:SetParent(page)
    f:ClearAllPoints()
    f.acTop, f.acFit, f.acCenter = tonumber(top) or 0, opts.fit and true or nil, opts.center and true or nil
    if f.acFit then
      DockFit(f, page)
      if not page.acFitHooked and page.HookScript then
        page.acFitHooked = true
        page:HookScript("OnSizeChanged", function(self)
          local d = self.acDockedFrame
          if d and d.acDocked == self and d.acFit then DockFit(d, self) end
        end)
      end
    else
      f:SetPoint("TOPLEFT", page, "TOPLEFT", 0, f.acTop)
      f:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
    end
    if opts.clip and page.SetClipsChildren then pcall(page.SetClipsChildren, page, true) end
    if page.GetFrameStrata and page:GetFrameStrata() then pcall(f.SetFrameStrata, f, page:GetFrameStrata()) end
    if page.GetFrameLevel and page:GetFrameLevel() then pcall(f.SetFrameLevel, f, page:GetFrameLevel() + 1) end
    f:EnableMouse(false)
    f.acDocked = page
    page.acDockedFrame = f
  else
    if not f.acDocked then return false end
    if f.acDocked.acDockedFrame == f then f.acDocked.acDockedFrame = nil end
    f:SetParent(UIParent)
    f:ClearAllPoints()
    if f.acScale then pcall(f.SetScale, f, f.acScale) end
    if f.acStrata then pcall(f.SetFrameStrata, f, f.acStrata) end
    for _, pt in ipairs(f.acPoints or {}) do
      if pt[1] then pcall(f.SetPoint, f, pt[1], pt[2] or UIParent, pt[3] or pt[1], pt[4] or 0, pt[5] or 0) end
    end
    f:EnableMouse(true)
    f.acDocked, f.acFit, f.acPoints, f.acCenter = nil, nil, nil, nil
  end
  ShowChrome(chrome, page == nil)
  return true
end

-- /비서 · 미니맵 왼쪽 클릭: 예전 창 스위치(legacy)가 켜져 있으면 예전 비서 창
function ns.OpenDefault()
  local d = MainDB()
  if d and d.legacy then
    if ns.OpenHub then ns.OpenHub() end
  else
    ns.OpenMain()
  end
end

-- 창 위치·크기·배율을 처음으로
function ns.MainReset()
  local d = MainDB()
  if not d then return end
  d.pos, d.w, d.h, d.scale = nil, nil, nil, nil
  if win then
    win:SetSize(W0, H0)
    pcall(win.SetScale, win, 1)
    win:ClearAllPoints()
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    ns.MainRelayout()
  end
end

function ns.MainSetScale(v)
  local d = MainDB()
  v = tonumber(v)
  if not (d and v) then return false end
  d.scale = v
  if win then pcall(win.SetScale, win, v) end
  return true
end

AC.Subscribe("MODULE_CHANGED", function()
  if win and win:IsShown() then
    DrawStatus()
    local pg = curCat and curPage and FindPage(curCat, curPage)
    if pg then AC.MarkPageDirty(pg.cat, pg.id) end
  end
end)
