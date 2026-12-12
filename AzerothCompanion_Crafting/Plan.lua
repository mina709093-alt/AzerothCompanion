-- 목표 숙련도와 제작 계획 (3단계)
--   게임 API에는 레시피의 "회색 시작 숙련도"(maxTrivialLevel)만 있고 노랑·초록 경계와 배우는 숙련도는 없습니다.
--   그래서 노랑 경계를 추정합니다. 모든 숫자는 예상값이고 화면에도 "약 N회"로 보여 줍니다.
--     · 기본: 노랑 = 회색 - P.GAP, 초록 = 노랑과 회색의 가운데 (고전 레시피 대부분이 이 모양)
--     · 배운 레시피는 전문기술 창에서 본 색(그때 숙련도)과 맞도록 노랑 추정을 고칩니다.
--     · 오를 확률: 노랑 전 100%, 노랑~회색은 (회색 - 숙련도) / (회색 - 노랑), 회색부터 0
--   (0.24.0) 빌드 자료(Data/CraftData.lua)에 레시피의 노랑·초록·회색과 배우는 숙련도가 있으면 그것을 먼저 씁니다.
--     · 노랑: 자료의 (회색 - 노랑) 간격을 게임 회색에 그대로 적용(게임 회색과 자료 회색이 다르면 간격만 씀). 창에서 본 색으로는 계속 고칩니다.
--     · 배우는 숙련도: 본 상급자 기록 > 자료 > 추정 순. 자료 값이면 learnSrc = "data"(추정 아님).
--     · 자료로 노랑을 알면 횟수 범위의 위쪽 끝(P.UNSURE)을 넓히지 않습니다.
--   계획은 저장하지 않고 볼 때마다 다시 계산합니다(목표·숙련도·레시피가 바뀌면 자동으로 새 계획).
--   저장: chars[키].goals[전문기술 키] = { target, mode, start, at }
local _, ns = ...
if not ns.AC then return end
local Num, Safe = ns.Num, ns.Safe

local P = {}
ns.Plan = P

P.GAP = 40          -- 노랑 경계 = 회색 - 40 (관찰이 없을 때)
P.UNLEARNED_COST = 4 -- 안 배운 레시피는 먼저 배워야 하고 불확실해서 비용을 4배로 봄
P.HAVE_WEIGHT = 0.1  -- "보유 재료 활용": 가진 재료로 만들 수 있는 몫은 비용을 1/10로 봄
P.MAX_TARGET = 450
P.SKIP_UNVERIFIED = true -- (고도화 3단계) Know.lua가 "Forever 미검증"으로 본 안 배운 레시피는 후보에서 뺌
P.UNSURE = 10 -- (고도화 6단계) 노랑 경계 추정이 이만큼 낮을 수 있다고 보고 횟수 위쪽 끝을 셈
P.BANK_OLD = 3600 -- (고도화 6단계) 은행 기록이 이보다 오래되면 재료 줄에 "(기록)"

P.MODES = { "crafts", "mats", "have", "gold" }
P.MODE_KO = { gold = "골드 최소", crafts = "횟수 최소", mats = "재료 최소", have = "보유 재료 활용" }
P.MODE_SHORT = { gold = "골드", crafts = "횟수", mats = "재료", have = "보유" } -- 좁은 예전 창 단추용

-- (0.25.0) 새 목표의 기본 방법: 가격(Auctionator)이 있으면 골드 최소, 없으면 횟수 최소
function P.DefaultMode()
  return (ns.Price and ns.Price.Available and ns.Price.Available()) and "gold" or "crafts"
end

