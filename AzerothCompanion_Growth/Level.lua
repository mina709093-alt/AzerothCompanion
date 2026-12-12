-- 레벨 구간 계획 (0.3.0, 화면 코드 없음)
--   · 지금 경험치·시간당 경험치·다음 레벨 예상: 코어 Quest 서비스 XP() (퀘스트 길잡이 0.66.1)
--   · 지난 레벨마다 걸린 시간·퀘스트 수·지역: Quest 서비스 Levels() (퀘스트 길잡이 0.66.2, /kqg 기록과 같은 기록)
--   · 앞으로 몇 레벨: 다음 레벨은 XP()의 예상, 그 뒤는 "최근 레벨 평균으로 어림"이라고 밝혀서 더합니다.
--     레벨마다 받을 특성 점수 1점(10레벨부터, 게임의 찍을 수 있는 점수 = 레벨 − 9 확인)에 추천 순서의 다음 칸을 붙입니다.
--   · 길잡이가 없으면 지금 경험치만 보여 주고 나머지는 "확인 불가"입니다. 직접 재지 않습니다(기록은 길잡이 하나만).
local _, ns = ...
if not ns.AC then return end

local LV = {}
ns.Level = LV

LV.AHEAD = 5        -- 앞으로 몇 레벨
LV.AVG_OF = 3       -- 평균을 낼 지난 레벨 수
LV.MIN_SECS = 120   -- 이보다 짧게 기록된 레벨은 평균에서 뺌(잠깐 접속 등)
LV.HISTORY = 30     -- 읽어 올 지난 기록 수
LV.TALENT_FROM = 10 -- 특성 점수를 받기 시작하는 레벨

-- 초 → "1시간 5분" / "12분" / "1분 미만"
function LV.Time(s)
  s = tonumber(s)
  if not s or s < 0 then return "?" end
  if s < 60 then return "1분 미만" end
  if s >= 3600 then return ("%d시간 %d분"):format(math.floor(s / 3600), math.floor(s % 3600 / 60)) end
  return ("%d분"):format(math.floor(s / 60))
end

local function Quest() return ns.Service("Quest") end

