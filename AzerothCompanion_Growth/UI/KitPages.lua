-- (0.8.0) 성장 메뉴 + 아이템 › 업그레이드 [레벨 순] = 코어 공통 페이지 틀(AzerothCompanion.Get("Kit")) 카드 페이지 (AGENTS.md 0-0절)
--   예전 창(UI/Main.lua)을 메인 창에 붙이지 않고 새로 그립니다. 자료는 예전 화면과 같은 함수(Talent·Record·Level·Spell·Gear)를 씁니다.
--   특성    : 숫자 칸(남은 점수·찍은 점수·다음 추천) + "특성 나무" 카드 안에 줄기 3개 칸 그림 + 오른쪽 레일(다음 추천·고른 칸)
--   찍은 순서: 숫자 칸 + 내가 찍은 순서 목록(최근이 위, 넘기기) + 상세(고른 칸·추천 순서 다음 칸들)
--   레벨    : 숫자 칸(지금 레벨·경험치·다음 레벨까지·레벨당 평균) + 앞으로·지난 기록 목록 + 상세
--   주문    : 숫자 칸(지금 배울 수 있음·비용·상급자 기록) + 레벨별 묶음 목록 + 상세
--   레벨 순 : (업그레이드 작은 탭) 숫자 칸(확보·착용·남은 목표) + 레벨별 목록 + 상세([칸별 목표 보기])
--   보여 주기만 합니다(특성을 찍지 않음). 전투 중에는 열지 않음(secure).
local _, ns = ...
if not ns.AC or not ns.UI then return end
local UI, Safe = ns.UI, ns.Safe

local KP = {}
ns.KitPages = KP

local function Kit()
  if type(ns.AC.Get) ~= "function" then return nil end
  local ok, k = pcall(ns.AC.Get, "Kit")
  return ok and type(k) == "table" and k or nil
end
KP.Kit = Kit
function KP.Active() return Kit() ~= nil and type(ns.AC.RegisterPage) == "function" end
local function T_() local s = ns.AC.Get("Skin") return s and s.T end
local function S_() return ns.AC.Get("Skin") end

KP.pages = {}
local function Dirty()
  if type(ns.AC.MarkPageDirty) ~= "function" then return end
  for _, t in ipairs(UI.TABS) do pcall(ns.AC.MarkPageDirty, UI.Target(t[1])) end
end
KP.Dirty = Dirty

-- 특성 자료 읽기(예전 UI.Refresh 머리와 같음): res, 머리 글, 추천
local function ReadTalent()
  local res, why = ns.Talent.Read()
  if res then ns.Record.Update(res) end
  UI.res = res
  local head, line, sug, swhy = UI.HeadText(res, why)
  UI.sug, UI.sugWhy = sug, swhy
  return res, head, line, sug, swhy, why
end

local function ItemTip(owner, id)
  local GT = rawget(_G, "GameTooltip")
  if not (id and GT) then return end
  pcall(function()
    GT:SetOwner(owner, "ANCHOR_RIGHT")
    GT:SetHyperlink("item:" .. tostring(id))
    GT:Show()
  end)
end

local STATE_T = { full = "warning", part = "success", can = "info", open = "text", lock = "muted" }

-- 특성 ---------------------------------------------------------------------------------------
local function TreeBuild(parent, pg)
  local K = Kit()
  pg.P = K.Dashboard(parent, { stats = 3, rail = true, title = "특성 나무" })
  local body = pg.P.main.body
  pg.heads, pg.cols, pg.btns = {}, {}, {}
  local s = S_()
  for b = 1, 3 do
    local h = s.Text(body, true, s.TYPE.section, s.T.text)
    pg.heads[b] = h
  end
  local function layout()
    local w = tonumber(body:GetWidth()) or 0
    local h = tonumber(body:GetHeight()) or 0
    if w <= 0 then return end
    local colW = math.floor(w / 3)
    local cell = math.max(34, math.min(56, math.floor((colW - 12) / UI.COLS)))
    local rowH = math.max(34, math.min(56, math.floor((h - 26) / UI.ROWS)))
    pg.cell, pg.rowH, pg.colW = cell, rowH, colW
    for b = 1, 3 do
      pg.heads[b]:ClearAllPoints()
      pg.heads[b]:SetPoint("TOPLEFT", body, "TOPLEFT", (b - 1) * colW, 0)
    end
    if pg.P.res then KP.TreePlace(pg) end
  end
  pg.layout = layout
  body:HookScript("OnSizeChanged", function() Safe("특성 배치", layout) end)
  layout()