-- 노랑 경계 추정. obsColor = 창에서 본 색(0~3), obsRank = 그때 숙련도, base = 시작값(없으면 회색 - P.GAP)
function P.Yellow(gray, obsColor, obsRank, base)
  gray = Num(gray)
  if not gray then return nil end
  local y = Num(base) or (gray - P.GAP)
  obsColor, obsRank = Num(obsColor), Num(obsRank)
  if obsColor and obsRank then
    if obsColor == 0 then
      if y < obsRank + 1 then y = obsRank + 1 end                 -- 주황: 아직 노랑 전
    elseif obsColor == 1 then
      if y > obsRank then y = obsRank end                         -- 노랑: 노랑 ≤ 숙련도 < 초록
      if y < 2 * obsRank - gray + 1 then y = 2 * obsRank - gray + 1 end
    elseif obsColor == 2 then
      if y > 2 * obsRank - gray then y = 2 * obsRank - gray end   -- 초록: 초록 ≤ 숙련도
    end
  end
  if y > gray - 1 then y = gray - 1 end
  if y < 1 then y = 1 end
  return y
end

-- (0.29.0) 유산 특성 "Working Overtime"(야근): 단계당 숙련 확률 +4%, 최대 5단계.
--   곱셈(기본 확률 × (1 + 0.04 × 단계))으로 봅니다. [추정: SkillUp Forever가 표본 408회로 곱셈에 맞춤. 게임 공식 미확인]
--   계정 공통 설정 db.overtime(0~5). 게임에서 단계를 읽는 함수는 찾지 못해 사용자가 정합니다.
P.OVERTIME_STEP, P.OVERTIME_MAX = 0.04, 5
function P.Overtime()
  local n = Num(ns.db and ns.db.overtime) or 0
  if n < 0 then n = 0 elseif n > P.OVERTIME_MAX then n = P.OVERTIME_MAX end
  return math.floor(n)
end
function P.SetOvertime(n)
  if not ns.db then return false end
  n = Num(n) or 0
  if n < 0 or n > P.OVERTIME_MAX then n = 0 end
  ns.db.overtime = math.floor(n) > 0 and math.floor(n) or nil
  if ns.Changed then ns.Changed("opts") end
  return true
end

-- (0.29.0) 골드 최소 계산에서 결과물 값(되팔면 돌아오는 돈)을 빼기. 기본 끔. 계정 공통 db.netValue
function P.NetValue() return ns.db and ns.db.netValue == true or false end
function P.SetNetValue(on)
  if not ns.db then return false end
  ns.db.netValue = on and true or nil
  if ns.Changed then ns.Changed("opts") end
  return true
end

-- 숙련도 s에서 한 번 만들 때 오를 확률 (0.29.0: 야근 보정 포함, 1을 넘지 않음)
function P.Chance(gray, yellow, s)
  if not (gray and yellow and s) then return 0 end
  if s >= gray then return 0 end
  if s < yellow then return 1 end
  local p = (gray - s) / (gray - yellow)
  local ot = P.Overtime()
  if ot > 0 then p = math.min(1, p * (1 + P.OVERTIME_STEP * ot)) end
  return p
end

-- 숙련도 s에서의 예상 색 (0 주황, 1 노랑, 2 초록, 3 회색)
function P.Color(gray, yellow, s)
  if s >= gray then return 3 end
  if s < yellow then return 0 end
  if s < (yellow + gray) / 2 then return 1 end
  return 2
end

-- (0.24.0) 빌드 자료의 레시피 숫자: { learn(배우는 숙련 또는 nil), yellow, green, gray } 또는 nil
function P.Static(id)
  local CD = ns.CraftData
  local r = type(CD) == "table" and type(CD.recipes) == "table" and CD.recipes[Num(id) or -1]
  if type(r) ~= "table" then return nil end
  -- (0.24.1) 8번째 칸 1 = 배우는 숙련을 Vanilla 자료에서 빌림(Forever 값 아님) → 자료 값으로 쓰되 "추정"으로 보임
  local out = { learn = Num(r[2]), borrowed = r[8] == 1 or nil }
  local c = r[7]
  if type(c) == "table" then
    local y, g, gr = Num(c[1]), Num(c[2]), Num(c[3])
    if y and gr and gr > y then out.yellow, out.green, out.gray = y, g, gr end
  end
  if not out.learn and not out.gray then return nil end
  return out
