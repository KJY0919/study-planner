# 하루한칸 — Flutter 스터디 플래너

날짜별 공부 계획을 세우고, 원하는 길이의 집중 세션과 최근 7일 기록을 확인하는 모바일 앱입니다. 계정 없이 기기 안에 데이터를 저장합니다.

## 기능

- 날짜별 할 일 추가, 완료 표시, 삭제 및 실행 취소
- 삭제한 계획은 휴지통에 30일 보관되며 복원할 수 있습니다. 기간이 지난 계획은 앱 실행 및 사용 중 자동 정리됩니다.
- 과목과 예상 공부 시간 기록
- 하루 계획의 완료율과 예정 공부 시간 표시
- 시간을 직접 설정하는 집중 타이머와 최근 7일 집중 시간 그래프
- 집중 시간 설정에서 종목을 입력하고 오늘의 종목별 집중 시간을 확인할 수 있습니다. 기존 기록은 '일반'으로 표시됩니다.
- `shared_preferences`를 이용한 로컬 저장

## 실행

Flutter 프로젝트와 Android 프로젝트 파일이 준비되어 있습니다. Windows에서는 현재 작업 폴더의 한글 경로 때문에 Android JNI 빌드가 실패하므로, 준비된 영문 경로 연결에서 명령을 실행하세요. 두 경로는 같은 프로젝트 파일을 가리킵니다.

```powershell
cd C:\Users\user\develop\study_planner_link
flutter pub get
flutter devices
flutter run
```

Android 기기를 USB로 연결하거나 에뮬레이터를 실행해야 앱을 실행할 수 있습니다. 기기 없이 설치 파일을 만들려면 영문 경로 연결에서 `flutter build apk --debug`를 실행하세요. 결과물은 `build/app/outputs/flutter-apk/app-debug.apk`에 생성됩니다. iOS용 파일은 macOS에서 `flutter create --platforms=ios .`로 생성할 수 있습니다.

Android 기기가 없을 때는 Chrome에서 화면을 확인할 수 있습니다.

```powershell
cd C:\Users\user\develop\study_planner_link
flutter run -d chrome
```

## 확인

```powershell
flutter analyze
flutter test
```

집중 기록은 초 단위로 저장되며, 세션을 끝내지 않아도 멈추거나 초기화한 시간이 반영됩니다. 진행 중이거나 일시 정지한 타이머의 시간을 바꾸려면 먼저 초기화하세요. 타이머는 앱을 완전히 종료하면 이어서 실행되지 않습니다.
