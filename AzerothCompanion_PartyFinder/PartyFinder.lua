-- 아제로스 비서 파티 찾기: 저장 자료, 보기 상태(창·아이콘·숨김), 모듈 등록, 명령, 단축키
--   감시(Watch)와 모음(Feed)은 창과 따로 돕니다. 창을 줄이거나 숨겨도 감시는 멈추지 않습니다.
--   db.view = "win" 창 / "icon" 작은 아이콘 / "none" 둘 다 숨김(감시는 계속)
local ADDON, ns = ...

local AC = rawget(_G, "AzerothCompanion")
ns.AC = AC
ns.MOD = "PartyFinder"

BINDING_HEADER_ACPARTYFINDER = "아제로스 비서 파티 찾기"
BINDING_NAME_ACPARTYFINDER_TOGGLE = "파티 찾기 창 열기 / 아이콘까지 숨기기"
BINDING_NAME_ACPARTYFINDER_MINIMIZE = "파티 찾기 최소화 / 복원"

-- 도우미 ----------------------------------------------------------------------

function ns.S() return AC and AC.Get and AC.Get("Skin") end
function ns.Kit() return AC and AC.Get and AC.Get("Kit") end

-- 전투 정보 보호 때문에 읽을 수 없는 값(비밀값)인지. 비밀값은 비교·찾기를 하면 오류가 나므로 늘 먼저 확인합니다.
function ns.IsSecret(v)
  local f = rawget(_G, "issecretvalue")
  if type(f) ~= "function" then return false end
  local ok, r = pcall(f, v)
  return ok and r == true
end

