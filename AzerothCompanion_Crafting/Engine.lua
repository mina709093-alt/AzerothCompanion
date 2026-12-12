-- 숙련도 계획 엔진 2판 (0.25.0, 숙련도 가이드 2단계: research/profession_mastery/PROFESSION_OPTIMIZATION_ENGINE.md)
--   예전 엔진(Plan.lua BuildV1)은 숙련도 1점마다 "기대 횟수(또는 재료 수)가 가장 적은 레시피"를 고르고,
--   안 배운 레시피는 비용을 4배로 봤습니다. 골드·수업료·도안값은 계산에 없었습니다.
--   이 엔진은
--     1) 후보마다 1회 비용(방법에 따라 횟수 / 재료 수 / 골드)과 배우는 비용(수업료·도안값 + 이동 부담)을 정하고,
--     2) 비용 행렬 C[숙련도][레시피] = 1점 올리는 기대 비용(= 1회 비용 / (오를 확률 × 오르는 양))을 만든 뒤,
--     3) 구간 DP(새 레시피로 바꿀 때 배우는 비용을 냄)로 첫 답을 내고,
--     4) "배울 레시피 묶음"에 하나씩 넣고 빼 보며 총비용이 줄면 받아들입니다(묶음이 정해지면 점마다 가장 싼 것이 최적).
--   단계마다 이유(reasons)·예상 골드(cost)·신뢰도(conf)를 붙입니다. 결과 모양은 예전 계획과 같고 칸만 더합니다.
--   방법
--     gold  = 골드 최소(Auctionator 가격 필요. 없으면 횟수 최소로 바꾸고 plan.fallback = "noPrice")
--     crafts = 횟수 최소, mats = 재료 최소, have = 보유 재료 활용(가진 재료는 싸게 보되, 가진 수를 넘게 쓰면 다시 계산)
--   드랍·퀘스트로만 얻는 안 배운 레시피는 넣지 않습니다(사용자 결정 D-8: 선택 사항으로만). 저장하지 않습니다.
local _, ns = ...
if not ns.AC or not ns.Plan then return end
local Num, P = ns.Num, ns.Plan

local E = {}
ns.Engine = E

E.HUGE = 1e15
E.GAP = 1e9                -- 쓸 레시피가 없는 점 1개의 벌점(묶음에서 빼서 빈 구간이 생기면 손해로 보이게)
E.KEEP = 5                 -- 점마다 이만큼 싼 후보만 남김(가지치기)
E.ROUNDS = 3               -- 넣고 빼기 바퀴
E.HAVE_WEIGHT = 0.1        -- 보유 재료 활용: 가진 재료의 값 비율
-- 배우는 부담(방법 단위). 골드 방법은 동(copper)
E.LEARN = {
  crafts = { base = 3, unknown = 3 },          -- 배우러 가는 부담 = 제작 3회 정도
  mats = { base = 10, unknown = 10 },
  have = { base = 10, unknown = 10 },
  gold = { base = 500, vendor = 2000, unknown = 5000 }, -- 이동 부담 5실버(상인 20실버), 값 모름 50실버
}
-- (0.30.2) 얻는 곳을 모르는 안 배운 레시피: 다른 길이 없을 때만 쓰도록 큰 벌점(배우는 기술까지 추정이면 2배)
E.NOSRC = { crafts = 40, mats = 600, have = 600, gold = 200000 }
-- (0.30.2) 횟수 최소: 횟수가 비슷하면 재료가 적은(싼) 레시피를 고름. 1회 비용 = 1 + 재료 수 × 이 값
E.CRAFT_MAT_W = 0.02
E.UNKNOWN_MIN = 100        -- 골드 방법: 값 모르는 재료 1개 벌점의 최소(동)

local function Price(id)
  local Pr = ns.Price
  if not (Pr and Pr.Unit) then return nil end
  local p, src, age = Pr.Unit(id)
  return p, src, age
end

