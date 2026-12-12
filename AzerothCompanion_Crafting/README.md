# 아제로스 비서: 제작 (AzerothCompanion_Crafting)

## 데이터 출처와 연락처 (Data sources & contact)

이 애드온은 아래에 적은 프로젝트들의 공개 데이터를 이용해 만들었습니다. 데이터를 만들고 공개해 주신 분들께 깊이 감사드립니다.

저작권자나 데이터를 제공하신 분께서 사용을 원하지 않으시면, 언제든 아래 메일로 알려 주십시오.
요청을 받는 즉시 해당 데이터의 사용을 멈추고, 이후 배포본에서 빼겠습니다. 그 밖에 필요하신 조치가 있으면 성심껏 협조하겠습니다.
미처 허락을 구하지 못한 부분이 있었다면 진심으로 사과드립니다.

- 연락처: mina709093@gmail.com

> This add-on is built with publicly available data from the projects listed below, and we are sincerely grateful to their authors.
> If you are a rights holder or data provider and would prefer that we not use your data, please contact us at any time at mina709093@gmail.com.
> We will stop using it immediately upon request, remove it from future releases, and cooperate fully with any further steps you may need.
> We apologize for any inconvenience this may have caused.

### 어떤 데이터를 어디서 가져오는지

| 데이터 | 가져온 곳 | 조건 | 들어 있는 파일 | 확인 방법 |
|---|---|---|---|---|
| 제작법 아이템의 판매 NPC·드랍 몬스터·오브젝트·퀘스트 보상, NPC 이름·부제·위치, 전문기술 상급자 위치 | [QuestieDB](https://github.com/Questie/QuestieDB) 1.1.7 Forever 자료(koKR 이름 포함) | GPLv3 | `Data/RecipeSources.lua` | 게임에서 직접 본 것이 아니므로 화면에 "외부 자료(Forever 미검증)"로 표시합니다. 레시피 연결은 이름 맞춤이라 같은 이름이 있으면 "후보"로 표시합니다 |
| 레시피별 배우는 숙련도·재료·결과물·도안 아이템·노랑/초록/회색, 자동 습득, 미구현 레시피 제외, 획득처(상급자·상인·퀘스트·상자·드랍 NPC 번호, Forever 상인 값) | [LibProfessionDB](https://www.curseforge.com/wow/addons/libprofessiondb) 1.10.1 (Pimptasty) Forever 자료, 클라이언트 빌드 1.60.1.70938. 획득처 일부는 TrinityCore·AzerothCore 세계 자료, Forever 값이 없으면 Vanilla 값 차용(표시함) | MIT (전문: `LICENSE_LibProfessionDB.txt`) | `Data/CraftData.lua` | 빌드 자료(신뢰도 B). 게임에서 직접 본 기록이 먼저입니다. 상급자 수업료는 자료에 없음 |
| 도안 아이템 몬스터 드랍 확률, 도안 아이템 상점 값·한정 수량 | [CMaNGOS Classic DB](https://github.com/cmangos/classic-db) (creature_loot_template, item_template, npc_vendor) | GPLv3 | `Data/CraftData.lua` | 빌드 자료(신뢰도 B) |
| RecipeSources에 없는 NPC의 이름(한글)·진영·위치, 퀘스트·상자 이름 | [QuestieDB](https://github.com/Questie/QuestieDB) Forever 자료 | GPLv3 | `Data/CraftData.lua` | 빌드 자료(신뢰도 B) |
| 채집 노드(약초·광맥)별 숙련 구간(주황·노랑·초록·회색 시작값)과 한글 이름 | [GatherLite](https://github.com/Wuild/GatherLite) (Wuild) `scripts/nodes.lua`·`locales/koKR.lua`, 커밋 f9a693f. 일부 Forever 새 노드의 최소 숙련은 GatherLite가 Wowhead 목록으로 확인한 값 | MIT (전문: `LICENSE_GatherLite.txt`). GatherLite의 GPL 길 안내 부품은 쓰지 않음 | `Data/GatherData.lua` | 외부 자료(신뢰도 B). 화면에 "채집 안내 · 확률 추정"으로 표시 |
| 채집 노드가 많이 나오는 지역과 지역별 알려진 자리 수(좌표는 넣지 않음) | GatherLite 경유 Wowhead: GatherLite `plugins/database/data/forever.lua`(GatherLite가 [Wowhead Forever](https://www.wowhead.com/forever/) 지도 좌표를 모은 것) | 출처 표시만 함. Wowhead의 허락은 받지 않음 | `Data/GatherData.lua` (zones) | 외부 자료. 자리 수는 "알려진 곳" 기준이며 실제 생성과 다를 수 있음 |
| 채집 숙련이 오를 확률(주황 100%·노랑 75%·초록 25%), 무두질 필요 숙련(레벨 20 이하 (레벨−10)×10, 그 위 레벨×5) | CMaNGOS 고전 공식 / 고전 공략 자료 | 공식(값 자료 없음) | `Gather.lua` | Forever 미확인 추정 |
| 전문기술·레시피·재료·숙련도·쿨다운·필요한 것(작업대 등) | 게임(`C_TradeSkillUI`) | - | 저장 자료 | 전문기술 창을 열 때 읽습니다 |
| 상급자가 가르치는 항목·숙련도·비용·위치 | 게임(상급자 창) | - | 저장 자료 | 직접 연 상급자 창 기록(가장 믿을 수 있는 정보) |
| 부족 재료 획득처 (실시간) | 설치된 ReagentSource(`ReagentSourceAPI`)·LootAssist(`LootAssistAPI`)를 읽기만 함 | 각 애드온 조건 | 없음 | 각 애드온의 출처 표 참고 |

- 아이템 자료의 권리는 Blizzard Entertainment에 있습니다.
- 게임 안에서 인터넷에 접속하지 않습니다. 자료는 개발할 때 만든 정적 파일입니다(도구: 상수팩 문서 저장소 `docs/tools/acc_recipe_sources.lua`, `docs/tools/acc_craft_data.lua`).
