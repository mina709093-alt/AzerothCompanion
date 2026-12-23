-- [장비] 화면: 전리품 도우미 BiS 목표를 칸별로
--   위: 갈래 탭 [공격대 전] [공격대] [지금 구간], [계산] 단추, 진행 글과 막대
--   왼쪽: 칸 줄(칸 · 지금 낀 것 → 목표 · 순위 · 얻는 곳 종류 · 상태). 줄을 누르면 오른쪽에 그 칸의 1~3위와 얻는 곳
--   갈래는 저장(db.ui.tier). 계산은 [계산]을 누를 때만(전리품 도우미 BiSStart)
local _, ns = ...
if not ns.AC then return end
local UI, G, Safe = ns.UI, ns.Gear, ns.Safe

local LIST_W, ROW_H, ROWS = 384, 18, 16
local DETAIL_X, DETAIL_W = 404, 184
local V = {}
-- (0.8.2) 지금 배치(폭 600 = 원래 값). 통합 창에서 페이지가 넓으면 목록·상세를 페이지 폭에 맞춰 넓힘
local lay = { lw = LIST_W, dx = DETAIL_X, dw = DETAIL_W }
UI.views.gear = V

local function Tier()
  local t = ns.db and ns.db.ui and ns.db.ui.tier
  return G.Tier(t)
end

local function SetTier(t)
  if ns.db and type(ns.db.ui) == "table" then ns.db.ui.tier = G.Tier(t) end
  V.selected, V.note = nil, nil -- 안내 글은 그 갈래 것이라 갈래를 바꾸면 지움
  UI.Refresh()
end

local function Cell(row, x, w, justify)
  local fs = UI.NewText(row, false, 11)
  fs:SetPoint("LEFT", row, "LEFT", x, 0)
  fs:SetWidth(w)
  fs:SetJustifyH(justify or "LEFT")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  return fs
end

local function NewRow(p, i)
  local S = UI.Skin()
  local r = CreateFrame("Button", nil, p)
  r:SetSize(LIST_W, ROW_H)
  r:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -60 - (i - 1) * ROW_H)
  local hl = r:CreateTexture(nil, "BACKGROUND")
  hl:SetAllPoints(r)
  if S then S.Solid(hl, { 1, 1, 1 }, 0) end
  r.hl = hl
  r.label = Cell(r, 4, 44)
  r.wear = Cell(r, 50, 118)
  r.arrow = Cell(r, 170, 12)
  r.target = Cell(r, 184, 118)
  r.rank = Cell(r, 304, 28)
  r.tag = Cell(r, 334, 14)
  r.state = Cell(r, 350, 34)
  r:SetScript("OnClick", function(self)
    V.selected = self.group
    Safe("칸 고르기", UI.Refresh)
  end)
  r:SetScript("OnEnter", function(self)
    if S then S.Solid(self.hl, { 1, 1, 1 }, 0.08) end
    if self.itemID then UI.ItemTip(self, self.itemID) end
  end)
  r:SetScript("OnLeave", function(self)
    if S then S.Solid(self.hl, { 1, 1, 1 }, self.group == V.selected and 0.05 or 0) end
    UI.HideTip()
  end)
  return r
end

-- 오른쪽 상세: 1~3위 블록(아이템 줄 + 얻는 곳)
local function NewBlock(p, i)
  local b = CreateFrame("Button", nil, p)
  b:SetSize(DETAIL_W, 16)
  b:SetPoint("TOPLEFT", p, "TOPLEFT", DETAIL_X, -60 - 22 - (i - 1) * 86)
  b.name = UI.NewText(b, true, 11)
  b.name:SetPoint("LEFT", b, "LEFT", 0, 0)
  b.name:SetWidth(DETAIL_W)
  if b.name.SetWordWrap then b.name:SetWordWrap(false) end
  b:SetScript("OnEnter", function(self) if self.itemID then UI.ItemTip(self, self.itemID) end end)
  b:SetScript("OnLeave", function() UI.HideTip() end)
  local S = UI.Skin()
  b.info = UI.NewText(p, false, 10, S and S.INK.label)
  b.info:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
  b.info:SetWidth(DETAIL_W)
  b.paths = UI.NewText(p, false, 10)
  b.paths:SetPoint("TOPLEFT", b.info, "BOTTOMLEFT", 0, -2)
  b.paths:SetWidth(DETAIL_W)
  if b.paths.SetWordWrap then b.paths:SetWordWrap(true) end
  return b
