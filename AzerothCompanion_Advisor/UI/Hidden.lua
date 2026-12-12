-- (0.3.0) [숨은 퀘스트] 화면: 묶음 3개(직업 퀘스트·숨은·추천 퀘스트·지금 레벨 던전), 각 최대 4줄
--   자료는 Hidden.lua(H.All). 줄에 마우스를 올리면 이유·상태와 "누르면: …"(UI.LineTip), 누르면 그 창을 엶(UI.Go: /kqg 직업·추천·던전).
--   보여 주기만 합니다(안내 시작 없음). 창이 열려 있을 때만 갱신(전투 중이면 끝난 뒤, UI.Queue).
local _, ns = ...
if not ns.AC then return end
local UI, H, Safe = ns.UI, ns.Hidden, ns.Safe

local LINE_H, WIDTH = 16, 576
local GROUP_H = 18 + H.MAX * LINE_H + 14
local V = {}
UI.views.hidden = V

local function NewGroup(p, i)
  local S = UI.Skin()
  local g = {}
  local top = -4 - (i - 1) * GROUP_H
  g.title = UI.NewText(p, true, 12, S and S.INK.label)
  g.title:SetPoint("TOPLEFT", p, "TOPLEFT", 12, top)
  g.title:SetWidth(WIDTH)
  g.lines = {}
  for j = 1, H.MAX do
    local b = CreateFrame("Button", nil, p)
    b:SetSize(WIDTH, LINE_H)
    b:SetPoint("TOPLEFT", p, "TOPLEFT", 12, top - 18 - (j - 1) * LINE_H)
    b.text = UI.NewText(b, false, 11)
    b.text:SetPoint("LEFT", b, "LEFT", 8, 0)
    b.text:SetWidth(WIDTH - 8)
    if b.text.SetWordWrap then b.text:SetWordWrap(false) end
    b:SetScript("OnEnter", function(self) if self.tip or self.go then UI.LineTip(self, nil, self.tip, self.go) end end)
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
  for i = 1, 3 do p.groups[i] = NewGroup(p, i) end
  return p
end

local function ShowGroup(g, data)
  local S = UI.Skin()
  local title = data and data.title or ""
  if data and data.more then title = title .. ("  |cffa8a8a8(외 %d개)|r"):format(data.more) end
  g.title:SetText(title)
  for j, b in ipairs(g.lines) do
    local l = data and data.lines[j]
    if l then
      b.tip = l.tip
      b.go = l.go or (data and data.click)
      b.text:SetText(l.text or "")
      if S then UI.Color(b.text, S.INK.text) end
      b:Show()
    elseif j == 1 and data and data.empty then
      b.tip = nil
      b.go = nil
      b.text:SetText(data.empty)
      if S then UI.Color(b.text, S.INK.off) end
      b:Show()
    else
      b.tip = nil
      b.go = nil
      b:Hide()
    end
  end
end

function V.Refresh(p)
  local ok, all = pcall(H.All)
  if not ok or type(all) ~= "table" then
    ns.errors = ns.errors + 1
    ns.lastError = "숨은 퀘스트: " .. tostring(all)
    all = {}
  end
  for i, g in ipairs(p.groups) do ShowGroup(g, all[i]) end
end
-- 갱신 계기: 퀘스트 기록 변경은 UI/Now.lua의 QUEST_LOG_UPDATE(창이 열려 있을 때 1초 묶음 → UI.Queue)가 지금 화면을 다시 그림

-- (0.9.0) 통합 메인 창 모험 › 숨은 퀘스트 = 코어 공통 틀 목록+상세 카드 페이지 (AGENTS.md 0-0절, research/main_ui/14_PAGE_KIT.md)
--   도구줄: 묶음 알약 [직업 퀘스트 n] [숨은·추천 n] [지금 레벨 던전 n] (고른 묶음은 db.ui.hiddenTab)
--   목록: 이름 + 둘째 줄(위치·단계·보상·준비) + 상태 알약 · 상세: 이름·묶음, 값 줄(상태·위치·보상 등), 이유 글, [그 화면에서 보기]
--   보여 주기만 합니다(안내 시작 없음). 단추는 예전 줄 누르기와 같은 곳(UI.Go)을 엽니다. 추천·던전은 그 항목을 미리 골라 둡니다.
local KP = {}
V.Kit = KP
KP.MAXN = 50
local TABS = { { "class", "직업 퀘스트" }, { "rec", "숨은·추천" }, { "dungeon", "지금 레벨 던전" } }
local function T_() local s = ns.AC.Get("Skin") return s and s.T end

local function StatePill(key, l)
  local T = T_()
  if key == "class" then
    local c = ({ ready = T.gold, doing = T.info, go = T.success, check = T.warning, pre = T.muted, soon = T.muted })[l.state] or T.muted
    return { l.tag or "?", c }
  elseif key == "rec" then
    local c = ({ progress = T.info, none = T.text2, unknown = T.muted })[l.state] or T.muted
    return { H.REC_STATE[l.state] or "?", c }
  else
    return { l.fit == "good" and "지금 좋음" or "곧", l.fit == "good" and T.success or T.warning }
  end
end

