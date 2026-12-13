-- (0.33.0) [추천] 카드의 [N회 만들기]
--   사용자가 단추를 눌렀을 때만 만듭니다. 저절로 시작하거나 다음 단계로 넘어가지 않습니다.
--   · 그 전문기술 창이 열려 있으면 누른 그 자리에서 C_TradeSkillUI.CraftRecipe(레시피, 횟수)를 부릅니다.
--   · 닫혀 있으면 C_TradeSkillUI.OpenTradeSkill(전문기술)로 창을 열고, 창 자료가 준비되면 이어서 만듭니다.
--     창이 늦게 준비되면 클릭 밖에서 부르게 되는데, 게임이 이것을 막는지는 확인하지 못했습니다.
--     막히면 "한 번 더 눌러 주세요"로 바꾸고, 그 게임 빌드에서는 이어서 만들기를 다시 시도하지 않습니다(db.makeNoAuto = 빌드).
--   · (0.33.2) 한 번 눌러 이어지게: 마우스를 누를 때 창을 열고(Mk.Down), 뗄 때 만듭니다(Mk.Press). 둘 다 사용자의 마우스 동작입니다.
--     뗄 때까지 창이 준비되지 않으면 위처럼 이어서 해 보고, 안 되면 한 번 더 누르라고 합니다. 결과는 db.makeTrace(최근 20줄).
--   · 제작 함수를 부르기 전에는 화면을 바꾸지 않습니다(DaylightUI Make.lua: 누른 단추를 먼저 숨기면 게임이 막음).
--   · 마법부여(대상을 골라야 함)·쿨다운·특수 레시피는 만들지 않습니다.
--   진행은 내 시전 이벤트로 세고, 만드는 동안에만 이벤트를 등록합니다.
local _, ns = ...
if not ns.AC then return end
local Safe, Num, Str, TSCall = ns.Safe, ns.Num, ns.Str, ns.TSCall

local Mk = {}
ns.Make = Mk
Mk.OPEN_WAIT = 3    -- 창이 열리기를 기다리는 초
Mk.SETTLE = 0.3    -- 창 이벤트가 온 뒤 이어서 만들기까지(목록이 채워지기를 기다림)
Mk.START_WAIT = 2   -- 제작 함수를 부른 뒤 시전이 시작되기를 기다리는 초
Mk.CAST_WAIT = 90  -- 시전 하나가 끝나기를 기다리는 최대 초(끝 알림을 놓쳐도 단추가 돌아오게)
Mk.DONE_SHOW = 2.5 -- 다 만든 뒤 완료 표시를 보여 주는 초(코어 하는 중 띠가 흐려지는 시간과 같음)
Mk.GAP_WAIT = 4     -- 한 번 만든 뒤 다음 시전을 기다리는 초

local pending -- 창을 기다리는 중 { id, n, key }
local state   -- 만드는 중 { id, total, done, casting, auto }
local message -- { id, text } 마지막 안내(그 레시피 카드에만 보임)
local down    -- 마우스를 누를 때 연 전문기술 { key, at }
local ended   -- 다 만들었을 때 { id, n, at, icon } (DONE_SHOW초 동안 완료 표시)
local opening = false -- OpenTradeSkill을 부르는 중(아직 클릭 안)
local turn = 0 -- 예전 타이머를 무시하기 위한 번호

Mk.onChange = {} -- 화면 갱신(UI가 넣음). 계획은 다시 계산하지 않으므로 ns.Changed를 쓰지 않음
local function Tell() for _, fn in ipairs(Mk.onChange) do Safe("만들기 화면", fn) end end
local function Say(id, text) message = text and { id = id, text = text } or nil end

local function Build()
  local ok, v, b = pcall(GetBuildInfo)
  return ok and (tostring(v) .. "." .. tostring(b)) or "?"
end
local function AutoOff() return ns.db ~= nil and ns.db.makeNoAuto == Build() end

