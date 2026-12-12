-- 채집 숙련 안내 (0.30.0, 숙련도 가이드 6단계-2: research/profession_mastery/PROFESSION_MASTERY_RESEARCH_REPORT.md 2.3)
--   약초채집·채광: GatherData.lua(GatherLite MIT)의 노드별 숙련 구간 { 주황, 노랑, 초록, 회색 }으로
--     지금 숙련도에서 캘 만한 노드·많이 나오는 지역과, 목표까지 노드를 바꿔 가는 순서(예상 채집 횟수)를 냅니다.
--   무두질: 짐승 레벨로 필요 숙련을 계산합니다(고전 공식, Forever 미확인).
--   오를 확률 [추정: CMaNGOS 고전 공식, Forever 미확인] 주황 100%, 노랑 75%, 초록 25%, 회색 0%.
--   저장하지 않습니다.
local _, ns = ...
if not ns.AC then return end
local Num = ns.Num

local G = {}
ns.Gather = G

G.KIND = { [182] = "herb", [186] = "ore", [393] = "skin" }
G.KIND_KO = { herb = "약초", ore = "광맥", skin = "짐승" }
G.CHANCE = { [0] = 1, [1] = 0.75, [2] = 0.25, [3] = 0 }
G.COLOR_KO = { [0] = "주황", [1] = "노랑", [2] = "초록", [3] = "회색" }
G.ZONES = 3 -- 지역 몇 곳까지 보여 줄지

-- 전문기술 키(또는 기록)의 채집 종류: "herb" | "ore" | "skin" | nil
function G.Kind(key)
  local prof = key ~= nil and ns.Char().profs[key]
  local line = type(prof) == "table" and Num(prof.skillLine) or Num(key)
  return line and G.KIND[line] or nil
end

-- 노드 숙련 구간(4칸). 최소값만 아는 노드는 +25/+50/+100으로 짐작하고 guess = true
function G.Levels(n)
  local lv = n.lv or {}
  if lv[4] then return lv, false end
  local r = Num(lv[1]) or 1
  return { r, r + 25, r + 50, r + 100 }, true
end

-- 숙련도 s에서 색(0 주황 ~ 3 회색). 아직 못 캐면 nil
function G.Color(lv, s)
  if not (lv and s) or s < lv[1] then return nil end
  if s >= lv[4] then return 3 elseif s >= lv[3] then return 2 elseif s >= lv[2] then return 1 end
  return 0
end

-- 지역 이름(uiMapID) — 게임에 물어봄. 모르면 "지역 #번호"
function G.ZoneName(id)
  local M = rawget(_G, "C_Map")
  if type(M) == "table" and type(M.GetMapInfo) == "function" then
    local ok, info = pcall(M.GetMapInfo, id)
    if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then return info.name end
  end
  return "지역 #" .. tostring(id)
end

function G.ZonesText(n, max)
  local out = {}
  for _, z in ipairs(n.zones or {}) do
    if #out >= (max or G.ZONES) then break end
    out[#out + 1] = ("%s(%d)"):format(G.ZoneName(z[1]), z[2])
  end
  return table.concat(out, ", ")
end

local function Nodes(kind)
  local D = ns.GatherData
  local out = {}
  for _, n in ipairs(D and D.nodes or {}) do if n.kind == kind then out[#out + 1] = n end end
  return out
end

-- 숙련도 s에서 캘 수 있는 노드 목록 → { { node, lv, guess, color, chance }, ... }
--   정렬: 오를 확률 높은 것 → 숙련 구간이 확실한 것 → 요구 숙련 높은 것(더 비싼 재료) → 이름
function G.Now(kind, s)
  s = Num(s) or 0
  local out = {}
  for _, n in ipairs(Nodes(kind)) do
    local lv, guess = G.Levels(n)
    local c = G.Color(lv, s)
    if c then out[#out + 1] = { node = n, lv = lv, guess = guess, color = c, chance = G.CHANCE[c] } end
  end
  table.sort(out, function(a, b)
    if a.chance ~= b.chance then return a.chance > b.chance end
    if a.guess ~= b.guess then return not a.guess end
    if a.lv[1] ~= b.lv[1] then return a.lv[1] > b.lv[1] end
    return a.node.key < b.node.key
  end)
  return out
end

-- 다음에 열리는 노드(지금보다 요구 숙련이 높은 것 중 가장 낮은 것, 확실한 것만)
function G.Next(kind, s)
  s = Num(s) or 0
  local best
  for _, n in ipairs(Nodes(kind)) do
    local lv, guess = G.Levels(n)
    if not guess and lv[1] > s and (not best or lv[1] < best.lv[1]) then best = { node = n, lv = lv } end
  end
  return best
end

-- 목표까지 순서: 점마다 확실한 노드 중 오를 확률이 가장 높은(같으면 요구 숙련 높은) 것
--   → { from, to, steps = { { node, from, to, gathers, color } }, gathers, gaps = { {from,to} } }
function G.Plan(kind, from, to)
  from, to = Num(from) or 0, Num(to) or 0
  local plan = { kind = kind, from = from, to = to, steps = {}, gathers = 0, gaps = {} }
  local full = {}
  for _, n in ipairs(Nodes(kind)) do
    local lv, guess = G.Levels(n)
    if not guess then full[#full + 1] = { node = n, lv = lv } end
  end
  local cur, gap
  for s = from, to - 1 do
    local best, bp
    for _, e in ipairs(full) do
      local c = G.Color(e.lv, s)
      local p = c and G.CHANCE[c] or 0
      if p > 0 and (not best or p > bp or (p == bp and e.lv[1] > best.lv[1])) then best, bp = e, p end
    end
    if not best then
      if gap and gap.to == s then gap.to = s + 1 else gap = { from = s, to = s + 1 } plan.gaps[#plan.gaps + 1] = gap end
      cur = nil
    else
      local g = 1 / bp
      if cur and cur.node == best.node and cur.to == s then
        cur.to, cur.exact = s + 1, cur.exact + g
      else
        cur = { node = best.node, lv = best.lv, from = s, to = s + 1, exact = g, color = G.Color(best.lv, s) }
        plan.steps[#plan.steps + 1] = cur
      end
    end
  end
  for _, st in ipairs(plan.steps) do
    st.gathers = math.ceil(st.exact - 1e-9)
    plan.gathers = plan.gathers + st.gathers
  end
  return plan
end

-- 무두질: 짐승 레벨 L에 필요한 숙련 [외부 자료: 고전 공식, Forever 미확인]
function G.SkinReq(L)
  L = Num(L) or 1
  if L <= 10 then return 1 end
  if L <= 20 then return (L - 10) * 10 end
  return L * 5
end

-- 무두질: 숙련 s에서 → 벗길 수 있는 가장 높은 레벨, 주황이 시작되는 레벨, 노랑이 시작되는 레벨(없으면 nil)
--   레벨이 높을수록 필요 숙련이 높아 색이 진합니다. 주황 = 필요 숙련 + 25 미만, 노랑 = + 50 미만.
function G.SkinRange(s)
  s = Num(s) or 0
  local maxL, orangeLo, yellowLo
  for L = 1, 63 do
    local r = G.SkinReq(L)
    if s >= r then
      maxL = L
      if not orangeLo and s < r + 25 then orangeLo = L end
      if not yellowLo and s < r + 50 then yellowLo = L end
    end
  end
  return maxL, orangeLo, yellowLo
end
