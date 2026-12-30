-- 파티 찾기: 채팅 듣기와 채널 목록
--   이벤트를 듣기만 합니다. 채팅창 글을 바꾸거나 거르지 않아 다른 채팅 애드온과 겹치지 않습니다.
--   게임이 채팅을 잠그는 동안(우두머리 전투 등)에는 글이 비밀값으로 와서 읽을 수 없습니다. 그 글은 세지 않고 "읽기 제한 중"으로 알립니다.
local _, ns = ...
local W = { limited = false, missed = 0 }
ns.Watch = W

local FIXED = {
  CHAT_MSG_YELL = { "yell", "외치기" },
  CHAT_MSG_SAY = { "say", "일반 대화" },
  CHAT_MSG_GUILD = { "guild", "길드" },
}
W.OFF = { say = true, guild = true } -- 처음부터 꺼 두는 채널
W.LFG = "파티찾기"

function W.Forget() W.stale = true end
function W.ChanOn(key)
  local v = ns.db.chans[key]
  if v == nil then return not W.OFF[key] end
  return v
end
function W.SetChan(key, on)
  ns.db.chans[key] = on and true or false
  W.Forget()
  ns.Changed()
end

-- 채널 열쇠: 지역 채널은 번호(지역이 바뀌어도 같음), 직접 만든 채널은 이름
local function ChanKey(zone, base)
  zone = tonumber(zone) or 0
  if zone > 0 then return "z" .. zone end
  return "c:" .. string.lower(base)
end
-- "일반 - 엘윈 숲" → "일반"
local function ShortName(base) return (base:gsub("%s+%-%s+.*$", "")) end

