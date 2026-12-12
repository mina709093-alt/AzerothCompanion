-- 재료 수급 동선 (8단계)
--   목표 계획의 부족 재료(4단계 비교)와 먼저 배울 레시피(5단계 상급자 기록)를 한 이동 계획으로 묶습니다.
--   · 재료마다 좌표가 확인된 획득처 하나를 고릅니다: 구매가 있으면 구매, 아니면 이미 들를 곳(같은 NPC·가까운 좌표)에서
--     얻을 수 있는 것, 그것도 없으면 Sources.For 순서의 첫 번째(기타 → 드랍 확률 높은 순).
--   · 같은 NPC이거나 같은 지도에서 좌표가 MERGE(0~1 단위) 안이면 한 곳으로 묶습니다.
--   · 방문 순서는 코어 Route.OrderStops(지금 위치 기준, 다른 대륙은 뒤로)로 정하고, [순서대로 안내]는 Route.Go로 보냅니다.
--   · 좌표가 없는 재료는 "위치 미확인"으로 따로 보여 주고 동선에 넣지 않습니다.
--   · (고도화 6단계) 먼저 배울 레시피에 상급자 기록이 없으면 레시피 획득 정보(Know.For)에서 좌표가 있는 첫 획득처
--     (직접 본 것 먼저, 다른 진영 뺌)를 넣고, 상급자 추정 레시피는 가장 가까운 상급자 후보(Know.Trainers)를 넣습니다.
--     외부 자료·후보로 넣은 곳은 ext = true(제목 끝 "외부 자료"). 넣을 곳이 없으면 unknownLearn에 남깁니다.
local _, ns = ...
if not ns.AC then return end
local Num = ns.Num

local Trip = {}
ns.Trip = Trip
Trip.MERGE = 0.02 -- 지도 좌표 2칸(0~100 기준) 안이면 같은 곳

local function Near(a, b)
  if a.npc and b.npc then return a.npc == b.npc end
  return a.map == b.map and math.abs(a.x - b.x) <= Trip.MERGE and math.abs(a.y - b.y) <= Trip.MERGE
end

local function FindStop(stops, s)
  for _, t in ipairs(stops) do
    if Near(t, s) then return t end
  end
  return nil
end

