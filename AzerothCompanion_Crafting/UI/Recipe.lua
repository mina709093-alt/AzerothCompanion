-- 레시피 상세 화면 (고도화 4단계): 레시피 목록에서 줄을 누르면 열립니다. UI.Open("recipe", { key = 전문기술, id = 레시피 })
--   위: 레시피 이름·배움 여부, 획득 상태(Know.STATE_KO)·신뢰도, 회색 숙련도·재료
--   아래: 획득처 줄(Know.For). [A] = 게임에서 직접 봄(상급자 창·상인 창), [B] = Forever 빌드 자료(QuestieDB, 미검증)
--   상급자 추정 레시피는 이 전문기술 상급자 후보(Know.Trainers, 가르치는 범위 미확인)를 보여 줍니다.
--   좌표가 있는 줄을 누르면 코어 길 안내(Go.To). 다른 대륙이면 좌표를 노랑으로.
local _, ns = ...
if not ns.AC or not ns.UI or not ns.Know then return end
local UI, Safe, K = ns.UI, ns.Safe, ns.Know

local ROWS = 8 -- (고도화 5단계) 9 → 8, 아래에 메모 줄
local ROW_H = 22
local WHERE_W = 150

local GRADE_COLOR -- A 초록, B 하늘색, 추천 상급자 기본
local GRADE_KO = { A = "게임에서 직접 봄", B = "Forever 빌드 자료(미검증)" }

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
  p.mats = UI.NewText(p, false, 10, S and S.INK.label)
  p.mats:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -40)
  p.mats:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -40)
  if p.mats.SetWordWrap then p.mats:SetWordWrap(false) end

  p.rows = {}
  for i = 1, ROWS do
    local b = CreateFrame("Button", nil, p)
    b:SetHeight(ROW_H - 2)
    b:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -58 - (i - 1) * ROW_H)
    b:SetPoint("TOPRIGHT", p, "TOPRIGHT", -8, -58 - (i - 1) * ROW_H)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b)
    if S then S.Solid(hl, { 1, 1, 1 }, 0.06) end
    b:SetScript("OnClick", function(self)
      if self.stop and ns.Go then Safe("길 안내", ns.Go.To, self.stop) end
    end)
    b:SetScript("OnEnter", function(self)
      local tip = rawget(_G, "GameTooltip")
      if not (self.e and tip and tip.SetOwner) then return end
      tip:SetOwner(self, "ANCHOR_RIGHT")
      tip:SetText(self.e.what or "획득처")
      tip:AddLine(self.e.note or "", 1, 1, 1)
      if self.travel then tip:AddLine(ns.Go.TRAVEL_KO[self.travel], 1, 0.82, 0) end
      if self.stop then tip:AddLine("누르면 길 안내를 시작합니다", 0.6, 0.85, 1) end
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

  -- (고도화 5단계) 내 메모(Enter로 저장) + [정보 틀림] 표시. 이 컴퓨터에만 저장(Know.SetNote / ToggleBad)
  local ml = UI.NewText(p, false, 11, S and S.INK.label)
  ml:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -241)
  ml:SetText("메모")
  local eb = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
  eb:SetSize(240, 18)
  eb:SetPoint("TOPLEFT", p, "TOPLEFT", 46, -238)
  eb:SetAutoFocus(false)
  eb:SetMaxLetters(40)
  local function SaveNote(self)
    local id = p.arg and p.arg.id
    if id then Safe("메모 저장", K.SetNote, id, self:GetText() or "") end
    self:ClearFocus()
  end
  eb:SetScript("OnEnterPressed", SaveNote)
  eb:SetScript("OnEditFocusLost", function(self)
    local id = p.arg and p.arg.id
    local n = id and K.Note(id)
    if (self:GetText() or "") ~= ((n and n.text) or "") then Safe("메모 저장", K.SetNote, id, self:GetText() or "") end
  end)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  p.note = eb
  local bad = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  bad:SetSize(84, 18)
  bad:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -238)
  bad:SetText("정보 틀림")
  if S then S.FlatButton(bad) end
  bad:SetScript("OnClick", function()
    local id = p.arg and p.arg.id
    if id then Safe("틀림 표시", K.ToggleBad, id) end
  end)
  p.bad = bad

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