-- 채널 고르기 목록: 지금 들어가 있는 채널 + 전에 본 채널 + 외치기·일반 대화·길드
function W.Channels()
  local out, seen = {}, {}
  local function Put(key, name, joined)
    if seen[key] then return end
    seen[key] = true
    out[#out + 1] = { key = key, name = name, joined = joined, on = W.ChanOn(key) }
  end
  local list = rawget(_G, "GetChannelList")
  if type(list) == "function" then
    local t = { list() }
    for i = 1, #t - 1, 3 do
      local name = t[i + 1]
      if type(name) == "string" and not ns.IsSecret(name) then
        local zone
        if C_ChatInfo and C_ChatInfo.GetChannelInfoFromIdentifier then
          local ok, info = pcall(C_ChatInfo.GetChannelInfoFromIdentifier, name)
          if ok and type(info) == "table" then zone = info.zoneChannelID end
        end
        local key = ChanKey(zone, name)
        ns.db.chanNames[key] = ShortName(name)
        Put(key, ShortName(name), true)
      end
    end
  end
  local rest = {}
  for key, name in pairs(ns.db.chanNames) do if not seen[key] then rest[#rest + 1] = { key, name } end end
  table.sort(rest, function(a, b) return a[2] < b[2] end)
  for _, x in ipairs(rest) do Put(x[1], x[2], false) end
  for _, ev in ipairs({ "CHAT_MSG_YELL", "CHAT_MSG_SAY", "CHAT_MSG_GUILD" }) do Put(FIXED[ev][1], FIXED[ev][2], true) end
  return out
end

-- 파티찾기 채널: 들어가 있는지 / 들어가기(단추를 누를 때만)
function W.InLfg()
  local f = rawget(_G, "GetChannelName")
  if type(f) ~= "function" then return false end
  local ok, id = pcall(f, W.LFG)
  return ok and (tonumber(id) or 0) > 0
end
function W.JoinLfg()
  local f = rawget(_G, "JoinPermanentChannel")
  if type(f) ~= "function" then return false end
  local cf = DEFAULT_CHAT_FRAME
  local ok = pcall(f, W.LFG, nil, cf and cf.GetID and cf:GetID() or 1)
  if C_Timer and C_Timer.After then C_Timer.After(1.5, function() W.Forget() ns.Changed() end) end
  return ok
end

-- 직업·레벨: 게임이 알려 준 값만. 없으면 nil("레벨 모름")
local function Who(guid)
  local f = rawget(_G, "GetPlayerInfoByGUID")
  if type(f) ~= "function" then return nil end
  local ok, cls, token, _, _, _, _, _, lv = pcall(f, guid)
  if not ok or ns.IsSecret(cls) or ns.IsSecret(token) or ns.IsSecret(lv) then return nil end
  lv = tonumber(lv)
  return type(cls) == "string" and cls ~= "" and cls or nil, lv and lv > 0 and lv or nil
end

local function SetLimited(on)
  if W.limited ~= on then
    W.limited = on
    ns.Changed()
  end
end
local function CheckLimit()
  local f = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
  if type(f) ~= "function" then return end
  local ok, r = pcall(f)
  if ok and not ns.IsSecret(r) then SetLimited(r and true or false) end
end

local function OnChat(event, text, name, _, _, _, _, zone, _, base, _, _, guid)
  if ns.IsSecret(text) or ns.IsSecret(name) or ns.IsSecret(guid) then
    W.missed = W.missed + 1
    SetLimited(true)
    return
  end
  if W.limited then CheckLimit() end
  if type(text) ~= "string" or type(name) ~= "string" or name == "" or type(guid) ~= "string" or guid == "" then return end
  if guid == UnitGUID("player") then return end
  local key, cn
  local fx = FIXED[event]
  if fx then
    key, cn = fx[1], fx[2]
  else
    if type(base) ~= "string" or ns.IsSecret(base) or base == "" then return end
    key, cn = ChanKey(zone, base), ShortName(base)
    ns.db.chanNames[key] = cn
  end
  if not W.ChanOn(key) then return end
  local p, what = ns.Feed.Add({ guid = guid, name = name, text = text, ck = key, cn = cn })
  if not p then return end
  if p.cls == nil or p.lv == nil then
    local cls, lv = Who(guid)
    p.cls, p.lv = p.cls or cls, p.lv or lv
  end
  if (what == "new" or what == "again") and p.alert and not ns.Feed.Hidden(p, ns.Feed.Party()) then ns.Icon.Alert(p) end
  ns.Changed()
end

-- 창을 그릴 때마다 채널 목록을 새로 만들지 않게, 보는 채널 수만 5초 동안 기억
local seenAt, seenN
function W.Count()
  local now = GetTime()
  if W.stale or not seenAt or now - seenAt > 5 then
    W.stale, seenAt, seenN = nil, now, 0
    for _, c in ipairs(W.Channels()) do if c.on and c.joined then seenN = seenN + 1 end end
  end
  return seenN
end

local EVENTS = { "CHAT_MSG_CHANNEL", "CHAT_MSG_YELL", "CHAT_MSG_SAY", "CHAT_MSG_GUILD" }
local f = CreateFrame("Frame")
f:SetScript("OnEvent", function(_, event, ...)
  if event == "ADDON_RESTRICTION_STATE_CHANGED" then
    -- 알림이 오는 동안에는 아직 바뀌기 전 값이라 잠시 뒤에 확인
    if C_Timer and C_Timer.After then C_Timer.After(0.5, function() ns.Safe("제한 확인", CheckLimit) end) end
    return
  end
  ns.Safe("채팅 " .. event, OnChat, event, ...)
end)
W.frame = f

local ticker
-- 감시 상태(모듈 켬 + [감시 중지] 아님)에 맞게 이벤트를 걸거나 풉니다.
function W.Apply()
  ns.Act.Apply()
  local on = ns.On() and ns.db.watching
  for _, e in ipairs(EVENTS) do if on then f:RegisterEvent(e) else f:UnregisterEvent(e) end end
  if on then
    pcall(f.RegisterEvent, f, "ADDON_RESTRICTION_STATE_CHANGED")
    CheckLimit()
  else
    pcall(f.UnregisterEvent, f, "ADDON_RESTRICTION_STATE_CHANGED")
    W.limited = false
  end
  -- 오래된 글 지우기와 "n분 전" 고치기. 모듈이 켜져 있는 동안만
  if ns.On() and not ticker and C_Timer and C_Timer.NewTicker then
    ticker = C_Timer.NewTicker(15, function() ns.Safe("오래된 글", function() ns.Feed.Prune() ns.Changed() end) end)
  elseif not ns.On() and ticker then
    ticker:Cancel()
    ticker = nil
  end
  W.running = on and true or false
end

function W.StateText()
  if not ns.On() then return "꺼짐" end
  if not ns.db.watching then return "감시 멈춤" end
  if W.limited then return "채팅 읽기 제한 중" end
  return "감시 중"
end
