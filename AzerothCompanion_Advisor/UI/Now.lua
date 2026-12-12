-- (0.2.0) [지금 할 일] 화면: 묶음 5개(지금 퀘스트·장비 퀘스트·지금 제작·던전과 노릴 아이템·최종 목표), 각 최대 3줄
--   자료는 Now.lua(N.All). 아이템 줄에 마우스를 올리면 툴팁. BiS 묶음 제목 오른쪽 [장비]는 [장비] 화면으로.
--   (0.3.0) 줄에 마우스를 올리면 이유 한 줄(Now.lua why)과 "누르면: …", 누르면 그 창을 엶(UI.Go: 길잡이 창·[장비]·제작 비서 창).
--   보여 주기만 합니다(안내 시작·목표 바꾸기 없음). 창이 열려 있을 때만 갱신(전투 중이면 끝난 뒤).
local _, ns = ...
if not ns.AC then return end
local UI, N, Safe = ns.UI, ns.Now, ns.Safe

local GROUP_H, LINE_H, WIDTH = 70, 16, 576
local V = {}
UI.views.now = V

local function NewGroup(p, i)
  local S = UI.Skin()
  local g = {}
  local top = -4 - (i - 1) * GROUP_H
  g.title = UI.NewText(p, true, 12, S and S.INK.label)
  g.title:SetPoint("TOPLEFT", p, "TOPLEFT", 12, top)
  g.title:SetWidth(WIDTH - 70)
  g.go = UI.NewButton(p, "장비", 56, 16)
  g.go:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, top + 2)
  g.go:SetScript("OnClick", function(self) if self.view then Safe("화면 이동", UI.Open, self.view) end end)
  g.lines = {}
  for j = 1, N.MAX do
    local b = CreateFrame("Button", nil, p)
    b:SetSize(WIDTH, LINE_H)
    b:SetPoint("TOPLEFT", p, "TOPLEFT", 12, top - 18 - (j - 1) * LINE_H)
    b.text = UI.NewText(b, false, 11)
    b.text:SetPoint("LEFT", b, "LEFT", 8, 0)
    b.text:SetWidth(WIDTH - 8)
    if b.text.SetWordWrap then b.text:SetWordWrap(false) end
    -- (0.3.0) 툴팁에 이유·누르면 열 곳, 누르면 그 창(UI.Go, 안내는 시작하지 않음)
    b:SetScript("OnEnter", function(self)
      if self.itemID or self.why or self.go then UI.LineTip(self, self.itemID, { self.why }, self.go) end
    end)
    b:SetScript("OnClick", function(self) if self.go then Safe("줄 누름", UI.Go, self.go) end end)
    b:SetScript("OnLeave", function() UI.HideTip() end)
    g.lines[j] = b
  end
  return g
end

function V.Build(f)
  local p = CreateFrame("Frame", nil, f)
  p:SetPoint("TOPLEFT", f, "TOPLEFT", 0, UI.TOP)
  p:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  p.groups = {}
  for i = 1, 5 do p.groups[i] = NewGroup(p, i) end
  return p
end

local function ShowGroup(g, data)
  local S = UI.Skin()
  local title = data and data.title or ""
  if data and data.more then title = title .. ("  |cffa8a8a8(외 %d개)|r"):format(data.more) end
  g.title:SetText(title)
  g.go.view = data and data.go or nil
  g.go:SetShown(g.go.view ~= nil)
  for j, b in ipairs(g.lines) do
    local l = data and data.lines[j]
    if l then
      b.itemID = l.itemID
      b.why, b.go = l.why, l.go or (data and data.click)
      b.text:SetText(l.text or "")
      if S then UI.Color(b.text, S.INK.text) end
      b:Show()
    elseif j == 1 and data and data.empty then
      b.itemID = nil
      b.why, b.go = nil, nil
      b.text:SetText(data.empty)
      if S then UI.Color(b.text, S.INK.off) end
      b:Show()
    else
      b.itemID = nil
      b.why, b.go = nil, nil
      b:Hide()
    end
  end
end

function V.Refresh(p)
  local ok, all = pcall(N.All)
  if not ok or type(all) ~= "table" then
    ns.errors = ns.errors + 1
    ns.lastError = "지금 할 일: " .. tostring(all)
    all = {}
  end
  for i, g in ipairs(p.groups) do ShowGroup(g, all[i]) end
end

