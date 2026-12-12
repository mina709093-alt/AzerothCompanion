-- 재료 획득처 화면 (6단계): 계획 화면 [재료] 탭에서 재료 줄을 누르면 열립니다. UI.Open("source", { key = 전문기술, id = 아이템 })
--   구매 → 기타(채집·퀘스트 등) → 드랍(확률 높은 순) → 던전 보스 순서. 자료는 ReagentSource·LootAssist 공개 함수(Sources.lua).
--   7단계: 좌표가 확인된 줄을 누르면 코어 길 안내(Go.lua → Route.Go). 다른 대륙이면 좌표를 노랑으로(툴팁·아래 줄에 "대륙 이동 필요").
local _, ns = ...
if not ns.AC or not ns.UI or not ns.Sources then return end
local UI, Safe, Src = ns.UI, ns.Safe, ns.Sources

local ROWS = 9
local ROW_H = 22
local WHERE_W = 170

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
    -- 줄 = 버튼(7단계: 좌표가 확인된 줄만 눌림 → 길 안내). 왼쪽 = 무엇(방법·이름·확률), 오른쪽 = 어디(지역 좌표)
    local b = CreateFrame("Button", nil, p)
    b:SetHeight(ROW_H - 2)
    b:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -40 - (i - 1) * ROW_H)
    b:SetPoint("TOPRIGHT", p, "TOPRIGHT", -8, -40 - (i - 1) * ROW_H)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b)
    if S then S.Solid(hl, { 1, 1, 1 }, 0.06) end
    b:SetScript("OnClick", function(self)
      if self.stop and ns.Go then Safe("길 안내", ns.Go.To, self.stop) end
    end)
    b:SetScript("OnEnter", function(self)
      local tip = rawget(_G, "GameTooltip")
      if not (self.stop and tip and tip.SetOwner) then return end
      tip:SetOwner(self, "ANCHOR_RIGHT")
      tip:SetText(self.stop.title or "목적지")
      tip:AddLine(self.stop.place or "", 1, 1, 1)
      if self.travel then tip:AddLine(ns.Go.TRAVEL_KO[self.travel], 1, 0.82, 0) end
      tip:AddLine("누르면 길 안내를 시작합니다", 0.6, 0.85, 1)
      tip:Show()
    end)
    b:SetScript("OnLeave", function()
      local tip = rawget(_G, "GameTooltip")
      if tip and tip.Hide then tip:Hide() end
    end)
    local r = UI.NewText(b, false, 11)
    r:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -4)
    r:SetPoint("TOPRIGHT", b, "TOPRIGHT", -4 - WHERE_W, -4)
    if r.SetWordWrap then r:SetWordWrap(false) end
    r.where = UI.NewText(b, false, 11, S and S.INK.label)
    r.where:SetPoint("TOPRIGHT", b, "TOPRIGHT", -4, -4)
    r.where:SetWidth(WHERE_W)
    r.where:SetJustifyH("RIGHT")
    if r.where.SetWordWrap then r.where:SetWordWrap(false) end
    r.button = b
    p.rows[i] = r
  end

  p.foot = UI.NewText(p, false, 10, S and S.INK.label)
  p.foot:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 12, 10)
  p.foot:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 10)

  p:EnableMouseWheel(true)
  p:SetScript("OnMouseWheel", function(self, delta)
    self.offset = math.max(0, (self.offset or 0) - (delta > 0 and 1 or -1) * (ROWS - 1))
    Safe("획득처 넘기기", UI.Refresh)
  end)
  p:Hide()
  return p
end

local KIND_COLOR -- 구매 하늘색, 드랍 주황(ReagentSource 툴팁과 같은 색), 기타·보스 기본
local function Refresh(p, arg)
  local S = UI.Skin()
  if p.arg ~= arg then p.arg, p.offset = arg, 0 end
  KIND_COLOR = KIND_COLOR or { vendor = { 0.40, 0.85, 1.00 }, drop = { 1.00, 0.65, 0.25 } }
  local id = arg and arg.id
  local db = ns.db
  local name = (db and db.items[id]) or ("아이템 #" .. tostring(id))
  local c = ns.Stock and ns.Stock.Count(id) or { bags = 0, bank = 0, have = 0, alts = 0 }
  p.head:SetText(name .. " 획득처")
  local need
  local g = arg and ns.Plan and ns.Plan.GetGoal(arg.key)
  if g then
    local plan = ns.Plan.Build(arg.key, g.target, g.mode)
    for _, m in ipairs(plan and plan.mats or {}) do if m.id == id then need = m.n end end
  end
  local info = string.format("가방 %d · 은행 %d", c.bags, c.bank)
  if need then
    local short = need - c.have
    info = string.format("필요 %d · %s · %s", need, info, short > 0 and ("부족 " .. short) or "충분")
  end
  if (c.alts or 0) > 0 then info = info .. " · 다른 캐릭터 " .. c.alts end
  p.info:SetText(info)

  local list = Src.For(id)
  local maxOff = math.max(0, #list - ROWS)
  if p.offset > maxOff then p.offset = maxOff end
  local Go, clickN, farN = ns.Go, 0, 0
  for _, e in ipairs(list) do
    if Go and Go.StopForSource(e) then
      clickN = clickN + 1
      if Go.Travel(e.uiMap) == "continent" then farN = farN + 1 end
    end
  end
  for i = 1, ROWS do
    local r, e = p.rows[i], list[p.offset + i]
    local b = r.button
    b.stop, b.travel = nil, nil
    if e then
      -- 7단계: 좌표가 확인된 줄만 버튼(위치 미확인은 안 눌림). 다른 대륙이면 좌표를 노랑으로
      b.stop = Go and Go.StopForSource(e) or nil
      b.travel = b.stop and Go.Travel(b.stop.map) or nil
      b:EnableMouse(b.stop ~= nil)
      r:SetText(e.what)
      r.where:SetText(e.where) -- 좌표가 잘리지 않게 글은 그대로, 다른 대륙은 색·툴팁·아래 줄로 알림
      r.where:Show()
      local col = KIND_COLOR[e.kind] or (S and S.INK.text)
      if col then UI.Color(r, col) end
      if b.travel == "continent" then UI.Color(r.where, { 1.00, 0.82, 0.00 })
      elseif S then UI.Color(r.where, b.stop and S.INK.text or S.INK.off) end
      r:Show()
      b:Show()
    elseif i == 1 then
      b:EnableMouse(false)
      r:SetText((Src.Best(id)))
      r.where:SetText("")
      if S then UI.Color(r, S.INK.off) end
      r:Show()
      b:Show()
    else
      b:EnableMouse(false)
      r:SetText("")
      r:Hide()
      r.where:SetText("")
      r.where:Hide()
      b:Hide()
    end
  end
  p.clickN, p.farN = clickN, farN
  local av = Src.Available()
  local from = {}
  if av.rs then from[#from + 1] = "ReagentSource" end
  if av.la then from[#from + 1] = "LootAssist" end
  local src = #from > 0 and ("자료: " .. table.concat(from, "·")) or "자료 없음"
  if #list > 0 then
    local hint = clickN > 0 and "좌표 줄을 누르면 길 안내" or "좌표가 확인된 곳이 없습니다"
    if farN > 0 then hint = hint .. " · 노란 좌표는 다른 대륙(대륙 이동 필요)" end
    p.foot:SetText(string.format("%d-%d / %d · %s · %s", p.offset + 1, math.min(#list, p.offset + ROWS), #list, src, hint))
  else
    p.foot:SetText(src)
  end
end

UI.views.source = { Build = Build, Refresh = Refresh, detail = true }
