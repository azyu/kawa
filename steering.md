# Steering — 문제 해결 시도 기록

> **이 파일을 반드시 읽고 나서 문제 해결을 시도할 것.** 같은 접근 반복 금지.

## Shift+Space 한/영 전환 시 Space 문자 누출

| # | 접근 | 구현 | 결과 | 실패 원인 |
|---|------|------|------|-----------|
| 1 | HID latch + CGEvent tap keyDown 소비 | `ShiftSpaceHIDMonitor`(IOHIDManager)가 Left Shift 상태 추적. `spaceConsumeTap`(CGEvent, keyDown만)이 latch 확인 후 Space keyDown을 nil 반환 | **실패** — Space 여전히 누출 | (a) **keyUp 미소비**: 이벤트 마스크가 keyDown만 포함. keyDown nil 반환해도 keyUp 통과 → 한글 IME가 keyUp에서 문자 삽입. (b) **HID↔CGEvent 타이밍 레이스**: IOHIDManager와 CGEvent tap이 같은 run loop의 서로 다른 source — 디스패치 순서 비결정적 → HID 상태가 CGEvent tap 시점에 아직 반영 안 될 수 있음 |
| 2 | Pure CGEvent tap (HID 의존성 완전 제거) | 단일 `spaceConsumeTap`에서 `flagsChanged`+`keyDown`+`keyUp` 모두 처리. `flagsChanged`에서 `NX_DEVICELSHIFTKEYMASK`(0x02)로 Left Shift 추적. keyDown 소비 시 `consumedSpaceKeyDown` 플래그 → keyUp도 소비. `ShiftSpaceHIDMonitor` 삭제 | **성공** — 권한 재부여(Input Monitoring + Accessibility OFF→ON) 후 정상 동작 | 초기 "미동작"은 코드 문제가 아니라 **TCC 권한 재평가** 이슈였음. 재서명된 바이너리에 대해 macOS가 기존 권한을 신뢰하지 않음 → 권한 토글 필요 |

## macOS IME API 변화 타임라인

| macOS | 변화 |
|-------|------|
| **13 Ventura** | CGEvent tap 간헐적 이벤트 수신 중단 버그(FB12113281). 샌드박스 앱 `TISSelectInputSource` 차단 (`com.apple.tsm.portname` deny) |
| **14 Sonoma** | TCC 권한 검증 강화 — 코드 서명 기반 재평가. `TISSelectInputSource` CJKV 불안정 악화. skhd 등 기존 앱 Accessibility 재부여 필요 |
| **15 Sequoia** | CGEvent tap + 코드 서명 "silent disable" — 재서명 후 Launch Services 실행 시 tap 설치되지만 콜백 미수신. Terminal 직접 실행은 정상. Input Monitoring/Accessibility TCC 정책 더 엄격 |

**결론**: macOS 15 기준 빌드 타겟으로 결정. `TISSelectInputSource` Carbon API 자체는 deprecated 아님. TCC 권한 재평가가 주요 변수이며, 코드 재서명 후 권한 재부여 필요.

## 참고 자료

- **keyUp 소비 필요성**: alt-tab-macos #633, #2914 — keyUp 미소비가 키 누출 원인
- **`NX_DEVICELSHIFTKEYMASK`**: `0x00000002`, macOS SDK `IOLLEvent.h`. `CGEventFlags.rawValue`에 device-specific bit 포함
- **Karabiner-Elements**: pure CGEvent tap 접근으로 키 소비 구현 (HID는 감지 전용, 소비는 CGEvent)
- **CGEvent tap silent disable**: https://danielraffel.me/til/2026/02/19/cgevent-taps-and-code-signing-the-silent-disable-race/
- **Karabiner CJKV 이슈**: https://github.com/tekezo/Karabiner-Elements/issues/1602

## macOS Tahoe Spotlight Clipboard 전용 단축키 타당성 검토

