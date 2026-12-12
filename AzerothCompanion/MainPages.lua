-- (0.4.0) 통합 메인 창의 기본 페이지 (코어가 직접 가진 화면)
--   홈 › 요약          캐릭터·켜진 기능·가방·길 안내 카드, 모듈 소식, 오른쪽 정보 레일(B안)
--   각 메뉴 › 바로 가기 그 메뉴에 드는 모듈 카드(상태 줄·[열기]·[설정]·[켜기/끄기]·모듈 단추). 예전 비서 창 카드와 같은 일
--                      각 애드온이 자기 페이지를 등록하기 전까지(2단계), 모든 기능에 여기서 닿습니다.
--   설정 › 모듈        모든 모듈 카드 / 설정 › 화면  창 열 때·배율·위치·미니맵 단추·예전 창 스위치
--   각 애드온의 창·저장·명령은 바꾸지 않습니다.
local _, ns = ...
local AC = ns.AC
local Safe, Print = ns.Safe, ns.Print

local CARD_H, CARD_GAP = 104, 10

local KIND_KO = { pillar = "주축", option = "옵션" }
local SLASH_HINT = { ReagentSource = "/획득처", DungeonAssist = "/던전" }
local WHY_KO = {
  off = "꺼진 모듈이라 열지 않았습니다. [켜기]를 누르면 열 수 있습니다.",
  combat = "전투 중에는 이 창을 열 수 없습니다. 전투가 끝나면 다시 눌러 주세요.",
  none = "따로 여는 창이 없는 모듈입니다.",
  error = "창을 여는 중 오류가 났습니다. /비서 상태 맨 아래에 기록됩니다.",
}
ns.MAIN_WHY = WHY_KO

local function S() return ns.Skin end

local function Clean(v)
  if v == nil or (ns.IsSecret and ns.IsSecret(v)) then return nil end
  return v
end

local function StateOf(m)
  local T = S().T
  if m.toggle == false then return "항상 켬", T.accentText end
  if m.enabled then return "켬", T.success end
  return "꺼짐", T.muted
end

local function Tell(ok, why)
  if not ok and WHY_KO[why] then Print(WHY_KO[why]) end
end

-- 모듈 카드 목록 (바로 가기·설정 › 모듈) ------------------------------------------

local function Card(pg, i)
  local c = pg.cards[i]
  if c then return c end
  local s = S()
  local T = s.T
  c = s.Card(pg.frame, 300, CARD_H)
  c.title = s.Text(c, true, s.TYPE.titleM, T.text)
  c.title:SetPoint("TOPLEFT", c, "TOPLEFT", 12, -10)
  c.title:SetPoint("RIGHT", c, "RIGHT", -70, 0)
  pcall(c.title.SetWordWrap, c.title, false)
  c.pill = s.Pill(c)
  c.pill:SetPoint("TOPRIGHT", c, "TOPRIGHT", -10, -10)
  c.meta = s.Text(c, false, s.TYPE.caption, T.muted)
  c.meta:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -3)
  c.meta:SetPoint("RIGHT", c, "RIGHT", -12, 0)
  pcall(c.meta.SetWordWrap, c.meta, false)
  c.line = s.Text(c, false, s.TYPE.bodyS, T.text2)
  c.line:SetPoint("TOPLEFT", c.meta, "BOTTOMLEFT", 0, -5)
  c.line:SetPoint("RIGHT", c, "RIGHT", -12, 0)
  pcall(c.line.SetWordWrap, c.line, false)
  local function Btn(text, w, fn)
    local b = s.NewButton(c, text, "secondary", w, 24)
    b:SetScript("OnClick", function(self) Safe("메인 창 카드 단추", fn, self:GetParent().id) end)
    return b
  end
  c.open = Btn("열기", 56, function(id) Tell(AC.OpenModule(id)) end)
  c.set = Btn("설정", 52, function(id) AC.OpenModuleSettings(id) end)
  c.tog = Btn("끄기", 52, function(id) AC.SetEnabled(id, not AC.IsEnabled(id)) end)
  c.act = Btn("", 92, function(id)
    Tell(AC.RunModuleAction(id))
    if pg.refresh then pg.refresh(pg) end
  end)
  pg.cards[i] = c
  return c
end

