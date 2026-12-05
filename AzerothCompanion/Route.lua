-- 경로 서비스: AzerothCompanion.Route
--   여러 애드온이 길 안내를 서로 덮어쓰지 않게 한 곳에서 관리합니다.
--   Shortest Path Forever(SPF) 공개 API가 있으면 그 길찾기를, 없으면 게임 기본 지도 핀을 씁니다.
--   참고한 코드(복사해서 다듬음, 원본은 그대로): KQuestGuide.lua의 SPF 연동, ReagentSource Popup.lua의 안내 표시줄
-- 공개 함수
--   version = 1
--   Go(owner, stops, { priority = "user"|"auto", bar = false })  → true, "spf"|"pin"|"wait" 또는 false, 이유
--       stops = { { map, x, y, title?, npc?, radius? }, ... }  x, y는 0~1
--       user 안내는 다른 안내를 덮어씁니다. auto 안내는 다른 owner의 안내나 SPF의 다른 안내를 덮어쓰지 않습니다.
--       전투 중이면 모아 뒀다가 전투가 끝나면(PLAYER_REGEN_ENABLED) 보냅니다("wait").
--   Stop(owner) / Pause(owner) / Resume(owner)
--   Current()            → { owner, priority, mode, index, count, stop, stops, paused, waiting, dist } 복사본 또는 nil
--   Ended(owner)         → 이유, 시각 ("arrived" 도착, "stopped" Stop, "button" 종료 버튼, "replaced" 다른 안내가 덮음,
--                           "taken" 다른 애드온·사용자가 가져감, "failed" 보내지 못함)
--   OrderStops(stops, from) → 순서를 고친 복사본, 전체 거리(야드), 원래 번호 목록
-- 알림: ROUTE_CHANGED(Current() 또는 끝났을 때 { owner, ended = 이유 })
local _, ns = ...
local AC = ns.AC
local Copy, IsSecret, Safe = ns.Copy, ns.IsSecret, ns.Safe

local R = { version = 1 }
AC.Route = R

local SPF_OWNER = "AzerothCompanion"
local MAX_STOPS = 64        -- SPF가 받는 최대 지점 수
local ARRIVE = 5            -- 도착 판정 거리 (야드, 지점의 radius가 없을 때)
local ZONE_WINDOW = 40      -- 지역 이동(로딩) 직후 이 시간(초) 안에 안내가 사라지면 다시 겁니다
local FAR = 1000000         -- 다른 대륙·위치를 모를 때의 거리
local MAP_YARDS = 1000      -- 세계 좌표를 못 얻을 때 지도 한 장을 대략 이 야드로 봄
R.ARRIVE, R.FAR, R.SPF_OWNER = ARRIVE, FAR, SPF_OWNER

local cur                   -- 안내 중인 상태
local ended = {}            -- [owner] = { reason, at }
local zoneChangeAt = -1000

local function Now() return GetTime and GetTime() or 0 end
local function InCombat() return InCombatLockdown and InCombatLockdown() and true or false end
local function JustChangedZone() return Now() - zoneChangeAt < ZONE_WINDOW end

-- SPF ---------------------------------------------------------------------------

local function SPFApi()
  local s = rawget(_G, "ShortestPathForever")
  return type(s) == "table" and type(s.API) == "table" and s.API or nil
end

local function SPFIndex()
  local api = SPFApi()
  if not (api and api.CurrentStop) then return nil end
  local ok, v = pcall(api.CurrentStop, SPF_OWNER)
  if ok and type(v) == "number" then return v end
  return nil
end

-- 다른 애드온이나 사용자가 SPF로 안내 중인지
local function SPFBusy()
  local api = SPFApi()
  if not (api and api.Active) then return false end
  local ok, on = pcall(api.Active)
  return ok and on == true and SPFIndex() == nil
end

local function SPFCancel()
  local api = SPFApi()
  if api and api.Cancel and SPFIndex() then pcall(api.Cancel, SPF_OWNER) end
end

-- 기본 지도 핀 ------------------------------------------------------------------

