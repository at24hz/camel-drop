# Camel Drop

iPhone Duo(폴더블)에 맞춘 낙하 블록 퍼즐 게임. 전통적인 규칙에 귀여운 젤리 블록과 낙타 마스코트를 입혔다.
App Store에는 올리지 않고, 맥에 iPhone을 연결해 직접 설치해서 쓴다.

## 구성

| 폴더 | 내용 |
|---|---|
| `GameCore/` | UI와 분리된 게임 엔진(Swift 패키지): 규칙, 회전, 점수, 7-bag, 모드 |
| `CamelDrop/` | iOS 앱. 프로젝트 파일은 `project.yml`에서 생성 (`cd CamelDrop && xcodegen generate`) |

## 웹앱 (iPhone Safari PWA)

`web/` 폴더는 같은 게임을 HTML/JavaScript로 옮긴 버전이다. 빌드 단계 없이 그대로 배포된다.

- 주소: https://at24hz.github.io/camel-drop/
- iPhone Safari에서 열고 공유 버튼 → **홈 화면에 추가**하면 전체화면 앱처럼 실행되고 오프라인에서도 된다.
- 안드로이드는 Chrome에서 열고 메뉴(⋮) → **홈 화면에 추가**(또는 **앱 설치**). 안드로이드는 진동도 된다. 뒤로 가기는 설정 닫기 → 게임 일시정지 → 메뉴 순서로 동작하고, 메뉴에서 누르면 앱이 닫힌다.
- `main`에 `web/` 변경을 push하면 GitHub Actions(`.github/workflows/pages.yml`)가 자동으로 배포한다.
- 파일을 바꾸면 `web/sw.js`의 `VERSION`을 올린다. 설치된 앱은 다음 실행 때 새 버전을 받는다.
- 로컬 실행: `web/` 폴더를 아무 정적 서버로 연다. 예: `npx serve web`
- 조작: 좌우로 끌기 이동, 화면 왼쪽/오른쪽 탭 회전, 천천히 아래로 끌기 소프트 드롭, 아래로 튕기기 하드 드롭, 위로 튕기기 보관.
- 효과 확인용 데모 보드: 주소 끝에 `#demo`를 붙이고 마라톤을 시작한다.
- 화면 배치(`web/js/layout.js`)는 앱의 4가지를 그대로 옮겼다. 세로(접힘·일반 iPhone), 넓게(펼침·가로·iPad), 책 모양·노트북 모양(반쯤 접힘, 버튼 패드)이다.
  - 세로·넓게는 화면 비율로 자동으로 고른다.
  - 반쯤 접힘은 웹 표준 Device Posture API·Viewport Segments로 감지한다. iPhone Safari는 지원하지 않아서, 게임 화면 오른쪽 위 책 버튼으로 바꾼다. 완전히 펴거나 접으면 저절로 풀린다. 설정에 감지 지원 여부가 나온다.
  - 반쯤 접은 배치에서는 같은 자리에 **'크게'** 버튼이 나온다. 누르면 접힌 선을 무시하고 큰 보드를 그린다. 노트북 자세에서는 화면 맨 아래에 **한 줄 버튼 패드**가 남아 칸이 약 22px → 43px이 된다. **'패드'**를 누르면 큰 버튼 패드 배치로 돌아온다. iOS 앱에도 같은 버튼이 있다.
- 낙타는 모든 배치에서 보드 밖에 있고, 블록 처리에 반응한다: 이동 방향을 보고, 회전에 갸웃하고, 바로 내리기에 납작해졌다 튀고, 줄 삭제에 웃으며 깡충, 4줄·T-스핀·퍼펙트에 한 바퀴 점프, 레벨 업에 두 번 점프, 블록이 위까지 차면 땀을 흘리며 떤다. 평소에는 숨쉬듯 흔들리고 가끔 눈을 깜빡인다. '동작 줄이기' 설정을 켜면 움직임을 끈다.
- 아이콘: `icons/icon-maskable-512.png`는 안드로이드가 원·둥근 사각형으로 잘라도 그림이 안 잘리게 가운데로 줄인 버전이다. `swift tools/make_icon.swift out.png --maskable`로 다시 만든다.
- 앱과 다른 점: iOS Safari는 진동 API가 없어 진동이 없다. 경첩 상태는 앱의 `UIHingeInteraction` 대신 웹 API에 의존한다.

## 테스트

```bash
cd GameCore && swift test
```

Xcode 없이 Command Line Tools만 있으면 아래처럼 실행한다.

```bash
cd GameCore && swift test -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
```

## 진행 단계

