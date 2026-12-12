-- 다음 배울 주문 (0.4.0, 화면 코드 없음)
--   직업 상급자 창을 열면 그 상급자가 가르치는 주문·필요 레벨·비용을 직업별로 기억합니다(계정 공통, 같은 직업 캐릭터가 함께 씀).
--   상급자 창 함수(GetTrainerService*)는 제작 비서가 게임에서 확인한 것(전문기술 상급자). 직업 상급자에서 각 칸의 뜻은
--   아직 게임 확인 전이라 처음 몇 항목의 원래 값(raw)을 같이 남깁니다.
--   전문기술 상급자(조건에 전문기술 이름이 있음)는 기록하지 않습니다(제작 비서 몫).
--   배웠는지: 이 캐릭터로 본 상태(used = 배움). 다른 캐릭터 기록만 있으면 "확인 불가"로 둡니다.
--   비용은 본 값입니다(평판 할인이 들어 있을 수 있음). 게임 창의 필터는 바꾸지 않습니다.
--   저장: db.spells[직업] = { list = { [키] = { name, sub, level, cost, icon } }, trainer, seenAt, n, raw = { 처음 5항목 } }
--         db.spellKnown["이름-서버"] = { [키] = true(배움) | false(아직) }
local _, ns = ...
if not ns.AC then return end

local SP = {}
ns.Spell = SP
SP.DELAY = 0.3
SP.RAW = 5
SP.AHEAD = 10 -- 앞으로 몇 레벨까지

local function DB()
  local db = ns.db or ns.InitDB()
  if type(db.spells) ~= "table" then db.spells = {} end
  if type(db.spellKnown) ~= "table" then db.spellKnown = {} end
  return db
end

local function G(name) return rawget(_G, name) end

-- 여러 값을 받고 비밀값은 nil로
local function Try(fn, ...)
  if type(fn) ~= "function" then return nil end
  local r = { pcall(fn, ...) }
  if not r[1] then return nil end
  table.remove(r, 1)
  for i = 1, 8 do if ns.IsSecret(r[i]) then r[i] = nil end end
  return r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8]
end

local function Key(name, sub)
  if sub and sub ~= "" then return name .. "|" .. sub end
  return name
end
SP.Key = Key

-- 원래 값 한 줄(진단용): 숫자·글·불 값만
local function Raw(...)
  local t = {}
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    local tv = type(v)
    if tv == "number" or tv == "string" or tv == "boolean" then t[i] = v end
  end
  return t
end