end

local function NodeBtn(pg, i)
  local b = pg.btns[i]
  if b then return b end
  local s = S_()
  b = CreateFrame("Button", nil, pg.P.main.body)
  b.hl = b:CreateTexture(nil, "BACKGROUND")
  b.hl:SetPoint("TOPLEFT", b, "TOPLEFT", -3, 3)
  b.hl:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 3, -3)
  b.edge = b:CreateTexture(nil, "BORDER")
  b.edge:SetPoint("TOPLEFT", b, "TOPLEFT", -1, 1)
  b.edge:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 1, -1)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints(b)
  b.rank = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.rank:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 6, -4)
  s.Font(b.rank, true, 10, "OUTLINE")
  b:SetScript("OnEnter", function(self) if UI.NodeTip then UI.NodeTip(self) end end)
  b:SetScript("OnLeave", function() UI.HideTip() end)
  b:SetScript("OnClick", function(self) pg.selNode = self.node and self.node.id Safe("특성 칸", KP.TreeRail, pg) end)
  pg.btns[i] = b
  return b
end

function KP.TreePlace(pg)
  local res = pg.P.res
  local s, T = S_(), T_()
  local used = 0
  local icon = math.max(26, (pg.cell or 42) - 12)
  for _, n in ipairs(res and res.list or {}) do
    if n.row <= UI.ROWS and n.col <= UI.COLS then
      used = used + 1
      local b = NodeBtn(pg, used)
      b.node = n
      b:SetSize(icon, icon)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", pg.P.main.body, "TOPLEFT", (n.branch - 1) * (pg.colW or 194) + (n.col - 1) * (pg.cell or 42) + 4,
        -26 - (n.row - 1) * (pg.rowH or 40))
      local key = UI.State(n)
      local tex = UI.SpellIcon and UI.SpellIcon(n.spell)
      if tex then b.icon:SetTexture(tex) else s.Solid(b.icon, T.muted, 0.6) end
      if b.icon.SetDesaturated then b.icon:SetDesaturated(key == "lock" or key == "open") end
      b.icon:SetAlpha(key == "lock" and 0.45 or 1)
      s.Solid(b.edge, T[STATE_T[key]] or T.text, 1)
      local sug = UI.sug and UI.sug.node == n
      local sel = pg.selNode == n.id
      s.Solid(b.hl, sel and T.accentText or T.accent, (sug or sel) and 0.9 or 0)
      b.rank:SetText(n.cur .. "/" .. n.max)
      s.Ink(b.rank, T[STATE_T[key]] or T.text)
      b:Show()
    end
  end
  for i = used + 1, #pg.btns do pg.btns[i]:Hide() pg.btns[i].node = nil end
  pg.count = used
end

