-- 체크리스트 화면 (9단계): 계획 화면 위 [체크] 버튼으로 엽니다. UI.Open("check", 전문기술 키)
--   줄을 누르면 손 체크를 켜고 끕니다. 자동 체크는 가방·숙련도·레시피가 바뀌면 1초 뒤 맞춰집니다(Check.lua).
local _, ns = ...
if not ns.AC or not ns.UI or not ns.Check then return end
local UI, Safe, C = ns.UI, ns.Safe, ns.Check

local ROWS = 9
local ROW_H = 22
local RIGHT_W = 130
local DONE_COL = { 0.45, 0.85, 0.45 }

local function Build(f)
  local S = UI.Skin()
  local p = CreateFrame("Frame", nil, f)
  p:SetPoint("TOPLEFT", f, "TOPLEFT", 0, UI.TOP)
  p:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  p.offset = 0

  local back = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  back:SetSize(64, 18)
  back:SetPoint("TOPLEFT", p, "TOPLEFT", 12, 0)
  back:SetText("← 뒤로")
  if S then S.FlatButton(back) end
  back:SetScript("OnClick", function() Safe("뒤로", UI.Back) end)
  p.back = back

  p.head = UI.NewText(p, true, 12)
  p.head:SetPoint("LEFT", back, "RIGHT", 8, 0)
  p.head:SetPoint("RIGHT", p, "RIGHT", -12, 0)

  p.info = UI.NewText(p, false, 11, S and S.INK.label)
  p.info:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -24)
  p.info:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -24)

  p.rows = {}
  for i = 1, ROWS do
    local b = CreateFrame("Button", nil, p)
    b:SetHeight(ROW_H - 2)
    b:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -40 - (i - 1) * ROW_H)
    b:SetPoint("TOPRIGHT", p, "TOPRIGHT", -8, -40 - (i - 1) * ROW_H)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b)
    if S then S.Solid(hl, { 1, 1, 1 }, 0.06) end
    b:SetScript("OnClick", function(self)
      if self.id then Safe("손 체크", C.Toggle, p.key, self.id) end
    end)
    b.text = UI.NewText(b, false, 11)
    b.text:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -4)
    b.text:SetPoint("TOPRIGHT", b, "TOPRIGHT", -4 - RIGHT_W, -4)
    if b.text.SetWordWrap then b.text:SetWordWrap(false) end
    b.right = UI.NewText(b, false, 11, S and S.INK.label)
    b.right:SetPoint("TOPRIGHT", b, "TOPRIGHT", -4, -4)
    b.right:SetWidth(RIGHT_W)
    b.right:SetJustifyH("RIGHT")
    if b.right.SetWordWrap then b.right:SetWordWrap(false) end
    b:Hide()
    p.rows[i] = b
  end

  p.empty = UI.NewText(p, false, 12, S and S.INK.off)
  p.empty:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -48)
  p.empty:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -48)

  p.foot = UI.NewText(p, false, 10, S and S.INK.label)
  p.foot:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 12, 10)
  p.foot:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 10)

  p:EnableMouseWheel(true)
  p:SetScript("OnMouseWheel", function(self, delta)
    self.offset = math.max(0, (self.offset or 0) - (delta > 0 and 1 or -1) * (ROWS - 1))
    Safe("체크리스트 넘기기", UI.Refresh)
  end)
  p:Hide()
  return p
end

local function Refresh(p, key)
  local S = UI.Skin()
  if p.key ~= key then p.key, p.offset = key, 0 end
  local prof = ns.Char().profs[key]
  p.head:SetText((type(prof) == "table" and prof.name or tostring(key)) .. " 체크리스트")
  local items, done, total = C.List(key)
  if not items then
    p.info:SetText("")
    p.empty:SetText(done or "")
    p.empty:Show()
    for i = 1, ROWS do p.rows[i]:Hide() end
    p.foot:SetText("")
    return
  end
  p.empty:Hide()
  p.info:SetText(string.format("진행 %d / %d · 목표 %d", done, total, ns.Plan.GetGoal(key).target))
  local maxOff = math.max(0, #items - ROWS)
  if p.offset > maxOff then p.offset = maxOff end
  for i = 1, ROWS do
    local b, e = p.rows[i], items[p.offset + i]
    if e then
      b.id = e.id
      local mark = e.done and (e.manual and not e.auto and "[손 체크] " or "[완료] ") or "[할 일] "
      b.text:SetText(mark .. e.text)
      b.right:SetText(e.right or "")
      if e.done then UI.Color(b.text, DONE_COL) elseif S then UI.Color(b.text, S.INK.text) end
      b:Show()
    else
      b.id = nil
      b:Hide()
    end
  end
  p.foot:SetText(string.format("%d-%d / %d · 줄을 누르면 손 체크 켜기·끄기 · 자동 체크는 가방·숙련도·레시피가 바뀌면 맞춰집니다",
    p.offset + 1, math.min(#items, p.offset + ROWS), #items))
end

UI.views.check = { Build = Build, Refresh = Refresh, detail = true }