- **검토 환경**: macOS 26.5.2. Apple 공식 사용 경로는 Spotlight를 연 뒤 `Command-4`를 누르는 2단계뿐이다.
- **공개 API**: macOS 26.5 SDK에서 Clipboard History를 열거나 조회하는 공개 API를 확인할 수 없었다. 앱이 Clipboard History 데이터를 직접 다루는 방식은 채택하지 않는다.
- **앱 적용 가능성**: 기존 `MASShortcut` 전역 단축키 등록과 `CGEvent` 기반 키 이벤트 처리를 재사용하면 단일 단축키로 Spotlight 열기 → Clipboard 필터 전환을 자동화할 수 있다.
- **권장 방식**: 고정 지연만 두지 말고 Spotlight 활성화 여부를 확인한 뒤 `Command-4`를 전송한다. Spotlight가 이미 열려 있을 때 `Command-Space`를 다시 보내 닫는 경우도 방지해야 한다.
- **권한/호환성**: 합성 키 전송에는 Accessibility의 Post Event 권한 확인이 필요하다. 기능은 macOS 26 이상에서만 노출하고, Clipboard History 최초 사용 시 표시되는 Spotlight의 Enable 승인은 사용자가 직접 수행한다.
- **비공개 경로 주의**: macOS 26.5.2의 Spotlight 번들은 `spotlight:` URL scheme을 등록하고 내부적으로 `com.apple.spotlight.zkw.pasteboard` 필터 식별자를 포함하지만, 둘 다 Clipboard 화면 직접 진입을 보장하는 공개 계약은 아니다. 직접 딥링크에 의존하지 않고 문서화된 `Command-4` UI 동작을 사용한다.
- **상태**: 구현 전 타당성 검토만 완료. 실제 구현 시 Spotlight 미실행/실행 중/이미 표시 중, 사용자 지정 Spotlight 단축키, 권한 거부, 최초 Enable 화면을 수동 검증해야 한다.

### 참고 자료

- Apple Mac User Guide — Search your Clipboard history in Spotlight on Mac: https://support.apple.com/guide/mac-help/search-your-clipboard-history-mchl40d5b86b/mac
- Apple Developer Documentation — NSPasteboard: https://developer.apple.com/documentation/appkit/nspasteboard
- Apple Developer Documentation — CGPreflightPostEventAccess: https://developer.apple.com/documentation/coregraphics/cgpreflightposteventaccess()
- Apple Developer Documentation — CGRequestPostEventAccess: https://developer.apple.com/documentation/coregraphics/cgrequestposteventaccess()

## macOS Tahoe Spotlight Clipboard 전용 단축키 구현

- **구현**: `SpotlightClipboardShortcut` 싱글턴을 추가하고 macOS 26 이상에서 `MASShortcutBinder`로 기본 `Control-Command-V`를 등록했다. Preferences의 단축키 레코더에서 변경하거나 지울 수 있다.
- **기본값 저장**: `registerDefaultShortcuts`의 registration domain은 사용자가 단축키를 지워도 기본값이 다시 나타났다. `MASShortcut`을 secure archive로 최초 1회 영구 저장하고 별도 initialized 키를 두는 방식으로 교체했다. 삭제 후 `Empty keyboard shortcut` 표시와 전역 단축키 미동작을 확인했다.
- **Spotlight 준비 감지**: `NSRunningApplication.isActive`와 activation notification은 Spotlight 창이 표시 중이어도 `false`/미발생이었다. `CGWindowListCopyWindowInfo`에서 `com.apple.Spotlight` 프로세스의 on-screen window를 25ms 간격으로 확인하고, 창 표시 50ms 후 `Command-4`를 전송하는 방식으로 교체했다.
- **권한**: 실행 전에 `CGPreflightPostEventAccess`를 확인하고 없으면 `CGRequestPostEventAccess`만 호출한 뒤 중단한다. Spotlight의 Clipboard History 최초 Enable 화면은 자동 조작하지 않는다.
- **UI**: Preferences 레이블을 `Spotlight Clipboard History`로 줄이고 225×22pt 영역을 배정했다. 시스템 폰트 실측 문자열 크기는 약 164×16pt다.
- **기능 검증(macOS 26.5.2)**: 배포한 Release 앱에서 `Control-Command-V` 입력 후 Spotlight Clipboard 창(720×627)이 표시됐다. Spotlight가 열린 상태에서 재입력해도 창이 닫히지 않고 1개로 유지됐다. 단축키 삭제 시 Spotlight 창이 열리지 않았고, 앱 재시작 후 기본 archive가 keyCode 9 / modifierFlags 1310720(Control+Command)로 유지됨을 확인했다.
- **빌드/배포**: `xcodebuild -scheme kawa -configuration Release clean build` 성공. Release 앱을 `/Applications/Kawa.app`에 배포하고 실행 및 Clipboard 단축키 smoke test 성공.
- **기존 기능 회귀 제한**: 재서명된 Release 앱의 TCC 권한 재평가 때문에 합성 이벤트로 Left Shift+Space 및 Left Option+Left Shift 이벤트 탭 동작을 확인하지 못했다. 현재 입력소스는 테스트 후 `com.apple.keylayout.ABC`로 복원했다. 사용자 지정 입력소스 단축키는 저장된 설정이 없어 실행하지 못했다. 기존 코드 경로는 변경하지 않았다.