-- 획득처 한 줄 → { what, where, note, grade, uiMap, x, y, npc, enemy }
local function SourceEntry(s)
  local what = "[" .. (s.grade or "?") .. "] " .. (K.KIND_KO[s.kind] or "?") .. " · " .. (s.name or "?")
  local extra = {}
  if s.kind == "quest" and s.giver then extra[#extra + 1] = s.giver end
  if s.kind == "trainer" and s.skill then extra[#extra + 1] = "숙련도 " .. s.skill end
  if s.cost and ns.Trainer then extra[#extra + 1] = ns.Trainer.Money(s.cost) end
  if s.kind == "drop" and s.level then extra[#extra + 1] = "레벨 " .. s.level end
  if #extra > 0 then what = what .. " (" .. table.concat(extra, " · ") .. ")" end
  local where = s.kind == "world" and "" or K.Where(s)
  if s.enemy then where = where .. " · 다른 진영" end
  -- (0.19.0) 취합 자료·친구에게 받은 줄은 출처(via), 직접 모은 드랍·퀘스트 보상은 "직접 봄"
  return { what = what, where = where, note = s.via or GRADE_KO[s.grade] or "", grade = s.grade,
    uiMap = s.uiMap, x = s.x, y = s.y, npc = s.npc, name = s.name, enemy = s.enemy }
end

-- 화면에 보일 줄 목록 (시험에서도 씀) → 줄들, Know.For 결과
local function Entries(key, id, learned)
  local k = K.For(id)
  local out = {}
  for _, s in ipairs(k.sources) do out[#out + 1] = SourceEntry(s) end
  if k.state == "trainerGuess" and not learned then
    local list, need = K.Trainers(key, id)
    local tierKO = K.TIERS[need] and K.TIERS[need][1] or "?"
    out[#out + 1] = { what = "상급자 후보(" .. tierKO .. " 단계 이상) · 가르치는 범위 미확인", where = "", header = true,
      note = "이 레시피를 가르치는지 자료에 없습니다. 상급자 창을 열면 확인됩니다." }
    for _, t in ipairs(list) do
      out[#out + 1] = { what = "[B] " .. t.name .. " (" .. t.sub .. ")", where = K.Where(t), grade = "B",
        note = GRADE_KO.B .. " · 가르치는 범위 미확인", uiMap = t.uiMap, x = t.x, y = t.y, npc = t.npc, name = t.name }
    end
  end
  return out, k
end
ns.RecipeEntries = Entries

local function Refresh(p, arg)
  local S = UI.Skin()
  if p.arg ~= arg then p.arg, p.offset = arg, 0 end
  GRADE_COLOR = GRADE_COLOR or { A = { 0.40, 0.90, 0.40 }, B = { 0.40, 0.85, 1.00 } }
  local key, id = arg and arg.key, arg and arg.id
  local db = ns.db
  local r = db and db.recipes and db.recipes[id]
  if type(r) ~= "table" then
    p.head:SetText("레시피 #" .. tostring(id))
    p.info:SetText("레시피 기록이 없습니다.")
    p.mats:SetText("")
    for i = 1, ROWS do p.rows[i].button:Hide() end
    p.foot:SetText("")
    return
  end
  local set = ns.Char().recipes and ns.Char().recipes[key]
  local learned = type(set) == "table" and type(set.learned) == "table" and set.learned[id] == true
  p.head:SetText((r.name or ("레시피 #" .. id)) .. (learned and " · 배움" or " · 안 배움"))

  local list, k = Entries(key, id, learned)
  local info = "획득 정보: " .. (K.STATE_KO[k.state] or k.state)
  if k.grade then info = info .. " · 신뢰도 " .. k.grade end
  if r.gray then info = info .. " · 회색 " .. r.gray end
  local learnAt = ns.Trainer and ns.Trainer.LearnAt(id)
  if learnAt then info = info .. " · 배우는 숙련도 " .. learnAt end
  local note = K.Note(id)
  if note and note.bad then info = info .. " · 틀림 표시함" end
  p.info:SetText(info)
  if not (p.note.HasFocus and p.note:HasFocus()) then p.note:SetText(note and note.text or "") end
  local bfs = p.bad.GetFontString and p.bad:GetFontString()
  p.bad:SetText(note and note.bad and "틀림 해제" or "정보 틀림")
  if bfs and S then UI.Color(bfs, note and note.bad and S.INK.bad or S.INK.off) end
  local rg = {}
  for i, x in ipairs(type(r.reagents) == "table" and r.reagents or {}) do
    rg[i] = { id = x[1], n = x[2], name = db.items and db.items[x[1]] }
  end
  p.mats:SetText("재료: " .. (ns.ReagentText and ns.ReagentText(rg) or ""))

  local maxOff = math.max(0, #list - ROWS)
  if p.offset > maxOff then p.offset = maxOff end
  local Go, clickN = ns.Go, 0
  for _, e in ipairs(list) do if Go and Go.StopForSource(e) then clickN = clickN + 1 end end
  for i = 1, ROWS do
    local row, e = p.rows[i], list[p.offset + i]
    local b = row.button
    b.stop, b.travel, b.e = nil, nil, e
    if e then
      b.stop = (not e.header and Go) and Go.StopForSource(e) or nil
      b.travel = b.stop and Go.Travel(b.stop.map) or nil
      b:EnableMouse(true)
      row:SetText(e.what)
      row.where:SetText(e.where or "")
      local col = e.header and (S and S.INK.title) or (GRADE_COLOR[e.grade] or (S and S.INK.text))
      if col then UI.Color(row, col) end
      if b.travel == "continent" then UI.Color(row.where, { 1.00, 0.82, 0.00 })
      elseif S then UI.Color(row.where, b.stop and S.INK.text or S.INK.off) end
      row:Show()
      row.where:Show()
      b:Show()
    elseif i == 1 then
      b:EnableMouse(false)
      local txt = ns.Trainer and ns.Trainer.SourceText(id, key) or "획득처 정보가 없습니다."
      row:SetText(learned and "이미 배운 레시피입니다." or txt)
      row.where:SetText("")
      if S then UI.Color(row, S.INK.off) end
      row:Show()
      b:Show()
    else
      b:EnableMouse(false)
      row:SetText("")
      row:Hide()
      row.where:SetText("")
      row.where:Hide()
      b:Hide()
    end
  end
  p.clickN, p.list = clickN, list
  local legend = "[A] 직접 봄 · [B] 빌드 자료(미검증)"
  if #list > 0 then
    p.foot:SetText(string.format("%d-%d / %d · %s · %s", p.offset + 1, math.min(#list, p.offset + ROWS), #list, legend,
      clickN > 0 and "좌표 줄을 누르면 길 안내" or "좌표 없음"))
  else
    p.foot:SetText(legend)
  end
end

UI.views.recipe = { Build = Build, Refresh = Refresh, detail = true }