-- 다른 애드온이나 사용자의 핀은 절대 지우지 않습니다. 비서가 찍은 핀(myPin)이 아직 그대로일 때만 지웁니다.
-- 이 파일의 핀 함수는 누군가 Go를 불렀을 때만 쓰입니다(로드·이벤트만으로는 핀·슈퍼트래킹을 건드리지 않음).
local myPin -- { map, x, y } 비서가 마지막으로 찍은 핀

-- 지금 지도 핀: nil(없음), true(비서 것), false(다른 것), "unknown"(읽을 수 없음)
local function PinState()
  if not myPin then return nil end
  if not (C_Map and C_Map.GetUserWaypoint) then return "unknown" end
  local ok, wp = pcall(C_Map.GetUserWaypoint)
  if not ok then return "unknown" end
  if not wp then return nil end
  local okc, same = pcall(function()
    local pos = wp.position
    local x, y = wp.x, wp.y
    if type(pos) == "table" then
      x, y = pos.x, pos.y
      if pos.GetXY then x, y = pos:GetXY() end
    end
    if IsSecret(wp.uiMapID) or IsSecret(x) or IsSecret(y) then return "unknown" end
    return wp.uiMapID == myPin.map and type(x) == "number" and type(y) == "number"
      and math.abs(x - myPin.x) < 0.0005 and math.abs(y - myPin.y) < 0.0005
  end)
  if not okc then return "unknown" end
  return same
end

local function SetPin(stop)
  if not (stop and C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then return false end
  local ok = pcall(function()
    if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(stop.map) then error("map") end
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(stop.map, stop.x, stop.y))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
      C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    end
  end)
  if ok then myPin = { map = stop.map, x = stop.x, y = stop.y } end
  return ok
end

local function ClearPin()
  local st = PinState()
  if st == true then -- 읽을 수 없으면("unknown") 남의 핀일 수 있어서 지우지 않음
    if C_Map and C_Map.ClearUserWaypoint then pcall(C_Map.ClearUserWaypoint) end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, false) end
  end
  myPin = nil
end

-- 위치와 거리 -------------------------------------------------------------------

-- 지도 좌표(0~1) → 세계 좌표 (인스턴스 번호, x, y). 못 얻으면 nil
local function WorldOf(map, x, y)
  if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
  local ok, inst, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
  if not (ok and inst and pos) or IsSecret(inst) then return nil end
  local wx, wy = pos.x, pos.y
  if pos.GetXY then wx, wy = pos:GetXY() end
  if type(wx) ~= "number" or type(wy) ~= "number" or IsSecret(wx) or IsSecret(wy) then return nil end
  return inst, wx, wy
end

local function PlayerPlace()
  if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
  local okm, m = pcall(C_Map.GetBestMapForUnit, "player")
  if not okm or type(m) ~= "number" or IsSecret(m) then return nil end
  local ok, pos = pcall(C_Map.GetPlayerMapPosition, m, "player")
  if not (ok and pos) then return nil end
  local px, py = pos.x, pos.y
  if pos.GetXY then px, py = pos:GetXY() end
  if type(px) ~= "number" or type(py) ~= "number" or IsSecret(px) or IsSecret(py) then return nil end
  return { map = m, x = px, y = py }
end

-- 거리 계산용 위치 { inst, wx, wy, map, x, y }
local function Pos(p)
  if not p then return nil end
  local inst, wx, wy = WorldOf(p.map, p.x, p.y)
  return { inst = inst, wx = wx, wy = wy, map = p.map, x = p.x, y = p.y }
end

-- 두 위치의 직선 거리(야드). 다른 대륙이면 FAR
local function PosDist(a, b)
  if not (a and b) then return FAR end
  if a.inst and b.inst then
    if a.inst ~= b.inst then return FAR end
    return math.sqrt((a.wx - b.wx) ^ 2 + (a.wy - b.wy) ^ 2)
  end
  if a.map == b.map then
    return math.sqrt(((a.x - b.x) * MAP_YARDS) ^ 2 + ((a.y - b.y) * MAP_YARDS) ^ 2)
  end
  return FAR
end
R.Distance = function(a, b) return PosDist(Pos(a), Pos(b)) end

-- 지점 검사 ---------------------------------------------------------------------

local function Num(v)
  if IsSecret(v) then return nil end
  return tonumber(v)
end

