-- (0.4.1) 통합 메인 창 2단계: 다른 애드온의 "기존 창"을 메인 창 페이지 안에 띄우기 (공개 함수 AC.EmbedWindow)
--   코어가 필요 없는 애드온(길잡이·전리품 도우미 등)이 자기 창을 그대로 두고 한 줄 등록만 하면 되게 만든 틀입니다.
--   · 창을 여는 기존 함수(명령·단추·메뉴가 부르는 것)를 바깥에서 감쌉니다. 창이 열리면 메인 창의 그 페이지를 열고,
--     창을 페이지에 붙입니다(AC.DockWindow: 제목 줄만큼 위로 올리고, 페이지 밖은 잘라 그리고, 페이지보다 크면 배율로 맞춤).
--   · 메인 창의 탭으로 그 페이지를 열면 여는 함수를 불러 창을 만들고 붙입니다. 못 열면 안내 글을 보입니다.
--   · 붙은 창을 그 창의 방식으로 닫으면(같은 명령을 다시 침, 작업 뒤 스스로 닫힘, ESC) 메인 창도 닫습니다.
--     부모(페이지)가 숨어서 안 보이게 된 것은 닫힘으로 치지 않습니다.
--   · 다른 페이지로 가거나 메인 창을 닫으면 창을 숨기고 떼어 둡니다(원래 자리·층·배율로). 그래서 예전 창 스위치를 켜면 바로 예전처럼.
--   · 보안 단추(SecureActionButton 등)가 든 창은 넣지 마세요. 메인 창이 전투 중에 닫히지 않게 됩니다.
-- 공개 함수 (AzerothCompanion.*)
--   EmbedWindow(def) → true/false
--     def = { cat, id, title, order, module, secure,
--             frame = "전역 창 이름" 또는 function() → 창, top = 올릴 제목 줄 높이, chrome = function(창) → 숨길 것들,
--             open = function() 창을 여는 함수, wrap = { { 표, "함수 칸" }, ... } 감쌀 여는 함수들(창을 처음 열 때 만드는 경우.
--             등록 때 창이 이미 있으면 창의 OnShow에 바로 고리를 걸어서 wrap 없이도 됨),
--             fit(기본 true), clip(기본 true), note = 창을 못 열었을 때 페이지에 보일 글,
--             (0.4.2) part = 작은 탭 이름(주면 cat·id 페이지 안의 작은 탭으로, MainParts.lua) + pageTitle·pageOrder,
--             center = true면 페이지보다 좁은 창을 가운데에,
--             redirect = false면 따로 연 창을 메인 창으로 옮기지 않음(메인 창 탭으로 열 때만 페이지 안에. 두 자리 창),
--             onDock = function(창, 붙음 true/false) 붙거나 뗀 뒤 부름(창이 페이지 폭에 맞춰 넓은 배치로 바꿀 때),
--             (0.4.4) stretch = function(창) → 넓게 펼 위젯 목록(AC.StretchRegions). fit = false와 같이 씀 }
--   (0.4.4) StretchRegions(창, 목록, 켬) → 바꾼 개수 · BackdropChrome(창) → chrome 목록에 넣을 백드롭 꾸러미
--   EmbedEnabled() → 지금 메인 창 안에 띄우는지(예전 창 스위치가 꺼져 있으면 true)
local _, ns = ...
local AC = ns.AC
local Safe = ns.Safe

local inside = false   -- 이 파일이 메인 창을 여는 중
local internal = false -- 이 파일이 창을 숨기는 중
local defs = {}

function AC.EmbedEnabled()
  return AC.UsesMainWindow() == true
end

local function FrameOf(def)
  if type(def.frame) == "function" then
    local ok, f = pcall(def.frame)
    return ok and type(f) == "table" and f or nil
  end
  local f = rawget(_G, def.frame)
  return type(f) == "table" and f or nil
end

local function PageShown(def)
  local shown, cat, id, part = AC.MainState()
  return shown and cat == def.cat and id == def.id and (def.part == nil or part == def.part)
end

local function Chrome(def, f)
  if type(def.chrome) ~= "function" then return nil end
  local ok, list = pcall(def.chrome, f)
  return ok and list or nil
end

