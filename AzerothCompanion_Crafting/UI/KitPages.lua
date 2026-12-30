-- (0.23.0) 제작 메뉴 = 코어 공통 페이지 틀(AzerothCompanion.Get("Kit"), 코어 0.5.2+) 카드 페이지 (AGENTS.md 0-0절)
--   예전 창(UI/Main.lua)을 메인 창에 붙이지 않고 페이지를 새로 그립니다. 자료 함수는 예전 화면과 같은 것(Recipes·Plan·Planner·
--   Stock·Sources·Trip·Check·Know)을 그대로 씁니다. 예전 창은 예전 창 스위치·코어가 없을 때를 위해 남겨 둡니다.
--   (0.26.0) 탭 [추천][레시피][계획][재료] (페이지 id는 home·recipes·plan·supply 그대로). 모든 페이지 위 도구줄 알약 = 전문기술.
--   추천  : Dashboard(코어 0.5.11 도구줄) · "지금 할 일" 카드(동사 제목·알약·왜/비용/재료/다음·주 단추·다른 방법) · 오른쪽 레일.
--           목표가 없으면 자동 목표(지금 최대 숙련도 또는 다음 단계 끝, 저장 안 함)
--   레시피: 검색칸 · 머리 단추 [추천순/숙련도순/이름순][전체/배움/안 배움][상태: …] · 추천순은 3구역(지금 쓸 것·배울 가치·나머지)
--           · 줄 툴팁 = 글 툴팁(F12 안 잡힘) · 상세(알약: 배움·믿을 만함, 획득처 목록(누르면 길 안내)·메모·[정보 틀림])
--   계획  : 도구줄 [목표 바꾸기] · 맨 위 "목표" 줄 + 단계 목록 · 머리 단추 [방법: …] · 상세(재료 표·가능 횟수·이유·대체)
--   재료  : 머리 단추 [재료][동선][체크] · 재료(부족 먼저)/들를 곳/체크 목록 · 상세(획득처 목록·길 안내·손 체크)
--   예전 상세 화면(recipe·source·check)으로 여는 요청(UI.Open)은 KP.Go가 해당 페이지와 고른 줄로 바꿉니다.
--   (0.32.0) 재료 범위 KP.scope = step(이번 단계, 기본) / next(다음 단계) / goal(목표까지 전체). [재료] 맨 위 "범위" 줄로 바꾸고,
--           [추천] 카드는 이번 단계 재료(가진 수/필요 수 막대)와 [이번 단계 부족 재료]·[목표 N까지 전체 재료] 단추.
--           계산은 Stock.CompareScope (research/crafting_material_scope/).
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
-- 카드 페이지를 쓰는지(틀이 있고 메인 창에 페이지를 등록할 수 있음)
function KP.Active() return Kit() ~= nil and type(ns.AC.RegisterPage) == "function" end

local function T_() local s = ns.AC.Get("Skin") return s and s.T end
local function DiffCol(c) return ns.DIFF and c ~= nil and ns.DIFF[c] or nil end
local function ProfName(key)
  local e = key ~= nil and ns.Char().profs[key]
  return type(e) == "table" and e.name or tostring(key)
end
local function ItemName(id)
  local db = ns.db
  return (db and db.items and db.items[id]) or ("아이템 #" .. tostring(id))
end

KP.pages = {}
local function Dirty(id)
  if type(ns.AC.MarkPageDirty) ~= "function" then return end
  if id then pcall(ns.AC.MarkPageDirty, "craft", id) return end
  for _, t in ipairs(UI.TABS) do pcall(ns.AC.MarkPageDirty, "craft", t[1]) end
end
KP.Dirty = Dirty
local function Redraw(pg) if pg and pg.P and pg.draw then Safe("제작 화면", pg.draw, pg, true) end end

