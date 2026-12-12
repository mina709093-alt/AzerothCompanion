-- (0.6.0) 늘 보이는 한 줄 띠: 창을 열지 않아도 "다음 할 일 · 다음 레벨 · 노릴 템"을 보여 줍니다(글은 Line.lua).
--   · 이름 없는 단추 하나(보안 프레임 아님). 화면 위쪽 가운데(특별 안내 띠 아래). 끌어서 옮기면 db.ui.linePos에 저장
--   · 누르면 상황 비서 창, 마우스를 올리면 칸별 글과 노릴 템 툴팁
--   · 5초마다 글을 새로 읽음(서비스 호출은 Line.lua에서 pcall). 접속 때 채팅 없음
--   · 끄기: /상황 한줄 끄기 (db.line = false). 모듈이 꺼져도 숨김
local _, ns = ...
if not ns.AC then return end
local Safe = ns.Safe
local UI = ns.UI

local LU = {}
ns.LineUI = LU
LU.EVERY = 5
LU.MAX_W = 420

local bar

local function Build()
  local S = UI.Skin()
  local b = CreateFrame("Button", nil, UIParent)
  -- (시각 QA 2026-12-11) 한 줄은 늘 떠 있는 안내라 LOW: 열어 둔 창(길잡이 파티 창 등)의 제목을 덮지 않고 창 뒤로 갑니다
  b:SetFrameStrata("LOW")
  b:SetClampedToScreen(true)
  b:SetMovable(true)
  b:EnableMouse(true)
  b:RegisterForDrag("LeftButton")
  b:RegisterForClicks("LeftButtonUp")
  b:SetScript("OnDragStart", function(self) self.dragged = true self:StartMoving() end)
  b:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    if ns.db and type(ns.db.ui) == "table" then ns.db.ui.linePos = { p, rp, x, y } end
  end)
  S.Strip(b, { maxW = LU.MAX_W })   -- (0.9.3) 공통 얇은 띠(코어 0.5.6 Skin)
  b:SetScript("OnClick", function(self)
    if self.dragged then self.dragged = nil return end
    if ns.UI and ns.UI.Toggle then Safe("창", ns.UI.Toggle) end
  end)
  b:SetScript("OnEnter", function(self)
    local GT = rawget(_G, "GameTooltip")
    if not GT then return end
    pcall(function()
      local P = self.parts or {}
      if P.itemID then UI.ItemTip(self, P.itemID) else GT:SetOwner(self, "ANCHOR_BOTTOM") GT:ClearLines() end
      GT:AddLine(" ")
      GT:AddLine("상황 비서 한 줄", 1, 0.82, 0)
      for _, k in ipairs({ "quest", "xp", "item" }) do
        if P[k] then GT:AddLine(P[k], 1, 1, 1, true) end
      end
      GT:AddLine("누르면 상황 비서 창 · 끌어서 옮김 · /상황 한줄 끄기", 0.66, 0.66, 0.66, true)
      GT:Show()
    end)
  end)
  b:SetScript("OnLeave", function() UI.HideTip() end)
  local p = ns.db and type(ns.db.ui) == "table" and ns.db.ui.linePos
  b:ClearAllPoints()
  if type(p) == "table" and p[1] then b:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else b:SetPoint("TOP", UIParent, "TOP", 0, -92) end
  b:Hide()
  return b
end

-- 글을 다시 읽고 보이기·숨기기
function LU.Refresh()
  local want = ns.enabled and ns.Line and ns.Line.On()
  if not want then
    if bar then bar:Hide() end
    return
  end
  local parts = ns.Line.Parts()
  local text = ns.Line.Text(parts)
  if not text then
    if bar then bar:Hide() end
    return
  end
  local S = UI.Skin()
  if not (S and S.Strip) then return end   -- 코어가 0.5.6보다 오래되면 띠 없이(코어와 같이 업데이트)
  bar = bar or Build()
  bar.parts = parts
  if not bar:IsShown() then bar:Show() end
  -- (0.9.5) 다음 레벨 시간은 덧글 자리에: 길면 퀘스트 이름 끝만 줄고 시간은 잘리지 않음
  if parts.quest and parts.xp then bar:SetLine(parts.quest, parts.xp) else bar:SetLine(text) end
end

function LU.Frame() return bar end

-- 5초마다 (접속 뒤부터)
local drv = CreateFrame("Frame")
local acc = 0
local function Tick(_, el)
  acc = acc + (el or 0)
  if acc < LU.EVERY then return end
  acc = 0
  Safe("한 줄", LU.Refresh)
end
ns.onLogin[#ns.onLogin + 1] = function()
  acc = LU.EVERY -- 첫 틱에 바로
  drv:SetScript("OnUpdate", Tick)
end
