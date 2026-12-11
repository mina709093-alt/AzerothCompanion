-- (0.1.3) 통합 설정 창: /비서 설정
--   비서에 붙은 모듈(주축·옵션) 목록, 모듈마다 [켬]/[끔], 버전, 모듈이 준 [설정] 단추(openSettings)
--   모듈을 끄면 그 모듈의 기능이 쉽니다(옵션 모듈도 마찬가지). 비서가 없으면 기존 애드온은 혼자 동작합니다.
--   부품 애드온이 자기 설정 창을 따로 키우지 않아도 되게 한곳에 모으는 것이 목적입니다.
--   이름 없는 프레임이고, 로드 때는 만들지 않습니다(처음 열 때 만듦). 위치는 AzerothCompanionDB.settingsPos.
local _, ns = ...
local AC = ns.AC
local Safe = ns.Safe

local W = 400
local ROW_H = 24
local TOP = 40          -- 제목 아래 목록 시작
local FOOT = 34         -- 맨 아래 단추 자리 (안내 글은 목록 바로 아래, 높이는 글자 높이만큼)

local KIND_KO = { pillar = "주축", option = "옵션" }

local win
local rows = {}

local function Skin() return ns.Skin end

local function SetOnOff(b, on)
  b:SetText(on and "켬" or "끔")
  local fs = b.GetFontString and b:GetFontString()
  if fs and fs.SetTextColor then
    if on then fs:SetTextColor(0.45, 0.85, 0.45) else fs:SetTextColor(0.6, 0.6, 0.6) end
  end
end

local function MakeRow(i)
  local S = Skin()
  local r = CreateFrame("Frame", nil, win)
  r:SetSize(W - 24, ROW_H)
  r:SetPoint("TOPLEFT", win, "TOPLEFT", 12, -(TOP + (i - 1) * ROW_H))

  local tog = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
  tog:SetSize(40, 18)
  tog:SetPoint("LEFT", r, "LEFT", 0, 0)
  if S then S.FlatButton(tog) end
  tog:SetScript("OnClick", function(self)
    Safe("설정 창 켬·끔", function()
      local id = self:GetParent().id
      if id then AC.SetEnabled(id, not AC.IsEnabled(id)) end
    end)
  end)
  r.tog = tog

  local set = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
  set:SetSize(44, 18)
  set:SetPoint("RIGHT", r, "RIGHT", 0, 0)
  set:SetText("설정")
  if S then S.FlatButton(set) end
  set:SetScript("OnClick", function(self)
    Safe("설정 창 모듈 설정", function()
      local id = self:GetParent().id
      if id then AC.OpenModuleSettings(id) end
    end)
  end)
  r.set = set

  r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  r.name:SetPoint("LEFT", tog, "RIGHT", 8, 0)
  r.name:SetWidth(150) -- 긴 이름은 "…"로 줄여 옆 정보와 겹치지 않게
  r.name:SetJustifyH("LEFT")
  r.name:SetWordWrap(false)
  if S then
    S.SetFont(r.name, true, 12, "")
    r.name:SetTextColor(S.INK.text[1], S.INK.text[2], S.INK.text[3])
  end

  r.info = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  r.info:SetPoint("LEFT", r.name, "RIGHT", 8, 0)
  r.info:SetPoint("RIGHT", set, "LEFT", -6, 0)
  r.info:SetJustifyH("LEFT")
  r.info:SetWordWrap(false)
  if S then
    S.SetFont(r.info, false, 11, "")
    r.info:SetTextColor(S.INK.label[1], S.INK.label[2], S.INK.label[3])
  end
  return r
end