local function Call(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, r = pcall(fn, ...)
  if ok and type(r) == "table" then return r end
  return nil
end

local function MaxLevel()
  local f = rawget(_G, "GetMaxPlayerLevel")
  if type(f) ~= "function" then return nil end
  local ok, v = pcall(f)
  return ok and ns.Num(v) or nil
end

-- 지금 경험치(길잡이가 없을 때도 보이게 직접 읽음). 비밀값이면 nil
local function OwnXP()
  local xp = ns.Num(UnitXP and UnitXP("player"))
  local mx = ns.Num(UnitXPMax and UnitXPMax("player"))
  if not xp or not mx or mx <= 0 then return nil end
  return { xp = xp, max = mx, left = math.max(0, mx - xp) }
end

-- 다 지난 레벨(지금 레벨 아래) 중 최근 AVG_OF개, 충분히 기록된 것의 평균 초
function LV.Average(rows, cur)
  local sum, cnt = 0, 0
  for i = #rows, 1, -1 do
    local r = rows[i]
    if cnt >= LV.AVG_OF then break end
    if cur and r.level < cur and (r.secs or 0) >= LV.MIN_SECS then
      sum, cnt = sum + r.secs, cnt + 1
    end
  end
  if cnt == 0 then return nil, 0 end
  return sum / cnt, cnt
end

-- 추천 순서에서 아직 못 채운 칸들(한 점씩): { 이름 c/m, ... }
local function TalentQueue(res)
  local out = {}
  if not (res and ns.Record and ns.Record.Source) then return out end
  local src = ns.Record.Source(res.class)
  if not src then return out, nil end
  for _, e in ipairs(src.list) do
    local n = type(e) == "table" and res.nodes[e.id]
    local r = tonumber(e.r) or 1
    if n and n.cur < r then out[#out + 1] = { name = n.name or ("칸 " .. n.id), r = r, max = n.max } end
  end
  return out, src
end

-- 화면에 쓸 것 모두: { level, max, xp(XP() 복사본 또는 직접 읽은 지금 경험치), rate, eta, how,
--   rows(지난 기록), avg, avgN, plan = { { level, eta, guess, talents = { 글 } } }, now(지금 찍을 칸 글), src, why }
function LV.Read()
  local o = { level = ns.Num(UnitLevel and UnitLevel("player")) or 0, max = MaxLevel(), rows = {}, plan = {} }
  local Q = Quest()
  local x = Q and Call(Q.XP)
  local own = OwnXP()
  if x and x.max then
    o.xp = x
    o.rate, o.eta, o.how = ns.Num(x.rate), ns.Num(x.eta), x.how
  else
    o.xp = own
  end
  local L = Q and Call(Q.Levels, LV.HISTORY)
  if L and type(L.rows) == "table" then
    for _, r in ipairs(L.rows) do
      if type(r) == "table" and ns.Num(r.level) then o.rows[#o.rows + 1] = r end
    end
  end
  if not Q then
    o.why = "확인 불가(퀘스트 길잡이가 없거나 아직 연결 전이라 속도·기록을 모릅니다)"
  elseif not L then
    o.why = "확인 불가(퀘스트 길잡이 0.66.2 이상의 레벨 기록이 필요합니다)"
  end
  o.avg, o.avgN = LV.Average(o.rows, o.level)

  -- 앞으로 몇 레벨
  if o.max and o.level >= o.max then
    o.top = true
    return o
  end
  local res = ns.Talent and ns.Talent.Read()
  local queue, src = TalentQueue(res)
  o.src = src
  local qi = 1
  local function take()
    local q = queue[qi]
    if not q then return nil end
    qi = qi + 1
    return ("%s %d/%d"):format(q.name, q.r, q.max or q.r)
  end
  -- 지금 남은 점수만큼은 "지금"
  local now = {}
  for _ = 1, (res and res.remaining or 0) do
    local t = take()
    if not t then break end
    now[#now + 1] = t
  end
  o.now = now
  local acc = o.eta
  for k = 1, LV.AHEAD do
    local lv = o.level + k
    if o.max and lv > o.max then break end
    local p = { level = lv, talents = {} }
    if k == 1 then
      p.eta = o.eta
    elseif acc and o.avg then
      acc = acc + o.avg
      p.eta, p.guess = acc, true
    end
    if lv >= LV.TALENT_FROM and res then
      local t = take()
      p.talents[1] = t
      p.point = true
    end
    o.plan[#o.plan + 1] = p
  end
  -- (0.4.0) 레벨마다 배울 주문(직업 상급자 기록이 있을 때)
  local sp = ns.Spell and ns.Spell.Plan(o.level, res and res.class)
  if sp and sp.seen then
    for _, p in ipairs(o.plan) do p.spells, p.spellCost = ns.Spell.At(sp, p.level) end
  end
  -- (0.5.0) 레벨마다 얻을 수 있게 되는 장비(전리품 도우미 BiS 계산이 있을 때)
  local gp = ns.Gear and ns.Gear.Plan(o.level)
  if gp and gp.ready then
    for _, p in ipairs(o.plan) do p.gear = ns.Gear.At(gp, p.level) end
  end
  return o
end

-- 머리 두 줄(시험에서도 씀)
function LV.HeadText(o)
  o = o or LV.Read()
  local head = ("지금 %d레벨"):format(o.level)
  if o.xp and o.xp.max then
    head = head .. (" · 경험치 %d / %d (%d%%)"):format(o.xp.xp or 0, o.xp.max, math.floor((o.xp.xp or 0) / o.xp.max * 100))
  end
  local line
  if o.top then
    line = "최고 레벨입니다."
  elseif o.eta and o.rate then
    line = ("다음 레벨까지 약 %s (%s 시간당 %d)"):format(LV.Time(o.eta),
      o.how == "recent" and "최근 30분" or "이 레벨", math.floor(o.rate))
  elseif o.why then
    line = o.why
  else
    line = "속도는 2분 이상 기록되면 계산됩니다(퀘스트 길잡이 기록)."
  end
  return head, line
end

-- 앞으로 몇 레벨 줄 글
function LV.PlanText(p)
  local s = ("%d레벨"):format(p.level)
  if p.eta then
    s = s .. (p.guess and "  어림 %s 뒤" or "  약 %s 뒤"):format(LV.Time(p.eta))
  else
    s = s .. "  시간 확인 불가"
  end
  if p.spells then s = s .. (" · 주문 %d개 %s"):format(p.spells, ns.Spell.Money(p.spellCost)) end
  if p.gear then s = s .. (" · 장비 %d개"):format(p.gear) end
  if p.point then
    s = s .. " · 특성 1점" .. (p.talents[1] and (": " .. p.talents[1]) or "")
  end
  return s
end

-- 지난 기록 줄 글
function LV.RowText(r, cur)
  local secs = r.secs or 0
  local rate = (secs > LV.MIN_SECS and (r.xp or 0) > 0) and math.floor(r.xp / secs * 3600) or nil
  local s = ("%d레벨%s  %s · 퀘스트 %d개"):format(r.level, r.level == cur and "(지금)" or "", LV.Time(secs), r.quests or 0)
  if rate then s = s .. " · 시간당 " .. rate end
  if r.zone then s = s .. " · " .. r.zone end
  return s
end

-- 경험치가 바뀌면 [레벨] 탭이 열려 있을 때만 잠시 뒤 갱신
local pending = false
local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "PLAYER_XP_UPDATE")
ev:SetScript("OnEvent", function()
  if not ns.enabled or pending then return end
  if not (ns.UI and ns.UI.IsShown and ns.UI.IsShown() and ns.UI.View() == "level") then return end
  pending = true
  local T = rawget(_G, "C_Timer")
  local function go() pending = false ns.UI.Queue() end
  if type(T) == "table" and type(T.After) == "function" then T.After(2, function() ns.Safe("레벨 갱신", go) end) else go() end
end)
