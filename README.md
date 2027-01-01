# 근력노트

아이폰용 운동 기록 앱. 세트 기록(무게·맨몸·버티기·유산소), 종목별 휴식 타이머와 지난 기록, 잠금화면 표시와 완료 버튼, 기록 달력, 분석, 체중·인바디 추적, 구글 드라이브 백업(원하면 자동)과 파일 백업이 있다.

**[개발 · 화면 디자인 문서](docs/liftnote-spec.md)**: 기능, 화면, 색과 크기, 동작 규칙, 데이터, 겪은 문제와 해결을 모았다. 다른 사람이나 AI가 이어서 만들 때 먼저 읽는다.

## 설치 (윈도우)

1. GitHub의 **Actions** → 가장 위의 성공한 빌드 → 아래 **Artifacts**에서 `LiftNote-ipa`를 받는다.
2. zip을 풀어 나온 `LiftNote.ipa`를 Sideloadly에 끌어다 놓는다.
3. 고급 옵션에서 **Remove app extensions는 체크하지 않는다.** (체크하면 잠금화면 표시가 빠진다)
4. 아이폰에서 개발자 모드를 켜고, 설정 → 일반 → VPN 및 기기 관리에서 앱을 신뢰한다.

## 구성

- `Core` 운동 규칙, 저장 데이터, 집계, 키패드 입력. `swift test --package-path Core`
- `App` 앱 화면과 상태, 소리, 알림
- `Widget` 잠금화면 표시
- `Tools/pictures.py` 운동 그림을 앱용으로 바꾼다
- `Tools/equipment.sh` 직접 만든 종목에 고르는 기구 그림을 받는다. Xcode 프로젝트를 만들기 전에 실행한다
- `Shared` 앱과 위젯이 함께 쓰는 코드
- `project.yml` XcodeGen 설정. Xcode 프로젝트는 빌드할 때 만든다
- `.github/workflows/screens.yml` 시뮬레이터에서 화면을 찍고 `UITests`의 밀기 동작을 시험한다 (직접 실행)

## 그림 출처

`App/Assets.xcassets/Exercises`의 그림은 [Open Exercise Illustrations](https://github.com/hitmanrepo/open-exercise-illustrations)(CC0)를 잘라 밝힌 것이다. AI로 만든 그림이라 참고용이다.

기구 그림: Exercise data by [RepDB (repdb.co)](https://repdb.co). 앱 안에서만 쓸 수 있고 다시 배포할 수 없어서 저장소에 넣지 않고, 빌드할 때 `Tools/equipment.sh`가 [공식 저장소](https://github.com/RepDB/exercise-dataset)에서 받는다.
