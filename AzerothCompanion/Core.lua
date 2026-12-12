-- 아제로스 비서(AZEROTH AI COMPANION) 코어
--   상수팩의 주축(퀘스트·제작·성장·상황 비서)과 옵션 애드온이 같이 쓰는 기반입니다.
--   전역은 AzerothCompanion 하나만 만듭니다. 다른 애드온은 rawget(_G, "AzerothCompanion")로 찾고,
--   version을 확인한 뒤 씁니다. 코어가 없어도 각 애드온은 혼자 동작해야 합니다.
-- 공개 함수 (AzerothCompanion.*)
--   version                          = 1 (함수나 결과 모양이 바뀌면 올림. 칸을 더하는 것만으로는 올리지 않음)
--   Provide(이름, 서비스표) / Get(이름) / Services()
--   Subscribe(이벤트, fn) / Unsubscribe(이벤트, fn) / Publish(이벤트, ...)   콜백은 pcall로 부름
--   RegisterModule(id, { title, kind = "pillar"|"option", onEnable, onDisable })
--                                    (0.1.3) 선택 칸: addon(폴더 이름), version(글), openSettings(설정 창 여는 함수)
--                                    (0.1.4) 선택 칸: toggle = false면 끌 수 없는 모듈(항상 켬, SetEnabled는 false, "locked")
--                                    (0.2.0) 선택 칸: open(그 모듈 창 여는 함수), slash(안내용 명령 글),
--                                            openInCombat = false면 전투 중에는 열지 않음(보안 버튼이 든 창)
--                                    (0.2.1) 선택 칸: action = { label = 함수(→ 단추 글), run = 함수 } 비서 창 카드의 모듈 단추 하나
--   IsEnabled(id) / SetEnabled(id, 켬) / Modules()                       켬·끔은 DB에 저장, 기본은 켬
--                                    (0.1.3) Modules() 줄에 version·addon·hasSettings 칸 추가, OpenModuleSettings(id)
--   AddStatus(id, fn, order)         /비서 상태에 줄 붙이기(0.1.1). fn()은 글 한 줄 또는 글 목록, nil이면 줄 없음.
--                                    같은 id로 다시 부르면 바꾸고, fn = nil이면 뺌. 한 id에 최대 6줄, 오류는 감쌈
--   (0.2.0) OpenModule(id) → true 또는 false, 이유("none"|"off"|"combat"|"error")
--   (0.2.1) ModuleActionLabel(id) → 글 또는 nil, RunModuleAction(id) → true 또는 false, 이유("none"|"off"|"error")
--           ModuleStatus(id) → 그 id가 AddStatus로 붙인 줄 목록
--           OldMinimapHidden() / SetOldMinimapHidden(숨김)  옛 상수팩 미니맵 단추를 숨길지(기본 숨김)
--           OpenHub(id)  비서 창 열기(id를 주면 그 모듈 카드)
--   (0.4.0) RegisterModule 선택 칸: category = "home"|"adventure"|"item"|"craft"|"growth"|"settings" (통합 메인 창 메뉴)
--           통합 메인 창 함수(RegisterPage·OpenMain·MarkPageDirty …)는 MainWindow.lua 머리말에 있습니다.
-- 알리는 이벤트: DB_READY, LOGIN, SERVICE_PROVIDED(이름), MODULE_CHANGED(id, 켬),
--   ROUTE_CHANGED(상태), CHARACTER_CHANGED(칸 이름), ITEM_TAGS_CHANGED(아이템 번호)
--   (0.2.0) OLD_MINIMAP_CHANGED(숨김)
local ADDON, ns = ...

local AC = {}
AzerothCompanion = AC
ns.AC = AC
AC.version = 1
AC.SCHEMA = 1            -- 저장 자료 모양 번호. 달라도 DB를 지우지 않습니다.

local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
AC.addonVersion = (GetMeta and GetMeta(ADDON, "Version")) or "?"

-- 도우미 ----------------------------------------------------------------------

local function Copy(t)
  if type(t) ~= "table" then return t end
  local o = {}
  for k, v in pairs(t) do o[Copy(k)] = Copy(v) end
  return o
end
ns.Copy = Copy

local function IsSecret(v)
  local f = rawget(_G, "issecretvalue")
  if type(f) ~= "function" then return false end
  local ok, r = pcall(f, v)
  return ok and r == true
end
ns.IsSecret = IsSecret