ns.errors = 0
function ns.Safe(where, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then
    ns.errors = ns.errors + 1
    ns.lastError = tostring(where) .. ": " .. tostring(err)
  end
  return ok, err
end
local Safe = ns.Safe

function ns.Print(msg)
  local cf = DEFAULT_CHAT_FRAME
  if cf and cf.AddMessage then cf:AddMessage("|cff3fa58e파티 찾기|r: " .. tostring(msg)) end
end

-- 저장해도 되는 시각(접속을 끊었다 와도 이어짐)
function ns.Now()
  local f = rawget(_G, "GetServerTime")
  return (f and f()) or time()
end

-- 저장 자료 -------------------------------------------------------------------

local DEFAULTS = {
  view = "icon",        -- 처음에는 작은 아이콘으로 시작
  watching = true,
  mode = "any",         -- 던전과 키워드를 함께 켰을 때: any 하나라도 / all 던전도 키워드도
  conds = {},           -- { { k = "d", id = 던전·묶음 열쇠 } | { k = "w", text, case, part } | { k = "x", text }, on, alert }
  chans = {},           -- [채널 열쇠] = false면 안 봄
  chanNames = {},       -- [채널 열쇠] = 이름(한 번이라도 본 채널)
  win = {}, icon = {},
  alert = { count = true, blink = true, sound = false, flash = false, talk = false, reply = true },
  keep = 15,            -- 글 유지 시간(분)
  again = 5,            -- 같은 사람이 같은 글을 다시 올렸을 때 다시 알릴 간격(분). 0이면 다시 알리지 않음
  hideSale = true,      -- 거래·버스·길드 모집 글 빼기
  posts = {},           -- /reload 대비 최근 글
  talkOK = false,       -- 첫 귓속말 확인을 마쳤는지
  contacts = {},        -- 연락 기록(Act.lua), 하루 지나면 지움
  presets = {},         -- 저장한 조건 묶음(Presets.lua)
  alias = {},           -- [줄임말] = 던전 열쇠
  hideDone = false,     -- 마감 글과 찬 역할 글: true 숨기기 / false 흐리게
  block = {},           -- [guid] = 이름. 차단 목록
  role = false,         -- 내 역할(tank·heal·dps). 게임이 알려 주지 않을 때만 씀
  roles = {},           -- [guid] = 사용자가 정해 준 파티원 역할
  want = { tank = 1, heal = 1, dps = 3 }, -- 바라는 파티 구성
}

local function Fill(t, def)
  for k, v in pairs(def) do
    if type(v) == "table" then
      if type(t[k]) ~= "table" then t[k] = {} end
      Fill(t[k], v)
    elseif type(t[k]) ~= type(v) and not (k == "role" and type(t[k]) == "string") then
      t[k] = v
    end
  end
end

function ns.InitDB()
  local db = rawget(_G, "AzerothCompanionPartyFinderDB")
  if type(db) ~= "table" then db = {} end
  AzerothCompanionPartyFinderDB = db
  Fill(db, DEFAULTS)
  if db.view ~= "win" and db.view ~= "icon" and db.view ~= "none" then db.view = "icon" end
  -- 귓속말 문구: 사용자가 지운 문구가 다시 생기지 않게 처음 한 번만 기본값을 넣음
  if type(db.talk) ~= "table" then db.talk = { unpack(ns.Act.TALK) } end
  for i = #db.talk, 1, -1 do if type(db.talk[i]) ~= "string" then table.remove(db.talk, i) end end
  for i = #db.presets, 1, -1 do
    local p = db.presets[i]
    if type(p) ~= "table" or type(p.name) ~= "string" or type(p.conds) ~= "table" then table.remove(db.presets, i)
    elseif p.mode ~= "all" then p.mode = "any" end
  end
  ns.db = db
  ns.Parse.Reset()
  return db
end

-- 보기 상태 -------------------------------------------------------------------

function ns.On() return ns.db ~= nil and AC ~= nil and AC.IsEnabled(ns.MOD) and true or false end

-- 저장된 보기 상태대로 창과 아이콘을 보이거나 숨깁니다.
function ns.ApplyView()
  local v = ns.On() and ns.db.view or "none"
  if ns.Window then Safe("창 보기", ns.Window.SetShown, v == "win") end
  if ns.Icon then Safe("아이콘 보기", ns.Icon.SetShown, v == "icon") end
end

function ns.SetView(v)
  if not ns.db then return end
  ns.db.view = v
  ns.ApplyView()
end

function ns.Open()
  if not ns.On() then
    ns.Print("꺼져 있습니다. 비서 창 설정 › 모듈에서 '파티 찾기'를 켜 주세요.")
    return
  end
  ns.SetView("win")
end
function ns.Minimize() if ns.On() then ns.SetView("icon") end end

function AzerothCompanionPartyFinder_Toggle()
  if ns.db and ns.On() and ns.db.view == "win" then ns.SetView("none") else ns.Open() end
end
function AzerothCompanionPartyFinder_Minimize()
  if ns.db and ns.On() and ns.db.view == "win" then ns.Minimize() else ns.Open() end
end

-- 감시 켬·끔(창의 [감시 중지]). 모듈을 끈 것과 달리 창과 모은 글은 그대로 둡니다.
function ns.SetWatching(on)
  if not ns.db then return end
  ns.db.watching = on and true or false
  ns.Watch.Apply()
  ns.Changed()
end

-- 화면 갱신: 여러 번 불러도 0.2초에 한 번만 그립니다.
local queued = false
function ns.Changed()
  if queued then return end
  queued = true
  local function Go()
    queued = false
    if ns.Icon then Safe("아이콘 그리기", ns.Icon.Refresh) end
    if ns.Window then Safe("창 그리기", ns.Window.Refresh) end
  end
  if C_Timer and C_Timer.After then C_Timer.After(0.2, Go) else Go() end
end

-- 명령 ------------------------------------------------------------------------

SLASH_ACPARTYFINDER1 = "/파찾"
SLASH_ACPARTYFINDER2 = "/파티찾기"
SLASH_ACPARTYFINDER3 = "/pf"
SlashCmdList["ACPARTYFINDER"] = function(msg)
  msg = tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if msg == "최소화" or msg == "min" then ns.Minimize()
  elseif msg == "숨김" or msg == "hide" then ns.SetView("none")
  elseif msg == "중지" or msg == "stop" then ns.SetWatching(false) ns.Print("감시를 멈췄습니다. /파찾 시작 으로 다시 켭니다.")
  elseif msg == "시작" or msg == "start" then ns.SetWatching(true) ns.Print("감시를 시작했습니다.")
  elseif msg == "설정" or msg == "config" then ns.OpenSettings()
  elseif msg == "자리" or msg == "reset" then
    ns.Window.ResetPlace()
    ns.Icon.ResetPlace()
    ns.Print("창과 아이콘 자리를 처음으로 되돌렸습니다.")
  elseif msg == "도움" or msg == "help" then
    ns.Print("/파찾 (창 열기) · 최소화 · 숨김 · 중지 · 시작 · 설정 · 자리")
  else ns.Open() end
end

function ns.OpenSettings()
  if AC and AC.OpenMain then AC.OpenMain("settings", "partyfinder") end
end

-- 시작 ------------------------------------------------------------------------

local function Status()
  if not ns.db then return nil end
  if not ns.On() then return "꺼짐: 채팅을 보지 않음" end
  local all, alert = ns.Feed.Unread()
  local lines = { string.format("%s · 모은 글 %d개 · 안 읽음 %d개(알림 %d)", ns.Watch.StateText(), #ns.Feed.posts, all, alert) }
  if ns.errors > 0 then lines[2] = string.format("감싼 오류 %d번 (마지막: %s)", ns.errors, tostring(ns.lastError)) end
  return lines
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:RegisterEvent("PLAYER_LOGOUT")
boot:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 == ADDON then Safe("저장 자료", ns.InitDB) end
  elseif event == "PLAYER_LOGIN" then
    if not ns.db then Safe("저장 자료", ns.InitDB) end
    Safe("연락 기록", ns.Act.Prune)
    Safe("지난 글", ns.Feed.Restore)
    -- 접속하자마자 큰 창이 뜨지 않게, 창을 연 채로 나갔으면 아이콘으로 시작
    if ns.db.view == "win" then ns.db.view = "icon" end
    ns.ready = true
    Safe("감시", ns.Watch.Apply)
    ns.ApplyView()
  elseif event == "PLAYER_LOGOUT" then
    Safe("글 저장", ns.Feed.Save)
  end
end)

if AC and type(AC.RegisterModule) == "function" then
  AC.RegisterModule(ns.MOD, {
    title = "파티 찾기", kind = "option", category = "adventure", addon = ADDON, slash = "/파찾",
    open = ns.Open,
    openSettings = function() ns.OpenSettings() end,
    action = {
      label = function() return ns.db and (ns.db.watching and "감시 중지" or "감시 시작") or nil end,
      run = function() ns.SetWatching(not ns.db.watching) end,
    },
    onEnable = function() if ns.ready then ns.Watch.Apply() ns.ApplyView() end end,
    onDisable = function() if ns.ready then ns.Watch.Apply() ns.ApplyView() end end,
  })
  if type(AC.AddStatus) == "function" then AC.AddStatus(ns.MOD, Status) end
end
