-- 업데이트 내역 (상수팩 업데이트 안내 창에 표시됨). 새 버전이 위로 오게 적습니다.
--   이 애드온은 SangsuPack.lua를 따로 넣지 않고, 먼저 읽히는 코어(AzerothCompanion)의 것을 씁니다. 코어가 없으면 내역만 빠집니다.
local ADDON = ...
local SP = rawget(_G, "SangsuPack")
if type(SP) ~= "table" or type(SP.RegisterChangelog) ~= "function" then return end
if type(SP.Register) == "function" then SP:Register(ADDON) end

SP:RegisterChangelog(ADDON, {
  { ver = "1.0.0",
    "새 기능 숲 시야: 그늘숲·잿빛 골짜기 같은 숲 지역에 들어가면 풀을 줄이고, 카메라가 나무에 당겨지지 않게 하고, 캐릭터 실루엣·외곽선·머리 아이콘을 켭니다.",
    "숲에 들어가는 순간 카메라를 15야드로 한 번 당기고, 숲을 나가면 들어가기 전 거리와 그래픽 값으로 되돌립니다. 숲 안에서 휠로 바꾼 거리는 그대로 둡니다.",
    "비서 창 설정 › 모듈 또는 모험 › 바로 가기의 '숲 시야' 카드에서 [켜기/끄기]. /fst 로 줌 거리(/fst set zoom 20, 0 = 줌 안 함)와 숲 지역 추가·제외를 바꿉니다.",
    "나무 자체를 투명하게 하는 기능은 게임이 애드온에 허락하지 않아 없습니다.",
  },
})
