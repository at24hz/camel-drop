# Camel Drop

iPhone Duo(폴더블)에 맞춘 낙하 블록 퍼즐 게임. 전통적인 규칙에 현대적인 네온 그래픽을 입힌다.

## 구성

| 폴더 | 내용 |
|---|---|
| `GameCore/` | UI와 분리된 게임 엔진(Swift 패키지): 규칙, 회전, 점수, 7-bag, 모드 |
| `CamelDrop/` | iOS 앱. 프로젝트 파일은 `project.yml`에서 생성 (`cd CamelDrop && xcodegen generate`) |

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
- [x] M4 사운드, 모드, 설정, Game Center
- [x] M5 QA와 출시 준비 (코드 쪽)

## 디버그 데모 (효과 확인용)

Debug 빌드에서만 동작한다. I 블록 하나로 4줄이 지워지는 보드로 시작하고, 효과를 느리게 재생한다.

```bash
xcrun simctl spawn booted defaults write com.cameldrop.app CDDemoClear -bool YES
```

끌 때는 `defaults delete com.cameldrop.app CDDemoClear`.

## Game Center 설정 (출시 전 필요)

코드는 들어가 있고, 로그인하지 않았거나 설정이 없으면 로컬 최고 기록만 저장한다.

1. Xcode에서 CamelDrop 타깃의 Signing에 본인 Team을 지정하고 번들 ID를 정한다 (현재 `com.cameldrop.app`).
2. App Store Connect에서 앱을 만들고 Game Center를 켠 뒤 리더보드 3개를 만든다.

| 리더보드 ID | 정렬 | 값 |
|---|---|---|
| `cameldrop.marathon.score` | 높은 순 | 점수 |
| `cameldrop.sprint40.time` | **낮은 순** | 1/100초 (예: 63.25초 → 6325) |
| `cameldrop.ultra120.score` | 높은 순 | 점수 |

## 출시 체크리스트

### 준비 완료
- [x] 앱 아이콘 1024×1024 (`tools/make_icon.swift`로 다시 만들 수 있음)
- [x] 어두운 실행 화면 (흰 화면 깜빡임 없음)
- [x] 개인정보 매니페스트 `PrivacyInfo.xcprivacy` (UserDefaults 사유 CA92.1, 추적 없음)
- [x] 수출 규정 `ITSAppUsesNonExemptEncryption = NO`
- [x] 버전 1.0 (1) — `project.yml`의 `MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`
- [x] Release 빌드 성공, 디버그 데모 코드는 Release에서 제외
- [x] VoiceOver 라벨 (보드, 보관, 다음, 점수, 버튼 패드)
- [x] iPhone Duo 접힘·반쯤 펼침(책·노트북)·펼침·회전 레이아웃
- [x] 시뮬레이터 측정: 게임 중 CPU 약 10%(Mac 코어 1개 기준), 메모리 약 31MB

### 직접 해야 하는 것
- [ ] Xcode Signing에 Team 지정, 번들 ID 확정
- [ ] App Store Connect 앱 생성, Game Center 리더보드 3개 (위 표)
- [ ] 실제 기기에서 확인: 소리, 진동, 120Hz 부드러움, 접을 때 전환
- [ ] 스토어 스크린샷 (접힘·펼침 화면), 설명, 연령 등급, 개인정보 처리방침 URL
- [ ] TestFlight 배포
