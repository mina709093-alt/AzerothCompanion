-- (0.6.0) 늘 보이는 한 줄 자료 ns.Line (화면 코드 없음, 띠는 UI/Line.lua)
--   "다음: [제출] 퀘스트 · 다음 레벨 약 25분 · 노릴 템: 통곡의 동굴 · 지팡이"
--   · 다음 단계: 코어 서비스 Quest의 Steps(1) (퀘스트 길잡이)
--   · 다음 레벨: Quest의 XP() (길잡이 0.66.1). 속도를 모르면 이 칸은 빠짐
--   · 노릴 템: 지금 구간 BiS 다음 목표 중 던전 드롭이 먼저(던전 레벨 낮은 순), 없으면 퀘스트 보상 (Now.lua와 같은 계산)
--   서비스가 없거나 오류면 그 칸만 빠집니다. 모든 호출은 pcall. 저장하지 않습니다.
local _, ns = ...
if not ns.AC then return end

local L = {}
ns.Line = L

function L.On() return not (ns.db and ns.db.line == false) end

-- 초 → "약 25분" / "약 1시간 20분"
function L.Time(s)
  s = math.floor(tonumber(s) or 0)
  if s >= 3600 then return ("약 %d시간 %d분"):format(math.floor(s / 3600), math.floor(s % 3600 / 60)) end
  return ("약 %d분"):format(math.max(1, math.floor(s / 60)))
end

local function quest()
  local Q = ns.Service("Quest")
  if not (Q and type(Q.Steps) == "function") then return nil end
  local ok, s = pcall(Q.Steps, 1)
  s = ok and type(s) == "table" and s[1]
  if type(s) ~= "table" then return nil end
  local name = ns.Str(s.name) or "이름 모름"
  if type(s.quests) == "table" and #s.quests > 1 then name = name .. (" 외 %d개"):format(#s.quests - 1) end
  return ("다음: [%s] %s"):format(ns.Now and ns.Now.KIND[s.kind] or "이동", name)
end

local function xp()
  local Q = ns.Service("Quest")
  if not (Q and type(Q.XP) == "function") then return nil end
  local ok, r = pcall(Q.XP)
  if not ok or type(r) ~= "table" then return nil end
  local eta = ns.Num(r.eta)
  if not eta or eta < 0 then return nil end
  return "다음 레벨 " .. L.Time(eta)
end

local function item()
  local N, G = ns.Now, ns.Gear
  if not (N and G) then return nil end
  local pre, why = G.List("pre")
  for _, fn in ipairs({ N.Dungeons, N.GearQuests }) do
    local ok, out = pcall(fn, pre, why)
    local first = ok and type(out) == "table" and out.lines and out.lines[1]
    if first and first.short then return "노릴 템: " .. first.short, first.itemID end
  end
  return nil
end

-- 칸들: { quest = 글, xp = 글, item = 글, itemID } (모르는 칸은 nil)
function L.Parts()
  local o = {}
  local ok1, q = pcall(quest)
  if ok1 then o.quest = q end
  local ok2, x = pcall(xp)
  if ok2 then o.xp = x end
  local ok3, it, id = pcall(item)
  if ok3 then o.item, o.itemID = it, id end
  return o
end

-- 한 줄 글(칸 사이 " · "): 다음 할 일과 다음 레벨만. 노릴 템은 길어서 툴팁에만 보이고, 앞 둘을 모를 때만 띠에 씀(0.9.4). 아무것도 없으면 nil
function L.Text(parts)
  parts = parts or L.Parts()
  local t = {}
  for _, k in ipairs({ "quest", "xp" }) do
    if parts[k] then t[#t + 1] = parts[k] end
  end
  if #t == 0 then t[1] = parts.item end
  if #t == 0 then return nil end
  return table.concat(t, "  |cff8a9197·|r  ")
end

-- /상황 한줄 [켜기|끄기]
function L.Command(arg)
  if not ns.db then return end
  local on
  if arg == "켜기" or arg == "on" then on = true
  elseif arg == "끄기" or arg == "off" then on = false
  else on = not L.On() end
  if on then ns.db.line = nil else ns.db.line = false end
  if ns.LineUI then ns.Safe("한 줄", ns.LineUI.Refresh) end
  ns.Print("늘 보이는 한 줄: " .. (on and "켬 (끌어서 옮기고, 누르면 상황 비서 창)" or "끔"))
end
