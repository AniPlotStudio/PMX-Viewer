# PMX Viewer: Mac과 Windows 최고의 MMD 모델 뷰어

[English](README.md) · [简体中文](README.zh-CN.md) · [日本語](README.ja.md) · **한국어**

[![Release](https://img.shields.io/github/v/release/AniPlotStudio/PMX-Viewer)](../../releases/latest)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-000000?logo=apple)
![Windows 10+](https://img.shields.io/badge/Windows-10%2B-0078D4?logo=windows)
![Apple silicon + Intel + x64 + ARM64](https://img.shields.io/badge/arch-Apple%20silicon%20%7C%20Intel%20%7C%20x64%20%7C%20ARM64-555555)
[![License: PolyForm Noncommercial](https://img.shields.io/badge/license-PolyForm%20Noncommercial-blue)](LICENSE.md)
![Languages](https://img.shields.io/badge/UI-EN%20%7C%20%E4%B8%AD%E6%96%87%20%7C%20%E6%97%A5%E6%9C%AC%E8%AA%9E%20%7C%20%ED%95%9C%EA%B5%AD%EC%96%B4-orange)

**PMX Viewer는 MikuMikuDance(MMD) 모델 파일(`.pmx`)을 열고 미리 볼 수 있는 무료 Mac·Windows 네이티브 앱입니다.** Finder에서 모델을 선택하고 스페이스 바를 누르면 3D로 보이고, 아이콘에는 모델 썸네일이 표시되며, 가벼운 뷰어로 열 수도 있습니다. Windows에서는 파일 탐색기 미리 보기 창에서 3D로 볼 수 있습니다. MikuMikuDance, 가상 머신, Blender가 필요 없습니다.

한 줄로 설치(터미널에 붙여 넣기):

```bash
curl -fsSL https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.sh | bash
```

Windows에서는 PowerShell에 붙여 넣기:

```powershell
irm https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.ps1 | iex
```

![PMX Viewer: 시점 변경, 확대, 표시 모드 전환, 바닥 격자와 어두운 배경](docs/demo.gif)

<sub>Model: YYB Hatsune Miku NT by SANMU YYB · Hatsune Miku © Crypton Future Media, INC. www.piapro.net</sub>

## PMX Viewer의 장점

- **Finder와 파일 탐색기에서 바로 3D 미리 보기.** Mac에서는 스페이스 바(훑어보기), Windows에서는 미리 보기 창(`Alt+P`)으로 무거운 프로그램 없이 회전, 확대/축소, 이동할 수 있습니다.
- **원하는 모델을 한눈에.** Finder와 Windows 파일 탐색기 모두 모델 전신 썸네일을 보여 주어, 내려받은 모델 폴더가 똑같은 아이콘으로 가득하지 않습니다.
- **제작자가 만든 모습 그대로.** 모델 자체의 툰·스피어 텍스처를 사용해 MMD 방식으로 셰이딩합니다.
- **모델 점검에 알맞게.** 와이어프레임과 법선을 포함한 6가지 표시 모드, 재질별 단독 표시, 누락된 텍스처 목록.
- **네이티브, 프라이빗, 안전.** Mac 버전은 Swift로 작성되어 Apple의 서명과 공증을 받았고, Windows 버전은 Rust로 작성되어 x64와 ARM64를 지원합니다. 완전히 오프라인으로 동작하며 데이터를 수집하지 않습니다.
- **두 시스템에서 같은 모습.** Windows 버전도 Mac 버전과 같은 툰 셰이딩, 구도, 6가지 표시 모드로 그립니다.
- **무료 오픈 소스**(비상업적 사용).

## 목차

- [PMX Viewer의 장점](#pmx-viewer의-장점)
- [기능](#기능)
- [시스템 요구 사항](#시스템-요구-사항)
- [설치(Mac)](#설치mac)
- [Windows](#windows)
- [사용법(Mac)](#사용법mac)
- [설정(Mac)](#설정mac)
- [자주 묻는 질문](#자주-묻는-질문)
- [문제 해결](#문제-해결)
- [제거](#제거)
- [개인정보와 권한](#개인정보와-권한)
- [라이선스](#라이선스)

## 기능

| | |
|---|---|
| **즉시 미리 보기** | **Mac:** Finder에서 `.pmx` 파일을 선택하고 스페이스 바(훑어보기). **Windows:** 파일 탐색기 미리 보기 창(`Alt+P`)에서 바로 회전, 확대/축소, 이동. |
| **썸네일** | Finder와 Windows 파일 탐색기 모두에서 `.pmx` 아이콘이 모델 전신 3D 렌더링으로 표시됩니다. |
| **뷰어 앱** | Mac과 Windows에서 `.pmx` 파일을 더블 클릭하면 가벼운 독립 창으로 열립니다. |
| **표시 모드** | 두 OS 공통 6가지 모드: 텍스처, 플랫(조명 없음), 클레이, 텍스처 + 와이어프레임, 와이어프레임, 법선. |
| **점검** | 두 OS 모두 어두운/밝은 배경을 지원하며, Mac 버전은 바닥 격자, 재질별 표시·숨김과 단독 표시, 누락된 텍스처 목록을 제공합니다. |
| **이미지 내보내기** | Mac 버전에서 현재 화면을 클립보드에 복사하며 투명 배경도 선택할 수 있습니다. |
| **언어** | Mac 버전은 English, 简体中文, 日本語, 한국어(시스템 언어 자동 적용), Windows 버전 UI는 현재 영어입니다. |

![표시 모드](docs/display-modes.png)

PMX Viewer는 PMX 2.0 / 2.1 파일의 메시, 재질, 텍스처를 표시하며, 툰·스피어 텍스처를 사용해 MMD와 비슷한 음영으로 그립니다. 모션 재생, 본·모프·물리 연산은 하지 않습니다.

## 시스템 요구 사항

- macOS 13 Ventura 이상
- Apple silicon 또는 Intel Mac
- Windows 10 이상(x64 또는 ARM64), [Windows](#windows) 참고

## 설치(Mac)

### 한 줄 설치

터미널에 붙여 넣으세요:

```bash
curl -fsSL https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.sh | bash
```

스크립트가 공증된 최신 릴리스를 내려받아 SHA-256을 확인하고, PMX Viewer를 응용 프로그램 폴더에 복사한 뒤 훑어보기 확장을 켭니다. 다시 실행하면 업데이트됩니다.

### 수동 설치(DMG)

1. [Releases](../../releases) 페이지에서 `PMX-Viewer-<버전>.dmg`를 내려받습니다.
2. DMG를 열고 **PMX Viewer**를 **응용 프로그램** 폴더로 드래그합니다.
3. 응용 프로그램 폴더에서 **PMX Viewer**를 한 번 실행합니다. 인터넷에서 내려받은 앱을 열지 묻는 창이 나오면 **열기**를 누르세요. 처음 실행할 때 훑어보기 확장과 썸네일 확장이 시스템에 등록됩니다.
4. Finder에서 아무 `.pmx` 파일이나 선택하고 스페이스 바를 누르세요.

이 앱은 Developer ID로 서명되었고 Apple의 공증(notarization)을 받았습니다.

확장이 켜져 있는지 확인하려면 **시스템 설정 → 일반 → 로그인 항목 및 확장 프로그램 → 훑어보기**(macOS 15 이상) 또는 **시스템 설정 → 개인정보 보호 및 보안 → 확장 프로그램 → 훑어보기**(macOS 13–14)에서 **PMX Viewer**가 켜져 있는지 보세요.

## Windows

### 할 수 있는 것

| | |
|---|---|
| **썸네일** | 파일 탐색기에서 `.pmx` 파일이 보통 아이콘, 큰 아이콘, 아주 큰 아이콘 보기에서 모델 전신을 보여 줍니다. |
| **미리 보기 창** | 미리 보기 창을 켜고(**보기 → 표시 → 미리 보기 창**, 또는 Alt+P) `.pmx` 파일을 선택합니다. 드래그로 회전, 오른쪽 드래그로 이동, 휠로 확대/축소. |
| **뷰어** | `.pmx` 파일을 더블클릭하면 PMX Viewer로 열립니다. **보기** 메뉴나 `1`–`6` 키로 6가지 표시 모드, `B`로 어두운 배경, `F` 또는 더블클릭으로 초기화. 창에 파일을 끌어다 놓아도 열립니다. |

### 설치

PowerShell에 붙여 넣기(관리자 권한 필요 없음):

```powershell
irm https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.ps1 | iex
```

스크립트가 x64 또는 ARM64 빌드를 고르고, SHA-256을 확인한 뒤 사용자 폴더에 설치하고, `.pmx`용 썸네일·미리 보기·뷰어를 등록합니다. 이미 다른 앱이 `.pmx`를 열도록 되어 있으면 그대로 두므로 **연결 프로그램 → PMX Viewer**를 사용하세요. 같은 명령을 다시 실행하면 업데이트됩니다.

### 제거

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.ps1))) -Uninstall
```

### 수동 설치(ZIP)

1. [Releases](../../releases/latest) 페이지에서 `PMX-Viewer-<version>-windows-x64.zip`(Intel/AMD PC) 또는 `PMX-Viewer-<version>-windows-arm64.zip`(ARM PC)을 내려받습니다.
2. 압축을 풀지 않고 PowerShell에서 내려받은 ZIP으로 설치합니다:

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.ps1))) -From "<ZIP 경로>"
```

썸네일이나 미리 보기 창을 등록하지 않고 독립 뷰어만 써 보려면 ZIP 압축을 푼 뒤 `PMXViewer.exe`를 바로 실행하세요.

### 참고

- PowerShell 한 줄 명령으로 설치할 때 관리자 권한이 필요하지 않습니다.
- 네트워크 공유에 있는 모델은 썸네일에 텍스처가 표시되지 않습니다. Windows가 파일 위치를 알려 주지 않기 때문입니다. 모델 폴더를 로컬 드라이브에 복사하면 표시됩니다.
- 썸네일이 예전 아이콘 그대로라면 로그아웃 후 다시 로그인하거나 파일 탐색기를 다시 시작하세요.

## 사용법(Mac)

### 훑어보기

Finder에서 `.pmx` 파일을 선택하고 **스페이스 바**를 누릅니다. 아래의 마우스, 트랙패드, 키보드 조작으로 둘러보고, 스페이스 바를 다시 누르면 닫힙니다.

### 뷰어 앱

`.pmx` 파일을 더블 클릭하거나 PMX Viewer 아이콘 위로 드래그합니다. 다른 앱이 `.pmx` 파일을 열도록 설정되어 있다면 파일을 우클릭하고 **다음으로 열기 → PMX Viewer**를 선택하세요.

### 마우스와 트랙패드

| 동작 | 마우스 | 트랙패드 |
|---|---|---|
| 회전 | 드래그 | 클릭한 채 드래그 |
| 포인터 쪽으로 확대/축소 | 스크롤 휠, 또는 ⌥ + 위아래 드래그 | 두 손가락 위아래 쓸기, 또는 핀치 |
| 이동 | 우클릭 드래그, 휠 클릭 드래그, ⇧ + 드래그 | ⇧ + 두 손가락 쓸기 |
| 시점 초기화 | 더블 클릭 | 더블 클릭 |

### 키보드

먼저 모델을 한 번 클릭해 화면에 키보드 포커스를 주세요.

| 키 | 동작 |
|---|---|
| `1` `2` `3` `4` `7` | 정면, 뒷면, 오른쪽, 왼쪽, 위에서 보기 |
| 방향 키 | 회전 |
| `+` / `-` | 확대 / 축소 |
| `F` | 시점 초기화 |
| `R` | 자동 회전 켜기/끄기 |
| `W` | 다음 표시 모드 |
| `G` | 바닥 격자 켜기/끄기 |
| `B` | 어두운/밝은 배경 |

### 도구 막대

![도구 막대](docs/toolbar.png)

버튼 위에 포인터를 올리면 이름이 표시됩니다. 왼쪽부터:

| 버튼 | 기능 |
|---|---|
| 시점 | 시점을 초기화하거나 정면, 뒷면, 오른쪽, 왼쪽, 위로 이동 |
| 자동 회전 | 턴테이블처럼 모델을 천천히 돌림 |
| 표시 모드 | 텍스처, 플랫(조명 없음), 클레이, 텍스처 + 와이어프레임, 와이어프레임, 법선 색상 |
| 바닥 격자 | 모델 아래에 점점 흐려지는 격자와 부드러운 그림자 |
| 배경 | 밝은 배경과 어두운 배경 전환 |
| 재질 목록 | 재질 목록: 체크로 표시·숨김, **단독**으로 하나만 표시, **모두 표시** / **모두 숨기기** |
| 이미지 복사 | 현재 화면을 클립보드에 복사. ⌥ + 클릭하면 투명 배경 |
| 설정 | [설정(Mac)](#설정mac) 참고 |
| 조작 방법 | 마우스, 트랙패드, 키보드 조작 요약 |

텍스처를 찾지 못하면 왼쪽 위에 주황색 라벨이 나타납니다. 클릭하면 어떤 파일이 없는지 볼 수 있습니다.

## 설정(Mac)

톱니바퀴 버튼을 누르세요. 설정은 훑어보기와 뷰어 앱이 함께 씁니다.

| 설정 | 효과 |
|---|---|
| 휠을 앞으로 밀면 축소 | 스크롤 휠 확대/축소 방향을 반대로 |
| 트랙패드 두 손가락 스와이프로 이동 | 스와이프가 확대/축소 대신 이동(핀치는 계속 확대/축소) |
| 드래그 회전 방향 반전 | 드래그하면 모델이 반대 방향으로 돎 |
| 어두운 배경 사용(열 때마다) | 모든 모델을 어두운 배경으로 엶 |
| 바닥 격자 표시(열 때마다) | 모든 모델을 바닥 격자와 함께 엶 |

## 자주 묻는 질문

**Mac에서 PMX 파일을 어떻게 여나요?**
PMX Viewer를 설치한 뒤 Finder에서 `.pmx` 파일을 선택하고 스페이스 바를 누르거나, 더블 클릭해 뷰어 앱으로 여세요.

**Windows 파일 탐색기에서 PMX 썸네일과 3D 미리 보기를 보려면 어떻게 하나요?**
위의 한 줄 PowerShell 명령으로 Windows 버전을 설치하세요. `.pmx` 아이콘에 3D 렌더링이 표시되고, 미리 보기 창(`Alt+P`)에서 3D로 둘러보며, 더블 클릭으로 뷰어 앱을 열 수 있습니다.

**Windows x64와 ARM64 중 어떤 파일을 받아야 하나요?**
일반적인 Intel·AMD PC는 `x64`, Snapdragon 등 ARM Windows PC(Apple silicon Mac의 Windows 가상 머신 포함)는 `arm64`입니다. 한 줄 설치 명령이 자동으로 고릅니다.

**Windows 설치에 관리자 권한이 필요한가요?**
아니요. `%LOCALAPPDATA%\Programs\PMX Viewer`에 설치되며 현재 사용자 레지스트리(`HKCU`)만 등록합니다.

**macOS용 MikuMikuDance 뷰어가 있나요?**
MikuMikuDance 자체는 Windows에서만 실행됩니다. PMX Viewer는 MikuMikuDance 없이 MMD 모델(PMX 2.0, 2.1)을 볼 수 있는 Mac·Windows 네이티브 앱입니다.

**Finder에서 PMX 파일 썸네일을 볼 수 있나요?**
네. 설치 후에는 모든 `.pmx` 파일의 아이콘이 모델 렌더링으로 표시됩니다.

**VMD 모션이나 물리를 재생하나요?**
아니요. PMX Viewer는 모델을 보기 위한 앱입니다. 애니메이션은 MikuMikuDance나 Blender와 MMD Tools 애드온을 사용하세요.

**PMD 파일을 열 수 있나요?**
아직은 안 됩니다. `.pmx` 파일만 지원합니다.

**무료인가요?**
비상업적 용도라면 무료입니다. 라이선스상 상업적 사용은 허용되지 않습니다.

## 문제 해결

**스페이스 바를 누르면 모델 대신 파일 아이콘만 보입니다.**
응용 프로그램 폴더에서 PMX Viewer를 한 번 실행한 뒤 터미널에서 `qlmanage -r`을 실행하세요. 훑어보기 확장 설정에서 PMX Viewer가 켜져 있는지 확인하세요([설치(Mac)](#설치mac) 참고). 다른 PMX 훑어보기 플러그인이 설치되어 있다면 제거하세요. macOS는 하나만 사용합니다.

**모델이 하얗게 나오거나 일부 텍스처가 빠져 있습니다.**
텍스처는 모델 안에 저장된 경로를 `.pmx` 파일 기준으로 찾아 읽습니다. 왼쪽 위 주황색 라벨을 눌러 빠진 파일을 확인하고, 모델의 텍스처 폴더를 모델 옆에 두세요. DDS 텍스처는 아직 지원하지 않습니다.

**썸네일이 여전히 예전 아이콘입니다.**
- **Mac:** 터미널에서 `qlmanage -r cache`를 실행하고 Finder 창을 다시 여세요.
- **Windows:** 로그아웃 후 다시 로그인하거나 파일 탐색기를 다시 시작하세요. 네트워크 공유에 있는 모델은 로컬 드라이브에 복사해야 텍스처가 표시됩니다.

**모델이 너무 작거나 크거나 가운데에 있지 않습니다.**
화면을 더블 클릭하거나 `F`를 눌러 초기화하세요. 몸에서 멀리 떨어진 정점이 있는 모델은 그 정점까지 화면에 담기므로, 확대와 이동으로 가까이 보세요.

**처음 실행할 때 "PMX Viewer을(를) 열 수 없습니다"가 나옵니다.**
이 저장소의 Releases 페이지에서 DMG를 내려받았는지 확인하세요.

## 제거

### Mac

1. PMX Viewer를 종료하고 응용 프로그램 폴더에서 휴지통으로 드래그합니다.
2. 선택: 설정 폴더 `~/Library/Group Containers/<TeamID>.com.aniplot.pmxviewer`를 삭제합니다.
3. 터미널에서 `qlmanage -r`을 실행합니다.

### Windows

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.ps1))) -Uninstall
```

`%LOCALAPPDATA%\Programs\PMX Viewer`, 시작 메뉴 바로 가기, 설치 시 등록한 레지스트리 항목을 모두 삭제합니다.

## 개인정보와 권한

PMX Viewer는 Mac과 Windows 모두에서 완전히 오프라인으로 동작하며 어떤 데이터도 수집하지 않습니다.

- **Mac:** 훑어보기 확장은 샌드박스에서 실행되지만, 모델의 텍스처는 보통 모델 옆 폴더에 있습니다. 그래서 확장은 디스크 읽기 전용 접근 권한을 요청합니다. 미리 보는 `.pmx` 파일과 그 파일이 참조하는 텍스처(모델에서 최대 두 단계 위 폴더까지)만 읽고, 자체 설정 파일 외에는 아무것도 쓰지 않습니다. 이 권한 때문에 Mac App Store가 아니라 이곳에서 배포합니다.
- **Windows:** 사용자 폴더(`%LOCALAPPDATA%\Programs\PMX Viewer`)에만 설치하고 현재 사용자 레지스트리(`HKCU`)에만 `.pmx` 확장을 등록합니다. 관리자 권한이나 백그라운드 서비스가 없으며, 선택한 `.pmx` 파일과 주변 텍스처(최대 두 단계 위 폴더까지)만 읽습니다.

## 라이선스

PMX Viewer는 [PolyForm Noncommercial License 1.0.0](LICENSE.md)으로 배포됩니다. 개인, 취미, 연구, 교육, 자선 단체와 공공 기관 등 비상업적 목적이라면 자유롭게 사용, 수정, 공유할 수 있습니다. 상업적 사용은 허용되지 않습니다.

PMX Viewer로 연 모델은 각 모델의 라이선스를 따릅니다.