-- 상급자 창 읽기 → 기록, 배움 표 또는 nil, 이유
function SP.Read()
  local num = ns.Num(Try(G("GetNumTrainerServices")))
  if not num or num <= 0 then return nil, "no_services" end
  local list, known, raw, n = {}, {}, {}, 0
  for i = 1, num do
    local name, status, icon, a4, a5, a6 = Try(G("GetTrainerServiceInfo"), i)
    name = ns.Str(name)
    if name and name ~= "" then
      local prof = ns.Str((Try(G("GetTrainerServiceSkillReq"), i)))
      if prof and prof ~= "" then return nil, "profession" end
      local cost = ns.Num((Try(G("GetTrainerServiceCost"), i)))
      local level = ns.Num((Try(G("GetTrainerServiceLevelReq"), i))) or ns.Num(a4)
      -- 등급 글: 6번째(하위 분류 글) 먼저, 없으면 5번째
      local sub = ns.Str(a6)
      if not sub or sub == "" then sub = ns.Str(a5) end
      if sub == "" then sub = nil end
      local key = Key(name, sub)
      list[key] = { name = name, sub = sub, level = level, cost = cost, icon = ns.Num(icon) or ns.Str(icon) }
      status = ns.Str(status)
      if status == "used" then known[key] = true
      elseif status == "available" or status == "unavailable" then known[key] = false end
      if #raw < SP.RAW then
        raw[#raw + 1] = { info = Raw(name, status, icon, a4, a5, a6), cost = cost, level = level }
      end
      n = n + 1
    end
  end
  if n == 0 then return nil, "no_services" end
  return { list = list, raw = raw, n = n }, known
end

-- 읽은 것을 저장(같은 직업 기록에 더함). 성공하면 true
function SP.Save()
  local rec, known = SP.Read()
  if not rec then return false, known end
  local class = ns.Talent and ns.Talent.ClassToken() or nil
  if not class then return false, "no_class" end
  local db = DB()
  local c = db.spells[class]
  if type(c) ~= "table" then c = { list = {} } db.spells[class] = c end
  if type(c.list) ~= "table" then c.list = {} end
  for k, v in pairs(rec.list) do c.list[k] = v end
  c.raw, c.n = rec.raw, rec.n
  c.trainer = ns.Str(Try(G("UnitName"), "npc"))
  c.seenAt = time and time() or 0
  local key = ns.CharKey()
  local mine = db.spellKnown[key]
  if type(mine) ~= "table" then mine = {} db.spellKnown[key] = mine end
  for k, v in pairs(known) do mine[k] = v end
  if ns.UI and ns.UI.Queue then ns.UI.Queue() end
  return true
end

-- 보여 줄 것: { class, seen(기록 있음), trainer, seenAt, now = { 항목 }, nowCost, ahead = { { level, items, cost } },
--   unknown(배웠는지 모르는 수), noLevel(필요 레벨을 못 읽은 수), why }
--   항목 = { key, name, sub, level, cost, known(true/false/nil) }
function SP.Plan(level, class)
  level = level or ns.Num(UnitLevel and UnitLevel("player")) or 0
  class = class or (ns.Talent and ns.Talent.ClassToken())
  local o = { class = class, now = {}, nowCost = 0, ahead = {}, unknown = 0, noLevel = 0 }
  local db = DB()
  local c = class and db.spells[class]
  if type(c) ~= "table" or type(c.list) ~= "table" or not next(c.list) then
    o.why = "확인 불가(직업 상급자 창을 한 번 열면 기록됩니다)"
    return o
  end
  o.seen, o.trainer, o.seenAt = true, c.trainer, c.seenAt
  local mine = db.spellKnown[ns.CharKey()]
  mine = type(mine) == "table" and mine or {}
  local byLevel = {}
  for k, v in pairs(c.list) do
    if type(v) == "table" and v.name then
      local it = { key = k, name = v.name, sub = v.sub, level = v.level, cost = v.cost, known = mine[k] }
      local lv = it.level
      if it.known == true then -- luacheck: ignore 542
        -- 이미 배움: 어디에도 넣지 않음
      elseif not lv then
        o.noLevel = o.noLevel + 1 -- 필요 레벨을 못 읽음: 지금·앞으로 어디에도 넣지 않음
      elseif lv <= level then
        o.now[#o.now + 1] = it
        if it.known == nil then o.unknown = o.unknown + 1 else o.nowCost = o.nowCost + (it.cost or 0) end
      elseif lv <= level + SP.AHEAD then
        byLevel[lv] = byLevel[lv] or { level = lv, items = {}, cost = 0 }
        local b = byLevel[lv]
        b.items[#b.items + 1] = it
        b.cost = b.cost + (it.cost or 0)
      end
    end
  end
  local function byName(a, b)
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
    return a.key < b.key
  end
  table.sort(o.now, byName)
  for _, b in pairs(byLevel) do
    table.sort(b.items, byName)
    o.ahead[#o.ahead + 1] = b
  end
  table.sort(o.ahead, function(a, b) return a.level < b.level end)
  return o
end

-- 코퍼 → "1골 2실 3코"
function SP.Money(c)
  c = tonumber(c)
  if not c then return "?" end
  c = math.floor(c)
  local g, s, k = math.floor(c / 10000), math.floor(c % 10000 / 100), c % 100
  local t = {}
  if g > 0 then t[#t + 1] = g .. "골" end
  if s > 0 then t[#t + 1] = s .. "실" end
  if k > 0 or #t == 0 then t[#t + 1] = k .. "코" end
  return table.concat(t, " ")
end

function SP.Label(it)
  return it.sub and (it.name .. " (" .. it.sub .. ")") or it.name
end

-- 레벨 하나에 배울 주문: 개수, 비용 (Level.lua 계획 줄이 씀). 기록이 없으면 nil
function SP.At(plan, lv)
  for _, b in ipairs(plan and plan.ahead or {}) do
    if b.level == lv then return #b.items, b.cost end
  end
  return nil
end

-- 이벤트: 상급자 창이 열리면 잠시 뒤 기록
SP.open = false
local pending = false
local function SaveSoon()
  if pending then return end
  pending = true
  local T = rawget(_G, "C_Timer")
  local function run()
    pending = false
    if ns.enabled and SP.open then ns.Safe("주문 기록", SP.Save) end
  end
  if type(T) == "table" and type(T.After) == "function" then T.After(SP.DELAY, run) else run() end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "TRAINER_SHOW", "TRAINER_UPDATE", "TRAINER_CLOSED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e)
  if e == "TRAINER_SHOW" then SP.open = true SaveSoon()
  elseif e == "TRAINER_UPDATE" then if SP.open then SaveSoon() end
  else SP.open = false end
end)