local function CleanStop(s)
  if type(s) ~= "table" then return nil end
  local map, x, y = Num(s.map), Num(s.x), Num(s.y)
  if not (map and x and y) or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
  local o = { map = map, x = x, y = y }
  if type(s.title) == "string" and not IsSecret(s.title) then o.title = s.title end
  local npc, radius = Num(s.npc), Num(s.radius)
  if npc then o.npc = npc end
  if radius and radius > 0 then o.radius = radius end
  return o
end

local function CleanStops(stops)
  if type(stops) ~= "table" or #stops == 0 then return nil, "no_stops" end
  if #stops > MAX_STOPS then return nil, "too_many" end
  local out = {}
  for i, s in ipairs(stops) do
    local c = CleanStop(s)
    if not c then return nil, "bad_stop" end
    out[i] = c
  end
  return out
end

-- 상태 --------------------------------------------------------------------------

local function State(c)
  if not c then return nil end
  return {
    owner = c.owner, priority = c.priority, mode = c.mode, index = c.index, count = #c.stops,
    stop = Copy(c.stops[c.index]), stops = Copy(c.stops), paused = c.paused and true or false,
    waiting = c.mode == "wait", dist = c.dist,
  }
end

function R.Current() return State(cur) end

function R.Ended(owner)
  local e = ended[owner]
  if e then return e.reason, e.at end
  return nil
end

local UpdateBar -- 아래에서 만듦

local function Changed(info)
  if UpdateBar then Safe("안내 표시줄", UpdateBar) end
  AC.Publish("ROUTE_CHANGED", State(cur) or info)
end