end

function V.Build(f)
  local p = CreateFrame("Frame", nil, f)
  p:SetPoint("TOPLEFT", f, "TOPLEFT", 0, UI.TOP)
  p:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  local S = UI.Skin()

  p.tiers = {}
  for i, t in ipairs(G.TIERS) do
    local b = UI.NewButton(p, t[2], 72, 18)
    b:SetPoint("TOPLEFT", p, "TOPLEFT", 12 + (i - 1) * 76, -2)
    b.tier = t[1]
    b:SetScript("OnClick", function(self) Safe("갈래 바꾸기", SetTier, self.tier) end)
    p.tiers[i] = b
  end
  p.calc = UI.NewButton(p, "계산", 56, 18)
  p.calc:SetPoint("TOPLEFT", p, "TOPLEFT", 12 + 3 * 76 + 8, -2)
  p.calc:SetScript("OnClick", function() Safe("계산", V.Calc) end)

  p.status = UI.NewText(p, false, 11)
  p.status:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -26)
  p.status:SetWidth(576)

  local track = p:CreateTexture(nil, "ARTWORK")
  track:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -44)
  track:SetSize(LIST_W, 4)
  local fill = p:CreateTexture(nil, "OVERLAY")
  fill:SetPoint("TOPLEFT", track, "TOPLEFT", 0, 0)
  fill:SetSize(1, 4)
  if S then
    S.Solid(track, { 1, 1, 1 }, 0.08)
    S.Solid(fill, S.INK.good, 0.9)
  end
  p.track, p.fill = track, fill

  p.rows = {}
  for i = 1, ROWS do p.rows[i] = NewRow(p, i) end

  p.dTitle = UI.NewText(p, true, 12)
  p.dTitle:SetPoint("TOPLEFT", p, "TOPLEFT", DETAIL_X, -60)
  p.dTitle:SetWidth(DETAIL_W)
  p.blocks = {}
  for i = 1, 3 do p.blocks[i] = NewBlock(p, i) end
  p:SetScript("OnSizeChanged", function(self, w) V.Layout(self, w) end)
  V.Layout(p, p:GetWidth())
  return p
end

-- (0.8.2) 페이지 폭에 맞춘 배치 (AGENTS.md 0절 "큰 화면에 작은 창을 띄우지 않기": 588폭을 왼쪽에 두지 않음)
--   폭 600 이하(따로 뜬 창)는 원래 값. 넓으면 늘어난 폭의 40%는 오른쪽 상세, 60%는 왼쪽 목록(지금 낀 것·목표 칸)에
local function Place(fs, row, x, w)
  fs:ClearAllPoints()
  fs:SetPoint("LEFT", row, "LEFT", x, 0)
  fs:SetWidth(w)
end

function V.Layout(p, w)
  w = tonumber(w) or 0
  local extra = math.max(0, math.floor(w - 600))
  local dw = DETAIL_W + math.floor(extra * 0.4)
  local lw = LIST_W + extra - (dw - DETAIL_W)
  local dx = 12 + lw + 8
  lay.lw, lay.dx, lay.dw = lw, dx, dw
  local e = lw - LIST_W
  local e1 = math.floor(e / 2)
  for i, r in ipairs(p.rows) do
    r:SetWidth(lw)
    Place(r.wear, r, 50, 118 + e1)
    Place(r.arrow, r, 170 + e1, 12)
    Place(r.target, r, 184 + e1, 118 + (e - e1))
    Place(r.rank, r, 304 + e, 28)
    Place(r.tag, r, 334 + e, 14)
    Place(r.state, r, 350 + e, 34)
  end
  p.track:SetWidth(lw)
  p.status:SetWidth(lw + 8 + dw)
  p.dTitle:ClearAllPoints()
  p.dTitle:SetPoint("TOPLEFT", p, "TOPLEFT", dx, -60)
  p.dTitle:SetWidth(dw)
  for i, b in ipairs(p.blocks) do
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", p, "TOPLEFT", dx, -60 - 22 - (i - 1) * 86)
    b:SetWidth(dw)
    b.name:SetWidth(dw)
    b.info:SetWidth(dw)
    b.paths:SetWidth(dw)
  end
  return lw, dx, dw
end
V.Lay = lay -- 시험용

-- [계산]
function V.Calc()
  local why = G.Start(Tier())
  V.note = (why ~= "ready") and (G.WHY_TEXT[why] or why) or nil
  UI.Refresh()
