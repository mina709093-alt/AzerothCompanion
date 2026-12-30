-- 파티 찾기: 귓속말·초대와 그 결과, 숨기기·차단
--   사용자가 누를 때만 보냅니다. 자동으로 보내는 코드는 넣지 않습니다.
--   상태는 게임이 알려 준 것만 적습니다: 귓속말 = CHAT_MSG_WHISPER_INFORM, 초대 = 시스템 글, 참가 = 파티 명단.
local _, ns = ...
local A = { REST = 2, WAIT = 120, MAXLEN = 255, KEEP = 24 * 3600, hidden = {} }
ns.Act = A

A.TALK = { "안녕하세요. 아직 자리 있나요?", "{던전} {역할} 자리 있나요?", "저도 참여하고 싶습니다.", "지금 출발 가능한가요?" }

-- 문구 ------------------------------------------------------------------------

-- {던전}·{역할}·{레벨} 채우기. 모르는 값이 하나라도 있으면 채우지 않고 nil(엉뚱한 글이 나가지 않게)
function A.Fill(t, p)
  local lv = tonumber(UnitLevel("player"))
  local v = { ["던전"] = p.r.dungeons[1], ["역할"] = ns.Group.RoleName(ns.db.role), ["레벨"] = lv and tostring(lv) }
  local miss = false
  local s = t:gsub("{(.-)}", function(k)
    if v[k] == nil then miss = true end
    return v[k]
  end)
  if miss then return nil end
  return s
end

