-- 현황 화면 (고도화 5단계): [현황] 탭. 창을 처음 열면 이 화면입니다. UI.Open("home")
--   위: 고른 전문기술 이름·상태 배지, 큰 숙련도 숫자, 목표·진행률, 막대
--   칸 두 개: 안 배운 레시피 수 / 그중 획득처 미확인 수(추가 조사·상급자 추정·미검증·정보 없음)
--   다음 할 일 3줄: 체크리스트(Check.List)에서 아직 안 끝난 것
--   아래: 전문기술 줄(예전 메인 목록과 같은 글). 줄을 누르면 그 전문기술을 고름. [진단] 버튼
local _, ns = ...
if not ns.AC or not ns.UI then return end
local UI, Safe = ns.UI, ns.Safe

local PROF_ROWS = 4
local TODO_ROWS = 3
local UNKNOWN = { research = true, trainerGuess = true, unverified = true, none = true }

-- 상태 배지 글·색 이름
local BADGE_KO = { none = "목표 없음", done = "달성", learn = "배울 것 있음", mats = "재료 확보 필요", craft = "제작하기" }
local BADGE_INK = { none = "off", done = "good", learn = "warn", mats = "warn", craft = "blue" }

local function Box(p, x, label)
  local S = UI.Skin()
  local b = CreateFrame("Frame", nil, p)
  b:SetSize(192, 38)
  b:SetPoint("TOPLEFT", p, "TOPLEFT", x, -62)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(b)
  if S then S.Solid(bg, { 1, 1, 1 }, 0.04) end
  b.label = UI.NewText(b, false, 10, S and S.INK.label)
  b.label:SetPoint("TOPLEFT", b, "TOPLEFT", 8, -5)
  b.label:SetText(label)
  b.value = UI.NewText(b, true, 15)
  b.value:SetPoint("TOPLEFT", b, "TOPLEFT", 8, -18)
  return b
end

local function Build(f)
  local S = UI.Skin()
  local p = CreateFrame("Frame", nil, f)
  p:SetPoint("TOPLEFT", f, "TOPLEFT", 0, UI.TOP)
  p:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)

  p.name = UI.NewText(p, true, 14, S and S.INK.title)
  p.name:SetPoint("TOPLEFT", p, "TOPLEFT", 12, 0)
  p.badge = UI.NewText(p, true, 11)
  p.badge:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -2)
  p.badge:SetJustifyH("RIGHT")
  p.rank = UI.NewText(p, true, 22, S and S.INK.title)
  p.rank:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -20)
  p.goal = UI.NewText(p, false, 11, S and S.INK.label)
  p.goal:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -28)
  p.goal:SetJustifyH("RIGHT")
  p.bar = {}
  p.bar.track = p:CreateTexture(nil, "ARTWORK")
  p.bar.track:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -50)
  p.bar.track:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -50)
  p.bar.track:SetHeight(5)
  p.bar.fill = p:CreateTexture(nil, "OVERLAY")
  p.bar.fill:SetPoint("TOPLEFT", p.bar.track, "TOPLEFT", 0, 0)
  p.bar.fill:SetHeight(5)
  if S then
    S.Solid(p.bar.track, { 1, 1, 1 }, 0.08)
    S.Grad(p.bar.fill, S.GRAD[1], S.GRAD[3], 1)
  end

  p.unlearned = Box(p, 12, "안 배운 레시피")
  p.unknown = Box(p, 216, "그중 획득처 미확인")

  p.todoLabel = UI.NewText(p, true, 11, S and S.INK.label)
  p.todoLabel:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -108)
  p.todoLabel:SetText("다음 할 일")
  p.todo = {}
  for i = 1, TODO_ROWS do
    local t = UI.NewText(p, false, 11)
    t:SetPoint("TOPLEFT", p, "TOPLEFT", 20, -108 - i * 16)
    t:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -108 - i * 16)
    if t.SetWordWrap then t:SetWordWrap(false) end
    p.todo[i] = t
  end

  p.profLabel = UI.NewText(p, true, 11, S and S.INK.label)
  p.profLabel:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -170)
  p.profLabel:SetText("전문기술")
  p.rows = {}
  for i = 1, PROF_ROWS do
    local r = CreateFrame("Button", nil, p)
    r:SetHeight(15)
    r:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -170 - i * 16)
    r:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -170 - i * 16)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(r)
    if S then S.Solid(hl, { 1, 1, 1 }, 0.05) end
    r:SetScript("OnClick", function(self)
      if self.key ~= nil then
        UI.prof = self.key
        Safe("전문기술 고르기", UI.Refresh)
      end
    end)
    r.name = UI.NewText(r, true, 11)
    r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -2)
    r.name:SetWidth(96)
    if r.name.SetWordWrap then r.name:SetWordWrap(false) end
    r.value = UI.NewText(r, false, 11)
    r.value:SetPoint("TOPLEFT", r, "TOPLEFT", 108, -2)
    r.value:SetWidth(70)
    r.sub = UI.NewText(r, false, 10, S and S.INK.label)
    r.sub:SetPoint("TOPLEFT", r, "TOPLEFT", 180, -3)
    r.sub:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -3)
    r.sub:SetJustifyH("RIGHT")
    if r.sub.SetWordWrap then r.sub:SetWordWrap(false) end
    r:Hide()
    p.rows[i] = r
  end

  p.empty = UI.NewText(p, false, 12, S and S.INK.off)
  p.empty:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -4)
  p.empty:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -4)
  p.empty:SetText("아직 기록된 전문기술이 없습니다. 접속 직후라면 잠시 뒤 다시 열어 보세요.")

  p.note = UI.NewText(p, false, 10, S and S.INK.label)
  p.note:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 12, 12)
  p.note:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -96, 12)
  p.note:SetText("레시피는 전문기술 창을 열면 모입니다.")
  if p.note.SetWordWrap then p.note:SetWordWrap(false) end

  local diag = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  diag:SetSize(72, 20)
  diag:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 10)
  diag:SetText("진단")
  if S then S.FlatButton(diag) end
  diag:SetScript("OnClick", function() if ns.DiagRun then Safe("진단 버튼", ns.DiagRun) end end)
  p.diag = diag
  p:Hide()
  return p