- [x] M0 게임 엔진과 테스트
- [x] M1 일반 iPhone에서 플레이 가능한 기본 화면
- [x] M2 iPhone Duo 화면 상태별 레이아웃
- [x] M3 귀여운 비주얼, 파티클, 햅틱, 낙타 마스코트
- [x] M4 사운드, 모드, 설정 (Game Center는 무료 서명에서 쓸 수 없어 제거)
- [x] M5 QA, 아이콘, 내 폰 설치 준비

## 디버그 데모 (효과 확인용)

Debug 빌드에서만 동작한다. I 블록 하나로 4줄이 지워지는 보드로 시작하고, 효과를 느리게 재생한다.

```bash
xcrun simctl spawn booted defaults write com.cameldrop.app CDDemoClear -bool YES
```

끌 때는 `defaults delete com.cameldrop.app CDDemoClear`.

## 내 폰에 설치하기 (무료 Apple ID)

Apple 개발자 프로그램(유료) 없이 설치한다. 대신 **설치한 앱은 7일 동안만 열린다.** 7일이 지나면 폰을 다시 연결해 `tools/install.sh`를 한 번 더 실행하면 된다. 기록과 설정은 그대로 남는다.

### 맥에서 처음 한 번
1. Xcode → Settings → Accounts에서 `+`를 눌러 본인 Apple ID로 로그인한다.
   목록에 "(Personal Team)"이 생긴다. 이 팀을 고르면 오른쪽 위에 **Team ID**(10자리)가 보인다.
2. 서명 파일을 만든다. 이 파일은 git에 올라가지 않는다.
   ```bash
   cp CamelDrop/Signing.local.xcconfig.example CamelDrop/Signing.local.xcconfig
   ```
   `DEVELOPMENT_TEAM`에 1번의 Team ID를 넣는다. `PRODUCT_BUNDLE_IDENTIFIER`에는 남과 겹치지 않는 ID를 넣는다. 예: `com.본인이름.cameldrop`.

### 폰마다 처음 한 번 (본인·지인 모두)
1. 케이블로 맥에 연결하고, 폰에 뜨는 **'이 컴퓨터를 신뢰'**를 누른다.
2. 폰의 **설정 → 개인정보 보호 및 보안 → 개발자 모드**를 켜고 재시동한다.
   이 메뉴가 안 보이면 아래 설치를 한 번 시도한 뒤 다시 들어가 본다.
3. 아래 설치 명령을 실행한다.
4. 앱을 처음 열면 "신뢰하지 않는 개발자" 안내가 뜬다. **설정 → 일반 → VPN 및 기기 관리**에서 본인 Apple ID를 골라 **신뢰**를 누른다.

### 설치 (그리고 7일마다 갱신)
```bash
tools/install.sh
```
- 연결된 iPhone을 찾아 Release로 빌드하고 설치한다. 처음 빌드는 몇 분 걸린다.
- 여러 대가 연결되어 있으면 UDID 목록을 보여 준다. `tools/install.sh <UDID>`로 한 대씩 설치한다.
- 처음에는 Xcode가 무료 인증서를 만들고 이 폰을 개인 팀에 등록한다. 맥 로그인 암호(키체인 접근)를 물으면 허용한다.

### 무료 서명의 제한
- 앱은 **7일** 뒤에 만료된다. 다시 설치하면 데이터는 유지된다.
- 한 폰에 무료 서명으로 설치한 앱은 **최대 3개**까지 동시에 쓸 수 있다.
- 무료 팀은 일주일에 새로 등록할 수 있는 앱 ID 수에 제한이 있다. 번들 ID를 자주 바꾸지 않는다.
- Game Center, 푸시 알림 같은 기능은 쓸 수 없다. 그래서 이 게임은 최고 기록을 폰 안에만 저장한다.

## 품질 점검 결과
- 앱 아이콘 1024×1024 (`tools/make_icon.swift`로 다시 만들 수 있음), 어두운 실행 화면
- 개인정보 매니페스트 `PrivacyInfo.xcprivacy` (UserDefaults 사유 CA92.1, 추적 없음)
- 버전 1.0 (1): `project.yml`의 `MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`
- Release 빌드 성공. 디버그 데모 코드는 Release에서 빠짐
- VoiceOver 라벨 (보드, 보관, 다음, 점수, 버튼 패드)
- iPhone Duo 접힘·반쯤 펼침(책·노트북)·펼침·회전 레이아웃
- 시뮬레이터 측정: 게임 중 CPU 약 10%(Mac 코어 1개 기준), 메모리 약 31MB
- **실기기에서 아직 확인하지 않음:** 소리, 진동, 120Hz 부드러움, 접을 때 전환