-- 도구줄 알약 = 전문기술. 누르면 모든 제작 페이지가 그 전문기술로
local function ProfPills(pg)
  local list = UI.Profs()
  local pills = {}
  for _, e in ipairs(list) do
    local name = e.name or tostring(e.key)
    if e.gone then name = name .. " (지금은 안 배움)" end
    pills[#pills + 1] = { e.key, name }
  end
  pg.P.toolbar:SetPills(pills, UI.Prof(), function(key)
    UI.prof = key
    pg.sel = nil
    Dirty()
    pg.draw(pg)
  end)
end

-- 길 안내 줄(좌표 있는 획득처) → Kit 목록 줄
local function SourceItems(list, T)
  local Go = ns.Go
  local out = {}
  for i, e in ipairs(list or {}) do
    local stop = (not e.header and Go) and Go.StopForSource(e) or nil
    local travel = stop and Go.Travel(stop.map) or nil
    local sub = e.where or ""
    if travel == "continent" then sub = sub .. " · 대륙 이동 필요" end
    if e.note and e.note ~= "" then sub = (sub ~= "" and (sub .. " · ") or "") .. e.note end
    out[#out + 1] = { key = "s" .. i, title = e.what or "?", sub = sub ~= "" and sub or nil, e = e, stop = stop,
      head = e.header or nil,
      pill = stop and { travel == "continent" and "대륙 이동" or "길 안내", travel == "continent" and T.warning or T.accent } or nil }
  end
  return out
end
-- (0.35.0) 하위 재료 줄(SubMats.Build) → 상세 카드 목록 줄
local function SubItems(sm, bankSeen, T)
  local out = {}
  -- 계획에 없던 재료라 이름 기록이 없을 수 있음: 게임에 물어보고, 늦게 오면 Recipes가 화면을 다시 그림
  local function Name(id) return ns.Recipes and ns.Recipes.ItemName(id) or ItemName(id) end
  for _, r in ipairs(sm and sm.rows or {}) do
    local sub = ("필요 %d · 가방 %d · 은행 %s"):format(r.need, r.bags, bankSeen and tostring(r.bank) or "?")
    if r.reserved > 0 then sub = sub .. (" · 따로 쓸 %d개 뺌"):format(r.reserved) end
    if r.depth > 1 and r.via then sub = Name(r.via) .. "용 · " .. sub end
    out[#out + 1] = { key = "sm" .. r.id, sm = r, id = r.id, title = Name(r.id), sub = sub,
      pill = r.short > 0 and { "부족 " .. r.short, T.danger } or { "충분", T.success } }
  end
  return out
end
local function GoStop(it) if it and it.stop and ns.Go then Safe("길 안내", ns.Go.To, it.stop) end end
function KP.RSState() return ns.Sources and ns.Sources.RSState and ns.Sources.RSState() or "none" end

-- 페이지 등록 도우미
local function Register(id, title, order, build, draw)
  ns.AC.RegisterPage("craft", id, { title = title, order = order, module = ns.MODULE_ID, tick = false,
    build = function(parent, pg)
      KP.pages[id] = pg
      pg.draw = draw
      Safe(title .. " 화면", build, parent, pg)
    end,
    refresh = function(pg) if pg.P then Safe(title .. " 갱신", draw, pg, true) end end })
end

-- 추천 (0.26.0, 예전 "현황") ------------------------------------------------------------------
--   Dashboard{ 도구줄(전문기술 알약), 가운데 "지금 할 일" 카드, 오른쪽 레일 }. 목표가 없으면 자동 목표(지금 최대 숙련도)로 계산.
--   카드 = 동사 문장 제목 · 결과 부제 · 알약(믿을 만함·가격·재료) · 왜/비용/재료/다음 · 단추(주 단추 하나) · [다른 방법] 목록
local function HomeBuild(parent, pg)
  local K = Kit()
  pg.P = K.Dashboard(parent, { toolbar = true, stats = 0, rail = true, title = "지금 할 일" })
  pg.P.detail = K.Detail(pg.P.main.body)
  pg.P.toolbar:SetPrimary("진단", function() if ns.DiagRun then Safe("진단 버튼", ns.DiagRun) end end, 80)
end

-- (0.32.0) 재료 범위 ---------------------------------------------------------------------------
--   세션 값(저장 안 함). /reload 뒤에는 기본 "이번 단계".
KP.scope = "step"
KP.SCOPE_KO = { step = "이번 단계", next = "다음 단계", goal = "목표까지" }
function KP.ScopeName(scope, target)
  if scope == "goal" then return target and ("목표 %d까지"):format(target) or "목표까지" end
  return KP.SCOPE_KO[scope] or KP.SCOPE_KO.step
end
function KP.SetScope(scope)
  if scope ~= "next" and scope ~= "goal" then scope = "step" end
  KP.scope = scope
end

-- 이번 단계 재료 줄(카드 안 목록): 이름 · 가진 수 / 필요 수 · 막대 · n개 부족
local function MatRows(v, T)
  local out = {}
  for _, m in ipairs(v and v.mats or {}) do
    local have = (m.bags or 0) + (m.bank or 0)
    local sub
    if (m.short or 0) > 0 then sub = ("%d개 부족"):format(m.short)
    elseif (m.bags or 0) < (m.need or 0) then sub = ("은행에서 %d개 꺼내기"):format((m.need or 0) - (m.bags or 0))
    else sub = "충분" end
    out[#out + 1] = { key = "m" .. tostring(m.id), id = m.id, title = m.name or ItemName(m.id), sub = sub,
      right = ("%d / %d개"):format(math.min(have, m.need or 0), m.need or 0),
      pill = (m.short or 0) > 0 and { "부족 " .. m.short, T.danger } or { "충분", T.success },
      bar = (m.need or 0) > 0 and math.min(1, have / m.need) or 1, barColor = (m.short or 0) > 0 and T.accent or T.success }
  end
  return out
end

-- 단계 한 줄 글: "120에서 ○○ 배우기" / "120~160 ○○"
local function StepLine(s)
  if not s then return nil end
  if not s.learned then return ("%d에서 %s 배우기"):format(s.from, s.name or "?") end
  return ("%d~%d · %s"):format(s.from, s.to, s.name or "?")
end

-- 지금 할 일 카드 자료 → d(ShowItem), rail blocks
function KP.NowCard(key)
  local T = T_()
  local P, PL = ns.Plan, ns.Planner
  local prof = key ~= nil and ns.Char().profs[key]
  if type(prof) ~= "table" then
    return { empty = "배운 전문기술이 없습니다. 도시의 전문기술 상급자에게 배우면 여기에 나옵니다." }
  end
  -- (0.30.0) 채집 전문기술(약초채집·채광·무두질)은 채집 안내 카드
  local gk = ns.Gather and ns.Gather.Kind(key)
  if gk then return KP.GatherCard(key, prof, gk) end
  local sum = ns.Recipes and ns.Recipes.Summary(key)
  if not (sum and sum.total) then
    return { title = "레시피를 아직 모릅니다", sub = prof.name,
      text = "게임의 이 전문기술 창을 한 번 열어 주세요. 채광·약초채집·무두질 같은 채집 전문기술은 만드는 레시피가 없고, 채집하면서 숙련도가 오릅니다." }
  end
  local plan, why, auto, target = nil, nil, false, nil
  if PL and PL.NowPlan then plan, why, auto, target = PL.NowPlan(key) end
  local goalText = target and (("목표 %d"):format(target) .. (auto and " (자동)" or "")) or "목표 없음"
  if not plan then
    return { title = "할 일을 계산하지 못했습니다", sub = prof.name .. " · " .. goalText, text = why or "",
      buttons = { { "목표 정하기", "primary", function() KP.Go("plan", key) end, 100 } } }
  end
  if plan.done or plan.from == plan.to then
    local nr = plan.nextRank
    return { title = "목표 달성!", sub = prof.name .. " · " .. goalText,
      text = nr and ("다음 단계는 %s 상급자에게 배우면 열립니다."):format(nr.name or "") or "새 목표를 정해 보세요.",
      buttons = { { "목표 바꾸기", "primary", function() KP.Go("plan", key) end, 100 } } }
  end
  local s = plan.steps and plan.steps[1]
  local views = {}
  if PL and s then views = PL.Steps(plan) or {} end
  local v = views[1]
  local badges = {}
  if s and s.conf and ns.Engine then
    local c = ns.Engine.ConfText(s.conf)
    badges[#badges + 1] = { "믿을 만함 " .. c, c == "높음" and T.success or (c == "보통" and T.info or T.warning) }
  elseif plan.confidence then
    badges[#badges + 1] = { "믿을 만함 " .. plan.confidence.label, T.info }
  end
  if ns.Price and ns.Price.Available() then badges[#badges + 1] = { "Auctionator 가격", T.text2 }
  else badges[#badges + 1] = { "가격 모름", T.muted } end
  if v and #v.mats > 0 then
    -- (0.32.0) 이번 단계 기준: 부족 / 제작 준비 완료(가방만으로) / 은행에서 꺼내면 됨
    if #v.short > 0 then badges[#badges + 1] = { "재료 부족 " .. #v.short .. "종", T.warning }
    elseif (v.canBags or 0) >= (v.need or 0) then badges[#badges + 1] = { "제작 준비 완료", T.success }
    else badges[#badges + 1] = { "은행에서 꺼내기", T.info } end
  end
  if not s then
    -- 단계가 없음: 상급자 단계 또는 빈 구간
    local nr = plan.nextRank
    local gp = plan.gaps and plan.gaps[1]
    local stop
    if nr and nr.trainer and ns.Go and ns.Go.StopForTrainer then stop = ns.Go.StopForTrainer(nr.trainer) end
    return { title = nr and ("상급자에게 %s 배우기"):format(nr.name or "다음 단계") or "쓸 레시피를 모릅니다",
      sub = prof.name .. " · " .. goalText, badges = badges,
      text = gp and ("%d~%d 구간에 쓸 레시피를 모릅니다. 상급자 창을 열어 새 레시피를 확인해 주세요."):format(gp.from, gp.to)
        or "최대 숙련도에 닿았습니다. 상급자에게 다음 숙련 단계를 배워야 더 오릅니다.",
      buttons = { stop and { "상급자 길 안내", "primary", function() Safe("길 안내", ns.Go.To, stop) end, 120 }
        or { "계획 보기", "primary", function() KP.Go("plan", key) end, 100 } } }
  end
  local colorKo = ns.DIFF_KO and ns.DIFF_KO[s.color]
  local d = { badges = badges, kv = {} }
  local stop
  if not s.learned then
    d.title = ("%s 배우기"):format(s.name or "?")
    d.sub = ("숙련도 %d에서 · 배운 뒤 %d → %d"):format(s.from, s.from, s.to)
    if s.learnKnown and ns.Trainer and ns.Go then
      local t = ns.Trainer.ForRecipe(s.id)[1]
      stop = t and ns.Go.StopForTrainer(t) or nil
    end
  else
    d.title = ("%s %s 만들기"):format(s.name or "?", P.CraftsText(s.craftsLo, s.crafts, s.craftsHi))
    d.sub = ("숙련도 %d → 약 %d%s"):format(s.from, s.to, colorKo and (" · 처음 " .. colorKo) or "")
  end
  local why1 = KP.ReasonLines(s.reasons, 1)[1]
  d.kv[#d.kv + 1] = { "왜", why1 and why1:gsub("^· ", "") or (s.learned and "지금 배운 레시피 중 이 구간에 가장 알맞습니다" or "이 구간을 올리려면 배워야 합니다") }
  local Money = ns.Price and ns.Price.Money
  if Money and plan.costs and plan.costs.priced then
    d.kv[#d.kv + 1] = { "비용", "약 " .. Money(s.cost or 0) .. ((s.unknownN or 0) > 0 and (" + 값 모름 %d종"):format(s.unknownN) or ""), T.gold }
  end
  if not s.learned then d.kv[#d.kv + 1] = { "배우기", P.LearnText(s) .. (ns.Trainer and (" · " .. ns.Trainer.SourceText(s.id, key, true)) or "") } end
  local nxt = plan.steps[2]
  local nv = views[2]
  d.kv[#d.kv + 1] = { "다음", nxt and (StepLine(nxt) .. ((nv and #nv.short > 0) and (" · 부족 %d종"):format(#nv.short) or ""))
    or ("목표 %d 도착"):format(plan.to) }
  -- (0.30.x까지 카드 목록이던) 다른 방법은 한 줄로: 카드 목록 자리는 이번 단계 재료(0.32.0)
  local alts = PL and PL.Alts and PL.Alts(key, plan, 1) or {}
  if #alts > 0 then
    local names = {}
    for i, a in ipairs(alts) do
      if i > 2 then break end
      names[#names + 1] = ("%s(약 %d회)"):format(a.name or "?", a.crafts or 0)
    end
    d.kv[#d.kv + 1] = { "다른 방법", table.concat(names, ", ") }
  end
  d.buttons = {}
  local function Add(label, fn, w, down)
    if #d.buttons >= 3 then return end
    d.buttons[#d.buttons + 1] = { label, #d.buttons == 0 and "primary" or "secondary", fn, w, down }
  end
  -- (0.33.0) [N회 만들기]: 가방 재료로 1회 이상 될 때(모자라면 되는 만큼). 눌렀을 때만 만듦(Make.lua)
  local Mk = ns.Make
  if Mk then
    local st = Mk.State()
    local n, why = Mk.Can(s, v)
    if st and st.opening then Add("전문기술 창 여는 중", nil, 140)
    elseif st then Add(("만드는 중 %d / %d회"):format(math.min(st.done + 1, st.total), st.total), nil, 140)
    elseif n then
      local part = n < (v.need or 0)
      Add((part and "있는 만큼 %d회 만들기" or "%d회 만들기"):format(n), function() Mk.Press(key, s.id, n) end, part and 150 or 110,
        function() Mk.Down(key) end)
    end
    d.text = Mk.Message(s.id) or why
    d.work = Mk.Work() -- (0.34.0) 단추 위 '하는 중' 띠(코어 0.5.21)
  end
  if stop then Add("상급자 길 안내", function() Safe("길 안내", ns.Go.To, stop) end, 120) end
  if v and #v.mats > 0 then
    -- (0.32.0) 이번 단계 재료만 / 목표까지 전체 재료를 따로 여는 단추
    Add(#v.short > 0 and "이번 단계 부족 재료" or "이번 단계 재료", function() KP.Go("supply", { key = key, scope = "step" }) end, 130)
    Add(("목표 %d까지 전체 재료"):format(plan.to), function() KP.Go("supply", { key = key, scope = "goal" }) end, 150)
  end
  if not s.learned and not stop then
    Add("획득 경로", function() KP.Go("recipe", { key = key, id = s.id }) end, 90)
  end
  if #d.buttons == 0 then Add("계획 보기", function() KP.Go("plan", key) end, 90) end
  -- 이번 단계 재료 = 카드 안 작은 목록(가진 수 / 필요 수 막대). 누르면 [재료] 이번 단계에서 그 재료
  if v and #v.mats > 0 then
    d.list = MatRows(v, T)
    d.listTitle = s.learned and ("이번 제작에 필요한 재료 · %d회"):format(v.need or 0)
      or ("배운 뒤 이번 제작에 필요한 재료 · %d회"):format(v.need or 0)
    d.onPick = function(it) KP.Go("supply", { key = key, scope = "step", id = it.id }) end
  end
  d.goalText, d.plan, d.view, d.auto, d.target = goalText, plan, v, auto, target
  return d
end

-- (0.30.0) 채집 안내 카드: 지금 캘 노드·지역, 목표(지금 최대 숙련)까지 노드 순서와 예상 채집 횟수
function KP.GatherCard(key, prof, kind)
  local T, G = T_(), ns.Gather
  local rank, max = tonumber(prof.rank) or 0, tonumber(prof.max)
  local target = (max and rank < max) and max or nil
  local goalText = target and ("목표 %d (자동)"):format(target) or "최대 숙련도"
  local badges = { { "채집 안내", T.info }, { "확률 추정", T.warning } }
  if kind == "skin" then
    local maxL, oLo, yLo = G.SkinRange(rank)
    local d = { badges = badges, goalText = goalText, target = target, kv = {} }
    if not maxL then
      d.title, d.sub = "레벨 1~10 짐승 벗기기", prof.name .. " · 숙련도 " .. rank
    else
      d.title = ("레벨 %d~%d 짐승 벗기기"):format(oLo or yLo or maxL, maxL)
      d.sub = ("%s · 숙련도 %d · %s"):format(prof.name, rank, oLo and "주황(매번 오름)" or "노랑(75%)")
      if yLo and oLo and yLo < oLo then d.kv[#d.kv + 1] = { "노랑", ("레벨 %d~%d (약 75%%)"):format(yLo, oLo - 1) } end
    end
    d.kv[#d.kv + 1] = { "다음", ("숙련도 %d부터 레벨 %d"):format(G.SkinReq((maxL or 10) + 1), (maxL or 10) + 1) }
    d.text = "필요 숙련 = 레벨 20 이하 (레벨−10)×10, 그 위 레벨×5 (고전 공식, Forever 미확인). 높은 레벨일수록 잘 오릅니다."
    return d
  end
  local now = G.Now(kind, rank)
  local best = now[1]
  local d = { badges = badges, goalText = goalText, target = target, kv = {} }
  if not best or best.chance <= 0 then
    local nx = G.Next(kind, rank)
    d.title = "지금 오르는 " .. G.KIND_KO[kind] .. "이 없습니다"
    d.sub = prof.name .. " · 숙련도 " .. rank
    d.text = nx and ("숙련도 %d부터 %s를 캘 수 있습니다."):format(nx.lv[1], nx.node.name)
      or "최대 숙련도에 닿았거나 자료가 없습니다. 상급자에게 다음 숙련 단계를 배워 보세요."
    return d
  end
  d.title = best.node.name .. " 캐기"
  d.sub = ("%s · 숙련도 %d · %s (약 %d%%)"):format(prof.name, rank, G.COLOR_KO[best.color], math.floor(best.chance * 100 + 0.5))
  d.kv[#d.kv + 1] = { "어디", G.ZonesText(best.node) ~= "" and G.ZonesText(best.node) or "자료 없음" }
  local alt = {}
  for i = 2, #now do
    if #alt >= 2 then break end
    if now[i].chance > 0 then alt[#alt + 1] = ("%s(%s)"):format(now[i].node.name, G.COLOR_KO[now[i].color]) end
  end
  if #alt > 0 then d.kv[#d.kv + 1] = { "그 밖에", table.concat(alt, ", ") } end
  local plan = target and G.Plan(kind, rank, target)
  if plan then
    d.kv[#d.kv + 1] = { "목표까지", ("%d까지 약 %d번 채집 · 노드 %d종"):format(target, plan.gathers, #plan.steps) }
    d.list = {}
    for i, st in ipairs(plan.steps) do
      d.list[#d.list + 1] = { key = "g" .. i, title = ("%d. %s"):format(i, st.node.name),
        sub = ("%d → %d · 약 %d번 · %s"):format(st.from, st.to, st.gathers, G.ZonesText(st.node, 2)), color = DiffCol(st.color) }
    end
    d.listTitle = "목표까지 순서"
  end
  local nx = G.Next(kind, rank)
  if nx then d.kv[#d.kv + 1] = { "다음 노드", ("숙련도 %d부터 %s"):format(nx.lv[1], nx.node.name) } end
  d.text = "노드 숙련 구간: GatherLite(MIT) 자료. 오를 확률(주황 100%·노랑 75%·초록 25%)은 고전 공식 추정입니다. 괄호 안 숫자는 알려진 자리 수."
  return d
end

function KP.HomeDraw(pg)
  ProfPills(pg)
  local key = UI.Prof()
  local d = KP.NowCard(key)
  pg.card = d
  pg.P.detail:ShowItem(d)
  pg.count = d.title and 1 or 0
  -- 오른쪽 레일
  local prof = key ~= nil and ns.Char().profs[key]
  local blocks = {}
  if type(prof) == "table" then
    local rank, target = tonumber(prof.rank) or 0, d.target
    blocks[#blocks + 1] = { cap = "숙련도", title = ("%d / %s"):format(rank, tostring(prof.max or "?")),
      text = d.goalText or "목표 없음", bar = target and target > 0 and math.min(1, rank / target) or nil }
    local plan = d.plan
    local nxt = plan and plan.steps and plan.steps[2]
    if plan and not plan.done then
      local St = ns.Stock
      local views = ns.Planner and ns.Planner.Steps(plan) or {}
      local nc = nxt and St and St.CompareScope and St.CompareScope(plan, "next", views)
      blocks[#blocks + 1] = { cap = "다음 단계", title = nxt and StepLine(nxt) or "없음",
        text = nxt and ((not nxt.learned and "배우기 필요" or ("약 %d회"):format(nxt.crafts or 0))
          .. ((nc and nc.shortN > 0) and (" · 부족 %d종"):format(nc.shortN) or ""))
          or ("남은 단계 %d"):format(#(plan.steps or {})) }
      -- (0.32.0) 재료 블록 = 이번 단계(크게) + 목표까지(작게)
      local sc = St and St.CompareScope and St.CompareScope(plan, "step", views)
      local cmp = St and St.Compare(plan)
      if cmp then
        local cost = ns.Price and ns.Price.Cost and ns.Price.Cost(cmp.rows)
        local title = "충분"
        if sc and not sc.none then title = sc.shortN > 0 and ("이번 단계 부족 %d종"):format(sc.shortN) or "이번 단계 준비 완료" end
        blocks[#blocks + 1] = { cap = "재료", title = title,
          text = (cmp.shortN > 0 and ("목표까지 부족 %d종"):format(cmp.shortN) or "목표까지 충분")
            .. ((cost and cost.known > 0) and (" · 약 " .. ns.Price.Money(cost.total)) or "") }
      end
    end
    local sum = ns.Recipes and ns.Recipes.Summary(key)
    if sum and sum.total then
      local unk = ns.HomeCounts and select(2, ns.HomeCounts(key)) or nil
      blocks[#blocks + 1] = { cap = "자료 상태", title = ("레시피 %d/%d 배움"):format(sum.learnedN or 0, sum.total),
        text = (unk and unk > 0) and ("획득처 미확인 %d · 상급자 창을 열면 더 정확해집니다"):format(unk) or "상급자 창을 열면 더 정확해집니다" }
    end
  end
  pg.P.rail:Show(blocks, {
    { "목표까지 계획", function() KP.Go("plan", key) end },
    { "레시피 비교", function() KP.Go("recipes", key) end },
    { "재료·경매장", function() KP.Go("supply", key) end } })
  pg.rail = blocks
end

-- 레시피 -------------------------------------------------------------------------------------
local FILTERS = { { "all", "전체" }, { "learned", "배움" }, { "unlearned", "안 배움" } }
-- (0.26.0) 정렬: 추천순(지금 쓸 것 / 배울 가치 / 나머지 구역) · 숙련도순 · 이름순
local SORTS = { { "rec", "추천순" }, { "skill", "숙련도순" }, { "name", "이름순" } }
KP.SORTS = SORTS

-- (0.26.0) 획득 정보 믿을 만함 알약(낱말 통일): 확인됨 / 외부 자료 / 추정 / 획득처 미확인 (+ 내가 표시한 틀림)
local TRUST = { confirmed = { "확인됨", "success" }, external = { "외부 자료", "info" }, partial = { "외부 자료", "info" },
  research = { "추정", "warning" }, trainerGuess = { "추정", "warning" }, unverified = { "획득처 미확인", "warning" },
  none = { "획득처 미확인", "warning" } }
function KP.TrustPill(state, id)
  local T = T_()
  local note = id and ns.Know and ns.Know.Note and ns.Know.Note(id)
  if note and note.bad then return { "틀림 표시", T.danger } end
  local t = TRUST[state] or TRUST.none
  return { t[1], T[t[2]] or T.text2 }
end

-- 지금 숙련도에서 레시피 색(0 주황 1 노랑 2 초록 3 회색). 배운 것은 게임에서 본 색, 아니면 자료 색 구간으로 계산
local function ColorNow(e, rank)
  if e.color ~= nil then return e.color end
  local st = ns.Plan and ns.Plan.Static and ns.Plan.Static(e.id)
  local gray = (st and st.gray) or e.gray
  if not gray or not rank then return nil end
  local yellow = (st and st.yellow) or (gray - 40)
  local green = (st and st.green) or math.floor((yellow + gray) / 2)
  if rank >= gray then return 3 elseif rank >= green then return 2 elseif rank >= yellow then return 1 end
  return 0
end
KP.ColorNow = ColorNow

local function LearnAtOf(id)
  local la = ns.Trainer and ns.Trainer.LearnAt(id)
  if la then return la, true end
  local st = ns.Plan and ns.Plan.Static and ns.Plan.Static(id)
  return st and st.learn or nil, false
end

-- 추천순 구역: 1 지금 쓸 레시피(배움·주황/노랑) · 2 배울 가치(안 배움·지금~+50에서 배울 수 있고 아직 회색 아님) · 3 나머지
function KP.RecGroup(e, rank)
  local c = ColorNow(e, rank)
  if e.learned then return (c == 0 or c == 1) and 1 or 3 end
  local la = LearnAtOf(e.id)
  if c ~= 3 and la and rank and la <= rank + 50 then return 2 end
  return 3
end
local GROUP_KO = { "지금 쓸 레시피 (배움)", "배울 가치 있는 레시피", "나머지" }

-- 줄 툴팁(글 툴팁, 최대 9줄). 아이템 툴팁이 아니라서 F12(재료 획득처)가 잡히지 않음
function KP.RecTipLines(key, e, rank)
  local out = { { e.name or "?", 1, 1, 1 } }
  rank = rank or 0
  local la, sure = LearnAtOf(e.id)
  if e.learned then out[#out + 1] = { "배운 레시피" }
  else out[#out + 1] = { "안 배움" .. (la and (" · 숙련도 %d부터 %s"):format(la, sure and "(확인됨)" or "(자료)") or "") } end
  local st = ns.Plan and ns.Plan.Static and ns.Plan.Static(e.id)
  if st and st.yellow then
    out[#out + 1] = { ("오름 구간: 노랑 %d · 초록 %s · 회색 %d"):format(st.yellow, tostring(st.green or "?"), st.gray) }
  elseif e.gray then out[#out + 1] = { ("회색 %d (노랑·초록은 약)"):format(e.gray) } end
  if not e.learned and ns.Trainer then out[#out + 1] = { "배우는 법: " .. ns.Trainer.SourceText(e.id, key, true) } end
  if ns.ReagentText then out[#out + 1] = { "재료(1회): " .. ns.ReagentText(e.reagents) } end
  if not e.learned and e.gray and rank >= e.gray then out[#out + 1] = { "지금 숙련도에서는 회색(더 오르지 않음)" } end
  out[#out + 1] = { "누르기: 자세히 · 획득 경로", 0.6, 0.6, 0.6 }
  return out
end

local function RecBuild(parent, pg)
  local K = Kit()
  pg.filter, pg.stateIdx, pg.search, pg.sort = "all", 1, "", "rec"
  pg.P = K.ListDetail(parent, { toolbar = true, stats = 0, listTitle = "레시피", detailTitle = "자세히", ratio = 0.55,
    list = { twoLine = true, rightW = 90, empty = "",
      onSelect = function(it) if it.e then pg.sel = it.key pg.draw(pg, true) end end,
      onEnter = function(row, it)
        if not (it and it.e) or not GameTooltip then return end
        Safe("레시피 툴팁", function()
          GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
          for i, l in ipairs(KP.RecTipLines(UI.Prof(), it.e, pg.rank)) do
            if i == 1 then GameTooltip:SetText(l[1], l[2], l[3], l[4]) else GameTooltip:AddLine(l[1], l[2] or 0.85, l[3] or 0.85, l[4] or 0.85, true) end
          end
          GameTooltip:Show()
        end)
      end,
      onLeave = function() if GameTooltip then GameTooltip:Hide() end end } })
  pg.P.toolbar:AddSearch(170, function(t) pg.search = t pg.draw(pg) end, "레시피·결과물 이름")
  pg.stateBtn = pg.P.listCard:AddHeadButton("상태: 전체", "ghost", 104, function()
    pg.stateIdx = (pg.stateIdx % #(ns.RECIPE_STATES or { 1 })) + 1
    pg.draw(pg)
  end)
  pg.sortBtn = pg.P.listCard:AddHeadButton("추천순", "secondary", 70, function()
    local i = 1
    for j, f in ipairs(SORTS) do if f[1] == pg.sort then i = j end end
    pg.sort = SORTS[(i % #SORTS) + 1][1]
    pg.draw(pg)
  end)
  pg.filterBtn = pg.P.listCard:AddHeadButton("전체", "secondary", 70, function()
    local i = 1
    for j, f in ipairs(FILTERS) do if f[1] == pg.filter then i = j end end
    pg.filter = FILTERS[(i % #FILTERS) + 1][1]
    pg.draw(pg)
  end)
end

function KP.RecDraw(pg, keepOff)
  local T = T_()
  ProfPills(pg)
  local key = UI.Prof()
  local R = ns.Recipes
  local sum = key ~= nil and R and R.Summary(key)
  local list = (key ~= nil and R and ns.NarrowRecipes) and ns.NarrowRecipes(R.List(key, pg.filter) or {}, pg.search, pg.stateIdx) or {}
  for _, f in ipairs(FILTERS) do if f[1] == pg.filter then pg.filterBtn:SetLabel(f[2]) end end
  for _, f in ipairs(SORTS) do if f[1] == pg.sort then pg.sortBtn:SetLabel(f[2]) end end
  local prof = key ~= nil and ns.Char().profs[key]
  local rank = type(prof) == "table" and tonumber(prof.rank) or nil
  pg.rank = rank
  if pg.sort == "name" then
    local copy = {}
    for i, e in ipairs(list) do copy[i] = e end
    table.sort(copy, function(a, b) if a.name ~= b.name then return (a.name or "") < (b.name or "") end return a.id < b.id end)
    list = copy
  elseif pg.sort == "rec" then
    local copy = {}
    for i, e in ipairs(list) do copy[i] = e e.grp = KP.RecGroup(e, rank) e.cnow = ColorNow(e, rank) e.la = LearnAtOf(e.id) end
    table.sort(copy, function(a, b)
      if a.grp ~= b.grp then return a.grp < b.grp end
      if a.grp == 1 and (a.cnow or 9) ~= (b.cnow or 9) then return (a.cnow or 9) < (b.cnow or 9) end
      if a.grp == 2 and (a.la or 0) ~= (b.la or 0) then return (a.la or 0) < (b.la or 0) end
      if (a.gray or 0) ~= (b.gray or 0) then return (a.gray or 0) < (b.gray or 0) end
      if a.name ~= b.name then return (a.name or "") < (b.name or "") end
      return a.id < b.id
    end)
    list = copy
  end
  local stName = (ns.RECIPE_STATES and ns.RECIPE_STATES[pg.stateIdx] or { "", "상태: 전체" })[2]
  pg.stateBtn:SetLabel(stName)
  pg.stateBtn:SetKind(pg.stateIdx > 1 and "selected" or "ghost")
  pg.P.listCard:SetTitle(sum and sum.total and ("레시피 %d/%d"):format(sum.learnedN or 0, sum.total)
    or "레시피")
  local items, selIt = {}, nil
  local lastGrp
  for _, e in ipairs(list) do
    if pg.sort == "rec" and e.grp ~= lastGrp then
      lastGrp = e.grp
      items[#items + 1] = { key = "h" .. e.grp, head = GROUP_KO[e.grp] }
    end
    local sub = ns.ReagentText and ns.ReagentText(e.reagents) or ""
    if e.qmax and e.qmax > 1 then
      sub = (e.qmin == e.qmax and ("×" .. e.qmax) or (e.qmin .. "~" .. e.qmax .. "개")) .. " 만듦 · " .. sub
    end
    if not e.learned and ns.Trainer then sub = ns.Trainer.SourceText(e.id, key, true) .. " · " .. sub end
    local right = e.gray and ("회색 " .. e.gray) or nil
    if right and e.ups and e.ups > 1 then right = right .. " · +" .. e.ups end
    local pill
    if not e.learned then pill = KP.TrustPill(ns.Know and ns.Know.State(e.id) or "none", e.id) end
    local cnow = e.learned and e.color or ColorNow(e, rank)
    local it = { key = e.id, e = e, title = e.learned and e.name or (e.name .. " (안 배움)"), sub = sub, right = right, pill = pill,
      color = e.learned and DiffCol(e.color) or nil, dot = (not e.learned) and DiffCol(cnow) or nil, dim = not e.learned }
    items[#items + 1] = it
    if it.key == pg.sel then selIt = it end
  end
  pg.P.list:SetEmpty(not sum and "아직 레시피 기록이 없습니다. 이 전문기술 창을 한 번 열어 주세요(채집 전문기술은 제작 창이 없습니다)."
    or "이 조건에 맞는 레시피가 없습니다.")
  if not selIt then for _, it in ipairs(items) do if it.e then selIt = it break end end end
  pg.sel = selIt and selIt.key or nil
  pg.P.list.sel = pg.sel
  pg.P.list:SetItems(items, keepOff)
  local n = 0
  for _, it in ipairs(items) do if it.e then n = n + 1 end end
  pg.count = n
  if not selIt then
    pg.P.detail:ShowItem({ empty = "레시피를 고르면 획득 정보와 재료가 나옵니다." })
    return
  end
  KP.RecDetail(pg, key, selIt.key)
end

-- 레시피 상세 (UI/Recipe.lua와 같은 자료)
function KP.RecDetail(pg, key, id)
  local T = T_()
  local K = ns.Know
  local db = ns.db
  local r = db and db.recipes and db.recipes[id]
  if type(r) ~= "table" or not K then
    pg.P.detail:ShowItem({ title = "레시피 #" .. tostring(id), text = "레시피 기록이 없습니다." })
    return
  end
  local set = ns.Char().recipes and ns.Char().recipes[key]
  local learned = type(set) == "table" and type(set.learned) == "table" and set.learned[id] == true
  local list, k = {}, { state = "none" }
  if ns.RecipeEntries then list, k = ns.RecipeEntries(key, id, learned) end
  local kv = { { "획득 정보", (K.STATE_KO and K.STATE_KO[k.state]) or tostring(k.state) .. (k.grade and (" · 신뢰도 " .. k.grade) or "") } }
  if r.gray then kv[#kv + 1] = { "회색 숙련도", tostring(r.gray) } end
  local learnAt = ns.Trainer and ns.Trainer.LearnAt(id)
  if learnAt then kv[#kv + 1] = { "배우는 숙련도", tostring(learnAt) } end
  local rg = {}
  for i, x in ipairs(type(r.reagents) == "table" and r.reagents or {}) do rg[i] = { id = x[1], n = x[2], name = db.items and db.items[x[1]] } end
  kv[#kv + 1] = { "재료", ns.ReagentText and ns.ReagentText(rg) or "" }
  KP.CondKV(id, kv)
  local note = K.Note(id)
  if note and note.bad then kv[#kv + 1] = { "표시", "정보 틀림으로 표시함", T.danger } end
  local items = SourceItems(list, T)
  local text
  if #items == 0 then
    text = learned and "이미 배운 레시피입니다." or (ns.Trainer and ns.Trainer.SourceText(id, key) or "획득처 미확인. 상급자 창·상인 창을 열거나 제작법을 얻으면 자동으로 채워집니다.")
  else
    text = "[A] 게임에서 직접 봄 · [B] 자료(미검증). 좌표가 있는 줄을 누르면 길 안내합니다."
  end
  local badges = { learned and { "배움", T.accent } or { "안 배움", T.muted } }
  if not learned then badges[#badges + 1] = KP.TrustPill(k.state, id) end
  if r.cd then badges[#badges + 1] = { "쿨다운", T.warning } end
  local la, sure = LearnAtOf(id)
  local sub = learned and "배운 레시피" or ("안 배운 레시피" .. (la and (" · 숙련도 %d부터%s"):format(la, sure and "" or "(자료)") or ""))
  pg.P.detail:ShowItem({ title = r.name or ("레시피 #" .. id), sub = sub, badges = badges, kv = kv, text = text,
    input = { label = "내 메모 (Enter로 저장, 이 컴퓨터에만)", text = note and note.text or "", hint = "예: 은행 옆 상인이 팖",
      onCommit = function(t) Safe("메모 저장", K.SetNote, id, t) Redraw(pg) end },
    list = #items > 0 and items or nil, listTitle = ("획득처 %d"):format(#items), onPick = GoStop,
    buttons = KP.RecButtons(pg, key, id, learned, note) })
end

-- 계획 ---------------------------------------------------------------------------------------
local function PlanBuild(parent, pg)
  local K = Kit()
  pg.P = K.ListDetail(parent, { toolbar = true, stats = 4, listTitle = "단계", detailTitle = "자세히", ratio = 0.55,
    list = { twoLine = true, rightW = 120, empty = "",
      onSelect = function(it) pg.sel = it.key pg.draw(pg, true) end } })
  pg.modeBtn = pg.P.listCard:AddHeadButton("방법", "ghost", 120, function()
    local key = UI.Prof()
    local P = ns.Plan
    local g = key ~= nil and P.GetGoal(key)
    if not g then return end
    local i = 1
    for j, m in ipairs(P.MODES) do if m == g.mode then i = j end end
    Safe("방법 바꾸기", P.SetMode, key, P.MODES[(i % #P.MODES) + 1])
    Dirty()
    pg.draw(pg)
  end)
  -- (0.26.0) 목표는 주 단추로도: 누르면 목표 줄을 골라 오른쪽에 입력칸·빠른 목표
  pg.P.toolbar:SetPrimary("목표 바꾸기", function() pg.sel = "goal" pg.draw(pg, true) end, 100)
end

local function SetGoal(pg, key, v)
  local ok, why = ns.Plan.SetGoal(key, v)
  pg.msg = (not ok) and why or nil
  pg.sel = "goal"
  Dirty()
  pg.draw(pg)
end

-- (0.25.0) 목표 상세의 키-값: 방법·진행 + 새 엔진이면 예상 비용·믿을 만함·가격 없음 안내
local function PlanKV(g, pr, plan)
  local P, T = ns.Plan, T_()
  local kv = { { "방법", P.MODE_KO[g.mode] or "" } }
  if pr then kv[#kv + 1] = { "진행", pr.done and "달성" or ("남은 %d · %d%%"):format(pr.left, pr.pct) } end
  if type(plan) ~= "table" or plan.done then return kv end
  if plan.fallback == "noPrice" then
    kv[#kv + 1] = { "골드 최소", "가격 정보(Auctionator)가 없어 횟수 최소로 계산했습니다", T and T.warning }
  end
  local c = plan.costs
  local Money = ns.Price and ns.Price.Money
  if c and c.priced and Money then
    local extra = {}
    if c.unknownKinds > 0 then extra[#extra + 1] = ("값 모름 재료 %d종"):format(c.unknownKinds) end
    if c.feeUnknown > 0 then extra[#extra + 1] = ("수업료 모름 %d개"):format(c.feeUnknown) end
    kv[#kv + 1] = { "예상 비용", Money(c.total) .. (#extra > 0 and (" + " .. table.concat(extra, ", ")) or ""), T and T.gold }
    if (c.value or 0) > 0 then kv[#kv + 1] = { "되팔면", "약 " .. Money(c.value) .. " 돌아옴(추정)", T and T.text2 } end
  end
  if plan.confidence then kv[#kv + 1] = { "믿을 만함", plan.confidence.label } end
  return kv
end

-- (0.29.0) 계산 설정: 유산 특성 "야근"(Working Overtime) 단계, 결과물 값 빼기
function KP.OptsText()
  local P = ns.Plan
  local ot = P.Overtime and P.Overtime() or 0
  return ("야근 %d단계 · 결과물 값 빼기 %s"):format(ot, (P.NetValue and P.NetValue()) and "켬" or "끔")
end

function KP.OptsDetail(pg)
  local P, T = ns.Plan, T_()
  local ot = P.Overtime()
  local net = P.NetValue()
  local kv = {
    { "유산 야근", ot > 0 and ("%d단계 · 노랑·초록 확률 ×%.2f"):format(ot, 1 + P.OVERTIME_STEP * ot) or "안 씀" },
    { "결과물 값 빼기", net and "켬 (골드 최소에서만)" or "끔", net and T.accent or T.muted },
  }
  local text = "야근(Working Overtime)은 유산 특성입니다. 단계마다 숙련 오를 확률이 4%씩 올라 계산 횟수가 줄어듭니다."
    .. " 곱셈으로 계산합니다(추정, 게임 공식 미확인). 게임에서 단계를 읽지 못해 직접 맞춰 주세요.\n"
    .. "결과물 값 빼기를 켜면 만든 물건을 되팔 값(경매가 ×0.95의 절반, 또는 상점 판매가)을 비용에서 뺍니다."
  local btns = {
    { ("야근 %d → %d단계"):format(ot, (ot + 1) % (P.OVERTIME_MAX + 1)), "primary", function()
      Safe("야근 단계", P.SetOvertime, (ot + 1) % (P.OVERTIME_MAX + 1)) Dirty() pg.draw(pg) end, 130 },
    { net and "결과물 값 빼기 끄기" or "결과물 값 빼기 켜기", "secondary", function()
      Safe("결과물 값", P.SetNetValue, not net) Dirty() pg.draw(pg) end, 140 },
  }
  pg.P.detail:ShowItem({ title = "계산 설정", sub = "모든 전문기술에 함께 적용", kv = kv, text = text, buttons = btns })
end

-- (0.29.0) 게임에서 본 쿨다운·필요한 것 → kv 줄들
function KP.CondKV(id, kv)
  local db = ns.db
  local r = db and db.recipes and db.recipes[id]
  if type(r) ~= "table" then return kv end
  local T = T_()
  if r.cd then
    local left = r.cdUntil and (r.cdUntil - time()) or 0
    local txt = left > 0 and ("있음 · 약 %s 남음"):format(left >= 3600 and (math.ceil(left / 3600) .. "시간") or (math.ceil(left / 60) .. "분"))
      or "있음"
    kv[#kv + 1] = { "쿨다운", txt .. " · 계획에서 뺌", T.warning }
  end
  if type(r.req) == "table" and r.req[1] then kv[#kv + 1] = { "필요한 것", table.concat(r.req, ", ") .. " (게임에서 봄)" } end
  return kv
end

-- (0.25.0) 이유 줄: 최대 n줄. "배워야 올릴 수 있음"이 있으면 "다른 방법 없음"은 뺌(같은 말)
function KP.ReasonLines(reasons, n)
  local E = ns.Engine
  local out, need = {}, false
  for _, r in ipairs(reasons or {}) do if r.kind == "learnNeeded" then need = true end end
  for _, r in ipairs(reasons or {}) do
    if #out >= (n or 2) then break end
    if not (need and r.kind == "noAlt") then
      local line = E and E.ReasonText(r)
      if line then out[#out + 1] = "· " .. line end
    end
  end
  return out
end

function KP.PlanDraw(pg, keepOff)
  local T = T_()
  ProfPills(pg)
  local key = UI.Prof()
  local P, PL = ns.Plan, ns.Planner
  local st = pg.P.stats
  if key == nil then
    for i = 1, 4 do st:Set(i, ({ "현재", "목표", "예상 횟수", "재료" })[i], "-", "", T.muted) end
    pg.P.list:SetEmpty("전문기술이 없습니다.")
    pg.P.list:SetItems({}, keepOff)
    pg.P.detail:ShowItem({ empty = "전문기술을 배우면 목표와 계획을 세울 수 있습니다." })
    pg.modeBtn:Hide()
    return
  end
  if pg.key ~= key then pg.key, pg.msg, pg.sel = key, nil, nil end
  local prof = ns.Char().profs[key]
  local g = P.GetGoal(key)
  local pr = P.Progress(key)
  local plan, why
  if g then
    if PL then plan, why = PL.Plan(key) else plan, why = P.Build(key, g.target, g.mode) end
  end
  st:Set(1, "현재", ("%s / %s"):format(tostring(type(prof) == "table" and prof.rank or "?"), tostring(type(prof) == "table" and prof.max or "?")),
    ProfName(key), T.text)
  if pr then
    st:Set(2, "목표", tostring(pr.target), pr.done and "달성" or ("남은 %d · %d%%"):format(pr.left, pr.pct), pr.done and T.success or T.accent)
  else
    st:Set(2, "목표", "없음", "맨 위 목표 줄에서 정합니다", T.muted)
  end
  local cmp = plan and not plan.done and ns.Stock and ns.Stock.Compare(plan)
  if plan and not plan.done then
    st:Set(3, "예상 횟수", P.CraftsText(plan.craftsLo, plan.crafts, plan.craftsHi), "범위는 예상값", T.text)
  else
    st:Set(3, "예상 횟수", "-", "", T.muted)
  end
  if cmp then
    st:Set(4, "재료", cmp.shortN > 0 and ("부족 " .. cmp.shortN .. "종") or "충분", "충분 " .. cmp.enoughN .. "종 · [재료]",
      cmp.shortN > 0 and T.warning or T.success)
  else
    st:Set(4, "재료", "-", "", T.muted)
  end
  pg.modeBtn:SetShown(g ~= nil)
  if g then pg.modeBtn:SetLabel("방법: " .. (P.MODE_KO[g.mode] or tostring(g.mode))) end
  -- 목록: 목표 줄 + 단계
  local items = {}
  items[1] = { key = "goal", title = g and ("목표 숙련도 %d · %s"):format(g.target, P.MODE_KO[g.mode] or "") or "목표 숙련도 정하기",
    sub = g and "누르면 목표 바꾸기·빠른 목표·지우기" or "누르고 오른쪽에 목표 숙련도를 넣어 주세요", dot = g and T.accent or T.warning,
    pill = g and nil or { "필요", T.warning } }
  local views, bankSeen = {}, false
  local empty
  if pg.msg then empty = pg.msg
  elseif not g then empty = nil
  elseif not plan then empty = why
  elseif plan.done or (pr and pr.done) then empty = "목표 달성! 새 목표를 넣어 주세요."
  else
    if PL then views, bankSeen = PL.Steps(plan) end
    for i, s in ipairs(plan.steps or {}) do
      local sub
      if s.learned then
        local mats = {}
        for _, m in ipairs(s.mats or {}) do mats[#mats + 1] = ("%s ×%d"):format(ItemName(m.id), (m.n or 0) * (s.crafts or 0)) end
        sub = #mats > 0 and table.concat(mats, ", ") or "재료 없음"
      elseif s.learnKnown and ns.Trainer then
        sub = "먼저 배우기 · " .. ns.Trainer.SourceText(s.id, key, true)
      else
        sub = "먼저 배워야 함 · " .. P.LearnText(s)
      end
      local v = views[i]
      local pill = v and #v.short > 0 and { "부족 " .. #v.short, T.danger } or (not s.learned and { "배우기", T.warning }) or nil
      items[#items + 1] = { key = "s" .. i, i = i, s = s, v = v, title = ("%d. %s%s"):format(i, s.name or "?", s.learned and "" or " (안 배움)"),
        sub = sub, right = ("%d→%d · %s"):format(s.from, s.to, P.CraftsText(s.craftsLo, s.crafts, s.craftsHi)),
        color = DiffCol(s.color), pill = pill }
    end
    if #items == 1 then empty = "쓸 수 있는 레시피가 없습니다." end
  end
  if empty then items[#items + 1] = { key = "empty", title = empty, dim = true } end
  -- (0.29.0) 계산 설정 줄(야근 단계·결과물 값 빼기)
  items[#items + 1] = { key = "opts", title = "계산 설정", sub = KP.OptsText(), dot = T.muted }
  local selIt
  for _, it in ipairs(items) do if it.key == pg.sel then selIt = it end end
  if not selIt or selIt.key == "empty" then selIt = items[2] and items[2].s and items[2] or items[1] end
  pg.sel = selIt.key
  pg.P.list.sel = pg.sel
  pg.P.list:SetItems(items, keepOff)
  pg.count = #items
  -- 주의(계획 전체)
  local warn = {}
  if plan and not plan.done then
    if plan.needTrainer then
      local nr = plan.nextRank
      if nr and ns.Trainer then
        warn[#warn + 1] = ("최대 숙련도 %s · 먼저 %s(숙련도 %d · %s) · %s"):format(tostring(plan.max), nr.name, nr.skill,
          ns.Trainer.Money(nr.cost), ns.Trainer.Where(nr.trainer))
      else
        local tier = PL and PL.TierAfter(plan.max)
        warn[#warn + 1] = "최대 숙련도 " .. tostring(plan.max) .. " · 상급자에게 다음 단계를 먼저 배워야 합니다"
          .. (tier and ("(%s, 최대 %d · 조건 미확인)"):format(tier.name, tier.cap) or "")
      end
    end
    if plan.learnFirst and #plan.learnFirst > 0 then warn[#warn + 1] = "안 배운 레시피 " .. #plan.learnFirst .. "개를 먼저 배워야 합니다" end
    for _, gp in ipairs(plan.gaps or {}) do warn[#warn + 1] = ("%d~%d: 쓸 레시피 없음"):format(gp.from, gp.to) end
  end
  if selIt.key == "opts" then
    KP.OptsDetail(pg)
    return
  end
  if selIt.key == "goal" or selIt.key == "empty" then
    local btns = {}
    for _, t in ipairs(PL and PL.Targets(key) or {}) do
      if #btns < 4 then btns[#btns + 1] = { t.label, "secondary", function() SetGoal(pg, key, t.value) end, 64 } end
    end
    if g then btns[#btns + 1] = { "지우기", "ghost", function() Safe("목표 지우기", P.ClearGoal, key) pg.msg = nil Dirty() pg.draw(pg) end, 70 } end
    pg.P.detail:ShowItem({ title = g and ("목표 숙련도 %d"):format(g.target) or "목표 숙련도", sub = ProfName(key),
      kv = g and PlanKV(g, pr, plan) or nil,
      text = (pg.msg and (pg.msg .. "\n") or "") .. "숫자를 넣고 Enter. 아래 단추는 빠른 목표입니다. 배운 레시피와 안 배운 레시피로 추천 순서를 계산합니다."
        .. (#warn > 0 and ("\n주의: " .. table.concat(warn, " · ")) or ""),
      input = { label = "목표 숙련도", text = g and tostring(g.target) or "", hint = "예: 150", onCommit = function(t) SetGoal(pg, key, t) end },
      buttons = btns })
    return
  end
  -- 단계 상세 (플래너 카드와 같은 자료)
  local s, v = selIt.s, selIt.v
  -- (0.25.0) 상세 카드가 넘치지 않게 줄을 줄임(스크린샷 2026-12-12: 재료 목록이 창 밖으로 나감)
  --   키-값 최대 5줄(구간+처음 색, 횟수, 배우기, 가능 횟수, 예상 재료값+믿을 만함), 설명 최대 3줄(이유 2 + 대체 1).
  --   계획 전체 주의는 목표 줄 상세에만 보여 줌.
  local colorKo = ns.DIFF_KO and ns.DIFF_KO[s.color]
  local kv = { { "구간", ("%d → %d"):format(s.from, s.to) .. (colorKo and (" · 처음 " .. colorKo) or "") },
    { "횟수", P.CraftsText(s.craftsLo, s.crafts, s.craftsHi) } }
  local stop
  if not s.learned and s.learnKnown and ns.Trainer and ns.Go then
    local t = ns.Trainer.ForRecipe(s.id)[1]
    stop = t and ns.Go.StopForTrainer(t.trainer) or nil
    kv[#kv + 1] = { "배우는 곳", ns.Trainer.SourceText(s.id, key, true) }
  elseif not s.learned then
    local k = ns.Know and ns.Know.Text(s.id, false, true)
    kv[#kv + 1] = { "배우기", P.LearnText(s) .. (k and (" · " .. k) or "") }
  end
  if v and #v.mats > 0 then
    local can = bankSeen and v.canAll or v.canBags
    kv[#kv + 1] = { "가능 횟수", ("%d회 / 필요 %d · %s%s"):format(can, v.need, bankSeen and "은행 포함" or "가방만",
      selIt.i > 1 and " · 앞 단계 뒤" or ""), can >= v.need and T.success or T.warning }
  end
  do
    local r = ns.db and ns.db.recipes and ns.db.recipes[s.id]
    if type(r) == "table" and type(r.req) == "table" and r.req[1] then kv[#kv + 1] = { "필요한 것", table.concat(r.req, ", ") } end
  end
  local mats = {}
  for _, m in ipairs(v and v.mats or {}) do
    mats[#mats + 1] = { key = m.id, id = m.id, title = ("%s ×%d"):format(m.name, m.n),
      sub = ("필요 %d · 가방 %d · 은행 %s"):format(m.need, m.bags, bankSeen and tostring(m.bank) or "?"),
      pill = m.short > 0 and { "부족 " .. m.short, T.danger } or { "충분", T.success } }
  end
  -- (0.25.0) 새 엔진: 예상 골드·믿을 만함·추천 이유
  local Money = ns.Price and ns.Price.Money
  if plan and plan.engine == 2 and ns.Engine then
    local parts = {}
    if Money and plan.costs and plan.costs.priced then
      parts[#parts + 1] = Money(s.cost or 0) .. ((s.unknownN or 0) > 0 and (" + 값 모름 %d종"):format(s.unknownN) or "")
    end
    if Money and (s.value or 0) > 0 then parts[#parts + 1] = "되팔기 −" .. Money(s.value) end
    if s.conf then parts[#parts + 1] = "믿을 만함 " .. ns.Engine.ConfText(s.conf) end
    if #parts > 0 then kv[#kv + 1] = { "예상 재료값", table.concat(parts, " · "), T.gold } end
  end
  local text = KP.ReasonLines(s.reasons, 2)
  local alts = PL and PL.Alts(key, plan, selIt.i) or {}
  local a = alts[1]
  if a then
    text[#text + 1] = ("대체: %s · 약 %d회%s%s"):format(a.name or "?", a.crafts, a.to < s.to and (" · %d까지"):format(a.to) or "",
      #alts > 1 and (" · 외 " .. (#alts - 1)) or "")
  end
  local btns = {}
  if stop then btns[#btns + 1] = { "상급자 길 안내", "primary", function() Safe("길 안내", ns.Go.To, stop) end, 120 } end
  -- (0.32.0) 1단계 = 이번 단계, 2단계 = 다음 단계, 그 뒤 = 목표까지(그 단계 재료는 이 상세 목록에 있음)
  local scope = selIt.i == 1 and "step" or (selIt.i == 2 and "next" or "goal")
  btns[#btns + 1] = { "재료 보기", stop and "secondary" or "primary", function() KP.Go("supply", { key = key, scope = scope }) end, 96 }
  pg.P.detail:ShowItem({ title = s.name or "?", sub = ("%d단계 · %s"):format(selIt.i, s.learned and "배움" or "안 배움"), kv = kv,
    text = #text > 0 and table.concat(text, "\n") or nil, list = #mats > 0 and mats or nil, listTitle = ("재료 %d종 (누르면 획득처)"):format(#mats),
    onPick = function(it) KP.Go("source", { key = key, id = it.id }) end, buttons = btns })
end

-- 재료 (0.26.0, 예전 "수급") ---------------------------------------------------------------------------------------
local SUP_TABS = { { "mats", "재료" }, { "want", "구할 것" }, { "trip", "동선" }, { "check", "체크" } }

local function SupBuild(parent, pg)
  local K = Kit()
  pg.tab = "mats"
  pg.P = K.ListDetail(parent, { toolbar = true, stats = 4, listTitle = "", detailTitle = "자세히", ratio = 0.52,
    list = { twoLine = true, rightW = 120, empty = "",
      onSelect = function(it)
        pg.sel = it.key
        pg.draw(pg, true)
      end,
      onCheck = function(it) if it.cid then Safe("손 체크", ns.Check.Toggle, UI.Prof(), it.cid) pg.sel = it.key pg.draw(pg, true) end end } })
  pg.tabBtns = {}
  for i = #SUP_TABS, 1, -1 do
    local t = SUP_TABS[i]
    pg.tabBtns[t[1]] = pg.P.listCard:AddHeadButton(t[2], "secondary", (t[1] == "check" or t[1] == "want") and 84 or 56, function()
      pg.tab, pg.sel = t[1], nil
      pg.draw(pg)
    end)
  end
end

function KP.SupDraw(pg, keepOff)
  local T = T_()
  ProfPills(pg)
  local key = UI.Prof()
  local P = ns.Plan
  local st = pg.P.stats
  local g = key ~= nil and P.GetGoal(key)
  local plan, why, target
  if g then
    if ns.Planner then plan, why = ns.Planner.Plan(key) else plan, why = P.Build(key, g.target, g.mode) end
    target = g.target
  elseif key ~= nil and ns.Planner and ns.Planner.NowPlan then
    -- (0.32.0) 목표를 저장하지 않았으면 [추천]과 같은 자동 목표 계획([추천]에서 단추를 눌렀는데 "목표가 없습니다"가 나오던 것)
    local auto
    plan, why, auto, target = ns.Planner.NowPlan(key)
    if not (plan and auto) then plan, target = nil, nil end
  end
  -- (0.32.0) 범위별 비교: 이번 단계 / 다음 단계 / 목표까지 (Stock.CompareScope)
  local scope = KP.scope
  local St = ns.Stock
  local cmp = plan and not plan.done and St and (St.CompareScope and St.CompareScope(plan, scope) or St.Compare(plan))
  local stepId = plan and ns.Planner and ns.Planner.StepId and ns.Planner.StepId(plan, scope == "next" and 2 or 1)
  if pg.tab == "mats" and scope ~= "goal" and pg.stepId ~= nil and stepId ~= pg.stepId and pg.sel ~= "scope" then
    pg.sel = nil -- 단계가 바뀜(단계 끝·목표 변경·재계산): 이전 단계 재료 줄 선택을 지움
  end
  pg.stepId = stepId
  local cItems, cDone, cTotal
  if key ~= nil and g and ns.Check then cItems, cDone, cTotal = ns.Check.List(key) end
  for k, b in pairs(pg.tabBtns) do b:SetKind(k == pg.tab and "selected" or "secondary") end
  pg.tabBtns.check:SetLabel(cTotal and ("체크 %d/%d"):format(cDone or 0, cTotal) or "체크")
  -- (0.28.0) 구할 것: 목표와 상관없이 사용자가 넣은 재료·레시피
  local wItems, wDone, wTotal = {}, 0, 0
  if key ~= nil and ns.Want then wItems, wDone, wTotal = ns.Want.Items(key) end
  pg.tabBtns.want:SetLabel(wTotal > 0 and ("구할 것 %d/%d"):format(wDone, wTotal) or "구할 것")
  if cmp and not cmp.none then
    st:Set(1, "부족", tostring(cmp.shortN) .. "종", KP.ScopeName(scope, target), cmp.shortN > 0 and T.warning or T.success)
    st:Set(2, "충분", tostring(cmp.enoughN) .. "종", "", T.success)
    st:Set(3, "은행", cmp.bankSeenAt and "확인" or "기록 없음", cmp.bankSeenAt and ns.Ago(cmp.bankSeenAt) or "은행을 한 번 열어 주세요",
      cmp.bankSeenAt and T.text or T.warning)
    local cost = ns.Price and ns.Price.Cost and ns.Price.Cost(cmp.rows)
    if cost and cost.known > 0 then
      st:Set(4, "부족분 값", ns.Price.Money(cost.total) .. (cost.unknown > 0 and "+" or ""), "Auctionator 가격", T.gold)
    else
      st:Set(4, "체크", cTotal and ("%d/%d"):format(cDone or 0, cTotal) or "-", "준비 항목", T.text)
    end
  else
    for i = 1, 4 do st:Set(i, ({ "부족", "충분", "은행", "체크" })[i], "-", "", T.muted) end
  end
  -- 주 단추: 동선 = 순서대로 안내, 재료·구할 것 = Auctionator 쇼핑 목록 만들기(부족한 것이 있을 때)
  local shop = (pg.tab == "mats" or pg.tab == "want") and key ~= nil and ns.Want and ns.Price and ns.Price.ShoppingAvailable()
    and ns.Want.Shopping(key, plan, scope) or nil
  if pg.tab == "trip" then
    pg.P.toolbar:SetPrimary("순서대로 안내", function() if ns.Trip then Safe("동선 안내", ns.Trip.Start, key) end end, 120)
  elseif shop and #shop > 0 then
    pg.P.toolbar:SetPrimary("쇼핑 목록 만들기", function() KP.MakeShopping(key, plan, scope) end, 130)
  else
    pg.P.toolbar:SetPrimary(nil)
  end
  local items, empty = {}, nil
  if key == nil then empty = "전문기술이 없습니다."
  elseif pg.tab == "want" then
    pg.P.listCard:SetTitle("") -- (0.31.1) 제목 없음: 머리 단추 4개가 자리를 다 써서 "구…"로 잘렸음. 고른 단추가 제목 역할
    for _, w in ipairs(wItems) do
      local sub, pill
      if w.kind == "item" then
        sub = ("필요 %d · 가방 %d · 은행 %d"):format(w.n, w.bags or 0, w.bank or 0)
        pill = w.done and { "충분", T.success } or { "부족 " .. w.short, T.danger }
      else
        sub = ns.Trainer and ns.Trainer.SourceText(w.id, key, true) or "레시피"
        pill = w.done and { "배움", T.success } or { "레시피", T.info }
      end
      items[#items + 1] = { key = "w" .. w.kind .. w.id, w = w, id = w.id, title = w.name, sub = sub, pill = pill, dim = w.done }
    end
    if #items == 0 then
      empty = "아직 넣은 것이 없습니다. 재료나 레시피 자세히에서 [구할 것에 넣기]를 누르면 여기에 모입니다."
    end
  elseif not g and not plan then empty = "목표가 없습니다. [계획]에서 목표 숙련도를 정해 주세요."
  elseif not plan then empty = why
  elseif plan.done then empty = "목표 달성! 새 목표를 넣어 주세요."
  elseif pg.tab == "mats" then
    pg.P.listCard:SetTitle("") -- (0.31.1) "목…"으로 잘리던 제목 대신 목표는 위 [부족] 칸에 "목표 n까지"
    -- (0.32.0) 맨 위 "범위" 줄: 누르면 오른쪽에서 [이번 단계][다음 단계][목표 N까지]
    items[1] = KP.ScopeRow(cmp, scope, target, T)
    local rows = {}
    if cmp then
      for _, r in ipairs(cmp.rows) do rows[#rows + 1] = r end
      for _, r in ipairs(cmp.unused) do rows[#rows + 1] = r end
    end
    for _, e in ipairs(rows) do
      local bank = tostring(e.bank or 0)
      if not cmp.bankSeenAt then bank = "?" elseif time() - cmp.bankSeenAt > P.BANK_OLD then bank = bank .. "(기록)" end
      local right = ("가방 %d · 은행 %s"):format(e.bags or 0, bank)
      if scope == "next" then right = ("남는 수 %d"):format(e.have or 0) end
      local sub, pill
      if e.status == "short" then
        local cost = ns.Price and ns.Price.ShortText(e.id, e.short)
        sub = (cost and (cost .. " · ") or "") .. (ns.Sources and ns.Sources.Best(e.id) or "획득처 미확인")
        if (e.alts or 0) > 0 then sub = sub .. (" · 다른 캐릭터 %d"):format(e.alts) end
        pill = { "부족 " .. e.short, T.danger }
      elseif e.status == "enough" then
        sub = ("필요 %d"):format(e.need) .. ((e.alts or 0) > 0 and (" · 다른 캐릭터 " .. e.alts) or "")
        pill = { "충분", T.success }
      else
        sub = "계획에 안 쓰임 · 이 전문기술 재료"
        pill = { "안 쓰임", T.muted }
      end
      items[#items + 1] = { key = "m" .. tostring(e.id), id = e.id, e = e, title = e.name or ItemName(e.id), sub = sub,
        right = right, pill = pill, dim = e.status ~= "short" and e.status ~= "enough" }
    end
    if #items == 1 and cmp and cmp.none then
      items[#items + 1] = { key = "none", title = scope == "next" and ("다음 단계가 없습니다. 이번 단계를 마치면 목표 %d에 닿습니다."):format(target or plan.to)
        or "이번 단계가 없습니다.", dim = true }
    elseif #items == 1 then
      items[#items + 1] = { key = "none", title = "이 범위에 필요한 재료가 없습니다.", dim = true }
    end
  elseif pg.tab == "trip" then
    pg.P.listCard:SetTitle("") -- (0.31.1)
    local trip, why2
    if ns.Trip then trip, why2 = ns.Trip.Build(key) end
    pg.trip = trip
    if not trip then empty = why2 or "동선을 만들 수 없습니다."
    else
      for i, e in ipairs(trip.stops) do
        local what = {}
        for _, m in ipairs(e.mats or {}) do what[#what + 1] = ("%s %d개"):format(m.name, m.short) end
        for _, n in ipairs(e.learn or {}) do what[#what + 1] = (e.kinds and e.kinds.trainer and "배우기 " or "구하기 ") .. n end
        local sub = table.concat(what, " · ")
        if e.ext then sub = sub .. " · 외부 자료(미검증)" end
        items[#items + 1] = { key = "t" .. i, e = e, title = ("%d. %s"):format(i, e.name or "목적지"), sub = sub, right = e.place,
          color = e.travel == "continent" and T.warning or nil,
          stop = ns.Go and { map = e.map, x = e.x, y = e.y, npc = e.npc, title = e.title, place = e.place } or nil }
      end
      if #items == 0 then
        empty = #trip.unknown > 0 and "부족한 재료의 좌표가 확인된 획득처가 없습니다." or "들를 곳이 없습니다(부족한 재료 없음)."
      end
    end
  else
    pg.P.listCard:SetTitle("") -- (0.31.1)
    if not cItems then empty = cDone or "체크리스트가 없습니다."
    else
      for _, e in ipairs(cItems) do
        items[#items + 1] = { key = "c" .. tostring(e.id), cid = e.id, e = e, title = e.text, right = e.right ~= "" and e.right or nil,
          check = e.done and true or false, dim = e.done,
          pill = e.done and (e.manual and not e.auto and { "손 체크", T.info } or { "완료", T.success }) or nil }
      end
    end
  end
  pg.P.list:SetEmpty(empty or "표시할 것이 없습니다.")
  local selIt
  for _, it in ipairs(items) do if it.key == pg.sel then selIt = it end end
  -- (0.32.0) 재료 탭은 범위 줄이 아닌 첫 재료 줄을 먼저 고름
  if not selIt and items[1] and items[1].key == "scope" then selIt = (items[2] and items[2].key ~= "none") and items[2] or items[1] end
  selIt = selIt or items[1]
  pg.sel = selIt and selIt.key or nil
  pg.P.list.sel = pg.sel
  pg.P.list:SetItems(items, keepOff)
  pg.count = #items
  if not selIt then
    pg.P.detail:ShowItem({ empty = empty or "표시할 것이 없습니다." })
    return
  end
  if pg.tab == "mats" and (selIt.key == "scope" or selIt.key == "none") then
    KP.ScopeDetail(pg, key, plan, scope, target)
  elseif pg.tab == "mats" then
    local e, id = selIt.e, selIt.id
    local c = ns.Stock and ns.Stock.Count(id) or { bags = 0, bank = 0, have = 0, alts = 0 }
    -- (0.31.1) 필요·가진 수를 한 줄로(부족은 위 알약). 줄이 많아 아래 획득처 목록이 단추를 덮던 것(친구 화면, 2026-12-13)
    local kv = { { "필요 · 가진 수", ("%d · %d (가방 %d · 은행 %d)"):format(e.need or 0, (c.bags or 0) + (c.bank or 0), c.bags or 0, c.bank or 0) } }
    -- (0.32.0) 다음 단계: 이번 단계가 먼저 쓰고 남는 수 / 목표까지: 단계별로 얼마나 쓰는지
    if scope == "next" and e.status ~= "unused" then
      kv[#kv + 1] = { "이번 단계 뒤", ("남는 수 %d (이번 단계에 %d개 씀)"):format(e.have or 0, math.max(0, (c.have or 0) - (e.have or 0))) }
    elseif scope == "goal" and e.byStep then
      local parts = {}
      for i, b in ipairs(e.byStep) do
        if i > 3 then parts[#parts + 1] = ("외 %d단계"):format(#e.byStep - 3) break end
        parts[#parts + 1] = ("%d. %s %d"):format(b.i, b.name or "?", b.need)
      end
      kv[#kv + 1] = { "단계별", table.concat(parts, " · ") }
    end
    if (c.alts or 0) > 0 then kv[#kv + 1] = { "다른 캐릭터", tostring(c.alts) } end
    local src = ns.Sources and ns.Sources.For(id) or {}
    local list = SourceItems(src, T)
    local listTitle = ("획득처 %d · 좌표 줄을 누르면 길 안내"):format(#list)
    -- (0.35.0) 부족한 재료를 직접 만들 수 있으면 하위 재료(가진 수 뺌)를 획득처 위에
    local SM = ns.SubMats
    local sm = SM and (e.short or 0) > 0 and SM.Build(id, e.short, { reserve = SM.Reserve(plan, scope, cmp) }) or nil
    local shown = list
    if sm then
      shown = SubItems(sm, cmp and cmp.bankSeenAt, T)
      if #list > 0 then shown[#shown + 1] = { key = "srcHead", head = true, title = listTitle } end
      for _, it in ipairs(list) do shown[#shown + 1] = it end
      listTitle = ("직접 만들려면 · %d회 제작 (한 번에 %d개%s)"):format(sm.crafts, sm.q, sm.qKnown and "" or "로 셈")
    end
    local av = ns.Sources and ns.Sources.Available() or {}
    local from = {}
    if av.rs then from[#from + 1] = "ReagentSource" end
    if av.la then from[#from + 1] = "LootAssist" end
    -- (0.27.0, 4단계) 재료 획득처 연결: [가까운 곳 길 안내](주) · [획득처 크게 보기](F12와 같은 페이지). 꺼짐·없음이면 안내 글
    local rsState = KP.RSState()
    local btns, note = {}, nil
    if rsState == "on" then
      local has = false
      for _, it in ipairs(list) do if it.stop then has = true break end end
      if has then
        btns[#btns + 1] = { "가까운 곳 안내", "primary", function()
          -- 재료 획득처가 못 하면(위치 없음 등) 이 목록의 첫 좌표 줄로 안내
          if not ns.Sources.RSGuide(id) then
            for _, it in ipairs(list) do if it.stop then GoStop(it) break end end
          end
        end, 100 }
      end
      local k = ns.Sources.RSKey()
      btns[#btns + 1] = { "크게 보기", #btns == 0 and "primary" or "secondary", function() ns.Sources.RSOpen(id) end, 76 }
      if k then note = ("재료 줄에서 %s를 눌러도 크게 보기와 같습니다."):format(k) end
    elseif rsState == "off" then
      note = "재료 획득처 모듈이 꺼져 있어 일부 획득처를 보여 줄 수 없습니다. (설정 › 모듈)"
    end
    if ns.Want then
      local has = ns.Want.Has(key, "item", id)
      btns[#btns + 1] = { has and "구할 것에서 빼기" or "구할 것에 넣기", #btns == 0 and "primary" or "ghost", function()
        if has then ns.Want.Remove(key, "item", id) else ns.Want.Add(key, "item", id, math.max(e.need or 1, 1)) end
        pg.draw(pg, true)
      end, 110 }
    end
    pg.P.detail:ShowItem({ title = selIt.title, kv = kv,
      badges = { (e.short or 0) > 0 and { "부족 " .. e.short, T.danger } or { "충분", T.success },
        e.status ~= "unused" and { KP.ScopeName(scope, target), T.info } or nil },
      text = (#list == 0 and ((ns.Sources and ns.Sources.Best(id) or "획득처 정보가 없습니다.") .. "\n") or "")
        .. (#from > 0 and ("자료: " .. table.concat(from, "·")) or "자료 없음")
        .. (note and ("\n" .. note) or ""),
      list = #shown > 0 and shown or nil, listTitle = listTitle, buttons = btns,
      onPick = function(it)
        if it and it.sm then
          if rsState == "on" then ns.Sources.RSOpen(it.id) end -- 하위 재료 줄 = 그 재료의 획득처 크게 보기
        else GoStop(it) end
      end })
  elseif pg.tab == "trip" then
    local e = selIt.e
    local kv = { { "장소", e.place or "-" } }
    if e.travel == "continent" then kv[#kv + 1] = { "이동", "다른 대륙", T.warning } end
    if e.ext then kv[#kv + 1] = { "자료", "외부 자료(미검증)", T.warning } end
    local text = selIt.sub
    local trip = pg.trip
    if trip and #trip.unknown > 0 then
      local names = {}
      for _, m in ipairs(trip.unknown) do names[#names + 1] = m.name end
      text = text .. "\n위치 미확인 재료: " .. table.concat(names, ", ")
    end
    pg.P.detail:ShowItem({ title = selIt.title, sub = "들를 곳", kv = kv, text = text,
      buttons = { { "여기만 안내", "primary", function() GoStop(selIt) end, 110 },
        { "순서대로 안내", "secondary", function() if ns.Trip then Safe("동선 안내", ns.Trip.Start, key) end end, 120 } } })
  elseif pg.tab == "want" then
    KP.WantDetail(pg, key, selIt.w)
  else
    local e = selIt.e
    pg.P.detail:ShowItem({ title = e.text, sub = e.done and "완료" or "할 일",
      kv = { e.right and e.right ~= "" and { "내용", e.right } or nil },
      text = "자동 체크는 가방·숙련도·레시피가 바뀌면 1초 뒤 맞춰집니다. 손 체크는 줄 왼쪽 칸이나 아래 단추로 켜고 끕니다.",
      buttons = { { e.done and "체크 끄기" or "체크 켜기", "primary", function()
        Safe("손 체크", ns.Check.Toggle, key, e.id)
        pg.draw(pg, true)
      end, 100 } } })
  end
end

-- (0.32.0) [재료] 맨 위 범위 줄: "이번 단계 · 돌비늘대구구이 12회" / "다음 단계 · ○○ 8회" / "목표 300까지 전체"
function KP.ScopeRow(cmp, scope, target, T)
  local st = cmp and cmp.step
  local title
  if scope == "goal" then title = KP.ScopeName("goal", target) .. " 전체"
  elseif st then
    title = ("%s · %s %d회%s"):format(KP.ScopeName(scope), st.name or "?", st.crafts or 0, st.learned and "" or " (배운 뒤)")
  else title = KP.ScopeName(scope) end
  return { key = "scope", title = title, sub = "범위 · 누르면 이번 단계 / 다음 단계 / 목표까지 바꾸기", dot = T.accent,
    pill = cmp and not cmp.none and (cmp.shortN > 0 and { "부족 " .. cmp.shortN .. "종", T.warning }
      or (cmp.ready and { scope == "goal" and "충분" or "준비 완료", T.success })) or nil }
end

-- 범위 상세: 세 범위의 부족 수 비교 + 범위 단추
function KP.ScopeDetail(pg, key, plan, scope, target)
  local T = T_()
  local St = ns.Stock
  if not (plan and St and St.CompareScope) then
    pg.P.detail:ShowItem({ empty = "계획이 없습니다." })
    return
  end
  local views = ns.Planner and ns.Planner.Steps(plan) or {}
  local kv = {}
  for _, sc in ipairs(St.SCOPES) do
    local c = St.CompareScope(plan, sc, views)
    local val
    if c.none then val = sc == "next" and "다음 단계 없음" or "없음"
    else
      val = c.shortN > 0 and ("부족 %d종 · 충분 %d종"):format(c.shortN, c.enoughN) or ("충분 %d종"):format(c.enoughN)
      if c.step then val = ("%s %d회 · "):format(c.step.name or "?", c.step.crafts or 0) .. val end
    end
    kv[#kv + 1] = { KP.ScopeName(sc, target) .. (sc == scope and " ✓" or ""), val,
      sc == scope and T.accent or ((not c.none and c.shortN > 0) and T.warning or nil) }
  end
  local btns = {}
  for _, sc in ipairs(St.SCOPES) do
    btns[#btns + 1] = { KP.ScopeName(sc, target), sc == scope and "primary" or "secondary", function()
      KP.SetScope(sc)
      pg.sel = "scope"
      pg.draw(pg)
    end, sc == "goal" and 110 or 86 }
  end
  pg.P.detail:ShowItem({ title = "재료 범위", sub = "지금: " .. KP.ScopeName(scope, target), kv = kv,
    text = "이번 단계 = 지금 추천 제작을 권장 횟수만큼 만들 재료. 다음 단계 = 이번 단계가 쓰고 남는 수로 셈. 목표까지 = 모든 단계 합계.",
    buttons = btns })
end

-- (0.28.0) 레시피 상세 단추: 안 배운 레시피면 [구할 것에 넣기/빼기] 먼저
function KP.RecButtons(pg, key, id, learned, note)
  local K = ns.Know
  local btns = {}
  if not learned and ns.Want then
    local has = ns.Want.Has(key, "recipe", id)
    btns[#btns + 1] = { has and "구할 것에서 빼기" or "구할 것에 넣기", has and "secondary" or "primary", function()
      ns.Want.Toggle(key, "recipe", id)
      Redraw(pg)
    end, 120 }
  end
  btns[#btns + 1] = { note and note.bad and "틀림 해제" or "정보 틀림", note and note.bad and "danger" or "secondary",
    function() Safe("틀림 표시", K.ToggleBad, id) Redraw(pg) end, 100 }
  btns[#btns + 1] = { "계획 보기", "ghost", function() KP.Go("plan", key) end, 90 }
  return btns
end

-- (0.28.0) 구할 것 상세: 재료 = 필요·가진 수·부족 + 획득처 단추, 레시피 = 배우는 곳 + [레시피 보기]
function KP.WantDetail(pg, key, w)
  local T = T_()
  local btns, kv, text = {}, {}, nil
  if w.kind == "item" then
    kv[#kv + 1] = { "필요", tostring(w.n) }
    kv[#kv + 1] = { "가방 · 은행", ("%d · %d"):format(w.bags or 0, w.bank or 0) }
    if (w.short or 0) > 0 then kv[#kv + 1] = { "부족", tostring(w.short), T.danger } end
    local cost = ns.Price and ns.Price.ShortText(w.id, w.short)
    if cost then kv[#kv + 1] = { "사면", cost, T.gold } end
    text = ns.Sources and ns.Sources.Best(w.id) or nil
    if KP.RSState() == "on" then
      btns[#btns + 1] = { "가까운 곳 길 안내", "primary", function() ns.Sources.RSGuide(w.id) end, 120 }
      btns[#btns + 1] = { "획득처 크게 보기", "secondary", function() ns.Sources.RSOpen(w.id) end, 120 }
    end
  else
    kv[#kv + 1] = { "상태", w.done and "배움" or "안 배움", w.done and T.success or T.warning }
    if ns.Trainer then kv[#kv + 1] = { "배우는 곳", ns.Trainer.SourceText(w.id, key, true) } end
    btns[#btns + 1] = { "레시피 보기", "primary", function() KP.Go("recipe", { key = key, id = w.id }) end, 100 }
  end
  btns[#btns + 1] = { "빼기", "ghost", function() ns.Want.Remove(key, w.kind, w.id) pg.sel = nil pg.draw(pg) end, 70 }
  pg.P.detail:ShowItem({ title = w.name, sub = w.kind == "item" and "구할 재료" or "구할 레시피",
    badges = { w.done and { w.kind == "item" and "충분" or "배움", T.success } or { w.kind == "item" and ("부족 " .. (w.short or 0)) or "안 배움", T.warning } },
    kv = kv, text = text, buttons = btns })
end

-- (0.28.0) Auctionator 쇼핑 목록 "상수팩: <전문기술>" 만들기 (계획 부족 재료 + 구할 것)
function KP.MakeShopping(key, plan, scope)
  local rows = ns.Want.Shopping(key, plan, scope)
  local ok, r = ns.Price.MakeShoppingList("상수팩: " .. ProfName(key), rows)
  if ok then ns.Print(("Auctionator 쇼핑 목록 '상수팩: %s'을 만들었습니다(%d개%s). 경매장 [쇼핑] 탭에서 검색하세요."):format(ProfName(key), r,
    scope and (" · " .. KP.ScopeName(scope, plan and plan.to) .. " 부족분 + 구할 것") or ""))
  else ns.Print("쇼핑 목록을 만들지 못했습니다: " .. tostring(r)) end
  return ok, r
end

-- 예전 화면 이름 → 페이지 ------------------------------------------------------------------
-- name = home·recipes·recipe·plan·supply·source·check, arg = 전문기술 키 또는 { key, id }
function KP.Go(name, arg)
  local key = type(arg) == "table" and arg.key or arg
  if key ~= nil then UI.prof = key end
  local tab = UI.TAB_OF[name] or "home"
  local pg = KP.pages[tab]
  if name == "recipe" and type(arg) == "table" then
    KP.wantRecipe = arg.id
    if pg then pg.sel = arg.id pg.filter, pg.stateIdx, pg.search = "all", 1, "" end
  elseif name == "source" and type(arg) == "table" then
    if pg then pg.tab, pg.sel = "mats", "m" .. tostring(arg.id) end
  elseif name == "check" then
    if pg then pg.tab, pg.sel = "check", nil end
  elseif name == "supply" and type(arg) == "table" and arg.scope then
    -- (0.32.0) 범위를 정해 [재료] › 재료로 (id가 있으면 그 재료 줄)
    KP.SetScope(arg.scope)
    if pg then pg.tab, pg.sel = "mats", arg.id and ("m" .. tostring(arg.id)) or nil end
  elseif name == "supply" and pg and pg.tab == "check" then
    pg.tab = "mats"
  end
  Dirty()
  local ok = pcall(ns.AC.OpenMain, "craft", tab)
  if ok and pg and pg.P then
    if name == "recipe" and pg.search ~= "" and pg.P.toolbar.search then pg.P.toolbar.search:SetText("") end
    Redraw(pg)
  end
  return ok
end

if KP.Active() then
  Register("home", "추천", 10, HomeBuild, KP.HomeDraw)
  Register("recipes", "레시피", 20, function(parent, pg)
    RecBuild(parent, pg)
    if KP.wantRecipe then pg.sel = KP.wantRecipe KP.wantRecipe = nil end
  end, KP.RecDraw)
  Register("plan", "계획", 30, PlanBuild, KP.PlanDraw)
  Register("supply", "재료", 40, SupBuild, KP.SupDraw)
  -- 자료가 바뀌면(스캔·체크·계획) 표시만 해 두고 보일 때 다시 그림
  ns.listeners = ns.listeners or {}
  ns.listeners[#ns.listeners + 1] = function() Dirty() end
  if ns.Make then ns.Make.onChange[#ns.Make.onChange + 1] = function() Dirty("home") end end
  local ev = CreateFrame("Frame")
  for _, e in ipairs({ "BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED" }) do pcall(ev.RegisterEvent, ev, e) end
  ev:SetScript("OnEvent", function() Dirty() end)
end
