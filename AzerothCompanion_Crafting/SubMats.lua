-- (0.35.0) 하위 재료 계산 — 부족한 재료를 직접 만들 때 필요한 재료를 끝까지 풀어 셉니다(청동 주괴 → 구리·주석 주괴 → 광석).
--   [재료] 상세 카드에만 씁니다. 추천 계획·부족 종 수·부족분 값·쇼핑 목록은 바꾸지 않습니다.
--   SubMats.Build(아이템, 부족 수, { reserve = { [아이템] = 다른 데 쓸 수 } })
--     → { crafts, q, qKnown, recipe, rows = { { id, need, bags, bank, have, reserved, short, depth, via(위 재료), craft(직접 만듦) } } }
--       만드는 법을 모르면 nil
--   · 단계마다 가방·은행 수를 먼저 빼고 모자란 만큼만 아래로 내려갑니다. 같은 재료를 여러 곳에 쓰면 합쳐서 한 번만 뺍니다.
--   · 결과물 개수: 게임에서 본 기록(qmin) → SM.YIELD(공개 자료로 확인) → 1(qKnown = false)
--   · 재료 하나짜리 연금술(변환)은 서로 돌고 도는 관계라 뺍니다. 돌아오는 레시피는 만나면 거기서 멈춥니다.
local _, ns = ...
if not ns.AC then return end
local Num = ns.Num

local SM = {}
ns.SubMats = SM
SM.MAX_DEPTH = 4
-- 빌드 자료(CraftData)에는 결과물 개수가 없음. 1이 아닌 것만 적음
--   청동 주괴 2개: https://outof.games/realms/forever/item/2841-bronze-bar/ (2026-12-29)
SM.YIELD = { [2841] = 2 }
local ALCHEMY = 171

local function Learned(prof, id)
  local rr = ns.Char().recipes
  local s = type(rr) == "table" and rr[prof]
  return type(s) == "table" and type(s.learned) == "table" and s.learned[id] == true
end

-- 결과물 하나를 만드는 레시피 고르기(배운 것 먼저, 그다음 번호가 작은 것) → { id, prof, mats = { { id, n } }, q, qKnown }
function SM.Recipe(item)
  local best
  for _, id in ipairs(ns.OutRecipes and ns.OutRecipes(item) or {}) do
    local seen = ns.db and ns.db.recipes and ns.db.recipes[id]
    if type(seen) ~= "table" then seen = nil end
    local cd = ns.CraftData and ns.CraftData.recipes and ns.CraftData.recipes[id]
    local mats = {}
    if seen and type(seen.reagents) == "table" and #seen.reagents > 0 then
      for i, r in ipairs(seen.reagents) do mats[i] = { id = r[1], n = r[2] } end
    elseif cd and type(cd[3]) == "table" then
      for i = 1, #cd[3], 2 do mats[#mats + 1] = { id = cd[3][i], n = cd[3][i + 1] } end
    end
    local prof = seen and seen.prof or (cd and cd[1])
    local skill = cd and cd[1] or prof
    local ok = #mats > 0 and not (skill == ALCHEMY and #mats == 1)
    for _, m in ipairs(mats) do if m.id == item then ok = false end end
    if ok then
      local q = seen and Num(seen.qmin)
      if q and q < 1 then q = nil end
      q = q or SM.YIELD[item]
      local r = { id = id, prof = prof, mats = mats, q = q or 1, qKnown = q ~= nil, learned = Learned(prof, id) }
      if not best or (r.learned and not best.learned) then best = r end
    end
  end
  return best
end

function SM.Build(item, short, opts)
  item, short = Num(item), Num(short)
  if not item or not short or short <= 0 then return nil end
  local reserve = opts and opts.reserve or {}
  -- 위 재료가 늘 아래 재료보다 먼저 오는 순서(깊이 우선, 뒤에서부터 방문한 뒤 뒤집음 = 화면 순서이기도 함)
  local nodes, post, visiting = {}, {}, {}
  local function Visit(id, depth)
    local nd = nodes[id]
    if nd then return end
    nd = { id = id, need = 0, depth = depth }
    nodes[id] = nd
    visiting[id] = true
    local r = depth < SM.MAX_DEPTH and SM.Recipe(id) or nil
    if r then
      for _, m in ipairs(r.mats) do if visiting[m.id] then r = nil break end end
    end
    if r then
      nd.recipe = r
      for i = #r.mats, 1, -1 do Visit(r.mats[i].id, depth + 1) end
    end
    visiting[id] = nil
    post[#post + 1] = nd
  end
  Visit(item, 0)
  local root = nodes[item]
  if not root.recipe then return nil end
  root.need = short
  local out = { rows = {}, recipe = root.recipe.id, q = root.recipe.q, qKnown = root.recipe.qKnown }
  for i = #post, 1, -1 do
    local nd = post[i]
    if nd.need > 0 then
      local miss = nd.need
      if nd ~= root then
        local c = ns.Stock and ns.Stock.Count(nd.id) or { bags = 0, bank = 0 }
        local bags, bank = Num(c.bags) or 0, Num(c.bank) or 0
        local reserved = math.min(bags + bank, Num(reserve[nd.id]) or 0)
        local have = bags + bank - reserved
        miss = math.max(0, nd.need - have)
        out.rows[#out.rows + 1] = { id = nd.id, need = nd.need, bags = bags, bank = bank, have = have, reserved = reserved,
          short = miss, depth = nd.depth, via = nd.via, craft = nd.recipe ~= nil }
        if nd.recipe and miss > 0 and not nd.recipe.qKnown then out.guess = true end
      end
      if nd.recipe and miss > 0 then
        local crafts = math.ceil(miss / nd.recipe.q)
        if nd == root then out.crafts = crafts end
        for _, m in ipairs(nd.recipe.mats) do
          local ch = nodes[m.id]
          ch.need = ch.need + crafts * m.n
          ch.via = ch.via or nd.id
        end
      end
    end
  end
  if not out.qKnown then out.guess = true end
  return out
end

-- [재료] 범위에서 다른 재료로 이미 쓰기로 한 수(그 범위의 직접 재료). 다음 단계면 이번 단계가 쓰는 것도 뺌
function SM.Reserve(plan, scope, cmp)
  local out = {}
  for _, r in ipairs(cmp and cmp.rows or {}) do out[r.id] = (out[r.id] or 0) + (Num(r.need) or 0) end
  if scope == "next" and ns.Planner then
    local v = (ns.Planner.Steps(plan))[1]
    for _, m in ipairs(v and v.mats or {}) do out[m.id] = (out[m.id] or 0) + (Num(m.need) or 0) end
  end
  return out
end
