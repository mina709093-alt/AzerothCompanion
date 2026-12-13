-- (0.28.0, 숙련도 가이드 5단계, 결정 D-4 (b)) "구할 것" 목록 — 전문기술마다 사용자가 직접 넣은 재료·레시피
--   계획 재료(Stock.Compare)와 따로, 사용자가 [구할 것에 넣기]로 넣은 것만 담습니다. 목표가 바뀌어도 지우지 않습니다.
--   저장: chars[키].want[전문기술 키] = { { kind = "item"|"recipe", id, n(재료 개수, 레시피는 1), at(넣은 시각) }, ... }
--   재료는 가진 수(Stock.Count, 가방+은행)가 n 이상이면 "충분", 레시피는 배웠으면 "배움". 끝난 것도 사용자가 뺄 때까지 남김.
--   Want.Shopping(key) = Auctionator 쇼핑 목록용 { { id, name, n(부족분) } } (계획 부족 재료 + 구할 것 재료, 같은 재료는 큰 쪽)
local _, ns = ...
if not ns.AC then return end
local Num = ns.Num

local W = {}
ns.Want = W
W.MAX = 40 -- 전문기술 하나에 담을 수 있는 최대 수

local function List(key, create)
  local rec = ns.Char()
  if type(rec.want) ~= "table" then
    if not create then return nil end
    rec.want = {}
  end
  local l = rec.want[key]
  if type(l) ~= "table" then
    if not create then return nil end
    l = {}
    rec.want[key] = l
  end
  return l
end

local function Find(l, kind, id)
  for i, e in ipairs(l or {}) do
    if type(e) == "table" and e.kind == kind and e.id == id then return i, e end
  end
end

function W.Has(key, kind, id)
  id = Num(id)
  return key ~= nil and id ~= nil and Find(List(key), kind, id) ~= nil
end

-- 넣기(이미 있으면 개수만 바꿈) → true / false, 이유
function W.Add(key, kind, id, n)
  id = Num(id)
  if key == nil or not id or (kind ~= "item" and kind ~= "recipe") then return false, "잘못된 값" end
  n = kind == "recipe" and 1 or math.max(1, math.floor(Num(n) or 1))
  local l = List(key, true)
  local _, e = Find(l, kind, id)
  if e then e.n = n
  else
    if #l >= W.MAX then return false, ("최대 %d개까지 담을 수 있습니다"):format(W.MAX) end
    l[#l + 1] = { kind = kind, id = id, n = n, at = time() }
  end
  ns.Changed("want")
  return true
end

function W.Remove(key, kind, id)
  id = Num(id)
  local l = List(key)
  local i = l and Find(l, kind, id)
  if not i then return false end
  table.remove(l, i)
  ns.Changed("want")
  return true
end

function W.Toggle(key, kind, id, n)
  if W.Has(key, kind, id) then W.Remove(key, kind, id) return false end
  W.Add(key, kind, id, n)
  return true
end

local function Learned(key, id)
  local rr = ns.Char().recipes
  local s = type(rr) == "table" and rr[key]
  return type(s) == "table" and type(s.learned) == "table" and s.learned[id] == true
end

-- 화면용 목록: { { kind, id, n, have, short, done, name } } (안 끝난 것 먼저, 넣은 순), 끝난 수, 전체 수
function W.Items(key)
  local out, nDone = {}, 0
  local db = ns.db
  for _, e in ipairs(List(key) or {}) do
    if type(e) == "table" and Num(e.id) then
      local it = { kind = e.kind, id = e.id, n = Num(e.n) or 1, at = e.at }
      if e.kind == "item" then
        local c = ns.Stock and ns.Stock.Count(e.id) or { have = 0, bags = 0, bank = 0 }
        it.have, it.bags, it.bank = Num(c.have) or 0, Num(c.bags) or 0, Num(c.bank) or 0
        it.short = math.max(0, it.n - it.have)
        it.done = it.short == 0
        it.name = (db and db.items and db.items[e.id]) or ("아이템 #" .. e.id)
      else
        local r = db and db.recipes and db.recipes[e.id]
        it.done = Learned(key, e.id)
        it.name = (type(r) == "table" and r.name) or ("레시피 #" .. e.id)
      end
      if it.done then nDone = nDone + 1 end
      out[#out + 1] = it
    end
  end
  table.sort(out, function(a, b)
    if a.done ~= b.done then return not a.done end
    return (a.at or 0) < (b.at or 0)
  end)
  return out, nDone, #out
end

-- 쇼핑 목록 줄: 계획 부족 재료(plan이 있으면) + 구할 것 재료의 부족분
--   (0.32.0) scope = "step"/"next"/"goal"(없으면 goal): 계획 부족 재료를 그 범위로만 셉니다(Stock.CompareScope)
function W.Shopping(key, plan, scope)
  local need, order = {}, {}
  local function Put(id, name, n)
    if not id or (n or 0) <= 0 then return end
    if not need[id] then order[#order + 1] = id need[id] = { id = id, name = name, n = 0 } end
    if n > need[id].n then need[id].n = n end
  end
  local St = ns.Stock
  local cmp = plan and not plan.done and St and (St.CompareScope and St.CompareScope(plan, scope or "goal") or St.Compare(plan))
  for _, r in ipairs(cmp and cmp.rows or {}) do
    if (r.short or 0) > 0 then Put(r.id, r.name, r.short) end
  end
  for _, it in ipairs((W.Items(key))) do
    if it.kind == "item" and it.short and it.short > 0 then Put(it.id, it.name, it.short) end
  end
  local out = {}
  for _, id in ipairs(order) do out[#out + 1] = need[id] end
  return out
end