local function Sub(key, l)
  if key == "class" then return l.where end
  if key == "rec" then
    local p = {}
    if l.tag then p[#p + 1] = l.tag end
    for _, x in ipairs(l.info or {}) do p[#p + 1] = x end
    return table.concat(p, " · ")
  end
  return table.concat(l.info or {}, " · ")
end

function KP.Build(parent, pg)
  local K = UI.Kit()
  pg.P = K.ListDetail(parent, {
    toolbar = true, listTitle = "숨은 퀘스트", detailTitle = "자세히", ratio = 0.55,
    list = { twoLine = true, empty = "",
      onSelect = function(it) pg.sel = it.key KP.Draw(pg, true) end,
      onEnter = function(row, it) if it.l and it.l.tip then UI.LineTip(row, nil, it.l.tip, nil) end end,
      onLeave = function() UI.HideTip() end },
  })
end

local function Tab()
  local t = ns.db and type(ns.db.ui) == "table" and ns.db.ui.hiddenTab
  for _, d in ipairs(TABS) do if d[1] == t then return t end end
  return "class"
end

function KP.Refresh(pg)
  local ok, all = pcall(H.All, KP.MAXN)
  if not ok or type(all) ~= "table" then
    ns.errors = (ns.errors or 0) + 1
    ns.lastError = "숨은 퀘스트: " .. tostring(all)
    all = {}
  end
  pg.all = all
  KP.Draw(pg, true)
end

function KP.Draw(pg, keepOff)
  local T = T_()
  local all = pg.all or {}
  local byKey = {}
  for _, g in ipairs(all) do byKey[g.key] = g end
  local tab = Tab()
  local pills = {}
  for _, d in ipairs(TABS) do
    local g = byKey[d[1]]
    local n = g and ((#g.lines) + (g.more or 0)) or 0
    pills[#pills + 1] = { d[1], d[2] .. " " .. n }
  end
  pg.P.toolbar:SetPills(pills, tab, function(key)
    if ns.db and type(ns.db.ui) == "table" then ns.db.ui.hiddenTab = key end
    pg.sel = nil
    KP.Draw(pg)
  end)
  local g = byKey[tab] or { lines = {} }
  pg.P.listCard:SetTitle(g.title or "숨은 퀘스트")
  local items, selL = {}, nil
  for i, l in ipairs(g.lines or {}) do
    local key = tab .. ":" .. tostring(l.key or l.id or l.name or i)
    local sub = Sub(tab, l)
    items[#items + 1] = { key = key, l = l, title = l.name or ns.Str(l.text) or "?", sub = (sub and sub ~= "") and sub or nil,
      pill = StatePill(tab, l), dim = tab == "class" and (l.state == "pre" or l.state == "soon") }
    if key == pg.sel then selL = items[#items] end
  end
  pg.P.list:SetEmpty(g.empty or "표시할 것이 없습니다.")
  if not selL then selL = items[1] end
  pg.P.list.sel = selL and selL.key
  pg.P.list:SetItems(items, keepOff)
  pg.count = #items
  if not selL then
    pg.P.detail:ShowItem({ empty = g.empty or "표시할 것이 없습니다." })
    return
  end
  local l = selL.l
  local pill = selL.pill
  local kv, text, btn = {}, nil, nil
  if tab == "class" then
    kv[#kv + 1] = { "상태", pill[1], pill[2] }
    if l.where then kv[#kv + 1] = { "위치", l.where } end
    text = H.CLASS_TIP[l.state]
    btn = { "직업 퀘스트 목록 (채팅)", "secondary", function() UI.Go(H.CLICK.class) end, 170 }
  elseif tab == "rec" then
    kv[#kv + 1] = { "상태", pill[1], pill[2] }
    if l.tag then kv[#kv + 1] = { "분류", l.tag } end
    for _, x in ipairs(l.info or {}) do
      if not x:find("^보상 ") then kv[#kv + 1] = { "진행", x } end
    end
    if l.reward and l.reward ~= "" then kv[#kv + 1] = { "보상", l.reward, T.gold } end
    if l.tags then kv[#kv + 1] = { "꼬리표", l.tags } end
    text = l.why
    btn = { "추천에서 보기", "primary", function()
      local Q = rawget(_G, "KQG")
      local R = type(Q) == "table" and Q.RecAPI
      if R and l.key then pcall(function() local d = R.DB() if d then d.sel = l.key end end) end
      UI.Go(H.CLICK.rec)
    end, 130 }
  else
    kv[#kv + 1] = { "판정", l.fitText or pill[1], pill[2] }
    if l.total and l.total > 0 then kv[#kv + 1] = { "퀘스트", ("%d / %d 완료"):format(l.done or 0, l.total) } end
    if l.ready then kv[#kv + 1] = { "준비", l.ready, l.ready:find("^준비 끝") and T.success or T.warning } end
    btn = { "던전에서 보기", "primary", function()
      local Q = rawget(_G, "KQG")
      local D = type(Q) == "table" and Q.DungeonAPI
      if D and l.key then pcall(D.SetSel, l.key) end
      UI.Go(H.CLICK.dungeon)
    end, 130 }
  end
  pg.P.detail:ShowItem({ title = selL.title, sub = g.title, kv = kv, text = text,
    buttons = { btn } })
end

if UI.Kit() and type(ns.AC.RegisterPage) == "function" then
  local def = UI.PAGES.hidden
  ns.AC.RegisterPage(def.cat, def.id, { title = def.title, order = def.order, module = ns.MODULE_ID, tick = false,
    build = function(parent, pg) KP.pg = pg Safe("숨은 퀘스트 화면", KP.Build, parent, pg) end,
    onShow = function() UI.NoteNative("hidden") end,
    refresh = function(pg) Safe("숨은 퀘스트 갱신", KP.Refresh, pg) end })
  local ev = CreateFrame("Frame")
  for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "PLAYER_LEVEL_UP" }) do pcall(ev.RegisterEvent, ev, e) end
  ev:SetScript("OnEvent", function()
    if type(ns.AC.MarkPageDirty) == "function" then pcall(ns.AC.MarkPageDirty, def.cat, def.id) end
  end)
end