local function Refresh()
  if not win then return end
  local list = AC.Modules()
  for i, m in ipairs(list) do
    local r = rows[i] or MakeRow(i)
    rows[i] = r
    r.id = m.id
    if m.toggle == false then -- (0.1.4) 끌 수 없는 모듈: 단추는 "항상", 누를 수 없음
      r.tog:SetText("항상")
      if r.tog.Disable then r.tog:Disable() end
    else
      if r.tog.Enable then r.tog:Enable() end
      SetOnOff(r.tog, m.enabled)
    end
    r.name:SetText(m.title)
    r.info:SetText(string.format("%s · %s%s", KIND_KO[m.kind] or m.kind, m.version and ("v" .. m.version) or "버전 모름",
      m.enabled and "" or " · 꺼짐"))
    r.set:SetShown(m.hasSettings and true or false)
    r:Show()
  end
  for i = #list + 1, #rows do rows[i]:Hide(); rows[i].id = nil end
  win.empty:SetShown(#list == 0)
  local n = math.max(#list, 1)
  -- 안내 글은 목록 바로 아래에 붙이고, 줄바꿈된 글자 높이만큼 창을 늘림 (목록과 겹치지 않게)
  local listH = TOP + n * ROW_H
  win.note:ClearAllPoints()
  win.note:SetPoint("TOPLEFT", win, "TOPLEFT", 12, -(listH + 8))
  win.note:SetPoint("TOPRIGHT", win, "TOPRIGHT", -12, -(listH + 8))
  local noteH = win.note.GetStringHeight and win.note:GetStringHeight()
  if type(noteH) ~= "number" or noteH < 12 then noteH = 28 end
  win:SetHeight(listH + 8 + noteH + 6 + FOOT)
end
ns.RefreshSettings = Refresh -- 시험용

local function Build()
  local S = Skin()
  local f = CreateFrame("Frame", nil, UIParent)
  f:SetSize(W, TOP + ROW_H + 40 + FOOT)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    if ns.db then ns.db.settingsPos = { p, rp, x, y } end
  end)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  if S then
    S.Solid(bg, S.BG, 0.95)
    S.TopLine(f)
  end

  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -12)
  f.title:SetText("아제로스 비서 · 모듈")
  if S then S.Title(f.title, 15) end

  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetSize(22, 22)
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
  if S then S.FlatButton(close, "×") end
  close:SetScript("OnClick", function() f:Hide() end)

  f.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  f.empty:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -(TOP + 4))
  f.empty:SetText("아직 붙은 모듈이 없습니다.")
  if S then S.SetFont(f.empty, false, 12, "") end

  f.note = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  f.note:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -(TOP + ROW_H + 8)) -- Refresh에서 목록 길이에 맞춰 다시 붙임
  f.note:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -(TOP + ROW_H + 8))
  f.note:SetJustifyH("LEFT")
  f.note:SetJustifyV("TOP")
  f.note:SetText("끄면 그 모듈의 기능이 쉽니다(툴팁·창·안내 등). 다시 켜면 바로 돌아옵니다.\n비서를 지우면 기존 상수팩 애드온은 예전처럼 혼자 동작합니다.")
  if S then
    S.SetFont(f.note, false, 11, "")
    f.note:SetTextColor(S.INK.label[1], S.INK.label[2], S.INK.label[3])
  end

  local st = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  st:SetSize(140, 18)
  st:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 8)
  st:SetText("채팅창에 상태 보기")
  if S then S.FlatButton(st) end
  st:SetScript("OnClick", function() if ns.Slash then Safe("상태 보기", ns.Slash, "상태") end end)

  local p = ns.db and ns.db.settingsPos
  f:ClearAllPoints()
  if type(p) == "table" and p[1] then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 80) end
  f:SetScript("OnShow", function() Safe("설정 창 새로 그리기", Refresh) end)
  f:Hide()
  return f
end

function ns.OpenSettings()
  if not win then win = Build() end
  if win:IsShown() then win:Hide() return end
  win:Show()
  Refresh()
end
ns.SettingsFrame = function() return win end -- 시험용

-- 켬·끔이 바뀌면(명령으로 바꿔도) 열린 창을 새로 그림
AC.Subscribe("MODULE_CHANGED", function()
  if win and win:IsShown() then Refresh() end
end)
