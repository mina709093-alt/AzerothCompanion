-- 숙련도 레벨링 플래너 계산 (레벨링 플래너 1차, 0.16.0)
--   계획 엔진은 Plan.Build 그대로 씁니다. 여기서는 그 결과 위에 얹는 계산만 합니다.
--   · PL.Plan(키): 목표 계획을 보관했다가, 숙련도·목표·방법·레시피 기록이 바뀌거나 ns.Changed가 오면 다시 계산합니다.
--     "보유 재료 활용" 방법만 가방·은행 변화(stock)에도 다시 계산합니다. 화면 넘기기·단계 넘기기는 다시 계산하지 않습니다.
--   · PL.Steps(계획): 단계마다 1회 재료·필요·가방·은행·지금 가능 횟수(가방만 / 은행 포함)·부족.
--     앞 단계가 쓸 재료를 빼고 다음 단계를 셉니다(가방 먼저 씀).
--   · PL.Alts(키, 계획, 단계 번호): 그 단계 구간의 대체 레시피(회색·미검증·배우는 숙련도 미확인은 뺌)와 이유.
--     오를 확률은 Plan.lua의 추정이라 "상승 효율"에는 "(추정)"을 붙입니다.
--   · PL.Targets(키): 목표 빠른 선택 [+10] [+25] [단계] [최대].
--   · PL.TierAfter(최대 숙련도): 다음 전문기술 단계 이름과 최대 숙련도(수습 75·숙련 150·전문 225·대가 300).
--     진급 조건(숙련도·레벨·비용)은 상급자 창에서 본 것만 씁니다. 안 본 것은 "미확인"입니다.
--   저장하지 않습니다(계산만).
local _, ns = ...
if not ns.AC or not ns.Plan then return end
local Num, P = ns.Num, ns.Plan

local PL = {}
ns.Planner = PL

PL.TIERS = { { 75, "수습" }, { 150, "숙련" }, { 225, "전문" }, { 300, "대가" } }
PL.ALT_MAX = 2
PL.MAT_ROWS = 4

-- 다시 계산 표시: 자료가 바뀌면 gen, 가방·은행이 바뀌면 stockGen을 올립니다
PL.gen, PL.stockGen = 0, 0
local cache = {}