-- 실제로 안내 걸기: SPF → 기본 핀. 전투 중이면 "wait"로 두고 전투가 끝난 뒤 다시 부릅니다.
local function Submit(c)
  if InCombat() then
    c.mode = "wait"
    return "wait"
  end
  if c.priority == "auto" and SPFBusy() then return nil, "spf_busy" end
  local api = SPFApi()
  if api and api.NavigateRoute then
    local list = {}
    for i = c.index, #c.stops do
      local s = c.stops[i]
      list[#list + 1] = { map = s.map, x = s.x, y = s.y, title = s.title, npc = s.npc, radius = s.radius }
    end
    local ok, res = pcall(api.NavigateRoute, SPF_OWNER, list)
    if ok and res == true then
      c.mode, c.base, c.started = "spf", c.index - 1, Now()
      ClearPin()
      return "spf"
    end
  end
  if SetPin(c.stops[c.index]) then
    if SPFIndex() then SPFCancel() end -- 예전에 SPF로 건 비서 안내가 남아 있으면 끔
    c.mode, c.started = "pin", Now()
    return "pin"
  end
  return nil, "no_route"
end

local function ApplyPause(c)
  if c.mode == "spf" then
    if InCombat() then c.pausePending = true return end -- SPF는 전투 중 호출을 거절함
    c.pausePending = nil
    local api = SPFApi()
    local fn = api and (c.paused and api.Pause or api.Resume)
    if fn then pcall(fn, SPF_OWNER) end
  elseif c.mode == "pin" then
    if c.paused then ClearPin() else SetPin(c.stops[c.index]) end
  end
end

local function Finish(reason, skipClear)
  local c = cur
  if not c then return end
  cur = nil
  if not skipClear then
    if c.mode == "spf" then SPFCancel() elseif c.mode == "pin" then ClearPin() end
  else
    myPin = nil -- 가져간 쪽의 핀·경로는 건드리지 않음
  end
  ended[c.owner] = { reason = reason, at = Now() }
  Changed({ owner = c.owner, ended = reason })
end

-- 공개 함수 ---------------------------------------------------------------------

function R.Go(owner, stops, opts)
  if type(owner) ~= "string" or owner == "" then return false, "owner" end
  local list, why = CleanStops(stops)
  if not list then return false, why end
  opts = type(opts) == "table" and opts or {}
  local pri = opts.priority == "auto" and "auto" or "user"
  if pri == "auto" then
    if cur and cur.owner ~= owner then return false, "busy" end
    if SPFBusy() then return false, "spf_busy" end
  end
  local old = cur
  local c = { owner = owner, stops = list, index = 1, priority = pri, bar = opts.bar ~= false, started = Now() }
  local mode, err = Submit(c)
  if not mode then return false, err end
  if old then
    if old.owner ~= owner then ended[old.owner] = { reason = "replaced", at = Now() } end
    if old.mode == "pin" and mode == "spf" then ClearPin() end
  end
  ended[owner] = nil
  cur = c
  Changed()
  return true, mode
end

function R.Stop(owner, reason)
  if not cur or cur.owner ~= owner then return false end
  Finish(reason or "stopped")
  return true
end

function R.Pause(owner)
  if not cur or cur.owner ~= owner then return false end
  if not cur.paused then
    cur.paused = true
    ApplyPause(cur)
    Changed()
  end
  return true
end

function R.Resume(owner)
  if not cur or cur.owner ~= owner then return false end
  if cur.paused then
    cur.paused = false
    cur.started = Now()
    ApplyPause(cur)
    Changed()
  end
  return true
end

-- 순서 고치기 (KQuestGuide Planner.lua 방식을 단순하게: 가까운 곳부터 → 2-opt → Or-opt) ---------

local MAX_PASS = 8
local EPS = 0.01

local function Improve(order, D)
  local n = #order
  if n < 3 then return order end
  for _ = 1, MAX_PASS do
    local improved = false
    -- 구간 뒤집기 (2-opt): order[i..j]를 뒤집음
    for i = 1, n - 1 do
      for j = i + 1, n do
        local p = (i > 1) and order[i - 1] or 0
        local q = order[j + 1]
        local before = D(p, order[i]) + (q and D(order[j], q) or 0)
        local after = D(p, order[j]) + (q and D(order[i], q) or 0)
        if after - before < -EPS then
          local cand = {}
          for k = 1, n do cand[k] = order[k] end
          for k = 0, j - i do cand[i + k] = order[j - k] end
          order = cand
          improved = true
        end
      end
    end
    -- 지점 옮기기 (Or-opt): 연속 L개를 떼어 가장 좋은 자리(뒤집어 넣기 포함)로
    for L = 1, 3 do
      for i = 1, n - L + 1 do
        local seg, rest = {}, {}
        for k = 1, n do
          if k >= i and k < i + L then seg[#seg + 1] = order[k] else rest[#rest + 1] = order[k] end
        end
        local p = (i > 1) and order[i - 1] or 0
        local q = order[i + L]
        local gain = D(p, seg[1]) + (q and D(seg[L], q) or 0) - (q and D(p, q) or 0)
        local best
        for r = 0, 1 do
          local s1, sL = seg[1], seg[L]
          if r == 1 then s1, sL = seg[L], seg[1] end
          for j = 1, #rest + 1 do
            if j ~= i then
              local u = (j > 1) and rest[j - 1] or 0
              local v = rest[j]
              local delta = D(u, s1) + (v and D(sL, v) or 0) - (v and D(u, v) or 0) - gain
              if delta < -EPS and (not best or delta < best[1]) then best = { delta, j, r == 1 } end
            end
          end
        end
        if best then
          local j, rev = best[2], best[3]
          local cand = {}
          for k = 1, j - 1 do cand[#cand + 1] = rest[k] end
          if rev then
            for k = L, 1, -1 do cand[#cand + 1] = seg[k] end
          else
            for k = 1, L do cand[#cand + 1] = seg[k] end
          end
          for k = j, #rest do cand[#cand + 1] = rest[k] end
          order = cand
          improved = true
        end
      end
    end
    if not improved then break end
  end
  return order
end

-- stops의 순서를 고친 복사본, 전체 거리(야드), 원래 번호 목록. from이 없으면 내 위치에서 출발합니다.
-- 내 위치도 모르면 출발점 없이(어디서 시작해도 되는 길) 계산합니다.
function R.OrderStops(stops, from)
  local list = CleanStops(stops)
  if not list then return {}, 0, {} end
  if from ~= nil then from = CleanStop(from) else from = PlayerPlace() end
  local P = {}
  for i, s in ipairs(list) do P[i] = Pos(s) end
  P[0] = from and Pos(from)
  local memo = {}
  local function D(a, b)
    if a == 0 and not from then return 0 end
    local k = a * 1000 + b
    local v = memo[k]
    if not v then
      v = PosDist(P[a], P[b])
      memo[k] = v
    end
    return v
  end
  -- 가까운 곳부터
  local order, placed, at = {}, {}, 0
  for _ = 1, #list do
    local best, bc
    for i = 1, #list do
      if not placed[i] then
        local c = D(at, i)
        if not bc or c < bc then best, bc = i, c end
      end
    end
    placed[best] = true
    order[#order + 1] = best
    at = best
  end
  order = Improve(order, D)
  local out, cost, prev = {}, 0, 0
  for k, i in ipairs(order) do
    out[k] = list[i]
    cost = cost + D(prev, i)
    prev = i
  end
  return out, cost, order
end

-- 지켜보기: 도착, 다음 지점, 다른 안내가 가져감, 지역 이동 뒤 다시 걸기 ---------------------------

local function Tick()
  local c = cur
  if not c or c.mode == "wait" then return end
  local t = Now()
  local stop = c.stops[c.index]
  local here = PlayerPlace()
  c.dist = here and PosDist(Pos(here), Pos(stop)) or nil
  if c.dist and c.dist >= FAR then c.dist = nil end
  if c.mode == "spf" then
    local idx = SPFIndex()
    if idx then
      c.retryAt = nil
      if c.base + idx ~= c.index then
        c.index = c.base + idx
        Changed()
      end
      return -- 도착 판정은 SPF가 합니다
    end
    if t - c.started <= 2 then return end
    local api = SPFApi()
    local why
    if api and api.Ended then
      local ok, r = pcall(api.Ended, SPF_OWNER)
      if ok then why = r end
    end
    local last = c.index == #c.stops
    if why == "replaced" then
      Finish("taken", true)          -- 다른 애드온·사용자가 새 길찾기를 시작함
    elseif why == "arrived" or (last and c.dist and c.dist < 30) then
      Finish("arrived", true)
    elseif JustChangedZone() then
      if t >= (c.retryAt or 0) then  -- 지역 이동 중 경로가 지워짐 → 2초 간격으로 다시 겁니다
        c.retryAt = t + 2
        Submit(c)
      end
    else
      Finish("taken", true)          -- SPF 쪽에서 직접 취소함
    end
    return
  end
  -- 기본 핀
  if c.paused then return end
  if t - c.started > 2 then
    local st = PinState()
    if st == false then
      Finish("taken", true)          -- 사용자나 다른 애드온이 다른 핀을 찍음 (그 핀은 그대로 둠)
      return
    elseif st == nil then
      if JustChangedZone() then
        if t >= (c.retryAt or 0) then
          c.retryAt = t + 2
          SetPin(stop)
        end
      else
        Finish("taken", true)        -- 사용자가 지도에서 핀을 지움
        return
      end
    end
  end
  if c.dist and c.dist < (stop.radius or ARRIVE) then
    if c.index < #c.stops then
      c.index = c.index + 1
      c.started = t
      SetPin(c.stops[c.index])
      Changed()
    else
      Finish("arrived")
    end
  elseif UpdateBar then
    Safe("안내 표시줄", UpdateBar)
  end
end
R._Tick = Tick -- 시험용

local watch = CreateFrame("Frame")
local acc = 0
watch:SetScript("OnUpdate", function(_, elapsed)
  if not cur then return end        -- 안내 중이 아니면 아무것도 하지 않음
  acc = acc + (type(elapsed) == "number" and elapsed or 0)
  if acc < 0.25 then return end
  acc = 0
  Safe("경로 확인", Tick)
end)
watch:RegisterEvent("PLAYER_ENTERING_WORLD")
watch:RegisterEvent("ZONE_CHANGED_NEW_AREA")
watch:RegisterEvent("PLAYER_REGEN_ENABLED")
local function OnEvent(event)
  if event == "PLAYER_REGEN_ENABLED" then
    local c = cur
    if not c then return end
    Safe("전투 뒤 안내", function()
      if c.mode == "wait" then
        local mode, err = Submit(c)
        if not mode then
          Finish(err == "spf_busy" and "taken" or "failed", true)
          return
        end
        if c.paused then ApplyPause(c) end
        Changed()
      elseif c.pausePending then
        ApplyPause(c)
      end
    end)
  else
    zoneChangeAt = Now()            -- 시각만 적음 (안내 중이 아니면 아무것도 바꾸지 않음)
  end
end
watch:SetScript("OnEvent", function(_, event) Safe("경로 이벤트", OnEvent, event) end)

-- 안내 표시줄 (KQG Skin 모양) ----------------------------------------------------

local bar
local MODE_KO = { spf = "길찾기", pin = "지도 핀", wait = "전투 뒤 시작" }

local function BuildBar()
  local S = ns.Skin
  local f = CreateFrame("Frame", nil, UIParent)
  f:SetSize(320, 46)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    if ns.db then ns.db.routeBarPos = { p, rp, x, y } end
  end)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  S.Solid(bg, S.BG, 0.92)
  S.TopLine(f)
  f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.text:SetPoint("TOPLEFT", 8, -8)
  f.text:SetPoint("TOPRIGHT", -8, -8)
  f.text:SetJustifyH("LEFT")
  f.text:SetWordWrap(false) -- (0.1.2) 긴 제목이 둘째 줄로 넘어가 거리 줄과 겹치지 않게 한 줄로("…")
  if f.text.SetMaxLines then f.text:SetMaxLines(1) end
  S.SetFont(f.text, true, 12, "")
  f.text:SetTextColor(S.INK.text[1], S.INK.text[2], S.INK.text[3])
  local stop = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  stop:SetSize(72, 18)
  stop:SetPoint("BOTTOMRIGHT", -6, 5)
  f.dist = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  f.dist:SetPoint("BOTTOMLEFT", 8, 7)
  f.dist:SetPoint("RIGHT", stop, "LEFT", -6, 0) -- (0.1.2) 버튼 밑으로 들어가지 않게
  f.dist:SetJustifyH("LEFT")
  f.dist:SetWordWrap(false)
  S.SetFont(f.dist, false, 11, "")
  f.dist:SetTextColor(S.INK.label[1], S.INK.label[2], S.INK.label[3])
  stop:SetText("안내 종료")
  S.FlatButton(stop)
  stop:SetScript("OnClick", function()
    Safe("안내 종료 버튼", function() if cur then R.Stop(cur.owner, "button") end end)
  end)
  local p = ns.db and ns.db.routeBarPos
  f:ClearAllPoints()
  if type(p) == "table" and p[1] then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("TOP", UIParent, "TOP", 0, -96) end
  f:Hide()
  return f
end

UpdateBar = function()
  if not (cur and cur.bar) then
    if bar then bar:Hide() end
    return
  end
  bar = bar or BuildBar()
  local s = cur.stops[cur.index]
  local title = s.title or "목적지"
  -- (0.1.2) 방식(길찾기·지도 핀)은 아래 줄 앞에 둡니다. 제목이 길어 "…"로 줄어도 방식은 보이게
  bar.text:SetText(string.format("%s (%d/%d)", title, cur.index, #cur.stops))
  local mode = MODE_KO[cur.mode] or tostring(cur.mode)
  if cur.paused then
    bar.dist:SetText(mode .. " · 잠시 멈춤")
  elseif cur.mode == "wait" then
    bar.dist:SetText("전투가 끝나면 안내를 시작합니다")
  elseif cur.dist then
    bar.dist:SetText(string.format("%s · 남은 거리 약 %d야드", mode, math.floor(cur.dist + 0.5)))
  else
    bar.dist:SetText(mode .. " · 다른 지역, 경로를 따라 이동하세요")
  end
  bar:Show()
end

-- /비서 상태 줄
ns.status[#ns.status + 1] = { order = 30, fn = function()
  local spf = SPFApi() and "SPF 있음" or "SPF 없음(지도 핀 사용)"
  if not cur then return { "경로: 안내 없음 · " .. spf } end
  local s = cur.stops[cur.index]
  return { string.format("경로: %s · %s · 지점 %d/%d%s%s · %s", cur.owner, MODE_KO[cur.mode] or cur.mode, cur.index, #cur.stops,
    cur.paused and " · 멈춤" or "", s.title and (" · " .. s.title) or "", spf) }
end }

AC.Provide("Route", R)
