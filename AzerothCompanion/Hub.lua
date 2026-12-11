-- (0.2.0) 비서 창(허브): /비서 한 창에서 모든 상수팩 기능을 봅니다. 비서 미니맵 단추도 여기서 만듭니다.
--   왼쪽 = 메뉴(맨 위 "한눈에", 그다음 비서에 붙은 모듈 순서), 오른쪽 = 고른 모듈의 카드
--   카드: 이름·주축/옵션·버전·켬끔, 그 모듈의 /비서 상태 줄, [열기](모듈이 준 open)·[설정]·[켬/끔] 단추, 명령 안내
--   (0.2.1) 모듈이 준 단추 하나(action, 예: 길잡이 [안내 정지]/[안내 시작]). 보이는 단추만 차례로 놓음
--   각 애드온의 창·저장·명령은 그대로입니다. 허브는 그 창을 열어 주기만 합니다(2026-12-11 사용자 결정: 화면 먼저 하나로).
--   로드 때는 아무것도 만들지 않습니다. 창은 처음 열 때, 미니맵 단추는 접속(PLAYER_LOGIN) 때 만듭니다.
--   저장: AzerothCompanionDB.hub = { pos, last, minimapAngle, minimapHide, oldMinimap }
local _, ns = ...
local AC = ns.AC
local Safe = ns.Safe
local Print = ns.Print

local W, H = 620, 440
local NAV_W = 150
local NAV_H = 22
local TOP = 40
local PAD = 12
local MAX_LINES = 24        -- 카드에 보이는 상태 줄 수 (넘치면 "/비서 상태"로 전체)
local REFRESH = 2           -- 열려 있는 동안 상태 줄 새로 그리는 간격(초)
local OVERVIEW = "__overview"

local KIND_KO = { pillar = "주축", option = "옵션" }
-- 등록 때 slash를 주지 않은 옛 모듈의 명령 안내 (그 애드온을 고치지 않고 보여 주기만)
local SLASH_HINT = { ReagentSource = "/획득처 (아이템 툴팁·F12 창·월드맵 검색)", DungeonAssist = "/던전 (Forever Dungeon Routes 지도 위에 붙음)" }
local WHY_KO = {
  off = "꺼진 모듈이라 열지 않았습니다. [켬]을 누르면 열 수 있습니다.",
  combat = "전투 중에는 이 창을 열 수 없습니다. 전투가 끝나면 다시 눌러 주세요.",
  none = "따로 여는 창이 없는 모듈입니다.",
  error = "창을 여는 중 오류가 났습니다. /비서 상태 맨 아래에 기록됩니다.",
}

local win
local navRows = {}
local selected = OVERVIEW

local function Skin() return ns.Skin end

local function HubDB()
  local db = ns.db
  if not db then return nil end
  if type(db.hub) ~= "table" then db.hub = {} end
  return db.hub
end

local function Ink(fs, key)
  local S = Skin()
  if S and fs and fs.SetTextColor then
    local c = S.INK[key] or S.INK.text
    fs:SetTextColor(c[1], c[2], c[3])
  end
end

local function MakeButton(parent, text, w)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w or 64, 20)
  b:SetText(text)
  local S = Skin()
  if S then S.FlatButton(b) end
  return b
end

local function FindModule(id)
  for _, m in ipairs(AC.Modules()) do
    if m.id == id then return m end
  end
  return nil
end

-- 오른쪽 카드 -----------------------------------------------------------------