ns.listeners = ns.listeners or {}
ns.listeners[#ns.listeners + 1] = function(what)
  if what == "stock" then PL.stockGen = PL.stockGen + 1 else PL.gen = PL.gen + 1 end
end

local function Sig(key, g)
  local prof = ns.Char().profs[key]
  local rec = ns.Char().recipes and ns.Char().recipes[key]
  return table.concat({
    tostring(type(prof) == "table" and prof.rank or "-"), tostring(type(prof) == "table" and prof.max or "-"),
    tostring(g.target), tostring(g.mode), tostring(type(rec) == "table" and rec.at or "-"),
    tostring(type(rec) == "table" and rec.learnedN or "-"), tostring(PL.gen),
    g.mode == "have" and tostring(PL.stockGen) or "",
  }, "|")
end

-- 목표 계획(보관본). 없으면 nil, 이유
function PL.Plan(key)
  local g = P.GetGoal(key)
  if not g then cache[key] = nil return nil, "목표가 없습니다" end
  local sig = Sig(key, g)
  local c = cache[key]
  if c and c.sig == sig then return c.plan, c.why end
  local plan, why = P.Build(key, g.target, g.mode)
  cache[key] = { sig = sig, plan = plan, why = why }
  return plan, why
end

-- (0.26.0) 목표가 없을 때 쓰는 자동 목표: 지금 최대 숙련도(아직 못 채웠으면) 또는 다음 숙련 단계 끝.
--   저장하지 않습니다([추천] 화면용). → 숫자 또는 nil
function PL.AutoTarget(key)
  local prof = ns.Char().profs[key]
  if type(prof) ~= "table" then return nil end
  local rank, max = Num(prof.rank) or 0, Num(prof.max)
  local t
  if max and rank < max then t = max else t = (PL.TierAfter(max or rank) or {}).cap end
  if not t or t <= rank then return nil end
  return math.min(t, P.MAX_TARGET or t)
end

-- (0.26.0) [추천] 화면 계획: 저장한 목표가 있으면 그 계획, 없으면 자동 목표(기본 방법)로 만든 계획(보관본).
--   → plan, why, auto(true면 자동 목표), target
function PL.NowPlan(key)
  local g = P.GetGoal(key)
  if g then
    local plan, why = PL.Plan(key)
    return plan, why, false, g.target
  end
  local t = PL.AutoTarget(key)
  if not t then return nil, "올릴 숙련도가 없습니다", true, nil end
  local mode = P.DefaultMode and P.DefaultMode() or "crafts"
  local ag = { target = t, mode = mode }
  local sig = "auto|" .. Sig(key, ag)
  local c = cache["auto:" .. tostring(key)]
  if c and c.sig == sig then return c.plan, c.why, true, t end
  local plan, why = P.Build(key, t, mode)
  cache["auto:" .. tostring(key)] = { sig = sig, plan = plan, why = why }
  return plan, why, true, t
end

function PL.Forget() cache = {} end

-- 단계마다 재료와 지금 가능 횟수 ---------------------------------------------------------
--   → { { step, i, after, mats = { { id, name, n, need, bags, bank, short } }, canBags, canAll, need, short = { ... } } }, bankSeen
function PL.Steps(plan)
  local out = {}
  if type(plan) ~= "table" or type(plan.steps) ~= "table" then return out, false end
  local St = ns.Stock
  local bankSeen = St and St.BankSeenAt() ~= nil or false
  local pool = {} -- [아이템] = { bags, bank } 앞 단계가 쓰고 남은 수
  local function Left(id)
    if not pool[id] then
      local c = St and St.Count(id) or { bags = P.Have(id), bank = 0 }
      pool[id] = { bags = Num(c.bags) or 0, bank = Num(c.bank) or 0 }
    end
    return pool[id]
  end
  local db = ns.db
  for i, st in ipairs(plan.steps) do
    local v = { step = st, i = i, after = st.to, need = st.crafts or 0, mats = {}, short = {} }
    local canB, canA
    for _, m in ipairs(st.mats or {}) do
      local l = Left(m.id)
      local n = Num(m.n) or 0
      if n > 0 then
        local need = n * v.need
        local row = { id = m.id, name = (db and db.items[m.id]) or m.name or ("아이템 #" .. tostring(m.id)),
          n = n, need = need, bags = l.bags, bank = l.bank, short = math.max(0, need - l.bags - l.bank) }
        v.mats[#v.mats + 1] = row
        if row.short > 0 then v.short[#v.short + 1] = row end
        local b, a = math.floor(l.bags / n), math.floor((l.bags + l.bank) / n)
        canB = canB and math.min(canB, b) or b
        canA = canA and math.min(canA, a) or a
        -- 이 단계가 쓸 만큼 뺌(가방 먼저)
        local use = math.min(need, l.bags + l.bank)
        local fromBags = math.min(use, l.bags)
        l.bags = l.bags - fromBags
        l.bank = l.bank - (use - fromBags)
      end
    end
    v.canBags, v.canAll = canB or 0, canA or 0
    out[i] = v
  end
  return out, bankSeen
end

-- (0.32.0) 단계 식별값: 레시피 · 끝 숙련도 · 목표 · 방법 (1단계 from은 숙련도가 오를 때마다 바뀌므로 넣지 않음)
--   [재료] 범위 화면이 단계가 바뀌었는지(이전 단계 줄 선택을 지울지) 판단할 때 씁니다. 저장하지 않습니다.
function PL.StepId(plan, idx)
  local st = type(plan) == "table" and plan.steps and plan.steps[idx or 1]
  if not st then return nil end
  return table.concat({ tostring(st.id), tostring(st.to), tostring(plan.to), tostring(plan.mode) }, ":")
end

-- 대체 루트 ---------------------------------------------------------------------------------
-- 레시피 하나로 구간 [from, to)를 오를 때: 횟수(추정), 실제로 오르는 끝(회색이 되면 멈춤), 재료 합계
local function Run(c, from, to)
  local e, s = 0, from
  while s < to do
    local p = P.Chance(c.gray, c.yellow, s)
    if p <= 0 then break end
    e = e + 1 / (p * (c.ups or 1))
    s = s + 1
  end
  local crafts = math.ceil(e - 1e-9)
  local St = ns.Stock
  local need, have, short = 0, 0, 0
  for _, m in ipairs(c.mats or {}) do
    local n = (Num(m.n) or 0) * crafts
    local h = St and St.Count(m.id).have or P.Have(m.id)
    need = need + n
    have = have + math.min(n, h)
    short = short + math.max(0, n - h)
  end
  return { crafts = crafts, to = s, need = need, ratio = need > 0 and have / need or 1, short = short }
end

-- 부족한 재료를 모두 상인에게 살 수 있는지(재료 획득처 자료에 판매가 있는지)
local function Buyable(c, crafts)
  local So, St = ns.Sources, ns.Stock
  if not (So and type(So.For) == "function") then return nil end
  for _, m in ipairs(c.mats or {}) do
    local h = St and St.Count(m.id).have or 0
    if (Num(m.n) or 0) * crafts > h then
      local ok = false
      for _, r in ipairs(So.For(m.id) or {}) do if r.kind == "vendor" then ok = true break end end
      if not ok then return false end
    end
  end
  return true
end

-- → { { id, name, learned, crafts, to, short, ratio, reach, tags = { 글 } } } (많아야 PL.ALT_MAX개)
local Alts
function PL.Alts(key, plan, idx)
  -- 같은 계획·같은 가방·은행이면 보관한 결과(후보를 다시 훑지 않음)
  local c = cache[key]
  if c and c.plan == plan and plan ~= nil then
    c.alts = c.alts or {}
    local k = tostring(idx or 1) .. "|" .. PL.stockGen
    if not c.alts[k] then c.alts[k] = { Alts(key, plan, idx) } end
    return c.alts[k][1], c.alts[k][2]
  end
  return Alts(key, plan, idx)
end

Alts = function(key, plan, idx)
  local out = {}
  local st = type(plan) == "table" and plan.steps and plan.steps[idx or 1]
  if not st or type(P.Candidates) ~= "function" then return out end
  local cands = P.Candidates(key)
  local base
  for _, c in ipairs(cands) do if c.id == st.id then base = c end end
  if not base then return out end
  local b = Run(base, st.from, st.to)
  b.reach = base.gray - st.from
  local list = {}
  for _, c in ipairs(cands) do
    -- 지금 만들 수 있고(배웠거나 확인된 배우는 숙련도 이상), 회색이 아닌 것만
    local usable = c.learned or ((c.learnKnown or c.learnSrc == "data") and st.from >= (c.learnAt or 0))
    if c.id ~= st.id and usable and P.Chance(c.gray, c.yellow, st.from) > 0 then
      local r = Run(c, st.from, st.to)
      r.id, r.name, r.learned, r.reach = c.id, c.name, c.learned, c.gray - st.from
      local tags = {}
      if r.ratio >= 0.5 and r.ratio > b.ratio + 0.2 then tags[#tags + 1] = "보유 재료 활용" end
      if r.short < b.short then tags[#tags + 1] = "추가 확보 적음" end
      if r.to >= st.to and r.crafts < b.crafts * 0.9 then tags[#tags + 1] = "상승 효율 좋음(추정)" end
      if r.learned and not st.learned then tags[#tags + 1] = "이미 배움" end
      if r.reach > b.reach + 10 then tags[#tags + 1] = "더 오래 씀" end
      if not r.learned then tags[#tags + 1] = "먼저 배워야 함" end
      if r.short > 0 and Buyable(c, r.crafts) then tags[#tags + 1] = "부족분 구매 가능" end
      r.tags = tags
      -- 기본보다 나은 점이 하나도 없으면 빼기(먼저 배워야 함·구매 가능만으로는 대체가 아님)
      local good = 0
      for _, t in ipairs(tags) do if t ~= "먼저 배워야 함" and t ~= "부족분 구매 가능" then good = good + 1 end end
      if good > 0 then
        r.good = good
        list[#list + 1] = r
      end
    end
  end
  -- 배운 것, 이 구간을 다 오르는 것, 나은 점이 많은 것, 부족이 적은 것, 횟수가 적은 것 순
  table.sort(list, function(x, y)
    if (x.learned and 1 or 0) ~= (y.learned and 1 or 0) then return x.learned == true end
    local fx, fy = x.to >= st.to, y.to >= st.to
    if fx ~= fy then return fx end
    if x.good ~= y.good then return x.good > y.good end
    if x.short ~= y.short then return x.short < y.short end
    if x.crafts ~= y.crafts then return x.crafts < y.crafts end
    return x.id < y.id
  end)
  for i = 1, math.min(#list, PL.ALT_MAX) do out[i] = list[i] end
  return out, b
end

-- 목표 빠른 선택 -----------------------------------------------------------------------------
function PL.TierAfter(max)
  max = Num(max) or 0
  for _, t in ipairs(PL.TIERS) do
    if t[1] > max then return { cap = t[1], name = t[2] } end
  end
  return nil
end

-- → { { label, value } } (지금 숙련도보다 높은 것만, P.MAX_TARGET 안)
function PL.Targets(key)
  local prof = ns.Char().profs[key]
  local rank = type(prof) == "table" and Num(prof.rank) or 0
  local max = type(prof) == "table" and Num(prof.max) or nil
  local top = PL.TIERS[#PL.TIERS][1]
  local stage = (max and rank < max) and max or (PL.TierAfter(max or rank) or {}).cap
  local out = {}
  local function Add(label, v)
    if v and v > rank then out[#out + 1] = { label = label, value = math.min(v, P.MAX_TARGET) } end
  end
  Add("+10", math.min(rank + 10, math.max(top, max or 0)))
  Add("+25", math.min(rank + 25, math.max(top, max or 0)))
  Add("단계", stage)
  Add("최대", math.max(top, max or 0))
  return out
end