local function DrawCard(c, m)
  local s = S()
  c.id = m.id
  c.title:SetText(m.title)
  local st, col = StateOf(m)
  s.SetPill(c.pill, st, col)
  local slash = m.slash or SLASH_HINT[m.id]
  c.meta:SetText(string.format("%s · %s%s", KIND_KO[m.kind] or m.kind or "", m.version and ("v" .. m.version) or "버전 모름",
    slash and (" · " .. slash) or ""))
  local lines = AC.ModuleStatus(m.id)
  local l1 = lines[1] or (m.hasOpen and "상태 줄 없음" or "창 없이 게임 화면(툴팁·지도 등)에 붙는 기능")
  c.line:SetText(lines[2] and (l1 .. "\n" .. lines[2]) or l1)
  c.open:SetShown(m.hasOpen and true or false)
  c.set:SetShown(m.hasSettings and true or false)
  c.tog:SetShown(m.toggle ~= false)
  c.tog:SetLabel(m.enabled and "끄기" or "켜기")
  local label = m.hasAction and AC.ModuleActionLabel(m.id) or nil
  c.act:SetShown(label ~= nil)
  if label then c.act:SetLabel(label) end
  local prev
  for _, b in ipairs({ c.open, c.set, c.tog, c.act }) do
    if b:IsShown() then
      b:ClearAllPoints()
      if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 12, 10) end
      prev = b
    end
  end
  c:Show()
end