function KP.TreeRail(pg)
  local res = pg.P.res
  local blocks = {}
  local sug = UI.sug
  if sug then
    blocks[#blocks + 1] = { cap = "다음 추천", title = ns.Talent.Label(sug.node), text = ("%d/%d · %s의 %s 기록"):format(sug.step, sug.total, sug.who, sug.kind) }
  else
    blocks[#blocks + 1] = { cap = "다음 추천", title = "확인 불가", text = tostring(UI.sugWhy or "") }
  end
  local n = res and pg.selNode and res.nodes[pg.selNode]
  if n then
    local _, label = UI.State(n)
    local B = res.branches[n.branch]
    blocks[#blocks + 1] = { cap = "고른 칸", title = n.name or ("칸 " .. n.id),
      text = ("%s · %d줄 · %d/%d · %s"):format(B and B.name or "?", n.row, n.cur, n.max, label), bar = n.max > 0 and (n.cur / n.max) or nil }
  else
    blocks[#blocks + 1] = { cap = "고른 칸", title = "칸을 누르면 여기에", text = "마우스를 올리면 주문 툴팁이 나옵니다." }
  end
  pg.P.rail:Show(blocks, { { "찍은 순서 보기", function() UI.Open("order") end }, { "레벨 계획 보기", function() UI.Open("level") end } })
  KP.TreePlace(pg)
end

function KP.TreeDraw(pg)
  local T = T_()
  local res, head, _, sug, swhy, why = ReadTalent()
  pg.P.res = res
  local st = pg.P.stats
  if res then
    st:Set(1, "남은 점수", res.remaining and tostring(res.remaining) or "확인 불가", "지금 찍을 수 있는 점수", (res.remaining or 0) > 0 and T.accent or T.text)
    st:Set(2, "찍은 점수", tostring(res.spent) .. (res.total and ("/" .. res.total) or ""), ns.Talent.CHECKED[res.class or ""] and "" or "줄기 이름은 게임 확인 전", T.text)
  else
    st:Set(1, "남은 점수", "-", tostring(why or head), T.muted)
    st:Set(2, "찍은 점수", "-", "", T.muted)
  end
  if sug then
    st:Set(3, "다음 추천", ns.Talent.Label(sug.node), ("%d/%d · %s 기록"):format(sug.step, sug.total, sug.who), T.info)
  else
    st:Set(3, "다음 추천", "확인 불가", tostring(swhy or ""), T.muted)
  end
  for b = 1, 3 do
    local B = res and res.branches[b]
    pg.heads[b]:SetText(B and ("%s  %d점"):format(B.name, B.spent) or "")
  end
  if pg.layout then pg.layout() end
  KP.TreeRail(pg)
end

-- 찍은 순서 -----------------------------------------------------------------------------------
local function OrderBuild(parent, pg)
  local K = Kit()
  pg.P = K.ListDetail(parent, { stats = 3, listTitle = "내가 찍은 순서 (최근이 위)", detailTitle = "자세히", ratio = 0.5,
    list = { twoLine = true, rightW = 80, empty = "아직 기록이 없습니다. 특성을 찍으면 순서가 남습니다.",
      onSelect = function(it) pg.sel = it.key pg.draw(pg, true) end } })
end

local function EntryParts(e, res)
  local n = res and res.nodes[e.id]
  local name = (n and n.name) or e.n or ("칸 " .. tostring(e.id))
  local pts = tostring(e.r or 1) .. ((n and n.max) and ("/" .. n.max) or "")
  local when = e.old and "기존" or ((e.lv and e.lv > 0) and (e.lv .. "레벨") or nil)
  local B = n and res.branches[n.branch]
  return name, pts, when, B and B.name, n
end

function KP.OrderDraw(pg, keepOff)
  local T = T_()
  local res, _, _, sug, swhy = ReadTalent()
  local order = ns.db and ns.db.order
  local rec = type(order) == "table" and order[ns.CharKey()] or nil
  local list = type(rec) == "table" and type(rec.list) == "table" and rec.list or {}
  local src = res and ns.Record.Source(res.class)
  local st = pg.P.stats
  st:Set(1, "찍은 점수", tostring(#list), "이 캐릭터 기록", T.text)
  st:Set(2, "다음 추천", sug and ns.Talent.Label(sug.node) or "확인 불가", sug and ("%d/%d"):format(sug.step, sug.total) or tostring(swhy or ""),
    sug and T.info or T.muted)
  st:Set(3, "추천 출처", src and src.who or "없음", src and ("%s 기록 %d점"):format(src.kind, #src.list) or "같은 직업 기록이 없습니다", src and T.text or T.muted)
  local items, selIt = {}, nil
  for i = #list, 1, -1 do
    local e = list[i]
    local name, pts, when, bname = EntryParts(e, res)
    local it = { key = i, e = e, title = ("%d. %s"):format(i, name), sub = table.concat({ bname or "", when or "" }, (bname and when) and " · " or ""),
      right = pts, dim = e.old }
    if it.sub == "" then it.sub = nil end
    items[#items + 1] = it
    if it.key == pg.sel then selIt = it end
  end
  selIt = selIt or items[1]
  pg.sel = selIt and selIt.key or nil
  pg.P.list.sel = pg.sel
  pg.P.list:SetItems(items, keepOff)
  pg.count = #items
  -- 추천 순서 다음 칸들
  local next = {}
  if src then
    local start = sug and sug.step or (#src.list + 1)
    for idx = start, math.min(#src.list, start + 39) do
      local e = src.list[idx]
      local name, pts = EntryParts(e, res)
      next[#next + 1] = { key = "r" .. idx, title = ("%d. %s"):format(idx, name), right = pts, color = idx == start and T.info or nil }
    end
  end
  local d = { list = #next > 0 and next or nil, listTitle = src and ("추천 순서 다음 칸 (%s의 %s 기록)"):format(src.who, src.kind) or "추천 순서" }
  if selIt then
    local name, pts, when, bname, n = EntryParts(selIt.e, res)
    d.title, d.sub = name, ("%d번째로 찍음"):format(selIt.key)
    d.kv = { { "점수", pts }, { "줄기", bname or "-" }, { "찍은 때", when or "-" } }
    if n then
      local _, label = UI.State(n)
      d.kv[#d.kv + 1] = { "지금 상태", label }
    end
  else
    d.title, d.sub = "추천 순서", nil
  end
  if #next == 0 then d.text = UI.sugWhy or "확인 불가(같은 직업으로 찍은 기록이 없습니다)" end
  pg.P.detail:ShowItem(d)
end

-- 레벨 ---------------------------------------------------------------------------------------
local function LevelBuild(parent, pg)
  local K = Kit()
  pg.P = K.ListDetail(parent, { stats = 4, listTitle = "레벨", detailTitle = "자세히", ratio = 0.56,
    list = { twoLine = true, rightW = 90, empty = "",
      onSelect = function(it) if not it.head then pg.sel = it.key pg.draw(pg, true) end end } })
end

function KP.LevelDraw(pg, keepOff)
  local T = T_()
  local LV = ns.Level
  local o = LV.Read()
  local st = pg.P.stats
  st:Set(1, "지금 레벨", tostring(o.level), o.top and "최고 레벨" or (o.max and ("최고 " .. o.max) or ""), T.text)
  if o.xp and o.xp.max then
    local pct = math.floor((o.xp.xp or 0) / o.xp.max * 100)
    st:Set(2, "경험치", pct .. "%", ("%d / %d"):format(o.xp.xp or 0, o.xp.max), T.accent)
  else
    st:Set(2, "경험치", "-", "", T.muted)
  end
  if o.top then
    st:Set(3, "다음 레벨까지", "-", "최고 레벨입니다", T.muted)
  elseif o.eta then
    st:Set(3, "다음 레벨까지", LV.Time(o.eta), o.rate and (("%s 시간당 %d"):format(o.how == "recent" and "최근 30분" or "이 레벨", math.floor(o.rate))) or "", T.info)
  else
    st:Set(3, "다음 레벨까지", "확인 불가", o.why or "2분 이상 기록되면 계산", T.muted)
  end
  st:Set(4, "레벨당 평균", o.avg and LV.Time(o.avg) or "-", o.avg and ("최근 %d레벨"):format(o.avgN or 0) or "기록이 모이면 계산", o.avg and T.text or T.muted)
  local items = {}
  if not o.top then
    items[#items + 1] = { key = "h:plan", head = true, title = ("앞으로 %d레벨"):format(LV.AHEAD) }
    local now = o.now or {}
    if #now > 0 then
      items[#items + 1] = { key = "now", kind = "now", title = ("지금 찍기 %d점"):format(#now), sub = table.concat(now, ", "), dot = T.info }
    end
    for _, p in ipairs(o.plan) do
      local sub = {}
      if p.eta then sub[#sub + 1] = (p.guess and "어림 %s 뒤" or "약 %s 뒤"):format(LV.Time(p.eta)) else sub[#sub + 1] = "시간 확인 불가" end
      if p.point then sub[#sub + 1] = "특성 1점" .. (p.talents[1] and (": " .. p.talents[1]) or "") end
      if p.spells then sub[#sub + 1] = ("주문 %d개"):format(p.spells) end
      if p.gear then sub[#sub + 1] = ("장비 %d개"):format(p.gear) end
      items[#items + 1] = { key = "p" .. p.level, kind = "plan", p = p, title = ("%d레벨"):format(p.level), sub = table.concat(sub, " · "),
        dim = p.guess, right = p.spells and ns.Spell.Money(p.spellCost) or nil }
    end
  end
  items[#items + 1] = { key = "h:rows", head = true, title = ("지난 레벨 기록 %d개 (최근이 위)"):format(#o.rows) }
  if #o.rows == 0 then items[#items + 1] = { key = "norows", title = o.why or "아직 기록이 없습니다.", dim = true } end
  for i = #o.rows, 1, -1 do
    local r = o.rows[i]
    local secs = r.secs or 0
    local rate = (secs > LV.MIN_SECS and (r.xp or 0) > 0) and math.floor(r.xp / secs * 3600) or nil
    local sub = { ("퀘스트 %d개"):format(r.quests or 0) }
    if rate then sub[#sub + 1] = "시간당 " .. rate end
    if r.zone then sub[#sub + 1] = r.zone end
    items[#items + 1] = { key = "r" .. r.level, kind = "row", r = r, rate = rate, title = ("%d레벨%s"):format(r.level, r.level == o.level and " (지금)" or ""),
      sub = table.concat(sub, " · "), right = LV.Time(secs), color = r.level == o.level and T.info or nil }
  end
  local selIt
  for _, it in ipairs(items) do if it.key == pg.sel then selIt = it end end
  if not selIt then for _, it in ipairs(items) do if not it.head and it.kind then selIt = it break end end end
  pg.sel = selIt and selIt.key or nil
  pg.P.list.sel = pg.sel
  pg.P.list:SetItems(items, keepOff)
  pg.count = #items
  local notes = {}
  if o.src then notes[#notes + 1] = ("특성 순서는 %s의 %s 기록"):format(o.src.who, o.src.kind)
  elseif #o.plan > 0 then notes[#notes + 1] = "특성: 확인 불가(같은 직업으로 찍은 기록이 없습니다)" end
  if o.avg then notes[#notes + 1] = ("어림 = 최근 %d레벨 평균 %s"):format(o.avgN, LV.Time(o.avg)) end
  if not selIt then
    pg.P.detail:ShowItem({ empty = o.top and "최고 레벨이라 앞으로 계획이 없습니다." or (o.why or "기록이 아직 없습니다.") })
    return
  end
  if selIt.kind == "now" then
    local list = {}
    for i, t in ipairs(o.now) do list[i] = { key = "n" .. i, title = t } end
    pg.P.detail:ShowItem({ title = "지금 찍을 특성", sub = ("남은 점수 %d"):format(#o.now), list = list, listTitle = "추천 순서대로",
      text = table.concat(notes, " · "), buttons = { { "특성 나무 보기", "primary", function() UI.Open("tree") end, 120 } } })
  elseif selIt.kind == "plan" then
    local p = selIt.p
    local kv = { { "도착", p.eta and ((p.guess and "어림 " or "약 ") .. LV.Time(p.eta) .. " 뒤") or "확인 불가" } }
    if p.point then kv[#kv + 1] = { "특성", p.talents[1] or "1점 (순서 기록 없음)" } end
    if p.spells then kv[#kv + 1] = { "주문", ("%d개 · %s"):format(p.spells, ns.Spell.Money(p.spellCost)), T.gold } end
    if p.gear then kv[#kv + 1] = { "장비", ("%d개 얻을 수 있게 됨"):format(p.gear) } end
    local btns = {}
    if p.spells then btns[#btns + 1] = { "주문 보기", "secondary", function() UI.Open("spell") end, 96 } end
    if p.gear then btns[#btns + 1] = { "장비 보기", "secondary", function() UI.Open("gear") end, 96 } end
    pg.P.detail:ShowItem({ title = selIt.title, sub = "앞으로", kv = kv, text = #notes > 0 and table.concat(notes, " · ") or nil, buttons = btns })
  else
    local r = selIt.r
    local kv = { { "걸린 시간", LV.Time(r.secs or 0) }, { "퀘스트", ("%d개"):format(r.quests or 0) } }
    if selIt.rate then kv[#kv + 1] = { "시간당 경험치", tostring(selIt.rate) } end
    if r.zone then kv[#kv + 1] = { "주로 있던 곳", r.zone } end
    pg.P.detail:ShowItem({ title = selIt.title, sub = "지난 레벨 기록", kv = kv, text = "기록은 퀘스트 길잡이가 모은 값입니다." })
  end
end

-- 주문 ---------------------------------------------------------------------------------------
local function SpellBuild(parent, pg)
  local K = Kit()
  pg.P = K.ListDetail(parent, { stats = 3, listTitle = "배울 주문", detailTitle = "자세히", ratio = 0.56,
    list = { twoLine = true, rightW = 100, empty = "",
      onSelect = function(it) if not it.head then pg.sel = it.key pg.draw(pg, true) end end } })
end

function KP.SpellDraw(pg, keepOff)
  local T = T_()
  local SP = ns.Spell
  local o = SP.Plan()
  local st = pg.P.stats
  local known = #o.now - (o.unknown or 0)
  st:Set(1, "지금 배울 수 있음", o.seen and tostring(known) or "-", (o.unknown or 0) > 0 and ("배웠는지 모름 %d"):format(o.unknown) or "", known > 0 and T.accent or T.text)
  st:Set(2, "비용", o.seen and SP.Money(o.nowCost) or "-", "지금 배울 것 합계", T.gold)
  local seenTxt = "기록 없음"
  if o.seen then
    seenTxt = o.trainer or "이름 모름"
    if o.seenAt and date then
      local ok, d = pcall(date, "%m월 %d일", o.seenAt)
      if ok and d then seenTxt = seenTxt .. " · " .. d end
    end
  end
  st:Set(3, "상급자 기록", o.seen and "있음" or "없음", o.seen and seenTxt or "직업 상급자 창을 한 번 열어 주세요", o.seen and T.text or T.warning)
  local items = {}
  if o.seen then
    if #o.now > 0 then
      items[#items + 1] = { key = "h:now", head = true, title = ("지금 배울 수 있음 %d"):format(#o.now) }
      for _, it in ipairs(o.now) do
        items[#items + 1] = { key = "s:" .. tostring(it.key), it = it, title = SP.Label(it), sub = ("%d레벨%s"):format(it.level or 0, it.known == nil and " · 배웠는지 모름" or ""),
          right = SP.Money(it.cost), dim = it.known == nil, dot = it.known == nil and nil or T.accent }
      end
    end
    items[#items + 1] = { key = "h:ahead", head = true, title = ("앞으로 %d레벨"):format(SP.AHEAD) }
    if #o.ahead == 0 then items[#items + 1] = { key = "none", title = "기록에 앞으로 배울 주문이 없습니다.", dim = true } end
    for _, b in ipairs(o.ahead) do
      items[#items + 1] = { key = "h:" .. b.level, head = true, title = ("%d레벨 · %s"):format(b.level, SP.Money(b.cost)) }
      for _, it in ipairs(b.items) do
        items[#items + 1] = { key = "s:" .. tostring(it.key), it = it, title = SP.Label(it), sub = ("%d레벨"):format(it.level or 0), right = SP.Money(it.cost) }
      end
    end
  end
  pg.P.list:SetEmpty(o.why or "확인 불가")
  local selIt
  for _, it in ipairs(items) do if it.key == pg.sel then selIt = it end end
  if not selIt then for _, it in ipairs(items) do if it.it then selIt = it break end end end
  pg.sel = selIt and selIt.key or nil
  pg.P.list.sel = pg.sel
  pg.P.list:SetItems(items, keepOff)
  pg.count = #items
  local foot = "비용은 상급자 창에서 본 값입니다(평판 할인이 들어 있을 수 있음)."
  if (o.noLevel or 0) > 0 then foot = foot .. (" 필요 레벨을 못 읽은 주문 %d개는 뺐습니다."):format(o.noLevel) end
  if not selIt then
    pg.P.detail:ShowItem({ empty = o.why or "배울 주문이 없습니다." })
    return
  end
  local it = selIt.it
  pg.P.detail:ShowItem({ title = SP.Label(it), sub = (it.level or 0) <= (ns.Num(UnitLevel and UnitLevel("player")) or 0) and "지금 배울 수 있음" or "앞으로",
    kv = { { "필요 레벨", tostring(it.level or "?") }, { "비용", SP.Money(it.cost), T.gold },
      { "배움", it.known == nil and "배웠는지 모름(이 캐릭터로 상급자 창을 열면 확인)" or "아직 안 배움", it.known == nil and T.muted or T.text } },
    text = foot })
end

-- 아이템 › 업그레이드 [레벨 순] ----------------------------------------------------------------
local function GearBuild(parent, pg)
  local K = Kit()
  pg.P = K.ListDetail(parent, { stats = 3, listTitle = "얻을 수 있는 레벨 순", detailTitle = "자세히", ratio = 0.56,
    list = { twoLine = true, rightW = 70, empty = "",
      onSelect = function(it) if not it.head then pg.sel = it.key pg.draw(pg, true) end end,
      onEnter = function(row, it) if it.it and it.it.id then ItemTip(row, it.it.id) end end,
      onLeave = function() UI.HideTip() end } })
end

function KP.GearDraw(pg, keepOff)
  local T = T_()
  local o = ns.Gear.Plan()
  local st = pg.P.stats
  if o.ready then
    st:Set(1, "BiS 확보", ("%d / %d"):format(o.secured or 0, o.need or 0), (o.label or "지금 구간") .. (o.cap and (" · " .. o.cap .. "레벨까지") or ""), T.accent)
    st:Set(2, "착용", tostring(o.worn or 0), "칸", T.text)
    local left = #o.now + #o.unknown
    for _, b in ipairs(o.ahead) do left = left + #b.items end
    st:Set(3, "남은 목표", tostring(left), #o.now > 0 and ("지금 얻을 수 있음 %d"):format(#o.now) or "", left > 0 and T.text or T.success)
  else
    for i = 1, 3 do st:Set(i, ({ "BiS 확보", "착용", "남은 목표" })[i], "-", i == 1 and (o.why or "") or "", T.muted) end
  end
  local items = {}
  local function add(it, lv)
    items[#items + 1] = { key = "g:" .. tostring(it.id) .. ":" .. tostring(it.slot), it = it, lv = lv,
      title = ("%s · %s"):format(it.slot, it.name), sub = it.how, right = it.rank and (it.rank .. "위") or nil }
  end
  if o.ready then
    if #o.now > 0 then
      items[#items + 1] = { key = "h:now", head = true, title = ("지금 얻을 수 있음 %d"):format(#o.now) }
      for _, it in ipairs(o.now) do add(it, "now") end
    end
    for _, b in ipairs(o.ahead) do
      items[#items + 1] = { key = "h:" .. b.level, head = true, title = ("%d레벨 · %d개"):format(b.level, #b.items) }
      for _, it in ipairs(b.items) do add(it, b.level) end
    end
    if #o.unknown > 0 then
      items[#items + 1] = { key = "h:unknown", head = true, title = ("얻는 레벨 모름 %d"):format(#o.unknown) }
      for _, it in ipairs(o.unknown) do add(it, nil) items[#items].dim = true end
    end
  end
  pg.P.list:SetEmpty(o.why or "남은 목표가 없습니다.")
  local selIt
  for _, it in ipairs(items) do if it.key == pg.sel then selIt = it end end
  if not selIt then for _, it in ipairs(items) do if it.it then selIt = it break end end end
  pg.sel = selIt and selIt.key or nil
  pg.P.list.sel = pg.sel
  pg.P.list:SetItems(items, keepOff)
  pg.count = #items
  local function toTarget()
    if type(ns.AC.OpenMain) == "function" then pcall(ns.AC.OpenMain, "item", "upgrade", "target") end
  end
  if not selIt then
    pg.P.detail:ShowItem({ empty = o.why or "남은 목표가 없습니다." })
    return
  end
  local it = selIt.it
  pg.P.detail:ShowItem({ title = it.name, sub = it.slot,
    kv = { { "순위", it.rank and (it.rank .. "위") or "-" },
      { "얻는 레벨", selIt.lv == "now" and "지금 가능" or (selIt.lv and (selIt.lv .. "레벨") or "모름"), selIt.lv == "now" and T.success or nil },
      { "얻는 법", it.how or "-" } },
    text = "칸별 자세한 BiS 1~3위는 [칸별 목표]에서 봅니다. 마우스를 올리면 아이템 툴팁이 나옵니다.",
    buttons = { { "칸별 목표 보기", "primary", toTarget, 130 } } })
end

-- 등록 ---------------------------------------------------------------------------------------
local DEFS = {
  tree = { TreeBuild, KP.TreeDraw }, order = { OrderBuild, KP.OrderDraw }, level = { LevelBuild, KP.LevelDraw },
  spell = { SpellBuild, KP.SpellDraw }, gear = { GearBuild, KP.GearDraw },
}

if KP.Active() then
  local HasParts = type(ns.AC.RegisterPagePart) == "function"
  for i, t in ipairs(UI.TABS) do
    local name, d = t[1], DEFS[t[1]]
    local usePart = name == "gear" and HasParts
    local reg = {
      title = usePart and UI.GEAR_PART.title or t[2],
      order = usePart and UI.GEAR_PART.order or i * 10,
      pageTitle = "업그레이드", pageOrder = 20,
      module = ns.MODULE_ID, secure = true, tick = false,
      build = function(parent, pg)
        KP.pages[name] = pg
        pg.draw = d[2]
        Safe(t[2] .. " 화면", d[1], parent, pg)
      end,
      onShow = function() UI.SetView(name) end,
      refresh = function(pg) if pg.P then Safe(t[2] .. " 갱신", d[2], pg, true) end end,
    }
    if usePart then
      ns.AC.RegisterPagePart(UI.GEAR_PART.cat, UI.GEAR_PART.id, UI.GEAR_PART.part, reg)
    else
      ns.AC.RegisterPage("growth", name, reg)
    end
  end
  local ev = CreateFrame("Frame")
  for _, e in ipairs({ "PLAYER_LEVEL_UP", "PLAYER_XP_UPDATE", "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE", "TRAINER_CLOSED" }) do
    pcall(ev.RegisterEvent, ev, e)
  end
  ev:SetScript("OnEvent", function() Dirty() end)
end
