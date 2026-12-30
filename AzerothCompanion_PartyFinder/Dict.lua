-- 파티 찾기: 던전·역할 낱말 사전
--   새 던전은 dungeons에 한 줄, 새 줄임말은 ko/en 목록에 낱말 하나만 더하면 됩니다.
--   줄 = { 열쇠, 낮은 레벨, 높은 레벨, 한글 이름, ... }
--     ko    = 글 안 어디에 있어도 찾는 한글 낱말
--     koW   = 낱말 첫머리이고, 같은 글에 모집 표시(구함·역할 등)가 있을 때만 인정(일상어와 겹치는 짧은 말)
--     en    = 영문 낱말(앞뒤가 영문·숫자가 아닐 때만), enNeed = 모집 표시가 있어야 인정하는 영문
--     group = 여러 구역을 묶는 큰 이름의 구역, raid = 공격대 던전
--   조사 기록: research/party_finder/02_COMMUNITY_AND_TERMS.md
local _, ns = ...

local X = {}
X.dungeons = {
  { "ragefire", 13, 19, "성난불길 협곡", ko = { "성난불길 협곡", "성난불길협곡", "성난불길", "성불" }, en = { "ragefire chasm", "ragefire", "rfc" } },
  { "hallofthanes", 13, 18, "영주의 전당", ko = { "영주의 전당", "영주의전당", "영주전당" }, en = { "hall of thanes" } },
  { "ruinsoflordaeron", 15, 20, "로데론의 폐허", ko = { "로데론의 폐허", "로데론의폐허", "로데론 폐허", "로데론폐허" }, koW = { "로데론" }, en = { "ruins of lordaeron" } },
  { "deadmines", 18, 24, "죽음의 폐광", ko = { "죽음의 폐광", "죽음의폐광", "죽폐" }, koW = { "폐광" }, en = { "the deadmines", "deadmines", "deadmine", "vc" } },
  { "wailingcaverns", 19, 25, "통곡의 동굴", ko = { "통곡의 동굴", "통곡의동굴", "통곡", "통동" }, en = { "wailing caverns", "wailing", "wc" } },
  { "shadowfang", 23, 29, "그림자송곳니 성채", ko = { "그림자송곳니 성채", "그림자송곳니성채", "그림자 송곳니", "그림자송곳니", "그송" }, en = { "shadowfang keep", "shadowfang", "sfk" } },
  { "excavationsite", 24, 29, "발굴 현장: 저습지", ko = { "발굴 현장", "발굴현장" }, en = { "excavation site", "excavation" } },
  { "blackfathom", 25, 31, "검은심연의 나락", ko = { "검은심연의 나락", "검은심연의나락", "검은심연", "검심", "심연" }, en = { "blackfathom deeps", "blackfathom", "bfd" } },
  { "stockade", 26, 32, "스톰윈드 지하감옥", ko = { "스톰윈드 지하감옥", "스톰윈드지하감옥", "지하감옥", "스톰감옥" }, koW = { "감옥" }, en = { "the stockades", "stockades", "stockade", "stocks" } },
  { "dalaran", 28, 33, "달라란", koW = { "달라란" }, en = { "city of dalaran" } },
  { "razorfenkraul", 30, 36, "가시덩굴 우리", ko = { "가시덩굴 우리", "가시덩굴우리", "가시우리", "돼지우리" }, en = { "razorfen kraul", "kraul", "rfk" } },
  { "gnomeregan", 31, 37, "놈리건", ko = { "놈리건", "놈리" }, en = { "gnomeregan", "gnomer" } },
  { "sm_graveyard", 31, 37, "수도원: 묘지", group = "sm", ko = { "수도원 묘지", "수도원묘지", "수도원 무덤", "수도원무덤" }, koW = { "묘지", "무덤" }, en = { "sm graveyard", "sm gy", "smgy" } },
  { "sm_library", 34, 40, "수도원: 도서관", group = "sm", ko = { "수도원 도서관", "수도원도서관", "수도원 도서" }, koW = { "도서관" }, en = { "sm library", "sm lib", "smlib" } },
  { "drownedcity", 35, 40, "가라앉은 도시", ko = { "가라앉은 도시", "가라앉은도시" }, en = { "the drowned city", "drowned city" } },
  { "sm_armory", 37, 43, "수도원: 무기고", group = "sm", ko = { "수도원 무기고", "수도원무기고" }, koW = { "무기고" }, en = { "sm armory", "sm armoury", "sm arms", "sm arm", "smarm" } },
  { "razorfendowns", 38, 44, "가시덩굴 구릉", ko = { "가시덩굴 구릉", "가시덩굴구릉", "가시구릉" }, koW = { "구릉" }, en = { "razorfen downs", "rfd" } },
  { "sm_cathedral", 39, 45, "수도원: 예배당", group = "sm", ko = { "수도원 예배당", "수도원예배당", "수도원 성당", "수도원성당" }, koW = { "예배당", "성당" }, en = { "sm cathedral", "sm cath", "smcath" } },
  { "kroldok", 40, 45, "크롤도크 보루", ko = { "크롤도크" }, en = { "krol'dok stronghold", "krol'dok", "kroldok" } },
  { "uldaman", 44, 50, "울다만", ko = { "울다만", "울다" }, en = { "uldaman", "ulda", "uld" } },
  { "zulfarrak", 45, 51, "줄파락", ko = { "줄파락", "줄파", "줄팔" }, en = { "zul'farrak", "zulfarrak", "zul farrak", "zf" } },
  { "alcazprison", 48, 53, "알카즈 감옥", ko = { "알카즈" }, en = { "alcaz prison", "alcaz" } },
  { "maraudon", 48, 54, "마라우돈", ko = { "마라우돈" }, koW = { "마라" }, en = { "maraudon", "mara" } },
  { "sunkentemple", 52, 58, "가라앉은 사원", ko = { "가라앉은 사원", "가라앉은사원", "아탈학카르 신전", "아탈학카르", "아탈", "학카르 신전", "학칼" }, koW = { "가라앉은" }, en = { "sunken temple", "atal'hakkar", "st" }, enNeed = { st = true } },
  { "blackrockdepths", 52, 60, "검은바위 나락", ko = { "검은바위 나락", "검은바위나락", "검바나락", "윈저" }, koW = { "나락" }, en = { "blackrock depths", "brd" } },
  { "lowerblackrock", 55, 60, "검은바위 첨탑 하층", group = "brs", ko = { "검은바위 첨탑 하층", "첨탑 하층", "첨탑하층" }, koW = { "하층" }, en = { "lower blackrock spire", "lbrs" } },
  { "upperblackrock", 55, 60, "검은바위 첨탑 상층", group = "brs", ko = { "검은바위 첨탑 상층", "첨탑 상층", "첨탑상층" }, koW = { "상층" }, en = { "upper blackrock spire", "ubrs" } },
  { "diremaul_east", 55, 60, "혈투의 전장: 동쪽", group = "dm2", ko = { "혈투의 전장 동쪽", "혈투 동쪽", "혈투동", "혈투 동", "혈장 동" }, en = { "dire maul east", "dme", "dm east", "dm:e" } },
  { "diremaul_west", 58, 60, "혈투의 전장: 서쪽", group = "dm2", ko = { "혈투의 전장 서쪽", "혈투 서쪽", "혈투서", "혈투 서", "혈장 서" }, en = { "dire maul west", "dmw", "dm west", "dm:w" } },
  { "diremaul_north", 58, 60, "혈투의 전장: 북쪽", group = "dm2", ko = { "혈투의 전장 북쪽", "혈투 북쪽", "혈투북", "혈투 북", "혈장 북" }, en = { "dire maul north", "dmn", "dmt", "dm north", "dm:n", "dm tribute" } },
  { "blackmawhold", 55, 60, "검은아귀 요새", ko = { "검은아귀" }, en = { "blackmaw hold", "blackmaw" } },
  { "scholomance", 58, 60, "스칼로맨스", ko = { "스칼로맨스", "스칼로" }, koW = { "스칼", "교장" }, en = { "scholomance", "scholo" } },
  { "stratholme", 58, 60, "스트라솔름", ko = { "스트라솔름", "스트라솔룸", "스솔", "솔름" }, en = { "stratholme", "strath", "strat ud", "strat live", "strat" } },
  { "shapersterrace", 58, 60, "구체자의 정원", ko = { "구체자의 정원", "구체자의정원", "구체자" }, en = { "shaper's terrace", "shapers terrace" } },
  { "barrowdeeps", 60, 60, "지하굴", raid = true, koW = { "지하굴" }, en = { "barrow deeps" } },
  { "hyjalsummit", 60, 60, "하이잘 정상", raid = true, ko = { "하이잘 정상", "하이잘정상" }, koW = { "하이잘" }, en = { "hyjal summit", "hyjal" } },
  { "onyxia", 60, 60, "오닉시아의 둥지", raid = true, ko = { "오닉시아" }, koW = { "오닉" }, en = { "onyxia", "ony" } },
  { "moltencore", 60, 60, "화산 심장부", raid = true, ko = { "화산 심장부", "화산심장부", "화심" }, en = { "molten core", "mc" } },
  { "blackwinglair", 60, 60, "검은날개 둥지", raid = true, ko = { "검은날개 둥지", "검은날개둥지", "검둥" }, en = { "blackwing lair", "bwl" } },
  { "zulgurub", 60, 60, "줄구룹", raid = true, ko = { "줄구룹", "줄굽" }, en = { "zul'gurub", "zulgurub", "zg" } },
  { "aq20", 60, 60, "안퀴라즈 폐허", raid = true, ko = { "안퀴라즈 폐허", "안퀴폐허" }, en = { "aq20" } },
  { "aq40", 60, 60, "안퀴라즈 사원", raid = true, ko = { "안퀴라즈 사원", "안퀴사원" }, en = { "aq40" } },
  { "naxxramas", 60, 60, "낙스라마스", raid = true, ko = { "낙스라마스", "낙스" }, en = { "naxxramas", "naxx" } },
}
-- 여러 구역·여러 뜻을 한꺼번에 가리키는 말 = { 열쇠, 이름, 구역 열쇠 목록, ... }. 구역 하나라도 찾는 던전이면 맞는 글로 봄
--   amb = 뜻이 둘 이상이라 조건 목록에는 넣지 않음
X.groups = {
  { "sm", "수도원", { "sm_graveyard", "sm_library", "sm_armory", "sm_cathedral" }, ko = { "붉은십자군 수도원", "붉은 십자군 수도원", "수도원", "붉은십자군" }, en = { "scarlet monastery", "monastery", "scarlet", "sm" } },
  { "diremaul", "혈투의 전장", { "diremaul_east", "diremaul_west", "diremaul_north" }, ko = { "혈투의 전장", "혈투의전장", "혈투", "혈장" }, en = { "dire maul", "diremaul" } },
  { "brs", "검은바위 첨탑", { "lowerblackrock", "upperblackrock" }, ko = { "검은바위 첨탑", "검은바위첨탑" }, koW = { "첨탑" }, en = { "blackrock spire", "brs" } },
  { "dm", "DM(폐광·혈투)", { "deadmines", "diremaul_east", "diremaul_west", "diremaul_north" }, en = { "dm" }, amb = true },
}
-- 뜻이 다른데 글자가 겹치는 말. 던전을 찾기 전에 먼저 지웁니다.
X.noise = { "얼마나", "만나락", "할줄아", "할 줄 아", "줄아는", "지하감옥 열쇠", "딜레이", "딜교", "힐끗", "손님", "손해", "왼손", "양손", "한손", "보조손", "마나락", "울다가", "성불하", "마라톤", "상층민", "나락갔", "나락 갔", "나락감", "마나", "탱탱" }
X.roles = {
  tank = { ko = { "방패전사", "탱커", "전탱", "보탱", "드탱", "곰탱", "메인탱", "방전", "탱" }, en = { "tanks", "tank", "mt" } },
  heal = { ko = { "힐러", "치유사", "신힐", "드힐", "술힐", "사제힐", "힐" }, en = { "healers", "healer", "heals", "heal", "resto" } },
  dps  = { ko = { "원거리딜러", "근접딜러", "딜러", "근딜", "원딜", "캐딜", "딜" }, en = { "dps", "dds", "dd", "damage", "ranged", "melee", "caster" } },
}

-- 열쇠 → 던전 줄
X.byKey = {}
for _, d in ipairs(X.dungeons) do X.byKey[d[1]] = d end
X.groupByKey = {}
for _, g in ipairs(X.groups) do X.groupByKey[g[1]] = g end

-- 조건 하나(던전 또는 묶음 열쇠)가 가리키는 구역 목록과 이름
function X.Keys(id)
  local g = X.groupByKey[id]
  if g then return g[3] end
  return X.byKey[id] and { id } or {}
end
function X.Name(id)
  local g = X.groupByKey[id]
  if g then return g[2] end
  local d = X.byKey[id]
  return d and d[4] or tostring(id)
end

ns.Dict = X
