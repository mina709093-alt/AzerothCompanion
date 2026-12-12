-- (0.5.0) BiS 자동 계산: [지금 할 일]·[장비]가 쓰는 "지금 구간"(pre)과 "공격대 전"(final) 순위를
--   접속 10초 뒤, 퀘스트 제출·레벨업·특성 변경 5초 뒤(이어지면 마지막 것 기준)에 조용히 계산해 둡니다(전리품 도우미 BiSStart).
--   * 전리품 도우미는 결과를 메모리에만 두고 퀘스트를 제출할 때마다 비우므로, 그때마다 다시 겁니다.
--   * 이미 결과가 있으면 BiSStart가 바로 "ready"를 돌려줘 계산하지 않습니다. 계산은 여러 프레임에 나눠 하고 전투 중에는 쉽니다.
--   * 채팅 출력은 없습니다. 전투 중이거나 모듈이 꺼져 있으면 예약을 남겨 두고 2초마다 다시 봅니다.
--   * 설정: AzerothCompanionAdvisorDB.autoBiS (false면 끔, 없으면 켬). /상황 자동계산 [켜기|끄기]
local _, ns = ...
if not ns.AC then return end

local A = {}
ns.Auto = A
A.TIERS = { "pre", "final" }
A.LOGIN_DELAY = 10
A.EVENT_DELAY = 5
A.RETRY = 2
A.due = nil          -- 이 시각(GetTime)이 지나면 계산을 겁니다
A.last = nil         -- 마지막 BiSStart 결과 { [갈래] = "ready"|"busy"|"NEED_SPEC"|... }

local drv = CreateFrame("Frame")
drv:Hide()

function A.On()
  return not (ns.db and ns.db.autoBiS == false)
end

-- 몇 초 뒤에 계산 (이어서 오면 마지막 것 기준으로 미룸)
function A.Schedule(delay)
  if not A.On() then return end
  A.due = GetTime() + (delay or A.EVENT_DELAY)
  drv:Show()
end

local function Clear()
  A.due = nil
  drv:Hide()
end

-- 지금 계산을 겁니다. 돌려줌: true(걸었음) / false, 이유
function A.Run()
  if not A.On() then return false, "off" end
  if not ns.enabled then return false, "disabled" end
  if not (ns.Gear and ns.Gear.Loot()) then return false, "noloot" end
  if InCombatLockdown and InCombatLockdown() then return false, "combat" end
  local out = {}
  for _, t in ipairs(A.TIERS) do out[t] = ns.Gear.Start(t) end
  A.last = out
  return true
end

-- 계산할 수 없는 이유(특성 없음 등)가 있으면 그 글, 아니면 nil
function A.Blocked(tier)
  local r = A.last and A.last[tier]
  if r and r ~= "ready" and r ~= "busy" and ns.Gear and ns.Gear.WHY_TEXT then return ns.Gear.WHY_TEXT[r] end
  return nil
end

drv:SetScript("OnUpdate", function()
  if not A.due then drv:Hide() return end
  if GetTime() < A.due then return end
  local ok, why = A.Run()
  if ok or (why ~= "combat" and why ~= "disabled") then
    Clear()
  else
    A.due = GetTime() + A.RETRY   -- 전투 중·모듈 꺼짐: 예약을 남겨 두고 조금 뒤 다시 봄
  end
end)

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
pcall(ev.RegisterEvent, ev, "QUEST_TURNED_IN")
pcall(ev.RegisterEvent, ev, "PLAYER_LEVEL_UP")
pcall(ev.RegisterEvent, ev, "PLAYER_SPECIALIZATION_CHANGED")
pcall(ev.RegisterEvent, ev, "ACTIVE_TALENT_GROUP_CHANGED")
ev:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then A.Schedule(A.LOGIN_DELAY) else A.Schedule(A.EVENT_DELAY) end
end)

-- /상황 자동계산 [켜기|끄기] (인자 없으면 바꿈)
function A.Command(arg)
  if not ns.db then return end
  local on
  if arg == "켜기" or arg == "on" then on = true
  elseif arg == "끄기" or arg == "off" then on = false
  else on = not A.On() end
  if on then ns.db.autoBiS = nil else ns.db.autoBiS = false end
  if on then A.Schedule(1) else Clear() end
  ns.Print("BiS 자동 계산: " .. (on and "켬 (접속·퀘스트 제출·레벨업 뒤 조용히 계산)" or "끔 ([장비]에서 [계산]을 누를 때만)"))
end
