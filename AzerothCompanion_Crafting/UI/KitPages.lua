-- (0.23.0) 제작 메뉴 = 코어 공통 페이지 틀(AzerothCompanion.Get("Kit"), 코어 0.5.2+) 카드 페이지 (AGENTS.md 0-0절)
--   예전 창(UI/Main.lua)을 메인 창에 붙이지 않고 페이지를 새로 그립니다. 자료 함수는 예전 화면과 같은 것(Recipes·Plan·Planner·
--   Stock·Sources·Trip·Check·Know)을 그대로 씁니다. 예전 창은 예전 창 스위치·코어가 없을 때를 위해 남겨 둡니다.
--   네 페이지 모두 위 도구줄 알약 = 전문기술(누르면 그 전문기술로), 숫자 칸, 왼쪽 목록 카드, 오른쪽 자세히 카드.
--   현황  : 숫자 칸(숙련도·목표·안 배운 레시피·획득처 미확인) · 전문기술 목록 · 상세(상태·다음 할 일·[계획][레시피][수급])
--   레시피: 검색칸 · 머리 단추 [전체/배움/안 배움][상태: …] · 레시피 목록 · 상세(획득 정보·재료·획득처 목록(누르면 길 안내)·메모·[정보 틀림])
--   계획  : 맨 위 "목표" 줄(누르면 목표 입력·빠른 목표·[지우기]) + 단계 목록 · 머리 단추 [방법: …] · 상세(재료 표·가능 횟수·부족·대체·주의)
--   수급  : 머리 단추 [재료][동선][체크] · 재료(부족 먼저)/들를 곳/체크 목록 · 상세(획득처 목록·길 안내·손 체크)
--   예전 상세 화면(recipe·source·check)으로 여는 요청(UI.Open)은 KP.Go가 해당 페이지와 고른 줄로 바꿉니다.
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
local function GoStop(it) if it and it.stop and ns.Go then Safe("길 안내", ns.Go.To, it.stop) end end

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

-- 현황 ---------------------------------------------------------------------------------------
local BADGE_KO = { none = "목표 없음", done = "달성", learn = "배울 것 있음", mats = "재료 확보 필요", craft = "제작하기" }
local function BadgeCol(T, b)
  return ({ none = T.muted, done = T.success, learn = T.warning, mats = T.warning, craft = T.info })[b] or T.text
end

local function HomeBuild(parent, pg)
  local K = Kit()
  pg.P = K.ListDetail(parent, { toolbar = true, stats = 4, listTitle = "전문기술", detailTitle = "자세히", ratio = 0.5,
    list = { twoLine = true, rightW = 110, empty = "아직 기록된 전문기술이 없습니다. 접속 직후라면 잠시 뒤 다시 열어 보세요.",
      onSelect = function(it) UI.prof = it.key Dirty() pg.draw(pg, true) end } })
  pg.P.toolbar:SetPrimary("진단", function() if ns.DiagRun then Safe("진단 버튼", ns.DiagRun) end end, 80)
end