-- 갱신 계기: 제작 계획 변경(코어 알림), 퀘스트 기록 변경(1초 모아서). BiS·장비는 UI/Gear.lua의 OnChange가 같이 처리
local pending = false
local function soon()
  if pending then return end
  pending = true
  local function run() pending = false; UI.Queue() end
  if C_Timer and C_Timer.After then C_Timer.After(1, run) else run() end
end
V.Soon = soon

ns.onLogin[#ns.onLogin + 1] = function()
  if type(ns.AC.Subscribe) == "function" then
    pcall(ns.AC.Subscribe, "CRAFT_PLAN_CHANGED", function() UI.Queue() end)
  end
  local f = CreateFrame("Frame")
  pcall(f.RegisterEvent, f, "QUEST_LOG_UPDATE")
  f:SetScript("OnEvent", function() if UI.IsShown() then soon() end end)
end

-- (0.9.2) 코어 공통 페이지 틀(Get("Kit"))이 있으면 홈 › 지금 할 일을 카드 페이지로 새로 그림(이 창을 붙이지 않음, AGENTS.md 0-0절)
--   위 알약: [전체] + 묶음 5개 · 숫자 칸 5(묶음별 개수) · 왼쪽 목록(전체면 묶음 제목 줄 + 묶음마다 KP.PER줄) · 오른쪽 자세히(이유, [그 창 열기])
--   보여 주기만 합니다(안내 시작·목표 바꾸기 없음). 단추는 예전 줄 누르기와 같은 곳(UI.Go)을 엽니다.
local KP = {}
V.Kit = KP
KP.MAXN, KP.PER = 20, 4
local SHORT = { quest = "퀘스트", gearquest = "장비 퀘스트", craft = "제작", dungeon = "던전", final = "최종 목표" }
local NOTE = { quest = "길잡이 다음 단계", gearquest = "지금 구간 BiS 보상", craft = "제작 계획·BiS 제작품", dungeon = "노릴 드롭", final = "공격대 전 BiS" }
local function T_() local s = ns.AC.Get("Skin") return s and s.T end
local function Key(g, i) return g.key or ("g" .. i) end
local function Count(g) return g and ((#(g.lines or {})) + (g.more or 0)) or 0 end

function KP.Build(parent, pg)
  local K = UI.Kit()
  pg.P = K.ListDetail(parent, {
    toolbar = true, stats = 5, listTitle = "지금 할 일", detailTitle = "자세히", ratio = 0.58,
    list = { twoLine = false, rightW = 90, empty = "",
      onSelect = function(it)
        if it.head then
          pg.tab = it.gkey
          if ns.db and type(ns.db.ui) == "table" then ns.db.ui.nowTab = it.gkey end
          pg.sel = nil
        else
          pg.sel = it.key
        end
        KP.Draw(pg, not it.head)
      end,
      onEnter = function(row, it)
        if it.l and (it.l.itemID or it.l.why) then UI.LineTip(row, it.l.itemID, { it.l.why }, nil) end
      end,
      onLeave = function() UI.HideTip() end },
  })
end

local function Tab(pg)
  local t = pg.tab or (ns.db and type(ns.db.ui) == "table" and ns.db.ui.nowTab) or "all"
  if t == "all" then return t end
  for i, g in ipairs(pg.all or {}) do if Key(g, i) == t then return t end end
  return "all"
end

function KP.Refresh(pg, keepOff)
  local ok, all = pcall(N.All, KP.MAXN)
  if not ok or type(all) ~= "table" then
    ns.errors = (ns.errors or 0) + 1
    ns.lastError = "지금 할 일: " .. tostring(all)
    all = {}
  end
  pg.all = all
  KP.Draw(pg, keepOff)
end

function KP.Draw(pg, keepOff)
  local T = T_()
  local all = pg.all or {}
  local tab = Tab(pg)
  pg.tab = tab
  -- 알약·숫자 칸
  local pills = { { "all", "전체" } }
  for i, g in ipairs(all) do
    local k = Key(g, i)
    pills[#pills + 1] = { k, (SHORT[k] or g.title or k) .. " " .. Count(g) }
    pg.P.stats:Set(i, SHORT[k] or g.title or k, tostring(Count(g)), (Count(g) == 0 and "없음") or NOTE[k] or "",
      Count(g) > 0 and T.accent or T.muted)
  end
  for i = #all + 1, 5 do pg.P.stats:Set(i, "", "-", "", T.muted) end
  pg.P.toolbar:SetPills(pills, tab, function(key)
    pg.tab = key
    if ns.db and type(ns.db.ui) == "table" then ns.db.ui.nowTab = key end
    pg.sel = nil
    KP.Draw(pg)
  end)
  -- 목록
  local items, first, selIt = {}, nil, nil
  for i, g in ipairs(all) do
    local k = Key(g, i)
    if tab == "all" or tab == k then
      local lines = g.lines or {}
      local per = tab == "all" and KP.PER or #lines
      local hidden = math.max(0, #lines - per) + (g.more or 0)
      if tab == "all" then
        items[#items + 1] = { key = "h:" .. k, head = true, gkey = k, title = g.title or k,
          right = hidden > 0 and ("외 %d개 ›"):format(hidden) or nil }
      end
      if #lines == 0 then
        items[#items + 1] = { key = k .. ":empty", g = g, title = g.empty or "표시할 것이 없습니다.", dim = true }
      end
      for j = 1, math.min(per, #lines) do
        local l = lines[j]
        local it = { key = k .. ":" .. j .. ":" .. tostring(l.itemID or l.text), g = g, l = l, title = l.text or "?",
          dot = T.accent }
        items[#items + 1] = it
        first = first or it
        if it.key == pg.sel then selIt = it end
      end
    end
  end
  local listTitle = "지금 할 일"
  for i, g in ipairs(all) do if tab ~= "all" and Key(g, i) == tab then listTitle = g.title or tab end end
  pg.P.listCard:SetTitle(listTitle)
  pg.P.list:SetEmpty("표시할 것이 없습니다.")
  selIt = selIt or first
  pg.sel = selIt and selIt.key or nil
  pg.P.list.sel = pg.sel
  pg.P.list:SetItems(items, keepOff)
  pg.count = #items
  -- 상세
  if not selIt then
    local why
    for _, g in ipairs(all) do if g.empty then why = g.empty break end end
    pg.P.detail:ShowItem({ empty = why or "지금 할 일이 없습니다." })
    return
  end
  local l, g = selIt.l, selIt.g
  local kv = { { "묶음", g.title or "?" } }
  local go = l.go or g.click
  if go and go.label then kv[#kv + 1] = { "누르면", go.label } end
  local buttons = {}
  if go then
    buttons[#buttons + 1] = { (go.view == "gear" and "칸별 목표 보기") or (go.slash and "제작 비서 열기") or "퀘스트 길잡이 열기", "primary",
      function() Safe("줄 누름", UI.Go, go) end, 150 }
  end
  if g.go and g.go ~= (go and go.view) then
    buttons[#buttons + 1] = { "장비 화면", "secondary", function() Safe("화면 이동", UI.Open, g.go) end, 100 }
  end
  pg.P.detail:ShowItem({ title = l.text or "?", sub = g.title, kv = kv,
    text = l.why or "이 줄에 대한 이유 글이 없습니다.", buttons = buttons })
end

if UI.Kit() and type(ns.AC.RegisterPage) == "function" then
  local def = UI.PAGES.now
  ns.AC.RegisterPage(def.cat, def.id, { title = def.title, order = def.order, module = ns.MODULE_ID, tick = false,
    build = function(parent, pg) KP.pg = pg Safe("지금 할 일 화면", KP.Build, parent, pg) end,
    onShow = function() UI.NoteNative("now") end,
    refresh = function(pg) Safe("지금 할 일 갱신", KP.Refresh, pg, true) end })
  local function dirty()
    if type(ns.AC.MarkPageDirty) == "function" then pcall(ns.AC.MarkPageDirty, def.cat, def.id) end
  end
  local ev = CreateFrame("Frame")
  for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "PLAYER_LEVEL_UP", "PLAYER_EQUIPMENT_CHANGED" }) do pcall(ev.RegisterEvent, ev, e) end
  ev:SetScript("OnEvent", dirty)
  ns.onLogin[#ns.onLogin + 1] = function()
    if type(ns.AC.Subscribe) == "function" then pcall(ns.AC.Subscribe, "CRAFT_PLAN_CHANGED", dirty) end
    local L = ns.Gear and ns.Gear.Loot and ns.Gear.Loot()
    if L and type(L.OnChange) == "function" then pcall(L.OnChange, dirty) end
  end
end