## PR #1 리뷰 — Spotlight 시스템 단축키 하드코딩 제거

- **리뷰 지적**: 사용자가 Spotlight 단축키를 변경하거나 비활성화하면 하드코딩한 `Command-Space`가 다른 동작을 실행하거나 timeout되는 문제.
- **직접 활성화 실험**: `NSWorkspace.open(spotlight:)`와 `NSRunningApplication.activate()`는 성공을 반환했지만 Spotlight 창을 표시하지 않았다. 공개적인 직접 활성화 경로로 사용할 수 없다.
- **수정**: `com.apple.symbolichotkeys`의 `AppleSymbolicHotKeys["64"]`에서 enabled, keyCode, modifier flags를 실행 시점에 읽어 실제 Spotlight 시스템 단축키를 전송한다. 따라서 변경된 키 조합도 그대로 따른다.
- **실패 안내**: Spotlight 단축키가 비활성화됐거나 설정을 해석할 수 없으면 System Settings 경로를 안내하는 alert를 표시한다. 설정된 키를 보냈지만 창이 timeout 내 열리지 않은 경우에도 alert를 표시한다.
- **검증**: 복원된 기본 설정은 keyCode 49/Command이며, Release clean build와 `Control-Command-V` → Spotlight Clipboard 창 표시를 다시 확인했다. opener 코드에 `kVK_Space` 하드코딩이 남지 않았다.
- **주의 — 반복 금지**: disabled 상태 자동 검증을 위해 `com.apple.symbolichotkeys` 도메인 전체를 임시 import하는 시도가 중단되면서 System Settings의 Spotlight 단축키 화면에 오류가 표시됐다. 사용자가 기본값 복원으로 복구했다. 이후 설정을 다시 쓰지 않고 read-only로 확인했으며, 현재 key 64는 enabled/default `Command-Space` 상태다. 향후 테스트에서도 시스템 symbolic hotkey 도메인을 직접 수정하지 않는다.

## 권한 상태 확인 창

- **구현**: `PermissionManager`에서 Input Monitoring을 `CGPreflightListenEventAccess()`, Accessibility를 `AXIsProcessTrusted()`로 확인한다. 앱 시작 시 둘 중 하나라도 누락되면 storyboard 기반 `Kawa Permissions` 창이 두 상태와 설정 이동 버튼을 표시한다.
- **권한 요청 위치**: `ModifierToggleMonitor` 시작 과정의 자동 요청을 제거했다. 사용자가 권한 창의 버튼을 누를 때 네이티브 요청 API를 호출하고 해당 Privacy & Security 화면을 연다.
- **기능 상태 조정**: Input Monitoring이 없으면 modifier 이벤트 탭을 시작하지 않는다. Accessibility까지 있어야 Shift+Space 소비 탭과 로컬 모니터를 시작한다. Spotlight의 `CGPreflightPostEventAccess()` 경계 검사는 유지했다.
- **앱 활성화 처리**: System Settings에서 돌아오면 보이는 권한 창과 이벤트 모니터 상태를 갱신한다. 권한 창이 열려 있을 때 기존 환경설정 창이 함께 열리지 않도록 `applicationDidBecomeActive` 조건을 분리했다.
- **UI 검증**: 별도 bundle identifier `net.noraesae.Kawa.PermissionTest`로 기존 TCC 설정을 건드리지 않고 두 권한의 `Not Granted` 표시와 레이아웃을 확인했다. 실제 Release 앱에서도 누락 창 표시, Input Monitoring 설정 화면 이동, 창 닫기, 누락 상태 재실행 시 재표시를 확인했다.
- **빌드/배포**: Xcode 26.5 SDK에서 `xcodebuild -scheme kawa -configuration Release clean build`가 성공했다. `/Applications/Kawa.app`에 배포하고 프로세스 실행을 확인했다. 새 권한 UI의 storyboard notice는 없으며 기존 notice 3건은 남아 있다.
- **검증 제한**: ad-hoc 재서명으로 Release 앱의 Input Monitoring과 Accessibility가 모두 재평가되어 승인 후 `Granted` 갱신, Left Option+Left Shift, Left Shift+Space, Spotlight 합성 이벤트는 실행하지 못했다. TCC를 자동 초기화하거나 시스템 설정을 자동 승인하지 않았다.