end

-- (0.24.0) 배우는 숙련도 글: 자료·상급자 값이면 "배우는 숙련도 N", 추정이면 "배우는 숙련도 약 N 이상 추정"
--   (0.24.1) 자료 값이 Vanilla에서 빌린 것이면 "배우는 숙련도 N(자료·추정)"
function P.LearnText(st)
  local n = Num(type(st) == "table" and st.learnAt) or 1
  if type(st) == "table" and (st.learnKnown or st.learnSrc == "data") then
    local tag = st.learnSrc == "data" and (st.learnBorrowed and "(자료·추정)" or "(자료)") or ""
    return string.format("배우는 숙련도 %d%s", n, tag)
  end
  return string.format("배우는 숙련도 약 %d 이상 추정", n)
end

-- 안 배운 레시피의 배우는 숙련도 추정(아래쪽 어림): 노랑 - (회색 - 노랑)
function P.LearnAt(gray, yellow)
  local l = yellow - (gray - yellow)
  if l < 1 then l = 1 end
  return l
end

-- 가진 수량(코어 Character.CountItem: 모든 캐릭터의 가방·은행·착용 합계 중 이 캐릭터 것)
function P.Have(itemID)
  local C = ns.Service("Character")
  if not (C and type(C.CountItem) == "function") then return 0 end
  local ok, per = pcall(C.CountItem, itemID)
  if not ok or type(per) ~= "table" then return 0 end
  local mine = per[ns.MyKey()]
  return type(mine) == "table" and Num(mine.total) or 0
end

local function Goals()
  local rec = ns.Char()
  if type(rec.goals) ~= "table" then rec.goals = {} end
  return rec.goals
end

function P.GetGoal(key)
  local g = Goals()[key]
  return type(g) == "table" and g or nil
end

local function Notify(key)
  local AC = ns.AC
  if type(AC.Publish) == "function" then pcall(AC.Publish, "CRAFT_PLAN_CHANGED", key) end
  ns.Changed("plan")
end

-- 목표 정하기. 돌려주는 값: true 또는 false, 이유
function P.SetGoal(key, target, mode)
  if type(target) == "string" then target = tonumber(target) end
  target = Num(target)
  if key == nil then return false, "전문기술이 없습니다" end
  if not target then return false, "숫자를 넣어 주세요" end
  target = math.floor(target)
  local prof = ns.Char().profs[key]
  local rank = type(prof) == "table" and Num(prof.rank) or 0
  if target <= rank then return false, "지금 숙련도(" .. rank .. ")보다 높게 정해 주세요" end
  if target > P.MAX_TARGET then return false, "최대 " .. P.MAX_TARGET .. "까지 정할 수 있습니다" end
  local old = P.GetGoal(key)
  if mode == nil then mode = old and old.mode or P.DefaultMode() end
  if not P.MODE_KO[mode] then mode = P.DefaultMode() end
  local start = rank
  if old and old.target == target and Num(old.start) then start = old.start end
  Goals()[key] = { target = target, mode = mode, start = start, at = time() }
  Notify(key)
  return true
end

function P.SetMode(key, mode)
  local g = P.GetGoal(key)
  if not g or not P.MODE_KO[mode] then return false end
  g.mode = mode
  Notify(key)
  return true
end

function P.ClearGoal(key)
  if not P.GetGoal(key) then return false end
  Goals()[key] = nil
  Notify(key)
  return true
end

-- 진행률: { rank, target, start, left, pct, done }
function P.Progress(key)
  local g = P.GetGoal(key)
  if not g then return nil end
  local prof = ns.Char().profs[key]
  local rank = type(prof) == "table" and Num(prof.rank) or 0
  local start = Num(g.start) or rank
  local span = g.target - start
  local pct = span > 0 and math.floor((rank - start) * 100 / span + 0.5) or 100
  if pct < 0 then pct = 0 end
  if pct > 100 then pct = 100 end
  local left = g.target - rank
  if left < 0 then left = 0 end
  return { rank = rank, target = g.target, start = start, left = left, pct = pct, done = rank >= g.target }
