-- 좌표 클릭 이동 (7단계)
--   새 길 안내를 만들지 않고 코어 Route.Go(owner "Crafting", priority "user")에 넘깁니다.
--   코어가 SPF(ShortestPathForever)가 있으면 SPF로(비행 경로 포함), 없으면 지도 핀으로 안내하고, 전투 중이면 전투 뒤로 미룹니다.
--   좌표가 확인된 곳(지도 번호와 0~100 좌표가 있는 곳)만 안내합니다. 위치 미확인에는 버튼을 만들지 않습니다.
--   다른 대륙이면 "대륙 이동 필요"를 알립니다(대륙은 C_Map.GetMapInfo의 parentMapID·mapType으로 찾고, 모르면 말하지 않음).
local _, ns = ...
if not ns.AC then return end
local Num, Str = ns.Num, ns.Str

local Go = {}
ns.Go = Go
Go.OWNER = "Crafting"

local function MapInfo(map)
  if not (C_Map and C_Map.GetMapInfo) then return nil end
  local ok, info = pcall(C_Map.GetMapInfo, map)
  if ok and type(info) == "table" then return info end
  return nil
end

-- 이 지도가 속한 대륙 지도 번호 (모르면 nil)
function Go.Continent(map)
  map = Num(map)
  local T = Enum and Enum.UIMapType
  if not (map and T and type(T.Continent) == "number") then return nil end
  for _ = 1, 10 do
    local info = MapInfo(map)
    if not info then return nil end
    local kind = Num(info.mapType)
    if kind == T.Continent then return map end
    if kind == T.World or kind == T.Cosmic then return nil end
    local parent = Num(info.parentMapID)
    if not parent or parent == 0 or parent == map then return nil end
    map = parent
  end
  return nil
end

local function PlayerMap()
  if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
  local ok, m = pcall(C_Map.GetBestMapForUnit, "player")
  if ok then return Num(m) end
  return nil
end

-- 지금 위치에서 이 지도까지: "here"(같은 지역) | "zone"(같은 대륙 다른 지역) | "continent"(다른 대륙) | nil(모름)
function Go.Travel(map)
  map = Num(map)
  local me = PlayerMap()
  if not (map and me) then return nil end
  if me == map then return "here" end
  local a, b = Go.Continent(me), Go.Continent(map)
  if not (a and b) then return nil end
  if a ~= b then return "continent" end
  return "zone"
end

Go.TRAVEL_KO = { here = "지금 지역", zone = "다른 지역", continent = "대륙 이동 필요" }

-- 획득처 줄(Sources.For, 좌표 0~100) → 코어 지점(0~1). 좌표가 없으면 nil
function Go.StopForSource(r)
  if type(r) ~= "table" then return nil end
  local map, x, y = Num(r.uiMap), Num(r.x), Num(r.y)
  if not (map and x and y) or x < 0 or x > 100 or y < 0 or y > 100 then return nil end
  return { map = map, x = x / 100, y = y / 100, title = Str(r.what) or Str(r.name), npc = Num(r.npc), place = Str(r.where) }
end

-- 상급자 기록(Trainer, 좌표 0~1) → 코어 지점. 위치를 못 읽은 상급자는 nil
function Go.StopForTrainer(t)
  if type(t) ~= "table" then return nil end
  local map, x, y = Num(t.map), Num(t.x), Num(t.y)
  if not (map and x and y) or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
  local name = Str(t.name) or "상급자"
  local place = string.format("%s %.1f, %.1f", Str(t.mapName) or ("지도 " .. map), x * 100, y * 100)
  return { map = map, x = x, y = y, title = "상급자 · " .. name, npc = Num(t.npc), place = place }
end

local WHY_KO = {
  no_route = "길 안내 기능을 쓸 수 없습니다(ShortestPathForever도 지도 핀도 안 됨)",
  bad_stop = "좌표가 올바르지 않습니다", no_stops = "좌표가 없습니다", busy = "다른 안내 중입니다",
  spf_busy = "ShortestPathForever가 다른 안내 중입니다",
}

-- 길 안내 시작. 결과: true, 방식("spf"|"pin"|"wait") 또는 false, 이유
function Go.To(stop)
  if type(stop) ~= "table" then return false, "no_stops" end
  local R = ns.Service("Route")
  if not (R and type(R.Go) == "function") then
    ns.Print("길 안내를 쓸 수 없습니다(아제로스 비서 코어의 길 안내가 없음).")
    return false, "no_route"
  end
  local ok, mode = R.Go(Go.OWNER, { { map = stop.map, x = stop.x, y = stop.y, title = stop.title, npc = stop.npc } },
    { priority = "user" })
  local what = (stop.title or "목적지") .. (stop.place and (" · " .. stop.place) or "")
  if not ok then
    ns.Print("길 안내를 시작하지 못했습니다: " .. (WHY_KO[mode] or tostring(mode)))
    return false, mode
  end
  local how = mode == "spf" and "ShortestPathForever로 안내" or mode == "pin" and "지도 핀으로 안내"
    or "전투가 끝나면 안내"
  local msg = "길 안내: " .. what .. " (" .. how .. ")"
  if Go.Travel(stop.map) == "continent" then msg = msg .. " · 다른 대륙입니다(대륙 이동 필요)" end
  ns.Print(msg)
  return true, mode
end