local function LaunchPage(filter, empty)
  local page = {}
  function page.build(parent, pg)
    local s = S()
    pg.cards, pg.off = {}, 0
    pg.empty = s.Text(parent, false, s.TYPE.body, s.T.text2)
    pg.empty:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -4)
    pg.empty:SetText(empty)
    pg.more = s.Text(parent, false, s.TYPE.caption, s.T.muted)
    pg.more:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, -2)
    pg.more:SetJustifyH("RIGHT")
    parent:EnableMouseWheel(true)
    parent:SetScript("OnMouseWheel", function(_, d)
      pg.off = pg.off + ((d or 0) > 0 and -pg.cols or pg.cols)
      Safe("메인 창 카드 넘기기", page.refresh, pg)
    end)
  end
  function page.refresh(pg)
    local list = {}
    for _, m in ipairs(AC.Modules()) do
      if filter(m) then list[#list + 1] = m end
    end
    local bw, bh = ns.MainBodyWidth(), ns.MainBodyHeight() - 16
    pg.cols = bw >= 560 and 2 or 1
    local cw = math.floor((bw - CARD_GAP * (pg.cols - 1)) / pg.cols)
    local fit = math.max(1, math.floor((bh + CARD_GAP) / (CARD_H + CARD_GAP))) * pg.cols
    local maxOff = math.max(0, math.ceil((#list - fit) / pg.cols) * pg.cols)
    if pg.off > maxOff then pg.off = maxOff end
    if pg.off < 0 then pg.off = 0 end
    local n = 0
    for i, m in ipairs(list) do
      local slot = i - pg.off
      if slot >= 1 and slot <= fit then
        n = n + 1
        local c = Card(pg, n)
        c:SetSize(cw, CARD_H)
        local col, row = (slot - 1) % pg.cols, math.floor((slot - 1) / pg.cols)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", pg.frame, "TOPLEFT", col * (cw + CARD_GAP), -row * (CARD_H + CARD_GAP))
        DrawCard(c, m)
      end
    end
    for i = n + 1, #pg.cards do pg.cards[i]:Hide(); pg.cards[i].id = nil end
    pg.empty:SetShown(#list == 0)
    pg.more:SetText(#list > fit and string.format("%d개 중 %d~%d · 휠로 넘기기", #list, pg.off + 1, math.min(#list, pg.off + fit)) or "")
    pg.count = #list
  end
  return page
end
ns.MainLaunchPage = LaunchPage

-- 홈 › 요약 --------------------------------------------------------------------

local RAIL_LINKS = {
  { text = "퀘스트 길잡이 열기", show = function()
    for _, m in ipairs(AC.Modules()) do if m.id == "KQuestGuide" and m.hasOpen then return true end end
  end, run = function() Tell(AC.OpenModule("KQuestGuide")) end },
  { text = "모험 › 바로 가기", run = function() AC.OpenMain("adventure", "launch") end },
  { text = "모듈 켬·끔", run = function() AC.OpenMain("settings", "modules") end },
  { text = "화면 설정", run = function() AC.OpenMain("settings", "screen") end },
}

-- (0.5.0) 공통 페이지 틀(MainKit.lua)로 조립: 대시보드형 = 숫자 칸 3개 + 가운데 "모듈 소식" 목록 카드 + 오른쪽 레일
local function SummaryBuild(parent, pg)
  local K = ns.Kit
  local P = K.Dashboard(parent, { stats = 3, rail = true, title = "모듈 소식" })
  pg.P = P
  pg.stats = P.stats
  pg.rail = P.rail
  pg.news = K.List(P.main.body, {
    empty = "켜진 기능의 소식이 아직 없습니다.",
    titleW = 120,
    onSelect = function(it)
      local cat = AC.ModuleCategory(it.key)
      if cat then AC.OpenMain(cat, "launch") else AC.OpenMain("settings", "modules") end
    end,
  })
end

local function SummaryRefresh(pg)
  local s = S()
  local T = s.T
  -- 캐릭터 레일
  local name = Clean(UnitName and UnitName("player")) or "?"
  local level = Clean(UnitLevel and UnitLevel("player"))
  local className = Clean(UnitClass and (UnitClass("player")))
  local xp, xpMax = Clean(UnitXP and UnitXP("player")), Clean(UnitXPMax and UnitXPMax("player"))
  local pct = (tonumber(xp) and tonumber(xpMax) and xpMax > 0) and (xp / xpMax) or nil
  local links = {}
  for _, l in ipairs(RAIL_LINKS) do
    if not l.show or l.show() then links[#links + 1] = { l.text, l.run } end
  end
  pg.rail:Show({
    { cap = "캐릭터", title = name, text = string.format("%s레벨 %s\n%s", tostring(level or "?"), className or "",
      pct and string.format("경험치 %d%%", math.floor(pct * 100)) or "경험치 정보 없음"), bar = pct or 0 },
    { cap = "지금 있는 곳", title = Clean(GetZoneText and GetZoneText()) or "-" },
  }, links)

  -- 숫자 칸
  local on, all = 0, 0
  for _, m in ipairs(AC.Modules()) do
    all = all + 1
    if m.enabled then on = on + 1 end
  end
  pg.stats:Set(1, "켜진 기능", string.format("%d / %d", on, all), "설정 › 모듈에서 켬·끔")
  local me = AC.Character and AC.Character.GetCharacter and AC.Character.GetCharacter()
  local bags = me and me.bags
  if type(bags) == "table" and tonumber(bags.free) then
    pg.stats:Set(2, "가방 빈칸", tostring(bags.free), string.format("전체 %s칸", tostring(bags.slots or "?")),
      tonumber(bags.free) <= 4 and T.warning or nil)
  else
    pg.stats:Set(2, "가방 빈칸", "-", "가방을 아직 읽지 않았습니다")
  end
  local cur = AC.Route and AC.Route.Current and AC.Route.Current()
  if cur then
    local stop = type(cur.stop) == "table" and cur.stop or nil
    pg.stats:Set(3, "길 안내", string.format("%s / %s", tostring(cur.index or "?"), tostring(cur.count or "?")),
      (stop and (stop.title or stop.npc)) or tostring(cur.owner or ""), T.accentText)
  else
    pg.stats:Set(3, "길 안내", "없음", "비서가 건 안내가 없습니다")
  end

  -- 모듈 소식: 켜진 모듈의 첫 상태 줄
  local items = {}
  for _, m in ipairs(AC.Modules()) do
    if m.enabled then
      local lines = AC.ModuleStatus(m.id)
      if lines[1] then
        items[#items + 1] = { key = m.id, title = m.title, sub = lines[1], dot = m.kind == "pillar" and T.accent or T.info }
      end
    end
  end
  pg.news:SetItems(items, true)
  pg.newsCount = #items
end

-- 설정 › 화면 --------------------------------------------------------------------

local function HubDB()
  local db = ns.db
  if not db then return nil end
  if type(db.hub) ~= "table" then db.hub = {} end
  return db.hub
end

local SETTINGS = {
  { key = "start", label = "창 열 때", desc = "비서 창을 열면 어느 메뉴부터 보일지",
    choices = { { "마지막 메뉴", false }, { "항상 홈", true } },
    get = function() local d = ns.MainDB(); return d and d.startHome and true or false end,
    set = function(v) local d = ns.MainDB(); if d then d.startHome = v or nil end end },
  { key = "scale", label = "창 크기 배율", desc = "게임 UI 배율에 더해 이 창만 키우거나 줄입니다",
    choices = { { "90%", 0.9 }, { "100%", 1 }, { "110%", 1.1 } },
    get = function() local d = ns.MainDB(); return (d and tonumber(d.scale)) or 1 end,
    set = function(v) ns.MainSetScale(v) end },
  { key = "reset", label = "창 위치·크기", desc = "끌어 옮기고 오른쪽 아래 모서리로 크기를 바꿉니다",
    action = { "처음으로", function() ns.MainReset() end } },
  { key = "minimap", label = "비서 미니맵 단추", desc = "왼쪽 클릭 = 이 창, 오른쪽 클릭 = 설정 › 모듈",
    choices = { { "보임", false }, { "숨김", true } },
    get = function() local h = HubDB(); return h and h.minimapHide and true or false end,
    set = function(v)
      local h = HubDB()
      if h and (h.minimapHide and true or false) ~= v and ns.ToggleMinimap then ns.ToggleMinimap() end
    end },
  { key = "old", label = "옛 상수팩 미니맵 단추", desc = "길잡이·전리품·매크로·버프 단추(각 애드온 설정은 그대로)",
    choices = { { "숨김", true }, { "보임", false } },
    get = function() return AC.OldMinimapHidden() end,
    set = function(v) AC.SetOldMinimapHidden(v) end },
  { key = "legacy", label = "예전 비서 창으로 열기", desc = "/비서와 미니맵 단추가 예전 비서 창을 엽니다. /비서 옛창 으로는 언제나 열립니다",
    choices = { { "끔", false }, { "켬", true } },
    get = function() local d = ns.MainDB(); return d and d.legacy and true or false end,
    set = function(v) local d = ns.MainDB(); if d then d.legacy = v or nil end end },
}
ns.MAIN_SETTINGS = SETTINGS

-- (0.5.0) 공통 틀 설정형: 묶음 제목 + 설정 줄 카드
local SCREEN_GROUPS = {
  { title = "창", keys = { start = true, scale = true, reset = true } },
  { title = "미니맵 단추", keys = { minimap = true, old = true } },
  { title = "예전 창", keys = { legacy = true } },
}

local function ScreenBuild(parent, pg)
  local groups = {}
  for _, g in ipairs(SCREEN_GROUPS) do
    local defs = {}
    for _, def in ipairs(SETTINGS) do if g.keys[def.key] then defs[#defs + 1] = def end end
    groups[#groups + 1] = { title = g.title, defs = defs }
  end
  pg.P = ns.Kit.Settings(parent, { groups = groups, onChange = function() AC.MarkPageDirty("settings", "screen") end })
  pg.rows = pg.P.rows
end

local function ScreenRefresh(pg)
  pg.P.Refresh()
end

-- 등록 --------------------------------------------------------------------------

AC.RegisterPage("home", "summary", { title = "요약", order = 10, build = SummaryBuild, refresh = SummaryRefresh })
local LAUNCH_EMPTY = "이 메뉴에 드는 기능이 아직 설치되지 않았거나 켜지지 않았습니다. 설정 › 모듈에서 확인하세요."
for _, cat in ipairs({ "home", "adventure", "item", "craft", "growth" }) do
  local def = LaunchPage(function(m) return AC.ModuleCategory(m.id) == cat end, LAUNCH_EMPTY)
  AC.RegisterPage(cat, "launch", { title = "바로 가기", order = 900, build = def.build, refresh = def.refresh })
end
do
  local def = LaunchPage(function() return true end, "아직 비서에 붙은 모듈이 없습니다.")
  AC.RegisterPage("settings", "modules", { title = "모듈", order = 10, build = def.build, refresh = def.refresh })
end
AC.RegisterPage("settings", "screen", { title = "화면", order = 20, build = ScreenBuild, refresh = ScreenRefresh })

AC.Subscribe("CHARACTER_CHANGED", function() AC.MarkPageDirty("home", "summary") end)
AC.Subscribe("ROUTE_CHANGED", function() AC.MarkPageDirty("home", "summary") end)
AC.Subscribe("OLD_MINIMAP_CHANGED", function() AC.MarkPageDirty("settings", "screen") end)