-- (0.4.4) 넓게 펴기: 창의 왼쪽에 붙은 위젯(줄·설명 글·목록 바탕 등)에 오른쪽 점을 하나 더 걸어 창 폭만큼 늘림.
--   왼쪽 여백과 같은 오른쪽 여백. 첫 점이 창의 TOPLEFT·LEFT·BOTTOMLEFT일 때만(다른 위젯 기준이면 그대로). 떼면 원래 점·폭으로.
--   "큰 화면에 작은 창을 띄우지 않기"(AGENTS.md 0절)를 위해 창 파일을 고치지 않고 등록 한 줄(stretch)로 씀
local SIDE = { TOPLEFT = "TOPRIGHT", LEFT = "RIGHT", BOTTOMLEFT = "BOTTOMRIGHT" }
function AC.StretchRegions(f, list, on)
  local n = 0
  for _, r in ipairs(type(list) == "table" and list or {}) do
    if type(r) == "table" and r.GetPoint and r.SetPoint then
      if on and not r.acStretch then
        local np = r.GetNumPoints and r:GetNumPoints() or 1
        local p, rel, rp, x, y = r:GetPoint(1)
        if type(rel) == "number" then rel, rp, x, y = nil, p, rel, rp end -- SetPoint(p, x, y) 줄임 꼴
        if np == 1 and SIDE[p] and (rel == nil or rel == f) and (rp == nil or rp == p) then
          r.acStretch = { p, x or 0, y or 0, r.GetWidth and r:GetWidth() or nil }
          r:SetPoint(SIDE[p], f, SIDE[p], -(x or 0), y or 0)
          n = n + 1
        end
      elseif not on and r.acStretch then
        local g = r.acStretch
        r.acStretch = nil
        r:ClearAllPoints()
        r:SetPoint(g[1], f, g[1], g[2], g[3])
        if g[4] and g[4] > 0 then r:SetWidth(g[4]) end
        n = n + 1
      end
    end
  end
  return n
end

-- (0.4.4) 백드롭 창(BackdropTemplate)의 바탕·테두리를 chrome 목록에 넣는 꾸러미. 숨기면 색을 투명으로, 보이면 원래 색으로.
--   chrome = function(f) return { AzerothCompanion.BackdropChrome(f) } end
function AC.BackdropChrome(f)
  if type(f) ~= "table" or type(f.SetBackdropColor) ~= "function" then return nil end
  return { SetShown = function(_, on)
    if on then
      local g = f.acBackdrop
      if not g then return end
      f.acBackdrop = nil
      pcall(f.SetBackdropColor, f, g[1], g[2], g[3], g[4])
      if f.SetBackdropBorderColor then pcall(f.SetBackdropBorderColor, f, g[5], g[6], g[7], g[8]) end
    else
      if not f.acBackdrop then
        local g = {}
        if f.GetBackdropColor then g[1], g[2], g[3], g[4] = f:GetBackdropColor() end
        if f.GetBackdropBorderColor then g[5], g[6], g[7], g[8] = f:GetBackdropBorderColor() end
        for i = 1, 8 do if type(g[i]) ~= "number" then g[i] = (i % 4 == 0) and 1 or 0 end end
        f.acBackdrop = g
      end
      pcall(f.SetBackdropColor, f, 0, 0, 0, 0)
      if f.SetBackdropBorderColor then pcall(f.SetBackdropBorderColor, f, 0, 0, 0, 0) end
    end
  end }
end

local function Stretch(def, f, on)
  if type(def.stretch) ~= "function" then return end
  local ok, list = pcall(def.stretch, f)
  if ok then AC.StretchRegions(f, list, on) end
end

local function OnDock(def, f, on)
  Stretch(def, f, on)
  if type(def.onDock) == "function" then Safe("메인 창 붙이기 " .. def.cat .. "/" .. def.id, def.onDock, f, on) end
end

local function Dock(def, f)
  if not def.page then return end
  local changed = AC.DockWindow(f, def.page, def.top, Chrome(def, f), { fit = def.fit ~= false, clip = def.clip ~= false, center = def.center })
  if def.page.cNote then def.page.cNote:Hide() end
  if changed then OnDock(def, f, true) end
end

-- 따로 열린 창을 메인 창의 그 페이지로
local function Redirect(def, f)
  if inside or not AC.EmbedEnabled() then return end
  if f.acDocked and f.acDocked == def.page and PageShown(def) then return end
  if PageShown(def) then
    Dock(def, f)
    return
  end
  inside = true
  Safe("메인 창 " .. def.cat .. "/" .. def.id, ns.OpenMain, def.cat, def.id, def.part)
  inside = false
  -- 전투 중이라 secure 페이지가 미뤄졌으면 창은 숨겨 둠(전투 뒤 코어가 페이지를 열면 다시 엶)
  if not (f.acDocked and PageShown(def)) and f:IsShown() then
    internal = true
    f:Hide()
    internal = false
  end