end

-- 쓸 수 있는 레시피 후보: { id, name, learned, gray, yellow, learnAt, ups, mats = { { id, n } }, matN }
local function Candidates(key)
  local R = ns.Recipes
  local list = R and R.List(key, "all") or {}
  local sum = R and R.Summary(key)
  local obsRank = sum and sum.rank
  local out = {}
  for _, e in ipairs(list) do
    local gray = Num(e.gray)
    if gray and gray > 0 then
      -- (0.24.0) 빌드 자료의 노랑·배우는 숙련도
      local st = P.Static(e.id)
      local base = st and st.yellow and (gray - (st.gray - st.yellow)) or nil
      local y = P.Yellow(gray, e.learned and e.color or nil, obsRank, base)
      local mats, matN = {}, 0
      for _, rg in ipairs(e.reagents or {}) do
        local n = Num(rg.n) or 0
        if rg.id and n > 0 then
          mats[#mats + 1] = { id = rg.id, n = n, name = rg.name }
          matN = matN + n
        end
      end
      -- 5단계: 본 상급자 기록에 배우는 숙련도가 있으면 그 값(확인됨), 없으면 추정
      local learnAt, learnKnown, learnSrc, learnBorrowed
      if not e.learned then
        local seen = ns.Trainer and ns.Trainer.LearnAt(e.id)
        if seen then learnAt, learnKnown, learnSrc = seen, true, "seen"
        elseif st and st.learn then learnAt, learnSrc, learnBorrowed = st.learn, "data", st.borrowed
        else learnAt, learnSrc = P.LearnAt(gray, y), "guess" end
      end
      -- (고도화 3단계) Forever에서 얻는 방법이 확인되지 않은 안 배운 레시피는 추천하지 않음
      local skip = not e.learned and learnSrc ~= "seen" and P.SKIP_UNVERIFIED and ns.Know
        and ns.Know.State(e.id) == "unverified"
      -- (0.29.0) 쿨다운이 있는 레시피(게임에서 봄)는 반복 제작이 안 되므로 계획에서 뺌
      if e.cd then skip = true end
      if not skip then out[#out + 1] = {
        id = e.id, name = e.name, learned = e.learned, gray = gray, yellow = y,
        learnAt = learnAt, learnKnown = learnKnown, learnSrc = learnSrc, learnBorrowed = learnBorrowed, yellowSrc = base and "data" or "guess",
        ups = (Num(e.ups) and e.ups > 0) and e.ups or 1, mats = mats, matN = matN,
      } end
    end
  end
  return out
end

P.Candidates = Candidates -- (레벨링 플래너) Planner.lua의 대체 루트가 같은 후보를 씀

-- 계획 만들기
--   → { key, from, to, max, mode, steps = { { id, name, learned, from, to, crafts, craftsLo, craftsHi, color, learnAt } },
--       mats = { { id, name, n, have } }, learnFirst = { 레시피 }, gaps = { { from, to } }, needTrainer, crafts, craftsLo, craftsHi }
--   (고도화 6단계) crafts = 추정 횟수(재료 합계에 씀). craftsLo = 매번 오를 때(주황)의 횟수 = 확실한 아래 끝,
--     craftsHi = 노랑 경계가 P.UNSURE만큼 낮을 때의 횟수. 둘이 같으면 확정 횟수로, 다르면 범위로 보여 줍니다.
--   또는 nil, 이유
function P.BuildV1(key, target, mode, have)
  local prof = ns.Char().profs[key]
  if type(prof) ~= "table" then return nil, "전문기술 기록이 없습니다" end
  local from = Num(prof.rank) or 0
  target = Num(target)
  if not target then return nil, "목표가 없습니다" end
  mode = (P.MODE_KO[mode] and mode ~= "gold") and mode or "crafts" -- 예전 엔진에는 골드 방법이 없음
  have = have or P.Have
  local plan = { key = key, from = from, to = target, max = Num(prof.max), mode = mode, engine = 1,
    steps = {}, mats = {}, learnFirst = {}, gaps = {}, crafts = 0, craftsLo = 0, craftsHi = 0 }
  if plan.max and target > plan.max then
    plan.needTrainer = true
    -- 5단계: 본 상급자 기록에서 아직 안 배운 다음 숙련도 단계
    for _, rk in ipairs(ns.Trainer and ns.Trainer.Ranks(key) or {}) do
      if rk.status ~= "used" then plan.nextRank = rk break end
    end
  end
  if target <= from then plan.done = true return plan end
  local cands = Candidates(key)
  if #cands == 0 then return nil, "레시피 기록이 없습니다. 이 전문기술 창을 한 번 열어 주세요" end

  local stock = {} -- "보유 재료 활용"에서 계획이 쓰고 남은 수량
  local function Stock(id)
    if stock[id] == nil then stock[id] = have(id) or 0 end
    return stock[id]
  end

  local cur, gap
  for s = from, target - 1 do
    local best, bestCost, bestP
    for _, c in ipairs(cands) do
      local usable = c.learned or s >= c.learnAt
      local p = usable and P.Chance(c.gray, c.yellow, s) or 0
      if p > 0 then
        local e = 1 / (p * c.ups)
        local cost
        if mode == "mats" then
          cost = e * math.max(1, c.matN)
        elseif mode == "have" then
          local w = 0
          for _, m in ipairs(c.mats) do w = w + m.n * (Stock(m.id) >= m.n and P.HAVE_WEIGHT or 1) end
          cost = e * math.max(P.HAVE_WEIGHT, w)
        else
          cost = e + c.matN * 0.001 -- 같은 횟수면 재료가 적은 것
        end
        if not c.learned then cost = cost * P.UNLEARNED_COST end
        if not best or cost < bestCost - 1e-9 or (math.abs(cost - bestCost) < 1e-9 and c.id < best.id) then
          best, bestCost, bestP = c, cost, p
        end
      end
    end
    if not best then
      if gap and gap.to == s then gap.to = s + 1 else gap = { from = s, to = s + 1 } plan.gaps[#plan.gaps + 1] = gap end
      cur = nil
    else
      local e = 1 / (bestP * best.ups)
      local pHi = P.Chance(best.gray, math.max(1, best.yellow - (best.yellowSrc == "data" and 0 or P.UNSURE)), s)
      local eHi = pHi > 0 and math.max(e, 1 / (pHi * best.ups)) or e
      if cur and cur.id == best.id and cur.to == s then
        cur.to = s + 1
        cur.exact = cur.exact + e
        cur.exactHi = cur.exactHi + eHi
      else
        cur = { id = best.id, name = best.name, learned = best.learned, from = s, to = s + 1, exact = e, exactHi = eHi,
          color = P.Color(best.gray, best.yellow, s), learnAt = best.learnAt,
          learnKnown = best.learnKnown, learnSrc = best.learnSrc, learnBorrowed = best.learnBorrowed, gray = best.gray, mats = best.mats, ups = best.ups }
        plan.steps[#plan.steps + 1] = cur
      end
      if mode == "have" then
        for _, m in ipairs(best.mats) do stock[m.id] = math.max(0, Stock(m.id) - m.n * e) end
      end
    end
  end

  -- 횟수는 단계마다 올림, 재료 합계
  local db = ns.db
  local need, order = {}, {}
  for _, st in ipairs(plan.steps) do
    st.crafts = math.ceil(st.exact - 1e-9)
    plan.crafts = plan.crafts + st.crafts
    st.craftsLo = math.min(st.crafts, math.ceil((st.to - st.from) / (st.ups or 1) - 1e-9))
    st.craftsHi = math.max(st.crafts, math.ceil(st.exactHi - 1e-9))
    plan.craftsLo = plan.craftsLo + st.craftsLo
    plan.craftsHi = plan.craftsHi + st.craftsHi
    if not st.learned then plan.learnFirst[#plan.learnFirst + 1] = st end
    for _, m in ipairs(st.mats) do
      if not need[m.id] then need[m.id] = 0 order[#order + 1] = m.id end
      need[m.id] = need[m.id] + m.n * st.crafts
    end
  end
  for _, id in ipairs(order) do
    plan.mats[#plan.mats + 1] = { id = id, name = db and db.items[id], n = need[id], have = have(id) or 0 }
  end
  table.sort(plan.mats, function(a, b)
    if a.n ~= b.n then return a.n > b.n end
    return a.id < b.id
  end)
  return plan
end

-- (0.25.0) 계획 만들기 입구: 새 엔진(Engine.lua). db.engine == "v1"이면 예전 엔진.
--   새 엔진이 오류를 내면 예전 엔진으로 만들고 plan.engineError에 남깁니다(창이 비지 않게).
function P.Build(key, target, mode, have)
  local E = ns.Engine
  if not E or (ns.db and ns.db.engine == "v1") then return P.BuildV1(key, target, mode, have) end
  local ok, plan, why = pcall(E.Build, key, target, mode, have)
  if ok then return plan, why end
  ns.errors = (ns.errors or 0) + 1
  local p2, w2 = P.BuildV1(key, target, mode, have)
  if p2 then p2.engineError = tostring(plan) end
  return p2, w2
end

-- (고도화 6단계) 횟수 글: 아래·위 끝이 같으면 "N회", 다르면 "약 N~M회"(확률·노랑 경계가 추정이라 확정하지 않음)
function P.CraftsText(lo, est, hi)
  lo, est, hi = Num(lo), Num(est) or 0, Num(hi)
  lo, hi = lo or est, hi or est
  if lo == hi then return string.format("%d회", lo) end
  return string.format("약 %d~%d회", lo, hi)
end

-- 저장된 목표로 계획 만들기
function P.ForGoal(key)
  local g = P.GetGoal(key)
  if not g then return nil, "목표가 없습니다" end
  return P.Build(key, g.target, g.mode)
end

-- 숙련도·레시피가 바뀌면 목표가 있는 전문기술의 계획이 바뀐 것이므로 알립니다.
ns.listeners = ns.listeners or {}
ns.listeners[#ns.listeners + 1] = function(what)
  if what ~= "profs" and what ~= "recipes" and what ~= "trainers" then return end
  local AC = ns.AC
  if type(AC.Publish) ~= "function" then return end
  for key in pairs(Goals()) do pcall(AC.Publish, "CRAFT_PLAN_CHANGED", key) end
end

-- /제작 목표 <전문기술 이름> <숙련도> · /제작 목표 <이름> 지우기
local function FindProf(name)
  if not name or name == "" then return nil end
  for key, e in pairs(ns.Char().profs) do
    if type(e) == "table" and e.name == name then return key end
  end
  return nil
end
P.FindProf = FindProf

ns.commands["목표"] = { order = 20, help = "<전문기술> <숙련도> : 목표 숙련도 정하기 (예: /제작 목표 요리 225, 지우기는 숫자 대신 지우기)",
  fn = function(rest)
    local name, value = (rest or ""):match("^(.-)%s+(%S+)%s*$")
    local key = FindProf(name)
    if not key then
      ns.Print("전문기술 이름을 찾지 못했습니다. 예: /제작 목표 요리 225")
      return
    end
    if value == "지우기" then
      P.ClearGoal(key)
      ns.Print(name .. " 목표를 지웠습니다.")
      return
    end
    local ok, why = P.SetGoal(key, value)
    if not ok then ns.Print(why) return end
    ns.Print(string.format("%s 목표 %d로 정했습니다. 계획 화면을 엽니다.", name, Goals()[key].target))
    if ns.UI and ns.UI.Open then Safe("계획 보기", ns.UI.Open, "plan", key) end
  end }
