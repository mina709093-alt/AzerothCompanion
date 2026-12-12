-- 특성 찍은 순서 기록과 추천 (화면 코드 없음)
--   특성이 바뀌는 이벤트가 오면 1초 뒤 지금 점수를 지난 점수와 비교해 오른 칸을 순서대로 붙입니다.
--   처음 기록할 때 이미 찍혀 있던 칸은 순서를 몰라서 old = true(줄 순서)로 둡니다.
--   찍은 점수가 줄면(초기화) 지금 순서를 예전 빌드로 옮기고 새로 시작합니다(예전 빌드는 3개까지).
--   추천: 같은 직업의 다른 캐릭터 기록(또는 내 예전 빌드) 중 가장 긴 순서를 따라, 아직 못 채운 첫 칸.
--   저장: db.order["이름-"] = { class, list = { { id, r(그때 점수), lv, n(이름), old } }, ranks = { [id] = 점수 }, spent, builds = { { class, list, spent, ended } } }
local ADDON, ns = ...
if not ns.AC then return end

local R = {}
ns.Record = R

R.MAX_BUILDS = 3
R.DELAY = 1

local function DB()
  local db = ns.db or ns.InitDB()
  if type(db.order) ~= "table" then db.order = {} end
  return db.order
end

local function Level()
  return ns.Num(UnitLevel and UnitLevel("player")) or 0
end

-- 지금 특성(res)과 저장된 기록을 비교해 기록을 고칩니다. 바뀌었으면 true
function R.Update(res, key)
  if type(res) ~= "table" then return false end
  key = key or ns.CharKey()
  local order = DB()
  local rec = order[key]
  if type(rec) ~= "table" then rec = {} order[key] = rec end
  rec.class = res.class or rec.class
  if type(rec.builds) ~= "table" then rec.builds = {} end
  local first = type(rec.ranks) ~= "table"
  if first then rec.ranks, rec.list, rec.spent = {}, {}, 0 end
  if type(rec.list) ~= "table" then rec.list = {} end

  -- 초기화: 찍은 점수가 줄었거나 어느 칸이 내려감
  local dropped = res.spent < (rec.spent or 0)
  if not dropped then
    for id, r in pairs(rec.ranks) do
      local n = res.nodes[id] -- 읽지 못한 칸(안 보임 등)은 초기화로 보지 않음
      if n and n.cur < r then dropped = true break end
    end
  end
  if dropped then
    if #rec.list > 0 then
      table.insert(rec.builds, 1, { class = rec.class, list = rec.list, spent = rec.spent, ended = time and time() or 0 })
      while #rec.builds > R.MAX_BUILDS do table.remove(rec.builds) end
    end
    rec.list, rec.ranks, rec.spent = {}, {}, 0
  end

  -- 오른 칸: 줄 → 칸 순으로 한 점씩 붙임
  local changed = dropped
  local lv = Level()
  for _, n in ipairs(res.list) do
    local had = rec.ranks[n.id] or 0
    if n.cur > had then
      for r = had + 1, n.cur do
        rec.list[#rec.list + 1] = { id = n.id, r = r, lv = lv, n = n.name, old = first or nil }
      end
      rec.ranks[n.id] = n.cur
      changed = true
    end
  end
  rec.spent = res.spent
  return changed
end

-- 추천 순서 고르기: 같은 직업 기록 중 가장 긴 것(다른 캐릭터의 지금 순서와 예전 빌드, 내 예전 빌드)
function R.Source(class, key)
  if not class then return nil end
  key = key or ns.CharKey()
  local best
  local function try(list, who, kind)
    if type(list) == "table" and #list > 0 and (not best or #list > #best.list) then
      best = { list = list, who = who, kind = kind }
    end
  end
  for k, rec in pairs(DB()) do
    if type(rec) == "table" then
      if k ~= key and rec.class == class then try(rec.list, k, "지금") end
      for _, b in ipairs(type(rec.builds) == "table" and rec.builds or {}) do
        if type(b) == "table" and (b.class or rec.class) == class then try(b.list, k, "예전") end
      end
    end
  end
  return best
end

-- 다음 추천 칸: { node, step, total, who, kind } 또는 nil, 이유
function R.Suggest(res, key)
  if type(res) ~= "table" then return nil, "특성 정보 없음" end
  local src = R.Source(res.class, key)
  if not src then return nil, "확인 불가(같은 직업으로 찍은 기록이 없습니다)" end
  for i, e in ipairs(src.list) do
    local n = type(e) == "table" and res.nodes[e.id]
    if n and n.cur < (tonumber(e.r) or 1) then
      return { node = n, step = i, total = #src.list, who = src.who, kind = src.kind }
    end
  end
  return nil, "기록한 순서를 다 따랐습니다", src
end

-- 이벤트: 특성이 바뀌거나 레벨이 오르면 잠시 뒤 비교
local pending = false
function R.Check()
  pending = false
  local res = ns.Talent and ns.Talent.Read()
  if not res then return false end
  local changed = R.Update(res)
  if ns.UI and ns.UI.Queue then ns.UI.Queue() end
  return changed
end

function R.Schedule(delay)
  if pending then return end
  pending = true
  local T = rawget(_G, "C_Timer")
  if type(T) == "table" and type(T.After) == "function" then
    T.After(delay or R.DELAY, function() ns.Safe("기록", R.Check) end)
  else
    ns.Safe("기록", R.Check)
  end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_LEVEL_UP", "TRAIT_CONFIG_UPDATED", "TRAIT_NODE_CHANGED",
  "TRAIT_TREE_CURRENCY_INFO_UPDATED" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, e)
  if not ns.enabled then return end
  R.Schedule(e == "PLAYER_LOGIN" and 5 or R.DELAY)
end)