-- 게임에서 어떻게 됐는지 남김(진단용, 최근 20줄)
local function Trace(text)
  local db = ns.db
  if not db then return end
  if type(db.makeTrace) ~= "table" then db.makeTrace = {} end
  local t = db.makeTrace
  t[#t + 1] = ("%s %.2f %s"):format(date("%m-%d %H:%M:%S"), GetTime(), text)
  while #t > 20 do table.remove(t, 1) end
end

local function Later(sec, fn)
  turn = turn + 1
  local mine = turn
  if C_Timer and C_Timer.After then
    C_Timer.After(sec, function() if mine == turn then Safe("만들기 기다림", fn) end end)
  end
end

local ev = CreateFrame("Frame")
local CASTS = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED" }
local function Listen(on)
  if not on then ev:UnregisterAllEvents() return end
  for _, e in ipairs(CASTS) do pcall(ev.RegisterUnitEvent, ev, e, "player") end
  for _, e in ipairs({ "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do pcall(ev.RegisterEvent, ev, e) end
end

local function Finish(text, id)
  id = id or state and state.id or pending and pending.id
  state, pending = nil, nil
  turn = turn + 1
  Listen(false)
  Say(id, text)
  Tell()
end

local function ProfName(key)
  local e = key ~= nil and ns.Char().profs[key]
  return type(e) == "table" and e.name or "전문기술"
end

-- 지금 열린 창이 그 전문기술인지(남의 창·바뀌는 중이면 아님)
function Mk.IsOpen(key)
  local e = ns.Char().profs[key]
  if not ns.tradeOpen or type(e) ~= "table" then return false end
  local w = ns.Scan.ReadWindow()
  if not w then return false end
  return w.id == key or w.id == e.skillLine or w.id == e.windowID or (w.name ~= nil and w.name == e.name)
end

-- 갖춰지지 않은 것(모루·도구 등) 이름들. 다 있으면 nil
local function Missing(id)
  local list = TSCall("GetRecipeRequirements", id)
  local out = {}
  for _, q in ipairs(type(list) == "table" and list or {}) do
    if type(q) == "table" and q.met == false then out[#out + 1] = Str(q.name) or "필요한 도구" end
  end
  return out[1] and table.concat(out, ", ") or nil
end

local function HasAPI()
  local t = rawget(_G, "C_TradeSkillUI")
  return type(t) == "table" and type(t.CraftRecipe) == "function" and type(t.OpenTradeSkill) == "function"
end

-- 이 단계를 단추로 만들 수 있는지 → 횟수 또는 nil, 이유(보여 줄 것이 없으면 nil)
--   step = 계획 단계, view = Planner.Steps 줄. 재료는 가방 것만 셈
--   (0.33.1) 권장 횟수보다 재료가 적으면 가방 재료로 되는 만큼(1회 이상)
function Mk.Can(step, view)
  if type(step) ~= "table" or type(view) ~= "table" or not step.learned or not HasAPI() then return nil end
  local need = Num(view.need) or 0
  if need < 1 or #(view.mats or {}) == 0 then return nil end
  local n = math.min(need, Num(view.canBags) or 0)
  if n < 1 then return nil end
  local r = ns.db and ns.db.recipes and ns.db.recipes[step.id]
  if type(r) ~= "table" then return nil end
  if r.enchant then return nil, "마법부여는 대상을 골라야 해서 전문기술 창에서 만들어 주세요." end
  if r.special or r.cd then return nil, "이 레시피는 전문기술 창에서 만들어 주세요." end
  return n
end

-- 만드는 중이면 { id, total, done }, 창을 기다리는 중이면 { id, opening = true }
function Mk.State()
  if state then return { id = state.id, total = state.total, done = state.done } end
  if pending then return { id = pending.id, opening = true } end
  return nil
end
-- (0.34.0) 하는 중 띠(코어 Detail d.work). 만드는 중·창 여는 중·방금 끝남이 아니면 nil
--   계획이 바뀌어 카드가 다른 레시피로 넘어가도 무엇을 만드는지 보이게 이름을 넣음
function Mk.Work()
  local function Name(id)
    local r = ns.db and ns.db.recipes and ns.db.recipes[id]
    return type(r) == "table" and Str(r.name) or "아이템"
  end
  if state then
    local st = state
    return { text = Name(st.id) .. " 만드는 중", icon = st.icon, total = st.done / st.total,
      count = ("%d / %d회"):format(math.min(st.done + 1, st.total), st.total),
      frac = function()
        if st.casting and st.from then
          local now = GetTime() * 1000
          return (now - st.from) / (st.to - st.from), (st.to - now) / 1000
        end
        if not st.casting and st.done > 0 then return 1 end -- 다음 시전을 기다리는 사이
        return nil
      end }
  end
  if pending then return { text = ProfName(pending.key) .. " 창 여는 중" } end
  if ended and GetTime() - ended.at < Mk.DONE_SHOW then
    local e = ended
    return { text = ("%s %d회 제작 완료"):format(Name(e.id), e.n), icon = e.icon, total = 1,
      doneAge = function() return GetTime() - e.at end }
  end
  return nil
end
function Mk.Message(id) return message and message.id == id and message.text or nil end

-- 제작 시작. 창이 열려 있을 때만 부름. auto = 클릭이 아니라 창이 열린 뒤 이어서 부름
local function Craft(id, n, key, auto)
  pending, ended = nil, nil
  local lack = Missing(id)
  if lack then return Finish(lack .. " 근처(또는 준비)가 필요합니다.", id) end
  local count = Num(TSCall("GetCraftableCount", id))
  if count and count < 1 then return Finish("게임이 재료가 부족하다고 합니다. 가방을 확인해 주세요.", id) end
  if count and count < n then n = count end
  if auto and AutoOff() then return Finish(ProfName(key) .. " 창을 열었습니다. [만들기]를 한 번 더 눌러 주세요.", id) end
  state = { id = id, total = n, done = 0, key = key, auto = auto }
  message = nil
  Listen(true)
  Trace((auto and "이어서 " or "클릭에서 ") .. "제작 부름 " .. id .. " x" .. n)
  local ok = pcall(C_TradeSkillUI.CraftRecipe, id, n)
  if not state then return end -- 부르는 동안 막혔거나 끝남
  if not ok then return Finish("만들기를 시작하지 못했습니다.") end
  if not state.casting and state.done == 0 then
    Later(Mk.START_WAIT, function()
      Trace("시전이 시작되지 않음")
      Finish(auto and ProfName(key) .. " 창을 열었습니다. [만들기]를 한 번 더 눌러 주세요."
        or "만들기가 시작되지 않았습니다. 움직이지 않고 다시 눌러 주세요.")
    end)
  end
  Tell()
end

-- 기다리던 창이 준비됐으면 이어서 만들기
local function TryPending(auto)
  local p = pending
  if not p or not Mk.IsOpen(p.key) or type(TSCall("GetRecipeInfo", p.id)) ~= "table" then return false end
  Craft(p.id, p.n, p.key, auto)
  return true
end

local function OpenWindow(line)
  opening = true
  pcall(C_TradeSkillUI.OpenTradeSkill, line)
  opening = false
end
local function Line(key)
  local e = ns.Char().profs[key]
  return type(e) == "table" and Num(e.skillLine) or nil
end

-- 마우스를 누른 순간(아직 떼지 않음): 창이 닫혀 있으면 열기만 함. 화면은 바꾸지 않음(누른 단추를 건드리면 클릭이 사라짐)
function Mk.Down(key)
  down = nil
  if not ns.enabled or not HasAPI() or state or pending or (InCombatLockdown and InCombatLockdown()) then return false end
  local line = Line(key)
  if not line or Mk.IsOpen(key) then return false end
  down = { key = key, at = GetTime() }
  Listen(true) -- 여는 것이 막히면 down을 지움
  Trace("누름: 창 열기")
  OpenWindow(line)
  -- 떼지 않고 벗어났을 때 정리
  Later(Mk.OPEN_WAIT, function() if not state and not pending then down = nil Listen(false) end end)
  return true
end

-- 단추를 눌렀을 때(클릭 안에서 부름) → true 또는 false
function Mk.Press(key, id, n)
  n = Num(n)
  -- 방금 누를 때 창을 열었으면 다시 열지 않음
  local opened = down ~= nil and down.key == key and GetTime() - down.at < Mk.OPEN_WAIT
  down = nil
  if not state then Listen(false) end
  if not ns.enabled or not HasAPI() or state or pending or not id or not n or n < 1 then return false end
  if InCombatLockdown and InCombatLockdown() then
    Say(id, "전투 중에는 만들 수 없습니다.")
    Tell()
    return false
  end
  if Mk.IsOpen(key) then
    Craft(id, n, key, false)
    return true
  end
  local line = Line(key)
  if not line then
    Say(id, ProfName(key) .. " 창을 직접 연 뒤 다시 눌러 주세요.")
    Tell()
    return false
  end
  pending = { id = id, n = n, key = key }
  message = nil
  if opened then Trace("뗌: 창이 아직 준비 안 됨") else OpenWindow(line) end
  -- 창이 바로 준비됐으면 아직 클릭 안이므로 그대로 만듦
  if pending and not TryPending(false) then
    Mk.WaitOpen(key)
    -- 누른 사이에 이미 창 이벤트가 지나갔을 수 있음
    if opened and ns.tradeOpen then Mk.OnWindow() end
    Tell()
  end
  return true
end

-- 창 이벤트. OpenTradeSkill을 부르는 중에 오면 아직 클릭 안이므로 Press가 바로 이어서 봅니다.
function Mk.WaitOpen(key)
  Later(Mk.OPEN_WAIT, function() Finish(ProfName(key) .. " 창이 준비되지 않았습니다. 직접 연 뒤 다시 눌러 주세요.") end)
end
function Mk.OnWindow()
  if not pending or opening then return end
  Later(Mk.SETTLE, function()
    local p = pending
    if p and not TryPending(true) then Mk.WaitOpen(p.key) end
  end)
end
for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED" }) do ns.On(e, Mk.OnWindow) end
ns.On("TRADE_SKILL_CLOSE", function()
  -- 다른 전문기술 창에서 바뀌는 동안에도 올 수 있으므로 기다리는 중이면 그대로 둠
  if state then Finish("전문기술 창이 닫혀 만들기를 멈췄습니다.") end
end)

local function OnCast(event, unit, spellID)
  if not state or ns.Str(unit) ~= "player" or Num(spellID) ~= state.id then return end
  if event == "UNIT_SPELLCAST_START" then
    if state.done == 0 then Trace((state.auto and "이어서 " or "클릭에서 ") .. "시작됨") end
    state.casting = true
    state.from, state.to = nil, nil
    local ok, _, _, icon, from, to = pcall(UnitCastingInfo, "player") -- ms
    if ok then
      from, to = Num(from), Num(to)
      if from and to and to > from then state.from, state.to = from, to end
      state.icon = Num(icon) or Str(icon) or state.icon
    end
    Later(Mk.CAST_WAIT, function() Finish(("%d회 만들고 멈췄습니다."):format(state and state.done or 0)) end) -- 끝 알림을 놓쳤을 때
    Tell()
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    state.casting = false
    state.done = state.done + 1
    if state.done >= state.total then
      local mine = { id = state.id, n = state.done, at = GetTime(), icon = state.icon }
      ended = mine
      -- 완료 표시가 끝나면 띠를 치움
      if C_Timer and C_Timer.After then
        C_Timer.After(Mk.DONE_SHOW + 0.05, function() if ended == mine then ended = nil Tell() end end)
      end
    end
    if state.done >= state.total then return Finish(("%d회 만들었습니다."):format(state.done)) end
    local done = state.done
    Later(Mk.GAP_WAIT, function() Finish(("%d회 만들고 멈췄습니다."):format(done)) end)
    Tell()
  else
    Finish(("%d회 만들고 멈췄습니다."):format(state.done))
  end
end

ev:SetScript("OnEvent", function(_, event, a, b, c)
  if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
    -- 우리 제작 호출이 막힘(시전이 시작되기 전만)
    local name = Str(a)
    if down and not state and name and name:find("^AzerothCompanion") then Trace("누를 때 창 열기 막힘") down = nil return end
    if not state or state.casting or state.done > 0 or not (name and name:find("^AzerothCompanion")) then return end
    local key, auto = state.key, state.auto
    Trace((auto and "이어서 " or "클릭에서 ") .. "부른 제작이 막힘")
    if auto and ns.db then ns.db.makeNoAuto = Build() end
    Safe("만들기 막힘", Finish, auto and ProfName(key) .. " 창을 열었습니다. [만들기]를 한 번 더 눌러 주세요."
      or "게임이 이 단추의 제작을 막았습니다. 전문기술 창에서 만들어 주세요.")
    return
  end
  Safe("만들기 시전", OnCast, event, a, c)
end)

ns.onDisable[#ns.onDisable + 1] = function()
  state, pending, message, down, ended = nil, nil, nil, nil, nil
  turn = turn + 1
  Listen(false)
end