function KP.HomeDraw(pg, keepOff)
  local T = T_()
  ProfPills(pg)
  local key = UI.Prof()
  local st = pg.P.stats
  local prof = key ~= nil and ns.Char().profs[key]
  local pr = key ~= nil and ns.Plan and ns.Plan.Progress(key)
  if type(prof) == "table" then
    local v = tostring(prof.rank or "?") .. " / " .. tostring(prof.max or "?")
    st:Set(1, "숙련도", v, (type(prof.bonus) == "number" and prof.bonus > 0) and ("보너스 +" .. prof.bonus) or ProfName(key), T.text)
    if pr then
      st:Set(2, "목표", pr.done and "달성" or (pr.pct .. "%"), pr.done and ("목표 " .. pr.target) or ("목표 " .. pr.target .. " · 남은 " .. pr.left),
        pr.done and T.success or T.accent)
    else
      st:Set(2, "목표", "없음", "[계획]에서 정합니다", T.muted)
    end
    local sum = ns.Recipes and ns.Recipes.Summary(key)
    if sum and sum.total and ns.HomeCounts then
      local n, unk = ns.HomeCounts(key)
      st:Set(3, "안 배운 레시피", tostring(n), "전체 " .. sum.total, n > 0 and T.text or T.success)
      st:Set(4, "획득처 미확인", tostring(unk), "안 배운 것 중", unk > 0 and T.warning or T.success)
    else
      st:Set(3, "안 배운 레시피", "-", "전문기술 창을 열면 모입니다", T.muted)
      st:Set(4, "획득처 미확인", "-", "", T.muted)
    end
  else
    for i = 1, 4 do st:Set(i, ({ "숙련도", "목표", "안 배운 레시피", "획득처 미확인" })[i], "-", "", T.muted) end
  end
  -- 전문기술 목록
  local items = {}
  for _, e in ipairs(UI.Profs()) do
    local sub = {}
    local p2 = ns.Plan and ns.Plan.Progress(e.key)
    if p2 then sub[#sub + 1] = p2.done and ("목표 " .. p2.target .. " 달성") or ("목표 " .. p2.target .. " · " .. p2.pct .. "%") end
    local sum = ns.Recipes and ns.Recipes.Summary(e.key)
    if sum and sum.total then sub[#sub + 1] = ("레시피 %d/%d"):format(sum.learnedN or 0, sum.total)
    elseif not e.gone then sub[#sub + 1] = "레시피 아직 안 모임" end
    sub[#sub + 1] = UI.SourceText(e.source) .. " · " .. ns.Ago(e.seenAt)
    local v = tostring(e.rank or "?") .. " / " .. tostring(e.max or "?")
    items[#items + 1] = { key = e.key, title = e.gone and (e.name .. " (지금은 배우지 않음)") or e.name, sub = table.concat(sub, " · "),
      right = v, dim = e.gone, dot = p2 and (p2.done and T.success or T.accent) or nil }
  end
  pg.P.list.sel = key
  pg.P.list:SetItems(items, keepOff)
  pg.count = #items
  if type(prof) ~= "table" then
    pg.P.detail:ShowItem({ empty = "전문기술을 고르면 상태와 다음 할 일이 나옵니다." })
    return
  end
  local badge, todo = "none", {}
  if ns.HomeTodo then badge, todo = ns.HomeTodo(key) end
  local kv = { { "상태", BADGE_KO[badge], BadgeCol(T, badge) } }
  if pr then kv[#kv + 1] = { "목표", pr.done and ("%d 달성"):format(pr.target) or ("%d · 남은 %d · %d%%"):format(pr.target, pr.left, pr.pct) } end
  local sum = ns.Recipes and ns.Recipes.Summary(key)
  if sum and sum.total then kv[#kv + 1] = { "레시피", ("%d / %d 배움"):format(sum.learnedN or 0, sum.total) } end
  local list = {}
  for i, t in ipairs(todo) do list[#list + 1] = { key = "t" .. i, title = t } end
  local text
  if #list == 0 then
    text = badge == "none" and "목표 숙련도를 정하면 할 일이 나옵니다([계획])."
      or badge == "done" and "목표를 이뤘습니다. 새 목표를 정해 보세요."
      or "남은 준비가 없습니다. [계획]의 순서대로 만들면 됩니다."
  end
  pg.P.detail:ShowItem({ title = prof.name or tostring(key), sub = "레시피는 전문기술 창을 열면 모입니다", kv = kv, text = text,
    list = #list > 0 and list or nil, listTitle = ("다음 할 일 %d"):format(#list),
    buttons = { { "계획 보기", "primary", function() KP.Go("plan", key) end, 100 },
      { "레시피", "secondary", function() KP.Go("recipes", key) end, 90 },
      { "수급", "secondary", function() KP.Go("supply", key) end, 80 } } })
end

-- 레시피 -------------------------------------------------------------------------------------
local FILTERS = { { "all", "전체" }, { "learned", "배움" }, { "unlearned", "안 배움" } }

local function RecBuild(parent, pg)
  local K = Kit()
  pg.filter, pg.stateIdx, pg.search = "all", 1, ""
  pg.P = K.ListDetail(parent, { toolbar = true, stats = 0, listTitle = "레시피", detailTitle = "자세히", ratio = 0.52,
    list = { twoLine = true, rightW = 90, empty = "",
      onSelect = function(it) pg.sel = it.key pg.draw(pg, true) end } })
  pg.P.toolbar:AddSearch(170, function(t) pg.search = t pg.draw(pg) end, "레시피·결과물 이름")
  pg.stateBtn = pg.P.listCard:AddHeadButton("상태: 전체", "ghost", 104, function()
    pg.stateIdx = (pg.stateIdx % #(ns.RECIPE_STATES or { 1 })) + 1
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
  local stName = (ns.RECIPE_STATES and ns.RECIPE_STATES[pg.stateIdx] or { "", "상태: 전체" })[2]
  pg.stateBtn:SetLabel(stName)
  pg.stateBtn:SetKind(pg.stateIdx > 1 and "selected" or "ghost")
  pg.P.listCard:SetTitle(sum and sum.total and ("레시피 %d/%d · 숙련도 %s 때 색"):format(sum.learnedN or 0, sum.total, tostring(sum.rank or "?"))
    or "레시피")
  local items, selIt = {}, nil
  for _, e in ipairs(list) do
    local sub = ns.ReagentText and ns.ReagentText(e.reagents) or ""
    if e.qmax and e.qmax > 1 then
      sub = (e.qmin == e.qmax and ("×" .. e.qmax) or (e.qmin .. "~" .. e.qmax .. "개")) .. " 만듦 · " .. sub
    end
    if not e.learned and ns.Trainer then sub = ns.Trainer.SourceText(e.id, key, true) .. " · " .. sub end
    local right = e.gray and ("회색 " .. e.gray) or nil
    if right and e.ups and e.ups > 1 then right = right .. " · +" .. e.ups end
    local pill
    if not e.learned and ns.StateBadge then
      local bt, bc = ns.StateBadge(ns.Know and ns.Know.State(e.id) or "none", e.id)
      pill = { bt, bc }
    end
    local it = { key = e.id, e = e, title = e.learned and e.name or (e.name .. " (안 배움)"), sub = sub, right = right, pill = pill,
      color = e.learned and DiffCol(e.color) or nil, dim = not e.learned }
    items[#items + 1] = it
    if it.key == pg.sel then selIt = it end
  end
  pg.P.list:SetEmpty(not sum and "아직 레시피 기록이 없습니다. 이 전문기술 창을 한 번 열어 주세요(채집 전문기술은 제작 창이 없습니다)."
    or "이 조건에 맞는 레시피가 없습니다.")
  selIt = selIt or items[1]
  pg.sel = selIt and selIt.key or nil
  pg.P.list.sel = pg.sel
  pg.P.list:SetItems(items, keepOff)
  pg.count = #items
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
  local note = K.Note(id)
  if note and note.bad then kv[#kv + 1] = { "표시", "정보 틀림으로 표시함", T.danger } end
  local items = SourceItems(list, T)
  local text
  if #items == 0 then
    text = learned and "이미 배운 레시피입니다." or (ns.Trainer and ns.Trainer.SourceText(id, key) or "획득처 정보가 없습니다.")
  else
    text = "[A] 게임에서 직접 봄 · [B] 빌드 자료(미검증). 좌표가 있는 줄을 누르면 길 안내합니다."
  end
  pg.P.detail:ShowItem({ title = r.name or ("레시피 #" .. id), sub = learned and "배운 레시피" or "안 배운 레시피", kv = kv, text = text,
    input = { label = "내 메모 (Enter로 저장, 이 컴퓨터에만)", text = note and note.text or "", hint = "예: 은행 옆 상인이 팖",
      onCommit = function(t) Safe("메모 저장", K.SetNote, id, t) Redraw(pg) end },
    list = #items > 0 and items or nil, listTitle = ("획득처 %d"):format(#items), onPick = GoStop,
    buttons = { { note and note.bad and "틀림 해제" or "정보 틀림", note and note.bad and "danger" or "secondary",
      function() Safe("틀림 표시", K.ToggleBad, id) Redraw(pg) end, 100 },
      { "계획 보기", "ghost", function() KP.Go("plan", key) end, 90 } } })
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
  end
  if plan.confidence then kv[#kv + 1] = { "믿을 만함", plan.confidence.label } end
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
    st:Set(4, "재료", cmp.shortN > 0 and ("부족 " .. cmp.shortN .. "종") or "충분", "충분 " .. cmp.enoughN .. "종 · [수급]",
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
  btns[#btns + 1] = { "수급 보기", stop and "secondary" or "primary", function() KP.Go("supply", key) end, 96 }
  pg.P.detail:ShowItem({ title = s.name or "?", sub = ("%d단계 · %s"):format(selIt.i, s.learned and "배움" or "안 배움"), kv = kv,
    text = #text > 0 and table.concat(text, "\n") or nil, list = #mats > 0 and mats or nil, listTitle = ("재료 %d종 (누르면 획득처)"):format(#mats),
    onPick = function(it) KP.Go("source", { key = key, id = it.id }) end, buttons = btns })
end

-- 수급 ---------------------------------------------------------------------------------------
local SUP_TABS = { { "mats", "재료" }, { "trip", "동선" }, { "check", "체크" } }

local function SupBuild(parent, pg)
  local K = Kit()
  pg.tab = "mats"
  pg.P = K.ListDetail(parent, { toolbar = true, stats = 4, listTitle = "재료", detailTitle = "자세히", ratio = 0.52,
    list = { twoLine = true, rightW = 120, empty = "",
      onSelect = function(it)
        pg.sel = it.key
        pg.draw(pg, true)
      end,
      onCheck = function(it) if it.cid then Safe("손 체크", ns.Check.Toggle, UI.Prof(), it.cid) pg.sel = it.key pg.draw(pg, true) end end } })
  pg.tabBtns = {}
  for i = #SUP_TABS, 1, -1 do
    local t = SUP_TABS[i]
    pg.tabBtns[t[1]] = pg.P.listCard:AddHeadButton(t[2], "secondary", t[1] == "check" and 84 or 56, function()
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
  local plan, why
  if g then
    if ns.Planner then plan, why = ns.Planner.Plan(key) else plan, why = P.Build(key, g.target, g.mode) end
  end
  local cmp = plan and not plan.done and ns.Stock and ns.Stock.Compare(plan)
  local cItems, cDone, cTotal
  if key ~= nil and g and ns.Check then cItems, cDone, cTotal = ns.Check.List(key) end
  for k, b in pairs(pg.tabBtns) do b:SetKind(k == pg.tab and "selected" or "secondary") end
  pg.tabBtns.check:SetLabel(cTotal and ("체크 %d/%d"):format(cDone or 0, cTotal) or "체크")
  if cmp then
    st:Set(1, "부족", tostring(cmp.shortN) .. "종", "목표까지", cmp.shortN > 0 and T.warning or T.success)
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
  pg.P.toolbar:SetPrimary(pg.tab == "trip" and "순서대로 안내" or nil,
    function() if ns.Trip then Safe("동선 안내", ns.Trip.Start, key) end end, 120)
  local items, empty = {}, nil
  if key == nil then empty = "전문기술이 없습니다."
  elseif not g then empty = "목표가 없습니다. [계획]에서 목표 숙련도를 정해 주세요."
  elseif not plan then empty = why
  elseif plan.done then empty = "목표 달성! 새 목표를 넣어 주세요."
  elseif pg.tab == "mats" then
    pg.P.listCard:SetTitle(("재료 · 목표 %d · %s"):format(g.target, P.MODE_KO[g.mode] or ""))
    local rows = {}
    if cmp then
      for _, r in ipairs(cmp.rows) do rows[#rows + 1] = r end
      for _, r in ipairs(cmp.unused) do rows[#rows + 1] = r end
    end
    for _, e in ipairs(rows) do
      local bank = tostring(e.bank or 0)
      if not cmp.bankSeenAt then bank = "?" elseif time() - cmp.bankSeenAt > P.BANK_OLD then bank = bank .. "(기록)" end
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
        right = ("가방 %d · 은행 %s"):format(e.bags or 0, bank), pill = pill, dim = e.status ~= "short" and e.status ~= "enough" }
    end
    if #items == 0 then empty = "필요한 재료가 없습니다." end
  elseif pg.tab == "trip" then
    pg.P.listCard:SetTitle("들를 곳")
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
    pg.P.listCard:SetTitle("체크리스트")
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
  selIt = selIt or items[1]
  pg.sel = selIt and selIt.key or nil
  pg.P.list.sel = pg.sel
  pg.P.list:SetItems(items, keepOff)
  pg.count = #items
  if not selIt then
    pg.P.detail:ShowItem({ empty = empty or "표시할 것이 없습니다." })
    return
  end
  if pg.tab == "mats" then
    local e, id = selIt.e, selIt.id
    local c = ns.Stock and ns.Stock.Count(id) or { bags = 0, bank = 0, have = 0, alts = 0 }
    local kv = { { "필요", tostring(e.need or 0) }, { "가방 · 은행", ("%d · %d"):format(c.bags or 0, c.bank or 0) } }
    if (e.short or 0) > 0 then kv[#kv + 1] = { "부족", tostring(e.short), T.danger } end
    if (c.alts or 0) > 0 then kv[#kv + 1] = { "다른 캐릭터", tostring(c.alts) } end
    local src = ns.Sources and ns.Sources.For(id) or {}
    local list = SourceItems(src, T)
    local av = ns.Sources and ns.Sources.Available() or {}
    local from = {}
    if av.rs then from[#from + 1] = "ReagentSource" end
    if av.la then from[#from + 1] = "LootAssist" end
    pg.P.detail:ShowItem({ title = selIt.title, sub = "재료 획득처", kv = kv,
      text = (#list == 0 and ((ns.Sources and ns.Sources.Best(id) or "획득처 정보가 없습니다.") .. "\n") or "")
        .. (#from > 0 and ("자료: " .. table.concat(from, "·")) or "자료 없음") .. (#list > 0 and " · 좌표 줄을 누르면 길 안내" or ""),
      list = #list > 0 and list or nil, listTitle = ("획득처 %d"):format(#list), onPick = GoStop })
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
  Register("home", "현황", 10, HomeBuild, KP.HomeDraw)
  Register("recipes", "레시피", 20, function(parent, pg)
    RecBuild(parent, pg)
    if KP.wantRecipe then pg.sel = KP.wantRecipe KP.wantRecipe = nil end
  end, KP.RecDraw)
  Register("plan", "계획", 30, PlanBuild, KP.PlanDraw)
  Register("supply", "수급", 40, SupBuild, KP.SupDraw)
  -- 자료가 바뀌면(스캔·체크·계획) 표시만 해 두고 보일 때 다시 그림
  ns.listeners = ns.listeners or {}
  ns.listeners[#ns.listeners + 1] = function() Dirty() end
  local ev = CreateFrame("Frame")
  for _, e in ipairs({ "BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED" }) do pcall(ev.RegisterEvent, ev, e) end
  ev:SetScript("OnEvent", function() Dirty() end)
end