### 참고 자료

- Cotabby PermissionManager: https://github.com/FuJacob/cotabby/blob/main/Cotabby/Services/Permission/PermissionManager.swift
- Karabiner-Elements InputMonitoringAlertView: https://github.com/pqrs-org/Karabiner-Elements/blob/main/src/apps/EventViewer/src/View/InputMonitoringAlertView.swift
- PermissionFlow InputMonitoringPermissionStatusProvider: https://github.com/jaywcjlove/PermissionFlow/blob/main/Sources/PermissionFlowInputMonitoringStatus/InputMonitoringPermissionStatusProvider.swift
- Ensemble Permission: https://github.com/saagarjha/Ensemble/blob/main/macOS/Permission.swift

## 1.1.5 릴리스 빌드 준비

- **변경 범위**: 이전 릴리스 커밋과 같은 방식으로 Debug/Release `MARKETING_VERSION`만 `1.1.4`에서 `1.1.5`로 갱신했다. 기능 코드는 수정하지 않았다.
- **빌드**: 전역 `xcode-select`가 Command Line Tools를 가리켜 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`를 명시했다. Xcode 26.5 SDK의 `xcodebuild -scheme kawa -configuration Release clean build`가 성공했다. 빌드 경고는 변경하지 않은 기존 API deprecation 2건과 AppIntents 미사용 메타데이터 1건이다.
- **산출물 검증**: Release 앱은 `CFBundleShortVersionString=1.1.5`, `CFBundleVersion=1`, bundle identifier `net.noraesae.Kawa`, arm64로 생성됐다. `codesign --verify --deep --strict`와 ZIP 무결성 검사가 통과했다. `/tmp/Kawa-1.1.5.zip`의 SHA-256은 `fd8a097e50dfe04e2c94ece5a269cae4358b6a735d4b88ff8b805127b9fcddfe`다.
- **배포/실행**: 기존 `/Applications/Kawa.app` 1.1.4를 확인한 뒤 1.1.5 Release 앱으로 교체했다. 설치본의 버전과 서명을 다시 확인했고 프로세스 실행 및 Preferences 창 표시를 확인했다.
- **권한 창 검증**: 재서명된 설치본에 대해 TCC 로그에서 Input Monitoring과 Accessibility가 모두 `authValue=0`으로 거부됐고 Kawa의 CGEvent tap은 생성되지 않았다. 재실행 시 `Kawa Permissions` 창이 나타나 두 항목을 `Not Granted`로 표시했다. Close로 닫은 뒤 다른 앱에서 Kawa를 재활성화하면 같은 실행 중 권한 창을 강제로 다시 열지 않고 Preferences를 표시했다.
- **스모크 테스트 제한**: Shift+Space 합성 이벤트는 입력소스를 전환하지 않았으며 이는 Input Monitoring/Accessibility 거부와 일치한다. 사용자 지정 입력소스 단축키가 저장돼 있지 않고 일본어 입력소스가 설치돼 있지 않아 custom shortcut과 Left Option+Left Shift는 실행하지 못했다. Accessibility가 거부된 상태라 Spotlight Clipboard History도 실행하지 않았다. TCC 초기화·자동 승인·시스템 symbolic hotkey 변경은 하지 않았다.
