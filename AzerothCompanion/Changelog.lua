-- 업데이트 내역 (상수팩 업데이트 안내 창에 표시됨). 새 버전이 위로 오게 적습니다.
if not SangsuPack or not SangsuPack.RegisterChangelog then return end

SangsuPack:RegisterChangelog("AzerothCompanion", {
  { ver = "0.1.0",
    "아제로스 비서(AZEROTH AI COMPANION)의 첫 기반 애드온입니다. 상수팩 애드온이 나중에 같이 쓸 공통 기능을 모았습니다.",
    "길 안내: 여러 애드온의 안내가 서로 덮어쓰지 않게 한 곳에서 관리합니다. Shortest Path Forever가 있으면 그 길찾기를, 없으면 지도 핀을 씁니다.",
    "캐릭터 기록: 캐릭터마다 장비·가방·은행(은행을 열었을 때)·전문기술·특성을 마지막 확인 시각과 함께 남깁니다.",
    "아이템 용도 표시: 애드온이 \"이 아이템은 쓸 데가 있음\"을 표시하고 필요 수량과 보유량을 비교합니다.",
    "/비서 (또는 /aac) : 지금 상태를 채팅창에 보여 줍니다.",
  },
})