local function Print(msg)
  local cf = DEFAULT_CHAT_FRAME
  if cf and cf.AddMessage then cf:AddMessage("|cff1e90ff아제로스 비서|r: " .. tostring(msg)) end
end
ns.Print = Print

-- 오류가 나도 게임을 막지 않게 감쌉니다. 마지막 오류는 /비서 에 보입니다.
ns.errors = 0
local function Safe(where, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then
    ns.errors = ns.errors + 1
    ns.lastError = tostring(where) .. ": " .. tostring(err)
  end
  return ok, err
end
ns.Safe = Safe

-- 서비스 등록소 ---------------------------------------------------------------

local services = {}

function AC.Provide(name, svc)
  if type(name) ~= "string" or name == "" or type(svc) ~= "table" then return false end
  services[name] = svc
  AC.Publish("SERVICE_PROVIDED", name)
  return true
end

function AC.Get(name)
  return services[name]
end

function AC.Services()
  local out = {}
  for k in pairs(services) do out[#out + 1] = k end
  table.sort(out)
  return out
end

-- 이벤트 알림 -----------------------------------------------------------------

local subs = {}   -- [이벤트] = { fn, ... }

function AC.Subscribe(event, fn)
  if type(event) ~= "string" or type(fn) ~= "function" then return false end
  local list = subs[event] or {}
  subs[event] = list
  for _, f in ipairs(list) do if f == fn then return true end end
  list[#list + 1] = fn
  return true
end

function AC.Unsubscribe(event, fn)
  local list = subs[event]
  if not list then return false end
  for i, f in ipairs(list) do
    if f == fn then table.remove(list, i) return true end
  end
  return false
end

-- 받는 쪽 하나가 오류를 내도 다른 받는 쪽은 그대로 부릅니다.
function AC.Publish(event, ...)
  local list = subs[event]
  if not list then return 0 end
  local snap = {}
  for i, f in ipairs(list) do snap[i] = f end
  local n = 0
  for _, f in ipairs(snap) do
    if Safe("알림 " .. tostring(event), f, ...) then n = n + 1 end
  end
  return n
end

-- 저장 자료 -------------------------------------------------------------------

local DEFAULTS = { modules = {}, chars = {}, tags = {}, hub = {}, main = {} } -- (0.2.0) hub: 비서 창·미니맵 설정, (0.4.0) main: 통합 메인 창

-- 없으면 기본값을 채웁니다. 이미 있는 값은 지우지 않습니다.
-- 표여야 할 칸에 다른 값이 있으면 그 값을 "<칸>_old"로 옮겨 두고 새 표를 만듭니다.
local function InitDB()
  local db = rawget(_G, "AzerothCompanionDB")
  if type(db) ~= "table" then db = {} end
  AzerothCompanionDB = db
  for k, v in pairs(DEFAULTS) do
    if db[k] == nil then
      db[k] = Copy(v)
    elseif type(db[k]) ~= type(v) then
      if db[k .. "_old"] == nil then db[k .. "_old"] = db[k] end
      db[k] = Copy(v)
    end
  end
  if type(db.schema) ~= "number" then
    db.schema = AC.SCHEMA
  elseif db.schema < AC.SCHEMA then
    -- 예전 모양에서 올라옴: 지금은 바꿀 것이 없음. 나중에 바꿀 일이 생기면 여기서 "옮기기"만 합니다.
    db.schemaFrom = db.schema
    db.schema = AC.SCHEMA
  end
  -- 더 새 번호(낮은 버전으로 되돌림)는 그대로 둡니다.
  ns.db = db
  return db
end
ns.InitDB = InitDB

-- 모듈 ------------------------------------------------------------------------

local modules, moduleOrder = {}, {}
local loggedIn = false

local function Run(m, on)
  if m.running == on then return end
  local fn = on and m.onEnable or m.onDisable
  m.running = on
  if type(fn) == "function" then Safe("모듈 " .. m.id, fn, m.id) end
end

function AC.IsEnabled(id)
  local db = ns.db
  local m = modules[id]
  if m and m.locked then return true end -- (0.1.4) 끌 수 없는 모듈
  if db and type(db.modules) == "table" and db.modules[id] == false then return false end
  return true
end

function AC.RegisterModule(id, def)
  if type(id) ~= "string" or id == "" then return false end
  def = type(def) == "table" and def or {}
  local m = modules[id]
  if not m then
    m = { id = id }
    modules[id] = m
    moduleOrder[#moduleOrder + 1] = id
  end
  m.title = type(def.title) == "string" and def.title or id
  m.kind = def.kind == "pillar" and "pillar" or "option"
  m.onEnable = def.onEnable
  m.onDisable = def.onDisable
  m.addon = type(def.addon) == "string" and def.addon or nil          -- (0.1.3)
  m.version = type(def.version) == "string" and not IsSecret(def.version) and def.version or nil
  m.openSettings = type(def.openSettings) == "function" and def.openSettings or nil
  m.locked = def.toggle == false or nil                               -- (0.1.4)
  m.open = type(def.open) == "function" and def.open or nil          -- (0.2.0)
  m.slash = type(def.slash) == "string" and def.slash or nil
  m.noCombat = def.openInCombat == false or nil
  m.action = type(def.action) == "table" and type(def.action.run) == "function" and def.action or nil -- (0.2.1)
  m.category = type(def.category) == "string" and def.category or nil -- (0.4.0)
  if loggedIn and AC.IsEnabled(id) then Run(m, true) end
  return true
end

function AC.SetEnabled(id, on)
  local m = modules[id]
  if not m or not ns.db then return false end
  if m.locked then return false, "locked" end -- (0.1.4)
  on = on and true or false
  ns.db.modules[id] = on
  if loggedIn then Run(m, on) end
  AC.Publish("MODULE_CHANGED", id, on)
  return true
end

-- (0.1.3) 모듈 버전: 등록 때 준 글 → 그 애드온 폴더의 TOC(addon 또는 id, 없으면 "AzerothCompanion_"..id)
local function Meta(name, key)
  if not (GetMeta and type(name) == "string") then return nil end
  local ok, v = pcall(GetMeta, name, key)
  if ok and type(v) == "string" and v ~= "" and not IsSecret(v) then return v end
  return nil
end

local function ModuleVersion(m)
  return m.version or Meta(m.addon or m.id, "Version") or (not m.addon and Meta("AzerothCompanion_" .. m.id, "Version")) or nil
end

function AC.Modules()
  local out = {}
  for _, id in ipairs(moduleOrder) do
    local m = modules[id]
    out[#out + 1] = { id = id, title = m.title, kind = m.kind, enabled = AC.IsEnabled(id),
      version = ModuleVersion(m), addon = m.addon, hasSettings = m.openSettings ~= nil,
      toggle = not m.locked, hasOpen = m.open ~= nil, slash = m.slash, hasAction = m.action ~= nil,
      category = m.category }
  end
  return out
end

-- (0.1.3) 모듈이 등록 때 준 설정 창 열기 함수를 부릅니다(오류는 감쌈). 없으면 false
function AC.OpenModuleSettings(id)
  local m = modules[id]
  if not (m and m.openSettings) then return false end
  return Safe("모듈 설정 " .. tostring(id), m.openSettings, id) and true or false
end

-- (0.2.0) 모듈 창 열기(비서 창 [열기] 단추). 꺼진 모듈은 열지 않고, 보안 버튼이 든 창은 전투 중에 열지 않습니다.
function AC.OpenModule(id)
  local m = modules[id]
  if not (m and m.open) then return false, "none" end
  if not AC.IsEnabled(id) then return false, "off" end
  if m.noCombat and InCombatLockdown and InCombatLockdown() then return false, "combat" end
  if Safe("모듈 열기 " .. tostring(id), m.open, id) then return true end
  return false, "error"
end

-- (0.2.1) 모듈이 준 단추(예: 길잡이 [안내 정지]). 글은 그때그때 모듈에 묻고, 오류·비밀값이면 nil
function AC.ModuleActionLabel(id)
  local m = modules[id]
  if not (m and m.action) then return nil end
  if type(m.action.label) ~= "function" then return type(m.action.label) == "string" and m.action.label or nil end
  local ok, s = pcall(m.action.label, id)
  if ok and type(s) == "string" and s ~= "" and not IsSecret(s) then return s end
  return nil
end

function AC.RunModuleAction(id)
  local m = modules[id]
  if not (m and m.action) then return false, "none" end
  if not AC.IsEnabled(id) then return false, "off" end
  if Safe("모듈 단추 " .. tostring(id), m.action.run, id) then return true end
  return false, "error"
end

-- (0.2.0) 옛 상수팩 미니맵 단추(길잡이·전리품·매크로·버프) 숨김. 값이 없으면 숨김(2026-12-11 사용자 결정)
--   코어는 남의 단추를 직접 숨기지 않습니다. 각 애드온이 이 값을 읽고 자기 단추를 숨깁니다.
function AC.OldMinimapHidden()
  local hub = ns.db and ns.db.hub
  return not (type(hub) == "table" and hub.oldMinimap == false)
end

function AC.SetOldMinimapHidden(hide)
  if not (ns.db and type(ns.db.hub) == "table") then return false end
  ns.db.hub.oldMinimap = hide and true or false
  AC.Publish("OLD_MINIMAP_CHANGED", hide and true or false)
  return true
end

-- 상태 출력 (/비서 상태) -----------------------------------------------------------
-- 다른 파일이 ns.status에 { order = 숫자, fn = 줄 목록을 돌려주는 함수 }를 넣습니다.

ns.status = {}

local KIND_KO = { pillar = "주축", option = "옵션" }

-- (0.1.1) 다른 애드온·모듈이 /비서 상태에 줄을 붙입니다. 코어 파일들의 줄(order 20~40) 뒤에 오도록 기본 order는 100
AC.STATUS_MAX = 6
local statusSeq = 0
function AC.AddStatus(id, fn, order)
  if type(id) ~= "string" or id == "" then return false end
  if fn ~= nil and type(fn) ~= "function" then return false end
  for i = #ns.status, 1, -1 do
    if ns.status[i].ext == id then table.remove(ns.status, i) end
  end
  if fn == nil then return true end
  ns.status[#ns.status + 1] = { ext = id, order = tonumber(order) or 100, fn = function()
    local ok, got = pcall(fn)
    if not ok then
      ns.errors = ns.errors + 1
      ns.lastError = "상태 줄 " .. id .. ": " .. tostring(got)
      return nil
    end
    if type(got) == "string" then got = { got } end
    if type(got) ~= "table" then return nil end
    local out = {}
    for i = 1, math.min(#got, AC.STATUS_MAX) do out[i] = tostring(got[i]) end
    return out
  end }
  return true
end

-- (0.2.0) 한 모듈이 붙인 상태 줄만 (비서 창 카드)
function AC.ModuleStatus(id)
  local out = {}
  for _, s in ipairs(ns.status) do
    if s.ext == id then
      local ok, got = pcall(s.fn)
      if ok and type(got) == "table" then
        for _, l in ipairs(got) do out[#out + 1] = tostring(l) end
      end
    end
  end
  return out
end

local function StatusLines()
  local lines = {}
  lines[#lines + 1] = string.format("%s (자료 번호 %s)", AC.addonVersion, tostring(ns.db and ns.db.schema or "-"))
  local sv = AC.Services()
  lines[#lines + 1] = "서비스: " .. (#sv > 0 and table.concat(sv, ", ") or "없음")
  local ms = AC.Modules()
  if #ms == 0 then
    lines[#lines + 1] = "모듈: 아직 붙은 모듈이 없습니다."
  else
    lines[#lines + 1] = "모듈:"
    for _, m in ipairs(ms) do
      lines[#lines + 1] = string.format("  [%s] %s (%s, %s)", m.toggle == false and "항상" or (m.enabled and "켬" or "끔"), m.title, m.id, KIND_KO[m.kind] or m.kind)
    end
  end
  -- 같은 order면 넣은 순서 그대로 (table.sort는 안정 정렬이 아니라서 번호를 붙여 비교)
  for _, s in ipairs(ns.status) do
    if not s.seq then statusSeq = statusSeq + 1; s.seq = statusSeq end
  end
  table.sort(ns.status, function(a, b)
    if (a.order or 0) ~= (b.order or 0) then return (a.order or 0) < (b.order or 0) end
    return a.seq < b.seq
  end)
  for _, s in ipairs(ns.status) do
    local ok, got = pcall(s.fn)
    if ok and type(got) == "table" then
      for _, l in ipairs(got) do lines[#lines + 1] = tostring(l) end
    end
  end
  if ns.errors > 0 then
    lines[#lines + 1] = string.format("감싼 오류 %d번 (마지막: %s)", ns.errors, tostring(ns.lastError))
  end
  return lines
end
ns.StatusLines = StatusLines

local function Slash(msg)
  msg = tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local cmd, rest = msg:match("^(%S*)%s*(.-)$")
  if cmd == "도움" or cmd == "help" then
    Print("/비서 : 비서 창 열기(모든 기능을 한 창에서)")
    Print("/비서 옛창 : 예전 비서 창(모듈 카드) 열기")
    Print("/비서 상태 : 채팅창에 상태 보기")
    Print("/비서 설정 : 모듈 켬·끔 창 열기")
    Print("/비서 미니맵 : 비서 미니맵 단추 보이기·숨기기")
    Print("/비서 옛단추 : 길잡이·전리품·매크로·버프 미니맵 단추 보이기·숨기기")
    Print("/비서 모듈 <id> 켬/끔 : 모듈 켜고 끄기")
    Print("/비서 안내종료 : 비서가 건 길 안내 끄기")
    return
  end
  if cmd == "설정" or cmd == "config" then -- (0.1.3) 통합 설정 창 (Settings.lua)
    if ns.OpenSettings then Safe("설정 창", ns.OpenSettings) end
    return
  end
  if cmd == "모듈" or cmd == "module" then
    local id, onoff = rest:match("^(%S+)%s+(%S+)$")
    local on
    if onoff == "켬" or onoff == "on" then on = true elseif onoff == "끔" or onoff == "off" then on = false end
    if not id or on == nil then
      Print("쓰는 법: /비서 모듈 <id> 켬/끔")
    else
      local done, why = AC.SetEnabled(id, on)
      if done then
        Print(string.format("%s 모듈을 %s니다.", id, on and "켰습" or "껐습"))
      elseif why == "locked" then
        Print(id .. " 모듈은 끌 수 없습니다(항상 켬).")
      else
        Print("그런 모듈이 없습니다: " .. id)
      end
    end
    return
  end
  if cmd == "" or cmd == "창" or cmd == "hub" then -- (0.2.0) 비서 창. 채팅 상태는 /비서 상태
    -- (0.4.0) 통합 메인 창(MainWindow.lua). 설정의 "예전 비서 창으로 열기"가 켜져 있으면 예전 창(Hub.lua)
    if ns.OpenDefault then Safe("비서 창", ns.OpenDefault) elseif ns.OpenHub then Safe("비서 창", ns.OpenHub) end
    return
  end
  if cmd == "옛창" or cmd == "oldhub" then -- (0.4.0) 예전 비서 창은 그대로 둡니다
    if ns.OpenHub then Safe("비서 창", ns.OpenHub) end
    return
  end
  if cmd == "미니맵" or cmd == "minimap" then
    if ns.ToggleMinimap then Safe("미니맵 단추", ns.ToggleMinimap) end
    return
  end
  if cmd == "옛단추" or cmd == "oldminimap" then
    local hide = not AC.OldMinimapHidden()
    AC.SetOldMinimapHidden(hide)
    Print(hide and "길잡이·전리품·매크로·버프 미니맵 단추를 숨겼습니다." or "길잡이·전리품·매크로·버프 미니맵 단추를 다시 보입니다(각 애드온 설정대로).")
    return
  end
  if cmd == "안내종료" or cmd == "stop" then
    local cur = AC.Route and AC.Route.Current()
    if cur then
      AC.Route.Stop(cur.owner)
      Print("길 안내를 껐습니다.")
    else
      Print("비서가 건 길 안내가 없습니다.")
    end
    return
  end
  for i, l in ipairs(StatusLines()) do
    if i == 1 then Print(l) else
      local cf = DEFAULT_CHAT_FRAME
      if cf and cf.AddMessage then cf:AddMessage("  " .. l) end
    end
  end
end
ns.Slash = Slash

SLASH_AZEROTHCOMPANION1 = "/비서"
SLASH_AZEROTHCOMPANION2 = "/aac"
SlashCmdList["AZEROTHCOMPANION"] = Slash

-- 시작 ------------------------------------------------------------------------
-- 같은 폴더 파일이 DB 준비·접속 뒤에 할 일을 넣는 곳 (외부 애드온은 DB_READY / LOGIN 알림을 씁니다)

ns.onInit, ns.onLogin = {}, {}

local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
local function OnBoot(self, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 ~= ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    InitDB()
    for _, fn in ipairs(ns.onInit) do Safe("초기화", fn) end
    AC.Publish("DB_READY")
  elseif event == "PLAYER_LOGIN" then
    if not ns.db then InitDB() end
    loggedIn = true
    for _, id in ipairs(moduleOrder) do
      if AC.IsEnabled(id) then Run(modules[id], true) end
    end
    for _, fn in ipairs(ns.onLogin) do Safe("접속", fn) end
    AC.Publish("LOGIN")
  end
end
-- 코어 오류가 게임이나 다른 애드온을 막지 않게 이벤트 처리기 전체를 감쌉니다.
boot:SetScript("OnEvent", function(self, event, arg1) Safe("시작 " .. tostring(event), OnBoot, self, event, arg1) end)