end

local function ShowBar(p, list)
  local ratio = 0
  if (list.need or 0) > 0 then ratio = math.min(1, (list.secured or 0) / list.need) end
  p.fill:SetWidth(math.max(1, lay.lw * ratio))
  p.fill:SetShown(ratio > 0)
end

local function ClearRows(p, from)
  for i = from, ROWS do
    local r = p.rows[i]
    r.group, r.itemID = nil, nil
    r:Hide()
  end
end

local function ShowDetail(p, row)
  for i = 1, 3 do
    local b = p.blocks[i]
    local it = row and row.items[i]
    if it then
      b.itemID = it.id
      b.name:SetText(("%s %s %s"):format(G.RankBadge(it.rank), G.Colored(it.id, it.name, it.quality), G.Tag(it)))
      b.info:SetText(("점수 %.1f · %s"):format(tonumber(it.score) or 0, it.stateText or "") .. (it.makeable and " · 바로 제작" or ""))
      local lines = {}
      for _, path in ipairs(it.paths or {}) do
        lines[#lines + 1] = "· " .. (path.text or path.type or "?")
        if #lines >= 3 then break end
      end
      b.paths:SetText(#lines > 0 and table.concat(lines, "\n") or "· 얻는 곳: 자료에 없음")
      b:Show(); b.info:Show(); b.paths:Show()
    else
      b.itemID = nil
      b:Hide(); b.info:Hide(); b.paths:Hide()
    end
  end
  p.dTitle:SetText(row and (row.label .. " 후보") or "줄을 누르면 1~3위와 얻는 곳이 나옵니다.")
end

function V.Refresh(p)
  local S = UI.Skin()
  local tier = Tier()
  for _, b in ipairs(p.tiers) do
    local fs = b.GetFontString and b:GetFontString()
    if fs and S then UI.Color(fs, b.tier == tier and S.INK.title or S.INK.off) end
  end
  local list, why = G.List(tier)
  if not list or not list.ready then
    ClearRows(p, 1)
    ShowDetail(p, nil)
    p.fill:SetShown(false)
    local blocked = list and ns.Auto and ns.Auto.On() and ns.Auto.Blocked(list.tier)
    local msg = blocked or list and ((ns.Auto and ns.Auto.On() and list.tier ~= "raid") and "계산하는 중입니다(자동 계산). 잠시 뒤 채워집니다. 바로 하려면 [계산]을 누르세요."
      or "아직 계산하지 않았습니다. [계산]을 누르면 목록을 만듭니다.") or (G.WHY_TEXT[why] or why)
    p.status:SetText(V.note or msg)
    p.calc:SetShown(list ~= nil)
    return
  end
  p.calc:SetShown(true)
  V.note = nil
  local head = G.ProgressText(list)
  if (list.loading or 0) > 0 then head = head .. (" · 정보를 못 받은 아이템 %d개(다시 [계산])"):format(list.loading) end
  p.status:SetText(head)
  ShowBar(p, list)
  local sel
  local n = 0
  for _, raw in ipairs(list.groups or {}) do
    n = n + 1
    if n > ROWS then break end
    local row = G.Row(raw)
    local r = p.rows[n]
    r.group = row.group
    r.itemID = row.target and row.target.id
    r.label:SetText(row.label)
    r.wear:SetText(row.wearing)
    r.arrow:SetText(row.done and "" or "→")
    if row.target then
      r.target:SetText(G.Colored(row.target.id, row.target.name, row.target.quality))
      r.rank:SetText(G.RankBadge(row.target.rank))
      r.tag:SetText(G.Tag(row.target))
    else
      r.target:SetText("|cff808080자료 없음|r")
      r.rank:SetText("")
      r.tag:SetText("")
    end
    r.state:SetText(row.state or "")
    if S then S.Solid(r.hl, { 1, 1, 1 }, row.group == V.selected and 0.05 or 0) end
    r:Show()
    if row.group == V.selected then sel = row end
  end
  ClearRows(p, n + 1)
  if n == 0 then p.status:SetText(head .. " · 찾은 후보가 없습니다.") end
  ShowDetail(p, sel)
end

-- 전리품 도우미가 바뀌면(BiS 계산 끝, 장비·가방) 창이 열려 있을 때만 갱신
ns.onLogin[#ns.onLogin + 1] = function()
  local L = G.Loot()
  if L and type(L.OnChange) == "function" then
    pcall(L.OnChange, function() UI.Queue() end)
  end
end

-- (0.9.0) 통합 메인 창 아이템 › 업그레이드 [칸별 목표] = 코어 공통 틀 목록+상세 카드 (AGENTS.md 0-0절, 14_PAGE_KIT.md)
--   도구줄: 갈래 알약 [공격대 전][공격대][지금 구간] + 오른쪽 [계산] / 숫자 칸: BiS 확보 · 착용 · 남은 칸
--   목록: 칸 · 목표(색 이름) / 지금 낀 것 · 순위 · 상태 알약 · 상세: 그 칸 1~3위(점수·상태·얻는 곳) + 목표의 얻는 곳 글
--   (0.10.0) 1~3위를 누르면 그 후보 기준. 제작품이면 내 숙련·배우는 곳·재료·비용 줄과 [전문기술에서 보기]·[구할 것에 넣기]
--   계산은 [계산]을 누를 때만(전리품 도우미 BiSStart), 갈래는 db.ui.tier (예전 화면과 같음)
local KV = {}
V.Kit = KV
local function TT() local s = ns.AC.Get("Skin") return s and s.T end

function KV.Build(parent, pg)
  local K = UI.Kit()
  pg.P = K.ListDetail(parent, {
    toolbar = true, stats = 3, listTitle = "칸별 목표", detailTitle = "후보 1~3위", ratio = 0.58,
    list = { twoLine = true, rightW = 30, empty = "",
      onSelect = function(it) V.selected = it.key KV.Draw(pg, true) end,
      onEnter = function(row, it) if it.itemID then UI.ItemTip(row, it.itemID) end end,
      onLeave = function() UI.HideTip() end },
  })
  pg.calc = pg.P.toolbar:SetPrimary("계산", function() V.Calc() KV.Draw(pg, true) end, 90)
end

function KV.Draw(pg, keepOff)
  local T = TT()
  local P = pg.P
  local tier = Tier()
  local pills = {}
  for _, t in ipairs(G.TIERS) do pills[#pills + 1] = { t[1], t[2] } end
  P.toolbar:SetPills(pills, tier, function(key)
    if ns.db and type(ns.db.ui) == "table" then ns.db.ui.tier = G.Tier(key) end
    V.selected, V.note = nil, nil
    KV.Draw(pg)
  end)
  local list, why = G.List(tier)
  pg.calc:SetShown(list ~= nil)
  if not list or not list.ready then
    local blocked = list and ns.Auto and ns.Auto.On() and ns.Auto.Blocked(list.tier)
    local msg = blocked or list and ((ns.Auto and ns.Auto.On() and list.tier ~= "raid") and "계산하는 중입니다(자동 계산). 잠시 뒤 채워집니다. 바로 하려면 [계산]을 누르세요."
      or "아직 계산하지 않았습니다. [계산]을 누르면 목록을 만듭니다.") or (G.WHY_TEXT[why] or why)
    P.stats:Set(1, "BiS 확보", "-", "계산 전", T.muted)
    P.stats:Set(2, "착용", "-", "", T.muted)
    P.stats:Set(3, "남은 칸", "-", "", T.muted)
    P.list:SetEmpty(V.note or msg)
    P.list:SetItems({})
    P.detail:ShowItem({ empty = V.note or msg })
    pg.count = 0
    return
  end
  V.note = nil
  local need, sec = list.need or 0, list.secured or 0
  P.stats:Set(1, "BiS 확보", ("%d / %d"):format(sec, need), "칸 " .. need .. "개 중", sec > 0 and T.success or T.text)
  P.stats:Set(2, "착용", tostring(list.worn or 0), "지금 낀 BiS", T.text)
  P.stats:Set(3, "남은 칸", tostring(math.max(0, need - sec)),
    (list.loading or 0) > 0 and ("정보를 못 받은 아이템 %d개(다시 [계산])"):format(list.loading) or "목표까지", need - sec > 0 and T.warning or T.success)
  local items, sel = {}, nil
  for _, raw in ipairs(list.groups or {}) do
    local row = G.Row(raw)
    local tgt = row.target
    local st = ns.Str(row.state) or ""
    items[#items + 1] = { key = row.group, row = row, itemID = tgt and tgt.id,
      title = row.label .. "  " .. (tgt and G.Colored(tgt.id, tgt.name, tgt.quality) or "|cff808080자료 없음|r"),
      sub = "지금: " .. row.wearing .. ((tgt and tgt.makeable) and " · |cff8fd3c1바로 제작|r" or ""), right = tgt and G.RankBadge(tgt.rank) or nil,
      pill = st ~= "" and { st:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""), row.done and T.success or T.text2 } or nil }
    if row.group == V.selected then sel = items[#items] end
  end
  P.list:SetEmpty(G.ProgressText(list) .. " · 찾은 후보가 없습니다.")
  if not sel then sel = items[1] end
  P.list.sel = sel and sel.key
  P.list:SetItems(items, keepOff)
  pg.count = #items
  if not sel then P.detail:ShowItem({ empty = "칸을 고르면 1~3위와 얻는 곳이 나옵니다." }) return end
  local row = sel.row
  local cands = {}
  -- (0.10.0) 1~3위 중 고른 후보(V.pick, 칸이 바뀌면 목표). 상세의 얻는 곳·제작 정보·단추는 이 후보 기준
  local pick
  if V.pickGroup ~= row.group then V.pick, V.pickGroup = nil, row.group end
  for i = 1, 3 do
    local it = row.items[i]
    if it then
      local p1 = it.paths and it.paths[1]
      cands[#cands + 1] = { key = it.id, itemID = it.id,
        title = G.RankBadge(it.rank) .. " " .. G.Colored(it.id, it.name, it.quality) .. " " .. G.Tag(it),
        sub = ("점수 %.1f · %s"):format(tonumber(it.score) or 0, it.stateText or "") .. (p1 and (" · " .. (p1.text or p1.type or "?")) or ""),
        pill = it.makeable and { "바로 제작", T.success } or nil }
      if it.id == V.pick then pick = it end
    end
  end
  local tgt = row.target
  pick = pick or tgt
  local lines = {}
  for _, path in ipairs(pick and pick.paths or {}) do
    lines[#lines + 1] = "· " .. (path.text or path.type or "?")
    if #lines >= 3 then break end
  end
  local kv = { { "상태", (ns.Str(row.state) or "-"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""), row.done and T.success or nil } }
  local cp = G.CraftPath(pick)
  for _, e in ipairs(G.CraftKV(cp)) do kv[#kv + 1] = { e[1], e[2], e[3] and T[e[3]] or nil } end
  local btns
  if cp and G.CraftService() and pick then
    local id = pick.id
    btns = { { "전문기술에서 보기", "primary", function() G.CraftOpen(id) end, 128 } }
    if cp.hasProf ~= false and not (cp.learned and (type(cp.reagents) ~= "table" or cp.makeable)) then
      btns[#btns + 1] = { "구할 것에 넣기", "secondary", function()
        ns.Print(G.CraftWant(id))
        KV.Draw(pg, true)
      end, 110 }
    end
  end
  local who = (pick and tgt and pick.id ~= tgt.id) and "고른 후보 얻는 곳" or "목표 얻는 곳"
  P.detail:ShowItem({ title = row.label .. " 후보", sub = "지금: " .. row.wearing,
    kv = kv,
    text = #lines > 0 and (who .. "\n" .. table.concat(lines, "\n")) or (who .. ": 자료에 없음"),
    listTitle = "1~3위 · 누르면 그 후보 기준으로 보기", list = cands, listSel = pick and pick.id,
    onPick = function(it) V.pick = it.key KV.Draw(pg, true) end,
    onEnter = function(r, it) if it.itemID then UI.ItemTip(r, it.itemID) end end,
    onLeave = function() UI.HideTip() end, buttons = btns })
end

if UI.Kit() and type(ns.AC.RegisterPagePart) == "function" then
  local def = UI.PAGES.gear
  ns.AC.RegisterPagePart(def.cat, def.id, def.part, { title = def.partTitle, order = def.partOrder,
    pageTitle = def.title, pageOrder = def.order, module = ns.MODULE_ID,
    build = function(parent, p) KV.pg = p Safe("칸별 목표 화면", KV.Build, parent, p) end,
    onShow = function() UI.NoteNative("gear") end,
    refresh = function(p) Safe("칸별 목표 갱신", KV.Draw, p, true) end })
  ns.onLogin[#ns.onLogin + 1] = function()
    local L = G.Loot()
    if L and type(L.OnChange) == "function" then
      pcall(L.OnChange, function() if type(ns.AC.MarkPageDirty) == "function" then pcall(ns.AC.MarkPageDirty, def.cat, def.id) end end)
    end
  end
end