-- 안 배운 레시피 얻는 법·비용: kind("auto"|"trainer"|"vendor"|"quest"|"drop"|"unknown"), 값(동 또는 nil), 출처("seen"|"data")
function E.Acquire(c)
  if c.learned then return "learned", 0 end
  local TR = ns.Trainer
  local seen = TR and TR.ForRecipe(c.id)[1]
  if seen then return "trainer", Num(seen.cost), "seen" end
  local K = ns.Know
  local s = K and K.CDSources and K.CDSources(c.id)
  if s then
    if s.a == true then return "auto", 0, "data" end
    local best
    for _, t in ipairs(type(s.t) == "table" and s.t or {}) do
      local v = type(t) == "table" and Num(t[2])
      if v and (not best or v < best) then best = v end
    end
    if type(s.t) == "table" and s.t[1] then return "trainer", best, "data" end
    best = nil
    for _, v in ipairs(type(s.v) == "table" and s.v or {}) do
      local x = type(v) == "table" and Num(v[2])
      if x and (not best or x < best) then best = x end
    end
    if type(s.v) == "table" and s.v[1] then return "vendor", best, "data" end
    if type(s.q) == "table" and s.q[1] then return "quest", nil, "data" end
    return "drop", nil, "data"
  end
  return "unknown", nil
end

-- 재료 값 표 만들기: price[아이템] = { unit, src("ah"|"vendor"|"craft"|"unknown"), old, conf }
--   중간 제작물(배운 레시피 결과물)은 min(시장가, 제작 원가). 원재료 값을 모르면 제작 원가도 모름(신뢰 물려받음).
local function PriceTable(cands)
  local tbl = {}
  local function Base(id)
    if tbl[id] then return tbl[id] end
    local p, src, age = Price(id)
    local e
    if p then
      local old = src == "ah" and (not age or age > ((ns.Price and ns.Price.OLD_DAYS) or 7))
      e = { unit = p, src = src, old = old or nil, conf = old and 0.4 or 1 }
    else
      e = { src = "unknown", conf = 0.2 }
    end
    tbl[id] = e
    return e
  end
  for _, c in ipairs(cands) do for _, m in ipairs(c.mats) do Base(m.id) end end
  -- 중간 제작물: 배운 레시피 중 결과물이 다른 후보의 재료인 것
  local db = ns.db
  for _, c in ipairs(cands) do
    local r = c.learned and db and db.recipes and db.recipes[c.id]
    local out = type(r) == "table" and Num(r.out)
    local e = out and tbl[out]
    if e then
      local qty = Num(r.qmin) or 1
      if qty < 1 then qty = 1 end
      local sum, conf, known = 0, 1, true
      for _, m in ipairs(c.mats) do
        local b = Base(m.id)
        if not b.unit then known = false break end
        sum = sum + b.unit * m.n
        if b.conf < conf then conf = b.conf end
      end
      if known and (not e.unit or sum / qty < e.unit) then
        e.unit, e.src, e.conf, e.old, e.via = sum / qty, "craft", math.min(conf, 0.7), nil, c.id
      end
    end
  end
  return tbl
end

-- 후보에 방법별 1회 비용(unit)·배우는 비용(fee)·신뢰를 붙임
-- (0.29.0) 1회 만들 때 결과물을 되팔면 돌아오는 돈(동). 결과물·값을 모르면 0
function E.OutValue(c)
  local db = ns.db
  local r = db and db.recipes and db.recipes[c.id]
  local out = type(r) == "table" and Num(r.out)
  if not out or not (ns.Price and ns.Price.SellValue) then return 0 end
  local v = ns.Price.SellValue(out)
  if not v then return 0 end
  local qmin, qmax = Num(r.qmin) or 1, Num(r.qmax) or Num(r.qmin) or 1
  local q = (qmin + qmax) / 2
  if q < 1 then q = 1 end
  return v * q
end