local function SetLines(lines)
  local shown, n = {}, #lines
  for i = 1, math.min(n, MAX_LINES) do shown[i] = lines[i] end
  if n > MAX_LINES then shown[#shown + 1] = string.format("… 외 %d줄 (/비서 상태로 전체 보기)", n - MAX_LINES) end
  win.body:SetText(#shown > 0 and table.concat(shown, "\n") or "")
end

local function OverviewLines()
  local lines = {}
  lines[1] = string.format("비서 %s · 모듈 %d개", AC.addonVersion, #AC.Modules())
  local all = ns.StatusLines and ns.StatusLines() or {}
  -- StatusLines 앞쪽(버전·서비스·모듈 목록)은 왼쪽 메뉴와 겹치므로 각 줄의 상태만 보여 줍니다.
  local skip = true
  for _, l in ipairs(all) do
    if skip then
      if not (l:find("^서비스: ") or l:find("^모듈") or l:find("^  %[") or l == all[1]) then skip = false end
    end
    if not skip then lines[#lines + 1] = l end
  end
  return lines
end

local function ShowOverview()
  win.head:SetText("한눈에")
  win.sub:SetText("왼쪽에서 기능을 고르면 상태와 [열기] 단추가 나옵니다.")
  SetLines(OverviewLines())
  win.open:Hide()
  win.set:Hide()
  win.tog:Hide()
  win.act:Hide()
  win.mods:Show()
  win.old:Show()
  win.old:SetText(AC.OldMinimapHidden() and "옛 미니맵 단추: 숨김" or "옛 미니맵 단추: 보임")
  win.hint:SetText("옛 미니맵 단추 = 길잡이·전리품·매크로·버프. 숨기면 비서 단추 하나만 남습니다(각 애드온 설정은 그대로).")
end

local function ShowModule(m)
  win.head:SetText(m.title)
  local state = m.toggle == false and "항상 켬" or (m.enabled and "켬" or "꺼짐")
  win.sub:SetText(string.format("%s · %s · %s", KIND_KO[m.kind] or m.kind, m.version and ("v" .. m.version) or "버전 모름", state))
  local lines = AC.ModuleStatus(m.id)
  if #lines == 0 then lines = { "이 모듈은 아직 상태 줄을 보내지 않았습니다." } end
  SetLines(lines)
  win.mods:Hide()
  win.old:Hide()
  win.open:SetShown(m.hasOpen and true or false)
  win.set:SetShown(m.hasSettings and true or false)
  win.tog:SetShown(m.toggle ~= false)
  win.tog:SetText(m.enabled and "끄기" or "켜기")
  -- (0.2.1) 모듈 단추: 글이 있을 때만. 보이는 단추만 왼쪽부터 차례로 놓습니다(빈칸 없이)
  local label = m.hasAction and AC.ModuleActionLabel(m.id) or nil
  win.act:SetShown(label ~= nil)
  if label then win.act:SetText(label) end
  local prev
  for _, b in ipairs({ win.open, win.set, win.tog, win.act }) do
    if b:IsShown() then
      b:ClearAllPoints()
      if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", win.sub, "BOTTOMLEFT", 0, -8) end
      prev = b
    end
  end
  local hint = {}
  local slash = m.slash or SLASH_HINT[m.id]
  if slash then hint[#hint + 1] = "명령: " .. slash end
  if not m.hasOpen then hint[#hint + 1] = "따로 여는 창이 없습니다. 기능은 게임 화면(툴팁·지도 등)에 붙어 있습니다." end
  win.hint:SetText(table.concat(hint, "\n"))
end

local function Refresh()
  if not win then return end
  local list = AC.Modules()
  local items = { { id = OVERVIEW, title = "한눈에" } }
  for _, m in ipairs(list) do items[#items + 1] = m end
  local S = Skin()
  for i, it in ipairs(items) do
    local r = navRows[i]
    if not r then
      r = CreateFrame("Button", nil, win)
      r:SetSize(NAV_W - 8, NAV_H)
      r:SetPoint("TOPLEFT", win, "TOPLEFT", 6, -(TOP + (i - 1) * NAV_H))
      r.bg = r:CreateTexture(nil, "BACKGROUND")
      r.bg:SetAllPoints(r)
      r.bar = r:CreateTexture(nil, "ARTWORK")
      r.bar:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
      r.bar:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
      r.bar:SetWidth(2)
      r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      r.text:SetPoint("LEFT", r, "LEFT", 10, 0)
      r.text:SetPoint("RIGHT", r, "RIGHT", -4, 0)
      r.text:SetJustifyH("LEFT")
      r.text:SetWordWrap(false)
      if S then S.SetFont(r.text, false, 12, "") end
      r:SetScript("OnClick", function(self)
        Safe("비서 창 메뉴", function()
          selected = self.id
          local d = HubDB()
          if d then d.last = self.id end
          Refresh()
        end)
      end)
      navRows[i] = r
    end
    r.id = it.id
    r.text:SetText(it.title)
    local on = it.id == selected
    if S then
      S.Solid(r.bg, { 1, 1, 1 }, on and 0.10 or 0)
      local a = S.Accent()
      S.Solid(r.bar, a, on and 1 or 0)
    end
    Ink(r.text, (it.id ~= OVERVIEW and it.enabled == false) and "off" or (on and "title" or "text"))
    r:Show()
  end
  for i = #items + 1, #navRows do navRows[i]:Hide(); navRows[i].id = nil end

  local m = selected ~= OVERVIEW and FindModule(selected) or nil
  if not m then selected = OVERVIEW end
  if m then ShowModule(m) else ShowOverview() end
end
ns.RefreshHub = Refresh -- 시험용

local function Build()
  local S = Skin()
  local f = CreateFrame("Frame", nil, UIParent) -- 전역 이름 없음(코어는 전역 프레임 이름을 만들지 않음)
  f:SetSize(W, H)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    local d = HubDB()
    if d then d.pos = { p, rp, x, y } end
  end)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  local nav = f:CreateTexture(nil, "BORDER")
  nav:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -(TOP - 6))
  nav:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
  nav:SetWidth(NAV_W)
  if S then
    S.Solid(bg, S.BG, 0.95)
    S.Solid(nav, { 0, 0, 0 }, 0.25)
    S.TopLine(f)
  end

  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.title:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -12)
  f.title:SetText("아제로스 비서")
  if S then S.Title(f.title, 15) end

  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetSize(22, 22)
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
  if S then S.FlatButton(close, "×") end
  close:SetScript("OnClick", function() f:Hide() end)

  local X = NAV_W + PAD
  f.head = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.head:SetPoint("TOPLEFT", f, "TOPLEFT", X, -TOP)
  if S then S.Title(f.head, 14) end

  f.sub = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  f.sub:SetPoint("TOPLEFT", f.head, "BOTTOMLEFT", 0, -4)
  f.sub:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
  f.sub:SetJustifyH("LEFT")
  if S then S.SetFont(f.sub, false, 11, "") end
  Ink(f.sub, "label")

  -- 단추 줄 (모듈: 열기·설정·켬끔 / 한눈에: 모듈 켬·끔 창·옛 미니맵 단추)
  f.open = MakeButton(f, "열기", 64)
  f.open:SetPoint("TOPLEFT", f.sub, "BOTTOMLEFT", 0, -8)
  f.open:SetScript("OnClick", function()
    Safe("비서 창 열기", function()
      local ok, why = AC.OpenModule(selected)
      if not ok and WHY_KO[why] then Print(WHY_KO[why]) end
    end)
  end)
  f.set = MakeButton(f, "설정", 56)
  f.set:SetPoint("LEFT", f.open, "RIGHT", 6, 0)
  f.set:SetScript("OnClick", function() Safe("비서 창 설정", AC.OpenModuleSettings, selected) end)
  f.tog = MakeButton(f, "끄기", 56)
  f.tog:SetPoint("LEFT", f.set, "RIGHT", 6, 0)
  f.tog:SetScript("OnClick", function()
    Safe("비서 창 켬·끔", function() AC.SetEnabled(selected, not AC.IsEnabled(selected)) end)
  end)
  f.act = MakeButton(f, "", 84) -- (0.2.1) 모듈이 준 단추
  f.act:SetPoint("LEFT", f.tog, "RIGHT", 6, 0)
  f.act:SetScript("OnClick", function()
    Safe("비서 창 모듈 단추", function()
      local ok, why = AC.RunModuleAction(selected)
      if not ok and WHY_KO[why] then Print(WHY_KO[why]) end
      if ns.RefreshHub then ns.RefreshHub() end
    end)
  end)
  f.mods = MakeButton(f, "모듈 켬·끔 창", 110)
  f.mods:SetPoint("TOPLEFT", f.sub, "BOTTOMLEFT", 0, -8)
  f.mods:SetScript("OnClick", function() if ns.OpenSettings then Safe("설정 창", ns.OpenSettings) end end)
  f.old = MakeButton(f, "옛 미니맵 단추: 숨김", 150)
  f.old:SetPoint("LEFT", f.mods, "RIGHT", 6, 0)
  f.old:SetScript("OnClick", function()
    Safe("옛 미니맵 단추", function() AC.SetOldMinimapHidden(not AC.OldMinimapHidden()) end)
  end)

  f.body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.body:SetPoint("TOPLEFT", f.sub, "BOTTOMLEFT", 0, -38)
  f.body:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
  f.body:SetJustifyH("LEFT")
  f.body:SetJustifyV("TOP")
  if S then S.SetFont(f.body, false, 12, "") end
  Ink(f.body, "text")

  f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  f.hint:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", X, 10)
  f.hint:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, 10)
  f.hint:SetJustifyH("LEFT")
  if S then S.SetFont(f.hint, false, 11, "") end
  Ink(f.hint, "label")

  local d = HubDB()
  local p = d and d.pos
  f:ClearAllPoints()
  if type(p) == "table" and p[1] then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 60) end
  if d and type(d.last) == "string" then selected = d.last end
  f.elapsed = 0
  f:SetScript("OnShow", function(self) self.elapsed = 0; Safe("비서 창 새로 그리기", Refresh) end)
  f:SetScript("OnUpdate", function(self, dt)
    self.elapsed = (self.elapsed or 0) + (tonumber(dt) or 0)
    if self.elapsed < REFRESH then return end
    self.elapsed = 0
    Safe("비서 창 새로 그리기", Refresh)
  end)
  f:Hide()
  return f
end

function ns.OpenHub(id)
  if not win then win = Build() end
  if type(id) == "string" then selected = id end
  if win:IsShown() and id == nil then win:Hide() return end
  win:Show()
  Refresh()
end
ns.HubFrame = function() return win end -- 시험용

-- 다른 모듈이 허브의 자기 카드를 열 때 (예: 나중에 각 애드온 명령에서)
function AC.OpenHub(id)
  Safe("비서 창", ns.OpenHub, id)
end

AC.Subscribe("MODULE_CHANGED", function()
  if win and win:IsShown() then Refresh() end
end)
AC.Subscribe("OLD_MINIMAP_CHANGED", function()
  if win and win:IsShown() then Refresh() end
end)

-- 비서 미니맵 단추 ------------------------------------------------------------
--   왼쪽 클릭 = 비서 창, 오른쪽 클릭 = 모듈 켬·끔 창, 끌기 = 위치 옮기기(각도 저장). /비서 미니맵으로 숨김

local mm
local atan2 = math.atan2 or math.atan

local function PlaceMinimap()
  local d = HubDB()
  if not (mm and Minimap) then return end
  local angle = math.rad((d and tonumber(d.minimapAngle)) or 225)
  local radius = (Minimap:GetWidth() / 2) + 5
  mm:ClearAllPoints()
  mm:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function BuildMinimap()
  if mm or not Minimap then return end
  local b = CreateFrame("Button", nil, Minimap)
  b:SetSize(31, 31)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  pcall(b.RegisterForClicks, b, "LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  local icon = b:CreateTexture(nil, "BACKGROUND")
  icon:SetSize(20, 20)
  icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
  icon:SetPoint("CENTER", b, "CENTER", 0, 1)
  local border = b:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  b:SetScript("OnClick", function(_, btn)
    if btn == "RightButton" then
      if ns.OpenSettings then Safe("설정 창", ns.OpenSettings) end
    else
      Safe("비서 창", ns.OpenHub)
    end
  end)
  b:SetScript("OnDragStart", function(self) self.dragging = true; if GameTooltip then GameTooltip:Hide() end end)
  b:SetScript("OnDragStop", function(self) self.dragging = false end)
  b:SetScript("OnUpdate", function(self)
    if not self.dragging then return end
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    local d = HubDB()
    if d and mx and cx then d.minimapAngle = math.deg(atan2(cy / scale - my, cx / scale - mx)) end
    PlaceMinimap()
  end)
  b:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("아제로스 비서", 1, 1, 1)
    GameTooltip:AddLine("왼쪽 클릭: 비서 창 (모든 기능)", 0.8, 0.8, 0.8)
    GameTooltip:AddLine("오른쪽 클릭: 모듈 켬·끔", 0.8, 0.8, 0.8)
    GameTooltip:AddLine("드래그: 위치 이동", 0.8, 0.8, 0.8)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  mm = b
  PlaceMinimap()
  local d = HubDB()
  if d and d.minimapHide then b:Hide() else b:Show() end
end
ns.MinimapButton = function() return mm end -- 시험용

function ns.ToggleMinimap()
  local d = HubDB()
  if not d then return end
  d.minimapHide = not d.minimapHide
  if mm then mm:SetShown(not d.minimapHide) end
  Print(d.minimapHide and "비서 미니맵 단추를 숨겼습니다. /비서 미니맵 으로 다시 보입니다." or "비서 미니맵 단추를 보입니다.")
end

ns.onLogin[#ns.onLogin + 1] = BuildMinimap
