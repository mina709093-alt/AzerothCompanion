-- 부족 재료 획득처 (6단계)
--   자료는 복사하지 않고 다른 상수팩 애드온의 읽기 전용 공개 함수를 실행 중에 읽습니다.
--     · ReagentSourceAPI.Sources(아이템) (ReagentSource 1.12.5~): 판매 NPC, 드랍 몬스터, 채집·낚시·퀘스트 보상
--     · LootAssistAPI.Sources(아이템) (LootAssist 0.10.0~): 던전 보스 드랍
--   두 애드온이 없으면 "획득처 미확인"만 보여 줍니다. 좌표는 그 애드온 자료의 좌표(0~100)를 그대로 씁니다.
--   결과 줄 = { kind = "vendor"|"drop"|"etc"|"boss", name, zone, uiMap, x, y, chance, method, what, where, label, short }
local _, ns = ...
if not ns.AC then return end
local Num, Str = ns.Num, ns.Str

local Src = {}
ns.Sources = Src
Src.MAX = 20 -- 한 재료에 보여 줄 최대 줄 수

local function API(name, minVersion)
  local a = rawget(_G, name)
  if type(a) ~= "table" or type(a.Sources) ~= "function" then return nil end
  if (Num(a.version) or 0) < minVersion then return nil end
  return a
end

-- 쓸 수 있는 자료: { rs = true/false, la = true/false }
function Src.Available()
  return { rs = API("ReagentSourceAPI", 1) ~= nil, la = API("LootAssistAPI", 1) ~= nil }
end

-- (0.27.0, 4단계) 재료 획득처(ReagentSource 1.21.0+) 화면 연결
--   Src.RSState() → "none"(없음·낮은 버전) | "off"(아제로스 비서에서 모듈 꺼 둠) | "on"
--   Src.RSOpen(아이템) → 획득처 전체 보기(F12와 같은 페이지), Src.RSGuide(아이템) → 가장 가까운 획득처 길 안내(ok, 이름|이유)
--   Src.RSKey() → 단축키 이름 또는 nil. 모든 호출은 함수가 있는지 확인하고 pcall
local function RSApi(fn)
  local a = API("ReagentSourceAPI", 1)
  if a and type(a[fn]) == "function" then return a end
  return nil
end
function Src.RSState()
  local a = RSApi("Open")
  if not a then return "none" end
  if type(a.Enabled) == "function" then
    local ok, on = pcall(a.Enabled)
    if ok and on == false then return "off" end
  end
  return "on"
end
function Src.RSOpen(itemID)
  local a = RSApi("Open")
  if not a then return false end
  local ok, r = pcall(a.Open, itemID)
  return ok and r == true
end
function Src.RSGuide(itemID)
  local a = RSApi("Guide")
  if not a then return false, "없음" end
  local ok, r, why = pcall(a.Guide, itemID)
  if not ok then return false, "오류" end
  return r == true, why
end
function Src.RSKey()
  local a = RSApi("KeyName")
  if not a then return nil end
  local ok, k = pcall(a.KeyName)
  return ok and Str(k) or nil
end

local KIND_ORDER = { vendor = 1, etc = 2, drop = 3, boss = 4 }
Src.KIND_KO = { vendor = "구매", drop = "드랍", etc = "기타", boss = "던전 보스" }

local function Row(kind, e)
  local x, y = Num(e.x), Num(e.y)
  if not (x and y and x >= 0 and x <= 100 and y >= 0 and y <= 100) then x, y = nil, nil end
  return {
    kind = kind, name = Str(e.name) or "이름 미확인", zone = Str(e.zone), uiMap = x and Num(e.uiMap) or nil,
    x = x, y = y, chance = Num(e.chance), method = Str(e.method), npc = Num(e.npc),
  }
end

-- 한 재료의 획득처: 구매 → 기타(채집·퀘스트 등) → 드랍(확률 높은 순, 같으면 원래 순서) → 던전 보스
function Src.For(itemID)
  itemID = Num(itemID)
  local out = {}
  if not itemID then return out end
  local rs = API("ReagentSourceAPI", 1)
  if rs then
    local ok, s = pcall(rs.Sources, itemID)
    if ok and type(s) == "table" then
      for _, e in ipairs(type(s.vendors) == "table" and s.vendors or {}) do out[#out + 1] = Row("vendor", e) end
      for _, e in ipairs(type(s.etc) == "table" and s.etc or {}) do out[#out + 1] = Row("etc", e) end
      for _, e in ipairs(type(s.drops) == "table" and s.drops or {}) do out[#out + 1] = Row("drop", e) end
    end
  end
  local la = API("LootAssistAPI", 1)
  if la then
    local ok, s = pcall(la.Sources, itemID)
    if ok and type(s) == "table" then
      for _, e in ipairs(s) do
        if type(e) == "table" then
          out[#out + 1] = { kind = "boss", name = Str(e.boss) or "보스", zone = Str(e.dungeon), chance = Num(e.chance) }
        end
      end
    end
  end
  for i, r in ipairs(out) do r.i = i end
  table.sort(out, function(a, b)
    local ka, kb = KIND_ORDER[a.kind], KIND_ORDER[b.kind]
    if ka ~= kb then return ka < kb end
    if a.kind == "drop" and (a.chance or 0) ~= (b.chance or 0) then return (a.chance or 0) > (b.chance or 0) end
    return a.i < b.i
  end)
  while #out > Src.MAX do table.remove(out) end
  for _, r in ipairs(out) do
    r.i = nil
    r.what, r.where, r.label, r.short = Src.What(r), Src.Where(r), Src.Text(r), Src.Short(r)
  end
  return out
end

local function Chance(r)
  if not r.chance then return "" end
  return " " .. ((r.chance % 1 == 0) and string.format("%d", r.chance) or string.format("%.1f", r.chance)) .. "%"
end

-- 무엇: "구매 · 엠룰 리크너선", "드랍 · 늑대 12%", "무두질 · 멧돼지"
function Src.What(r)
  local how = (r.kind == "etc" and r.method) or Src.KIND_KO[r.kind] or "?"
  return how .. " · " .. r.name .. Chance(r)
end

-- 어디: "아이언포지 59.8, 37.8", "붉은마루 산맥 · 위치 미확인", "위치 미확인"
function Src.Where(r)
  if r.x and r.y then return string.format("%s %.1f, %.1f", r.zone or "지역 미확인", r.x, r.y) end
  if r.zone and r.zone ~= r.name then return r.zone .. " · 위치 미확인" end
  return "위치 미확인"
end

-- 한 줄 글(채팅 등): "드랍 · 늑대 12% · 엘윈 숲 40.1, 60.2"
function Src.Text(r) return Src.What(r) .. " · " .. Src.Where(r) end

-- 좁은 줄용(좌표가 잘리지 않게 어디를 앞에): "엘윈 숲 40.1, 60.2 · 드랍 늑대 12%"
function Src.Short(r)
  local how = (r.kind == "etc" and r.method) or Src.KIND_KO[r.kind] or "?"
  return Src.Where(r) .. " · " .. how .. " " .. r.name .. Chance(r)
end

-- 가장 먼저 볼 획득처 한 줄 (없으면 이유)
function Src.Best(itemID)
  local list = Src.For(itemID)
  if list[1] then return list[1].short, #list end
  local av = Src.Available()
  if not av.rs and not av.la then return "획득처 미확인(ReagentSource가 없거나 낮은 버전)", 0 end
  return "획득처 미확인", 0
end