-- 재료 하나의 획득처 고르기 → 지점(Go.StopForSource) 또는 nil
local function Pick(stops, list)
  local Go = ns.Go
  local located = {}
  for _, e in ipairs(list) do
    local s = Go.StopForSource(e)
    if s then
      s.kind, s.src = e.kind, e
      located[#located + 1] = s
    end
  end
  if not located[1] then return nil end
  if located[1].kind == "vendor" then return located[1] end
  for _, s in ipairs(located) do
    if FindStop(stops, s) then return s end
  end
  return located[1]
end

local function AddTo(stops, s, what)
  local t = FindStop(stops, s)
  if not t then
    t = { map = s.map, x = s.x, y = s.y, npc = s.npc, place = s.place, name = s.src and s.src.name or s.title,
      kinds = {}, mats = {}, learn = {} }
    stops[#stops + 1] = t
  end
  if s.kind then t.kinds[s.kind] = true end
  if what.mat then t.mats[#t.mats + 1] = what.mat end
  if what.learn then t.learn[#t.learn + 1] = what.learn end
  if what.ext then t.ext = true end
  return t
end

-- 지점 제목: "엠룰 · 고기·소금 구매" / "상급자 핌블 · 배우기 2개"
local function Title(t)
  local parts = {}
  if #t.mats > 0 then
    local names = {}
    for _, m in ipairs(t.mats) do names[#names + 1] = m.name end
    local how = t.kinds.vendor and "구매" or t.kinds.drop and "사냥" or "얻기"
    parts[#parts + 1] = table.concat(names, "·") .. " " .. how
  end
  if #t.learn > 0 then
    parts[#parts + 1] = (t.kinds.trainer and "레시피 배우기 " or "레시피 구하기 ") .. #t.learn .. "개"
  end
  local title = (t.name or "목적지") .. " · " .. table.concat(parts, " · ")
  if t.ext then title = title .. " · 외부 자료" end
  return title
end
Trip.Title = Title

-- 동선 만들기: { stops = 순서대로 { map, x, y, npc, name, place, title, mats = { {id,name,short} }, learn = { 레시피 이름 },
--   kinds, travel, ext }, unknown = { {id,name,short} }, unknownLearn = { { id, name, state } },
--   cost(야드, 모르면 nil), ordered = Route로 순서를 정했는지 } 또는 nil, 이유
function Trip.Build(key)
  local P, S, Src, Go = ns.Plan, ns.Stock, ns.Sources, ns.Go
  if not (P and S and Src and Go) then return nil, "제작 비서 일부가 없습니다" end
  local g = P.GetGoal(key)
  if not g then return nil, "목표 숙련도를 먼저 정해 주세요." end
  local plan, why = P.Build(key, g.target, g.mode)
  if not plan then return nil, why end
  local out = { stops = {}, unknown = {}, unknownLearn = {} }
  if plan.done then return out end
  local stops = {}
  local cmp = S.Compare(plan)
  -- 구매로 해결되는 재료를 먼저 놓아야 나머지가 그곳에 묶일 수 있음(재료 순서와 상관없이 같은 결과)
  local later = {}
  for _, r in ipairs(cmp.rows) do
    if r.status == "short" then
      local mat = { id = r.id, name = r.name or ("아이템 #" .. tostring(r.id)), short = r.short }
      local list = Src.For(r.id)
      local s = Pick(stops, list)
      if not s then out.unknown[#out.unknown + 1] = mat
      elseif s.kind == "vendor" then AddTo(stops, s, { mat = mat })
      else later[#later + 1] = { mat = mat, list = list } end
    end
  end
  for _, l in ipairs(later) do AddTo(stops, Pick(stops, l.list), { mat = l.mat }) end
  local TR = ns.Trainer
  local K = ns.Know
  for _, st in ipairs(plan.learnFirst or {}) do
    local t = TR and st.learnKnown and TR.ForRecipe(st.id)[1]
    local s = t and Go.StopForTrainer(t.trainer)
    if s then
      s.kind = "trainer"
      AddTo(stops, s, { learn = st.name })
    elseif K then
      -- (고도화 6단계) 상급자 기록이 없으면 레시피 획득 정보에서
      local k = K.For(st.id)
      local pick
      for _, src in ipairs(k.sources) do
        if not src.enemy and src.kind ~= "world" then
          local stop = Go.StopForSource(src)
          if stop then
            stop.kind, stop.src, stop.ext = src.kind, src, src.grade ~= "A"
            pick = stop
            break
          end
        end
      end
      if not pick and k.state == "trainerGuess" then
        for _, tr in ipairs((K.Trainers(key, st.id))) do
          local stop = Go.StopForSource(tr)
          if stop then
            stop.kind, stop.src, stop.ext = "trainer", tr, true
            pick = stop
            break
          end
        end
      end
      if pick then
        AddTo(stops, pick, { learn = st.name, ext = pick.ext })
      else
        out.unknownLearn[#out.unknownLearn + 1] = { id = st.id, name = st.name, state = k.state }
      end
    end
  end
  for _, t in ipairs(stops) do t.title = Title(t) end
  local R = ns.Service("Route")
  if R and type(R.OrderStops) == "function" and #stops > 1 then
    local ok, _, cost, order = pcall(R.OrderStops, stops)
    if ok and type(order) == "table" and #order == #stops then
      local list = {}
      for k, i in ipairs(order) do list[k] = stops[i] end
      stops, out.cost, out.ordered = list, Num(cost), true
    end
  end
  for _, t in ipairs(stops) do t.travel = Go.Travel(t.map) end
  out.stops = stops
  return out
end

-- [순서대로 안내]: 동선 전체를 코어 길 안내로
function Trip.Start(key)
  local trip, why = Trip.Build(key)
  if not trip then
    ns.Print(why)
    return false, why
  end
  if #trip.stops == 0 then
    ns.Print("동선에 넣을 곳이 없습니다(부족한 재료가 없거나 좌표가 확인된 획득처가 없음).")
    return false, "no_stops"
  end
  local R = ns.Service("Route")
  if not (R and type(R.Go) == "function") then
    ns.Print("길 안내를 쓸 수 없습니다(아제로스 비서 코어의 길 안내가 없음).")
    return false, "no_route"
  end
  local list = {}
  for i, t in ipairs(trip.stops) do
    list[i] = { map = t.map, x = t.x, y = t.y, npc = t.npc, title = t.title }
  end
  local ok, mode = R.Go(ns.Go.OWNER, list, { priority = "user" })
  if not ok then
    ns.Print("길 안내를 시작하지 못했습니다: " .. tostring(mode))
    return false, mode
  end
  local far = 0
  for _, t in ipairs(trip.stops) do if t.travel == "continent" then far = far + 1 end end
  local how = mode == "spf" and "ShortestPathForever로 안내" or mode == "pin" and "지도 핀으로 안내" or "전투가 끝나면 안내"
  local msg = string.format("동선 안내: %d곳 (%s) · 첫 곳: %s", #list, how, list[1].title)
  if far > 0 then msg = msg .. string.format(" · %d곳은 다른 대륙(대륙 이동 필요)", far) end
  ns.Print(msg)
  return true, mode
end