end

local function Install(def, f)
  if f.acEmbedHooked or not f.HookScript then return end
  f.acEmbedHooked = true
  f:HookScript("OnShow", function(self)
    if def.redirect == false then return end -- (0.4.2) 따로 연 창은 그 자리에 둠(두 자리 창)
    if not inside and AC.EmbedEnabled() and not (self.acDocked and PageShown(def)) then Redirect(def, self) end
  end)
  f:HookScript("OnHide", function(self)
    if inside or internal or not self.acDocked then return end
    if self:IsShown() then return end -- 부모(페이지)가 숨어서 안 보이게 된 것
    if PageShown(def) then AC.CloseMain() end
  end)
end

-- 여는 함수 감싸기: 부른 뒤 창이 있으면 고리를 걸고, 열려 있으면 메인 창으로
local function Wrap(def, t, key)
  if type(t) ~= "table" or type(key) ~= "string" or type(t[key]) ~= "function" then return false end
  local mark = "__acEmbed_" .. key
  if rawget(t, mark) then return true end
  local orig = t[key]
  t[mark] = orig
  t[key] = function(...)
    local r1, r2, r3 = orig(...)
    local f = FrameOf(def)
    if f then
      Install(def, f)
      if f:IsShown() and AC.EmbedEnabled() then Redirect(def, f) end
    end
    return r1, r2, r3
  end
  return true
end

local function OnShow(def, pg)
  def.page = pg.frame
  local f = FrameOf(def)
  if f and f:IsShown() and not f.acDocked then
    Install(def, f)
    Dock(def, f) -- 따로 열린 창을 옮겨 오는 중
  elseif not (f and f.acDocked == def.page and f:IsShown()) then
    inside = true
    local ok = pcall(def.open)
    inside = false
    f = FrameOf(def)
    if f then
      Install(def, f)
      if f:IsShown() then Dock(def, f) end
    end
    if not ok then f = nil end
  end
  local docked = f ~= nil and f:IsShown() and f.acDocked == def.page
  if def.page.cNote then def.page.cNote:SetShown(not docked) end
end

local function OnHide(def)
  local f = FrameOf(def)
  if not (f and f.acDocked) then return end
  internal = true
  f:Hide()
  AC.DockWindow(f, nil, 0, Chrome(def, f))
  internal = false
  OnDock(def, f, false)
end

function AC.EmbedWindow(def)
  if type(def) ~= "table" or type(def.cat) ~= "string" or type(def.id) ~= "string" or type(def.open) ~= "function"
      or (type(def.frame) ~= "string" and type(def.frame) ~= "function") then
    return false
  end
  local d = {}
  for k, v in pairs(def) do d[k] = v end
  d.top = tonumber(d.top) or 0
  for _, w in ipairs(type(d.wrap) == "table" and d.wrap or {}) do
    if type(w) == "table" then Wrap(d, w[1], w[2]) end
  end
  local reg = {
    title = d.title,
    order = d.order,
    module = d.module,
    secure = d.secure,
    build = function(page)
      d.page = page
      local s = ns.Skin
      if s and s.Text and s.T then
        page.cNote = s.Text(page, false, s.TYPE.bodyS, s.T.muted)
        page.cNote:SetPoint("TOPLEFT", page, "TOPLEFT", 4, -8)
        page.cNote:SetText(type(d.note) == "string" and d.note or "이 화면을 열지 못했습니다. 채팅 창의 안내를 확인하세요.")
        page.cNote:SetWidth(420)
        page.cNote:Hide()
      end
    end,
    onShow = function(pg) OnShow(d, pg) end,
    onHide = function() OnHide(d) end,
    pageTitle = d.pageTitle,
    pageOrder = d.pageOrder,
  }
  local ok
  if d.part ~= nil then
    ok = type(AC.RegisterPagePart) == "function" and AC.RegisterPagePart(d.cat, d.id, d.part, reg) or false
  else
    ok = AC.RegisterPage(d.cat, d.id, reg)
  end
  if ok then
    defs[d.cat .. "/" .. d.id .. (d.part and ("/" .. d.part) or "")] = d
    -- 창이 이미 있으면(접속 때 만드는 창) 지금 고리를 걸어, 어떤 길로 열어도(f:Show) 메인 창으로 옮김
    local f = FrameOf(d)
    if f then Install(d, f) end
  end
  return ok
end

ns.EmbedDef = function(cat, id, part) return defs[cat .. "/" .. id .. (part and ("/" .. part) or "")] end -- 시험용