local function Prepare(cands, mode, prices, stock, ownW)
  local net = mode == "gold" and P.NetValue and P.NetValue()
  -- 골드 방법의 "값 모름" 벌점 = 아는 재료 값 가운데값의 2배(최소 E.UNKNOWN_MIN)
  local known = {}
  for _, e in pairs(prices) do if e.unit then known[#known + 1] = e.unit end end
  table.sort(known)
  local pen = known[1] and math.max(E.UNKNOWN_MIN, 2 * known[math.floor((#known + 1) / 2)]) or E.UNKNOWN_MIN
  local L = E.LEARN[mode] or E.LEARN.crafts
  local out = {}
  for _, c in ipairs(cands) do
    local kind, fee, feeSrc = E.Acquire(c)
    if kind ~= "quest" and kind ~= "drop" then
      local unit, gold, unknownN, oldN, conf = 0, 0, 0, 0, 1
      for _, m in ipairs(c.mats) do
        local pe = prices[m.id]
        if pe.unit then gold = gold + pe.unit * m.n else unknownN = unknownN + 1 end
        if pe.old then oldN = oldN + 1 end
        if pe.conf < conf then conf = pe.conf end
        local w = (stock and (stock[m.id] or 0) > 0) and (ownW[m.id] or E.HAVE_WEIGHT) or 1
        if mode == "gold" then
          unit = unit + (pe.unit or pen) * m.n
        elseif mode == "mats" then
          unit = unit + m.n
        elseif mode == "have" then
          unit = unit + m.n * w
        end
      end
      if mode == "crafts" then unit = 1 + c.matN * E.CRAFT_MAT_W
      elseif mode == "have" then unit = math.max(E.HAVE_WEIGHT, unit) end
      if mode == "mats" then unit = math.max(1, unit) end
      -- (0.29.0) 골드 최소 + 결과물 값 빼기: 1회 비용에서 되팔 값을 뺌(최소 1동)
      local value = 0
      if mode == "gold" and net then
        value = E.OutValue(c)
        if value > 0 then unit = math.max(1, unit - value) end
      end
      local feeCost = 0
      if not c.learned then
        if mode == "gold" then
          feeCost = (fee or L.unknown) + (kind == "vendor" and L.vendor or L.base)
          if kind == "auto" then feeCost = 0 end
        else
          feeCost = L.base + (fee == nil and kind ~= "auto" and L.unknown or 0)
        end
        if kind == "unknown" then
          feeCost = feeCost + (E.NOSRC[mode] or E.NOSRC.crafts) * (c.learnSrc == "guess" and 2 or 1)
        end
      end
      if c.yellowSrc ~= "data" and conf > 0.4 then conf = 0.4 end
      if not c.learned and c.learnSrc == "guess" and conf > 0.4 then conf = 0.4 end
      local e = {}
      for k, v in pairs(c) do e[k] = v end
      e.unit, e.gold, e.unknownN, e.oldN, e.conf = unit, gold, unknownN, oldN, conf
      e.acq, e.fee, e.feeSrc, e.feeCost = kind, fee, feeSrc, feeCost
      e.value = value
      out[#out + 1] = e
    end
  end
  return out
end

-- 비용 행렬과 가지치기
local function Matrix(job)
  local cands, from, to = job.cands, job.from, job.to
  local C, keep = {}, {}
  for s = from, to - 1 do
    local row, top = {}, {}
    for i, c in ipairs(cands) do
      local usable = c.learned or s >= (c.learnAt or 0)
      local p = usable and P.Chance(c.gray, c.yellow, s) or 0
      if p > 0 then
        local v = c.unit / (p * c.ups)
        row[i] = v
        top[#top + 1] = i
      end
    end
    table.sort(top, function(a, b)
      local fa, fb = row[a] + (cands[a].learned and 0 or 0.5 * cands[a].feeCost / 10),
        row[b] + (cands[b].learned and 0 or 0.5 * cands[b].feeCost / 10)
      if fa ~= fb then return fa < fb end
      return cands[a].id < cands[b].id
    end)
    for k = 1, math.min(E.KEEP, #top) do keep[top[k]] = true end
    -- 배운 것 중 가장 싼 것은 늘 남김(대안 설명용)
    for _, i in ipairs(top) do if cands[i].learned then keep[i] = true break end end
    C[s] = row
  end
  local K = {}
  for i in pairs(keep) do K[#K + 1] = i end
  table.sort(K)
  job.C, job.K = C, K
end

-- 묶음 sel(안 배운 후보 번호 집합)의 총비용과 점마다 고른 것
local function Eval(job, sel)
  local cands, C = job.cands, job.C
  local total, pick = 0, {}
  for i in pairs(sel) do total = total + cands[i].feeCost end
  for s = job.from, job.to - 1 do
    local row, best, bv = C[s], nil, E.HUGE
    for _, i in ipairs(job.K) do
      local v = row[i]
      if v and (cands[i].learned or sel[i]) then
        if v < bv - 1e-9 or (math.abs(v - bv) <= 1e-9 and best and cands[i].id < cands[best].id) then best, bv = i, v end
      end
    end
    pick[s] = best
    total = total + (best and bv or E.GAP)
  end
  return total, pick
end
E.Eval = Eval

-- 구간 DP로 첫 묶음
local function SegmentDP(job)
  local cands, C, K = job.cands, job.C, job.K
  local dp, back = {}, {}
  local first = true
  for s = job.from, job.to - 1 do
    local row = C[s]
    local bv, bp = first and 0 or E.HUGE, nil
    if not first then for k = 1, #K do if dp[k] < bv then bv, bp = dp[k], k end end end
    local nd, bk = {}, {}
    for k = 1, #K do
      local i = K[k]
      local v = row[i]
      if v then
        local c = cands[i]
        local stay = first and E.HUGE or dp[k]
        local enter = bv + (c.learned and 0 or c.feeCost)
        if stay <= enter then nd[k], bk[k] = stay + v, k else nd[k], bk[k] = enter + v, bp end
      else
        nd[k], bk[k] = E.HUGE, nil
        -- 이 점에서 못 쓰면 이어 가지 못함
      end
    end
    -- 아무것도 못 쓰는 점(빈 구간)은 앞 값을 그대로 넘김
    local any = false
    for k = 1, #K do if nd[k] < E.HUGE then any = true break end end
    if not any and not first then
      for k = 1, #K do nd[k], bk[k] = bv, bp end
    end
    dp, back[s] = nd, bk
    if any then first = false end
  end
  -- 되짚어 쓰인 안 배운 후보
  local sel = {}
  local bk, bv = nil, E.HUGE
  for k = 1, #K do if dp[k] and dp[k] < bv then bv, bk = dp[k], k end end
  for s = job.to - 1, job.from, -1 do
    if not bk then break end
    local i = K[bk]
    if C[s][i] and not cands[i].learned then sel[i] = true end
    bk = back[s] and back[s][bk]
  end
  return sel
end

-- 넣고 빼기 다듬기
local function Polish(job, sel)
  local cands = job.cands
  local best = Eval(job, sel)
  for _ = 1, E.ROUNDS do
    local improved = false
    for _, i in ipairs(job.K) do
      if not cands[i].learned then
        local had = sel[i]
        sel[i] = (not had) or nil
        local v = Eval(job, sel)
        if v < best - 1e-6 then best, improved = v, true else sel[i] = had end
      end
    end
    if not improved then break end
  end
  return sel, best
end

-- 이 레시피만으로 구간을 갈 때의 비용(못 쓰는 점이 있으면 nil)
local function SegCost(job, i, a, b)
  local t = 0
  for s = a, b - 1 do
    local v = job.C[s][i]
    if not v then return nil end
    t = t + v
  end
  return t
end

-- 계획 만들기 (P.Build와 같은 인자, 같은 모양 + 칸 추가)
function E.Build(key, target, mode, have)
  local prof = ns.Char().profs[key]
  if type(prof) ~= "table" then return nil, "전문기술 기록이 없습니다" end
  local from = Num(prof.rank) or 0
  target = Num(target)
  if not target then return nil, "목표가 없습니다" end
  mode = P.MODE_KO[mode] and mode or "crafts"
  have = have or P.Have
  local plan = { key = key, from = from, to = target, max = Num(prof.max), mode = mode, engine = 2,
    steps = {}, mats = {}, learnFirst = {}, gaps = {}, crafts = 0, craftsLo = 0, craftsHi = 0 }
  if mode == "gold" and not (ns.Price and ns.Price.Available()) then
    mode, plan.mode, plan.fallback = "crafts", "crafts", "noPrice"
  end
  if plan.max and target > plan.max then
    plan.needTrainer = true
    for _, rk in ipairs(ns.Trainer and ns.Trainer.Ranks(key) or {}) do
      if rk.status ~= "used" then plan.nextRank = rk break end
    end
  end
  if target <= from then plan.done = true return plan end
  local raw = P.Candidates(key)
  if #raw == 0 then return nil, "레시피 기록이 없습니다. 이 전문기술 창을 한 번 열어 주세요" end

  local prices = PriceTable(raw)
  local stock, ownW
  if mode == "have" then
    stock, ownW = {}, {}
    for _, c in ipairs(raw) do for _, m in ipairs(c.mats) do
      if stock[m.id] == nil then stock[m.id] = have(m.id) or 0 end
    end end
  end

  local job, sel, total, pick
  for iter = 1, (mode == "have" and 3 or 1) do
    job = { from = from, to = target, cands = Prepare(raw, mode, prices, stock, ownW) }
    Matrix(job)
    sel = SegmentDP(job)
    sel, total = Polish(job, sel)
    total, pick = Eval(job, sel)
    if mode ~= "have" then break end
    -- 가진 수를 넘게 쓰는 재료는 다음 바퀴에 제값으로
    local use = {}
    for s = from, target - 1 do
      local i = pick[s]
      if i then
        local c = job.cands[i]
        local p = P.Chance(c.gray, c.yellow, s)
        for _, m in ipairs(c.mats) do use[m.id] = (use[m.id] or 0) + m.n / (p * c.ups) end
      end
    end
    local again = false
    for id, n in pairs(use) do
      if (stock[id] or 0) > 0 and n > stock[id] + 1e-9 and (ownW[id] or E.HAVE_WEIGHT) < 1 then
        ownW[id] = math.min(1, (ownW[id] or E.HAVE_WEIGHT) * 4)
        again = true
      end
    end
    if not again then break end
  end
  job.sel = sel

  -- 단계 묶기
  local cands = job.cands
  local cur, gap
  for s = from, target - 1 do
    local i = pick[s]
    if not i then
      if gap and gap.to == s then gap.to = s + 1 else gap = { from = s, to = s + 1 } plan.gaps[#plan.gaps + 1] = gap end
      cur = nil
    else
      local c = cands[i]
      local p = P.Chance(c.gray, c.yellow, s)
      local e = 1 / (p * c.ups)
      local unsure = c.yellowSrc == "data" and 0 or P.UNSURE
      local pHi = P.Chance(c.gray, math.max(1, c.yellow - unsure), s)
      local eHi = pHi > 0 and math.max(e, 1 / (pHi * c.ups)) or e
      if cur and cur.ci == i and cur.to == s then
        cur.to = s + 1
        cur.exact, cur.exactHi = cur.exact + e, cur.exactHi + eHi
      else
        cur = { ci = i, id = c.id, name = c.name, learned = c.learned, from = s, to = s + 1, exact = e, exactHi = eHi,
          color = P.Color(c.gray, c.yellow, s), learnAt = c.learnAt, learnKnown = c.learnKnown, learnSrc = c.learnSrc,
          gray = c.gray, mats = c.mats, ups = c.ups, conf = c.conf, acq = c.acq, fee = c.fee, feeSrc = c.feeSrc }
        plan.steps[#plan.steps + 1] = cur
      end
    end
  end

  -- 횟수·재료·골드·이유
  local db = ns.db
  local need, order = {}, {}
  local reagents, unknownKinds, oldKinds, seenUnknown, seenOld = 0, 0, 0, {}, {}
  local fees, feeUnknown, values = 0, 0, 0
  local confSum, confN, weakest, weakConf = 0, 0, nil, 2
  for si, st in ipairs(plan.steps) do
    local c = cands[st.ci]
    st.crafts = math.ceil(st.exact - 1e-9)
    plan.crafts = plan.crafts + st.crafts
    st.craftsLo = math.min(st.crafts, math.ceil((st.to - st.from) / (st.ups or 1) - 1e-9))
    st.craftsHi = math.max(st.crafts, math.ceil(st.exactHi - 1e-9))
    plan.craftsLo = plan.craftsLo + st.craftsLo
    plan.craftsHi = plan.craftsHi + st.craftsHi
    if not st.learned then plan.learnFirst[#plan.learnFirst + 1] = st end
    -- 골드(아는 값만), 모르는 재료
    st.cost = c.gold * st.crafts
    st.value = (c.value or 0) * st.crafts
    values = values + st.value
    st.unknownN, st.oldN = c.unknownN, c.oldN
    reagents = reagents + st.cost
    for _, m in ipairs(st.mats) do
      if not need[m.id] then need[m.id] = 0 order[#order + 1] = m.id end
      need[m.id] = need[m.id] + m.n * st.crafts
      local pe = prices[m.id]
      if not pe.unit and not seenUnknown[m.id] then seenUnknown[m.id] = true unknownKinds = unknownKinds + 1 end
      if pe.old and not seenOld[m.id] then seenOld[m.id] = true oldKinds = oldKinds + 1 end
    end
    if not st.learned then
      if st.fee then fees = fees + st.fee elseif st.acq ~= "auto" then feeUnknown = feeUnknown + 1 end
    end
    -- 이유
    local reasons = {}
    local mine = SegCost(job, st.ci, st.from, st.to) or 0
    local altI, altV
    for _, i in ipairs(job.K) do
      if i ~= st.ci and (cands[i].learned or sel[i]) then
        local v = SegCost(job, i, st.from, st.to)
        if v and (not altV or v < altV) then altI, altV = i, v end
      end
    end
    if altI then
      reasons[#reasons + 1] = { kind = "cheaper", than = cands[altI].id, thanName = cands[altI].name, by = altV - mine,
        unit = mode == "gold" and "copper" or (mode == "crafts" and "crafts" or "mats") }
    else
      reasons[#reasons + 1] = { kind = "noAlt" }
    end
    if not st.learned then
      local without = {}
      for i in pairs(sel) do if i ~= st.ci then without[i] = true end end
      local v = Eval(job, without)
      local saves = v - total
      if saves >= E.GAP / 2 then
        -- 빼면 쓸 레시피가 없는 점이 생김(벌점 E.GAP) → 숫자 대신 "배워야 올릴 수 있음"
        reasons[#reasons + 1] = { kind = "learnNeeded" }
      elseif saves > 0 then reasons[#reasons + 1] = { kind = "learnSaves", amount = saves,
        unit = mode == "gold" and "copper" or (mode == "crafts" and "crafts" or "mats") } end
    end
    if st.value > 0 then reasons[#reasons + 1] = { kind = "sells", amount = st.value } end
    if c.unknownN > 0 then reasons[#reasons + 1] = { kind = "unknownPrice", n = c.unknownN } end
    if c.yellowSrc ~= "data" then reasons[#reasons + 1] = { kind = "estimate" } end
    st.reasons = reasons
    confSum, confN = confSum + c.conf * st.crafts, confN + st.crafts
    if c.conf < weakConf then weakConf, weakest = c.conf, si end
    st.ci = nil
  end
  for _, id in ipairs(order) do
    local pe = prices[id]
    plan.mats[#plan.mats + 1] = { id = id, name = db and db.items[id], n = need[id], have = have(id) or 0,
      unit = pe.unit, priceSrc = pe.src, old = pe.old }
  end
  table.sort(plan.mats, function(a, b)
    if a.n ~= b.n then return a.n > b.n end
    return a.id < b.id
  end)
  plan.costs = { reagents = reagents, fees = fees, total = reagents + fees, value = values, net = values > 0 or nil,
    unknownKinds = unknownKinds,
    oldKinds = oldKinds, feeUnknown = feeUnknown, priced = ns.Price and ns.Price.Available() or false }
  local score = confN > 0 and confSum / confN or 1
  plan.confidence = { score = score, label = score >= 0.7 and "높음" or (score >= 0.4 and "보통" or "낮음"), weakest = weakest }
  plan.objective = total
  return plan
end

-- 이유 글 한 줄 (화면용). money = 동 → 글 함수
function E.ReasonText(r)
  if type(r) ~= "table" then return nil end
  local Money = ns.Price and ns.Price.Money or tostring
  local function Amount(v, unit)
    if unit == "copper" then return "약 " .. Money(v) end
    if unit == "crafts" then return string.format("약 %d회", math.floor(v + 0.5)) end
    return string.format("재료 약 %d개", math.floor(v + 0.5))
  end
  if r.kind == "cheaper" then
    if r.by <= 0.5 then return (r.thanName or "다른 레시피") .. "와 비슷합니다" end
    return string.format("%s보다 %s 적게 듭니다", r.thanName or "다른 레시피", Amount(r.by, r.unit))
  elseif r.kind == "noAlt" then
    return "이 구간에는 다른 방법이 없습니다"
  elseif r.kind == "learnSaves" then
    return string.format("배우면 전체가 %s 줄어듭니다", Amount(r.amount, r.unit))
  elseif r.kind == "learnNeeded" then
    return "배워야 이 구간을 올릴 수 있습니다"
  elseif r.kind == "sells" then
    return string.format("만든 것을 팔면 약 %s 돌아옵니다(추정)", Money(r.amount))
  elseif r.kind == "unknownPrice" then
    return string.format("재료 %d종 가격 모름(경매장을 한 번 훑어 주세요)", r.n)
  elseif r.kind == "estimate" then
    return "숙련도 구간은 짐작값입니다"
  end
  return nil
end

-- 신뢰도 글
function E.ConfText(conf)
  conf = Num(conf) or 0
  if conf >= 0.7 then return "높음" elseif conf >= 0.4 then return "보통" end
  return "낮음"
end