-- 글에 맞게 채운 문구 목록(채울 수 없는 문구는 뺌)
function A.Texts(p)
  local out = {}
  for _, t in ipairs(ns.db.talk) do
    local s = A.Fill(t, p)
    if s then out[#out + 1] = s end
  end
  return out
end

-- 연락 기록 -------------------------------------------------------------------
-- db.contacts[guid] = { name, w 귓속말 시각, ws try·sent·fail, wt 보낸 글, r 답장 시각, rt 답장 글,
--                       i 초대 시각, is try·sent·declined·busy·fail·joined, role 글에 적힌 역할 }

function A.Contact(guid) return ns.db.contacts[guid] end
local function Touch(p)
  local c = ns.db.contacts[p.guid]
  if not c then
    c = {}
    ns.db.contacts[p.guid] = c
  end
  c.name = p.name
  if p.r.conf >= ns.Parse.SURE and p.r.intent == "seek" and p.r.roles then
    local one, n = nil, 0
    for _, x in ipairs(ns.Group.ROLES) do
      local r = p.r.roles[x[1]]
      if r and not r.has then one, n = x[1], n + 1 end
    end
    c.role = n == 1 and one or nil
  end
  return c
end
local function Last(c) return math.max(c.w or 0, c.i or 0, c.r or 0) end

function A.Prune()
  local old = ns.Now() - A.KEEP
  for g, c in pairs(ns.db.contacts) do
    if type(c) ~= "table" or type(c.name) ~= "string" or Last(c) < old then ns.db.contacts[g] = nil end
  end
end

-- 최근 연락한 사람, 새것부터
function A.Recent()
  local out = {}
  for g, c in pairs(ns.db.contacts) do out[#out + 1] = { guid = g, c = c, t = Last(c) } end
  table.sort(out, function(a, b) return a.t > b.t end)
  return out
end

local INV = { declined = "초대 거절함", busy = "이미 다른 파티", fail = "초대 안 됨" }
function A.InviteText(guid)
  local c = A.Contact(guid)
  if not (c and c.i) then return nil end
  if ns.Group.Has(guid) then return "파티에 참가함" end
  if c.is == "joined" then return "참가했다 나감" end
  if INV[c.is] then return INV[c.is] end
  if ns.Now() - c.i > A.WAIT then return "초대 응답 확인 안 됨" end
  return c.is == "sent" and "초대 보냄" or "초대 요청함"
end
function A.WhisperText(guid)
  local c = A.Contact(guid)
  if not (c and c.w) then return nil end
  if c.r and c.r >= c.w then return "답장 옴" end
  if c.ws == "fail" then return "귓속말 안 됨(접속 안 함)" end
  if c.ws == "sent" then return "귓속말함" end
  return ns.Now() - c.w > 10 and "귓속말 전송 확인 안 됨" or "귓속말 보내는 중"
end
function A.StateText(guid)
  local a, b = A.WhisperText(guid), A.InviteText(guid)
  if a and b then return a .. " · " .. b end
  return a or b
end

-- 보내기 ----------------------------------------------------------------------
-- 돌려주는 값: true 또는 false, 알려 줄 글, 한 번 더 누르면 되는지("again")

local lastAct
local armed -- 한 번 더 눌러야 하는 동작
local function Rest()
  local now = GetTime()
  return lastAct ~= nil and now - lastAct < A.REST
end
local function Again(key, msg)
  if armed == key then armed = nil return nil end
  armed = key
  return msg
end
function A.Disarm() armed = nil end

function A.Whisper(p, text)
  text = tostring(text or ""):gsub("[\r\n|]", " "):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return false, "보낼 글이 비어 있습니다." end
  if #text > A.MAXLEN then return false, "글이 너무 깁니다. 한글 약 80자까지 보낼 수 있습니다." end
  if ns.Watch.limited then return false, "게임이 채팅을 잠근 동안에는 귓속말을 보낼 수 없습니다." end
  if Rest() then return false, "조금 뒤에 다시 눌러 주세요." end
  local c = A.Contact(p.guid)
  local ask
  if not ns.db.talkOK then ask = "처음 보내는 귓속말입니다. 아래 칸의 글을 확인하고 한 번 더 누르면 보냅니다."
  elseif c and c.w and c.wt == text and ns.Now() - c.w < 300 and c.ws ~= "fail" then ask = "방금 같은 글을 보냈습니다. 한 번 더 누르면 다시 보냅니다." end
  if ask then
    ask = Again("w" .. p.guid .. text, ask)
    if ask then return false, ask, "again" end
  end
  local send = C_ChatInfo and C_ChatInfo.SendChatMessage or rawget(_G, "SendChatMessage")
  if type(send) ~= "function" then return false, "귓속말 기능을 찾지 못했습니다." end
  c = Touch(p)
  c.w, c.ws, c.wt = ns.Now(), "try", text -- 보내는 도중에 확인 이벤트가 올 수 있어 먼저 적음
  local ok = pcall(send, text, "WHISPER", nil, p.name)
  if not ok then
    c.w, c.ws, c.wt = nil, nil, nil
    return false, "귓속말을 보내지 못했습니다."
  end
  lastAct, armed = GetTime(), nil
  ns.db.talkOK = true
  ns.Changed()
  return true
end

function A.Invite(p)
  local P = C_PartyInfo
  if type(P) ~= "table" or type(P.InviteUnit) ~= "function" then return false, "초대 기능을 찾지 못했습니다." end
  if ns.Group.Has(p.guid) then return false, "이미 우리 파티에 있습니다." end
  if Rest() then return false, "조금 뒤에 다시 눌러 주세요." end
  local ok, can = pcall(P.CanInvite)
  if ok and can == false then return false, "초대할 권한이 없습니다. 파티장에게 부탁해 주세요." end
  local ok2, full = pcall(P.IsPartyFull)
  if ok2 and full == true then return false, "파티가 꽉 찼습니다." end
  local c = A.Contact(p.guid)
  if c and c.i then
    if (c.is == "sent" or c.is == "try") and ns.Now() - c.i <= A.WAIT then return false, "이미 초대했습니다. 응답을 기다리는 중입니다." end
    local ask = Again("i" .. p.guid, "전에 초대한 사람입니다. 한 번 더 누르면 다시 초대합니다.")
    if ask then return false, ask, "again" end
  end
  c = Touch(p)
  local was, wasS = c.i, c.is
  c.i, c.is = ns.Now(), "try"
  if not pcall(P.InviteUnit, p.name) then
    c.i, c.is = was, wasS
    return false, "초대하지 못했습니다."
  end
  lastAct, armed = GetTime(), nil
  ns.Changed()
  return true
end

-- 숨기기(이번 접속만)·차단(계속) --------------------------------------------------

function A.Blocked(guid) return A.hidden[guid] ~= nil or ns.db.block[guid] ~= nil end
function A.Hide(p) A.hidden[p.guid] = p.name ns.Filter.Done() end
function A.Block(p) ns.db.block[p.guid] = p.name ns.Filter.Done() end
function A.Unblock(guid)
  A.hidden[guid], ns.db.block[guid] = nil, nil
  ns.Filter.Done()
end

-- 결과 듣기 -------------------------------------------------------------------

-- 게임 문구(ERR_…)와 온 글이 맞는지: 문구의 고정된 부분이 차례로 모두 있고 이름도 있어야 함.
--   한국어 문구에는 "%s|1이;가;" 같은 조사 표시가 있고, 온 글에서는 그대로이거나 풀려 있을 수 있어 그 부분은 비교하지 않습니다.
function A.Same(text, fmt, name)
  if type(fmt) ~= "string" or not string.find(text, name, 1, true) then return false end
  local s = fmt:gsub("|1[^;]*;[^;]*;", "\1"):gsub("%%%d*%$?s", "\1")
  local from, len = 1, 0
  for part in s:gmatch("[^\1]+") do
    part = part:gsub("^%s+", ""):gsub("%s+$", "")
    -- 조사 표시가 풀린 글과 어긋나지 않게 문장 부호만 있는 조각은 건너뜀
    if part:find("[%w\128-\255]") then
      local a, b = string.find(text, part, from, true)
      if not a then return false end
      from, len = b + 1, len + #part
    end
  end
  return len >= 4
end

local INVITE_MSG = { { "ERR_INVITE_PLAYER_S", "sent" }, { "ERR_DECLINE_GROUP_S", "declined" }, { "ERR_ALREADY_IN_GROUP_S", "busy" },
  { "ERR_BAD_PLAYER_NAME_S", "fail" }, { "ERR_IGNORING_YOU_S", "fail" } }

local function OnSystem(text)
  if ns.IsSecret(text) or type(text) ~= "string" then return end
  local now = ns.Now()
  for _, c in pairs(ns.db.contacts) do
    if c.i and (c.is == "try" or c.is == "sent") and now - c.i <= A.WAIT then
      for _, x in ipairs(INVITE_MSG) do
        if A.Same(text, rawget(_G, x[1]), c.name) then
          c.is = x[2]
          ns.Changed()
          break
        end
      end
    end
    if c.ws == "try" and now - (c.w or 0) <= 10 and A.Same(text, rawget(_G, "ERR_CHAT_PLAYER_NOT_FOUND_S"), c.name) then
      c.ws = "fail"
      ns.Changed()
    end
  end
end

local function OnRoster()
  for _, m in ipairs(ns.Group.Members()) do
    local c = A.Contact(m.guid)
    if c and c.i and c.is ~= "joined" then c.is = "joined" end
  end
  ns.Changed()
end

local function OnWhisper(event, text, name, _, _, _, _, _, _, _, _, _, guid)
  if ns.IsSecret(guid) or ns.IsSecret(text) or ns.IsSecret(name) or type(guid) ~= "string" then return end
  local c = A.Contact(guid)
  if not c then return end
  if event == "CHAT_MSG_WHISPER_INFORM" then
    if c.ws == "try" then c.ws = "sent" end
  elseif c.w or c.i then
    c.r, c.rt = ns.Now(), text
    if ns.db.alert.reply then
      local p = ns.Feed.Reply(guid)
      if p then ns.Icon.Alert(p) end
    end
  end
  ns.Changed()
end

local EVENTS = { CHAT_MSG_SYSTEM = function(_, t) OnSystem(t) end, UI_INFO_MESSAGE = function(_, _, t) OnSystem(t) end,
  UI_ERROR_MESSAGE = function(_, _, t) OnSystem(t) end, GROUP_ROSTER_UPDATE = OnRoster, PLAYER_ROLES_ASSIGNED = OnRoster,
  CHAT_MSG_WHISPER = OnWhisper, CHAT_MSG_WHISPER_INFORM = OnWhisper }
local f = CreateFrame("Frame")
f:SetScript("OnEvent", function(_, event, ...) ns.Safe("연락 " .. event, EVENTS[event], event, ...) end)
A.frame = f

-- 모듈이 켜져 있는 동안만 들음([감시 중지]와는 상관없음: 이미 보낸 초대의 결과는 알아야 함)
function A.Apply()
  for e in pairs(EVENTS) do if ns.On() then pcall(f.RegisterEvent, f, e) else f:UnregisterEvent(e) end end
end