end

-- 안 배운 레시피 수, 그중 획득처 미확인 수 (시험에서도 씀)
local function Counts(key)
  local R, K = ns.Recipes, ns.Know
  local list = R and R.List(key, "unlearned") or {}
  local unknown = 0
  if K then
    for _, e in ipairs(list) do if UNKNOWN[K.State(e.id)] then unknown = unknown + 1 end end
  end
  return #list, unknown
end

-- 상태 배지 + 다음 할 일 (시험에서도 씀) → 배지 이름, { 할 일 글 }
local function Todo(key)
  local P, C = ns.Plan, ns.Check
  local g = P and P.GetGoal(key)
  if not g then return "none", {} end
  local pr = P.Progress(key)
  if pr and pr.done then return "done", {} end
  local items = C and C.List(key) or {}
  local out, learn, mats = {}, false, false
  for _, e in ipairs(items) do
    if not e.done and e.kind ~= "goal" then
      if e.kind == "learn" or e.kind == "rank" then learn = true end
      if e.kind == "mat" then mats = true end
      out[#out + 1] = e.text .. (e.right and e.right ~= "" and (" · " .. e.right) or "")
    end
  end
  return learn and "learn" or mats and "mats" or "craft", out
end
ns.HomeCounts, ns.HomeTodo = Counts, Todo

local function Refresh(p)
  local S = UI.Skin()
  local list = UI.Profs()
  local key = UI.Prof()
  local prof = key ~= nil and ns.Char().profs[key]
  local has = type(prof) == "table"
  for _, fs in ipairs({ p.name, p.badge, p.rank, p.goal, p.todoLabel, p.profLabel }) do fs:SetShown(has) end
  p.unlearned:SetShown(has)
  p.unknown:SetShown(has)
  p.bar.track:SetShown(has)
  p.empty:SetShown(#list == 0)
  if has then
    p.name:SetText(prof.name or tostring(key))
    local v = tostring(prof.rank or "?") .. " / " .. tostring(prof.max or "?")
    if type(prof.bonus) == "number" and prof.bonus > 0 then v = v .. " (+" .. prof.bonus .. ")" end
    p.rank:SetText(v)
    local pr = ns.Plan and ns.Plan.Progress(key)
    if pr then
      p.goal:SetText(pr.done and string.format("목표 %d 달성", pr.target)
        or string.format("목표 %d · 남은 %d · %d%%", pr.target, pr.left, pr.pct))
      UI.SetBar(p.bar, (prof.rank or 0), pr.target, UI.W - 24)
    else
      p.goal:SetText("") -- 목표 없음은 오른쪽 위 배지가 알려 줌
      UI.SetBar(p.bar, prof.rank, prof.max, UI.W - 24)
    end
    local sum = ns.Recipes and ns.Recipes.Summary(key)
    if sum and sum.total then
      local n, unk = Counts(key)
      p.unlearned.value:SetText(string.format("%d개 / 전체 %d", n, sum.total))
      p.unknown.value:SetText(unk .. "개")
      if S then UI.Color(p.unknown.value, unk > 0 and S.INK.warn or S.INK.good) end
    else
      p.unlearned.value:SetText("아직 안 모임")
      p.unknown.value:SetText("-")
      if S then UI.Color(p.unknown.value, S.INK.off) end
    end
    local badge, todo = Todo(key)
    p.badge:SetText(BADGE_KO[badge])
    if S then UI.Color(p.badge, S.INK[BADGE_INK[badge]] or S.INK.text) end
    p.badgeKey = badge
    for i = 1, TODO_ROWS do
      local t = p.todo[i]
      if todo[i] then
        t:SetText("· " .. todo[i])
        if S then UI.Color(t, S.INK.text) end
      elseif i == 1 then
        t:SetText(badge == "none" and "· 목표 숙련도를 정하면 할 일이 나옵니다([계획] 탭)."
          or badge == "done" and "· 목표를 이뤘습니다. 새 목표를 정해 보세요."
          or "· 남은 준비가 없습니다. [계획] 탭 순서대로 만들면 됩니다.")
        if S then UI.Color(t, S.INK.off) end
      else
        t:SetText("")
      end
      t:SetShown(todo[i] ~= nil or i == 1)
    end
    if #todo > TODO_ROWS then p.todo[TODO_ROWS]:SetText("· " .. todo[TODO_ROWS] .. " 외 " .. (#todo - TODO_ROWS) .. "개") end
  else
    for i = 1, TODO_ROWS do p.todo[i]:Hide() end
  end

  -- 전문기술 줄 (예전 메인 목록과 같은 글)
  for i = 1, PROF_ROWS do
    local r, e = p.rows[i], list[i]
    if e then
      r.key = e.key
      r.name:SetText(e.gone and (e.name .. " (지금은 배우지 않음)") or e.name)
      UI.Color(r.name, S and (e.gone and S.INK.off or (e.key == key and S.INK.title or S.INK.text)))
      local v = tostring(e.rank or "?") .. " / " .. tostring(e.max or "?")
      if type(e.bonus) == "number" and e.bonus > 0 then v = v .. " (+" .. e.bonus .. ")" end
      r.value:SetText(v)
      local sub = UI.SourceText(e.source) .. " · " .. ns.Ago(e.seenAt)
      local sum = ns.Recipes and ns.Recipes.Summary(e.key)
      if sum and sum.total then
        sub = string.format("레시피 %d/%d · %s", sum.learnedN or 0, sum.total, sub)
      elseif not e.gone then
        sub = "레시피 아직 안 모임(이 전문기술 창을 한 번 열어 주세요) · " .. sub
      end
      local pr = ns.Plan and ns.Plan.Progress(e.key)
      if pr then
        sub = (pr.done and string.format("목표 %d 달성 · ", pr.target)
          or string.format("목표 %d · %d%% · ", pr.target, pr.pct)) .. sub
      end
      r.sub:SetText(sub)
      r:Show()
    else
      r.key = nil
      r:Hide()
    end
  end
end

UI.views.home = { Build = Build, Refresh = Refresh }
