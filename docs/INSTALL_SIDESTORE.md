# Mac 없이 내 아이폰에 설치하기 (SideStore)

Windows PC와 무료 Apple ID만으로 한달을 내 아이폰에 설치하는 방법이에요.

```
이 폴더 ──▶ GitHub ──▶ GitHub Actions(클라우드의 Mac)이 Handal.ipa를 만들어요
                                   │
아이폰 Safari로 내려받기 ◀──────────┘
        │
        ▼
SideStore가 내 Apple ID로 서명해서 설치 (7일마다 아이폰에서 새로고침)
```

- 처음 설치할 때는 Windows PC가 필요해요.
- 7일마다 하는 새로고침은 아이폰만으로 돼요.
- 앱을 고치거나 SideStore를 다시 설치할 때는 PC가 필요해요.
- 앱을 고쳐서 GitHub에 올리면 새 설치 파일이 자동으로 만들어져요.
- 가계부 데이터는 아이폰 안에만 있어요. GitHub에는 앱 코드만 올라가요.

## 미리 알아 둘 것

**무료 Apple ID의 제한**

- 설치한 앱은 **7일마다 새로고침**해야 해요. 아이폰의 SideStore 앱에서 하면 돼요.
- 직접 설치한 앱은 **동시에 3개까지** 켜 둘 수 있어요. SideStore가 1개를 차지해요.
- **7일 동안 App ID를 10개까지** 만들 수 있어요. 한달은 앱과 위젯에 2개를 써요. 새로고침할 때는 새로 쓰지 않아요.

**SideStore 버전**

- 2026년 12월 기준으로 iloader의 **Stable**이 설치하는 0.7.0-alpha를 쓰면 돼요.
- 0.6.4와 그 이전 버전은 로그인이 되지 않으니 쓰지 마세요.

**준비물**

| 준비물 | 참고 |
|---|---|
| Windows PC | 64비트 Windows 8 이상. ARM 기반 Windows는 안 돼요 |
| 아이폰 | iOS 17 이상, 잠금 암호 설정 |
| USB 케이블 | 처음 한 번만 써요 |
| Wi-Fi | 설치와 새로고침은 Wi-Fi에서만 돼요 |
| Apple ID | 무료 계정이면 돼요. 아이폰에 로그인된 계정과 달라도 되고, 이 용도로 따로 만든 계정도 괜찮아요. 다만 **앞으로 계속 같은 계정**을 써야 해요 (아래 "데이터를 지키려면" 참고) |
| GitHub 계정 | [github.com](https://github.com)에서 무료로 만들어요 |
| Git for Windows | [git-scm.com](https://git-scm.com/download/win)에서 받아요. Claude에게 올려 달라고 할 때도 필요해요 |

## 1단계. GitHub에 올리고 설치 파일 만들기

PC에 [Git](https://git-scm.com/download/win)이 깔려 있으면 GitHub Desktop은 없어도 돼요. 올리는 일은 Claude에게 부탁하거나 아래 명령어로 직접 하면 돼요.

1. [github.com](https://github.com)에 로그인하고 오른쪽 위 **+ > New repository**를 눌러 빈 저장소를 만들어요.
   - **Repository name**은 `handal`처럼 영어로 적어요.
   - **Add README**, **.gitignore**, **license**는 모두 고르지 마세요. 저장소가 비어 있어야 해요.
   - 공개 여부를 골라요.
     - **Public(추천)**
       - 빌드 시간이 무료로 무제한이에요.
       - 아이폰에서 로그인 없이 설치 파일을 받을 수 있어요.
       - 코드는 누구나 볼 수 있지만, 가계부 데이터는 올라가지 않아요.
     - **Private**
       - GitHub 무료 계정은 Mac 빌드를 한 달에 약 190분까지 무료로 쓸 수 있어요. 한 번 올릴 때 테스트와 설치 파일 만들기가 함께 돌아서, 대략 한 달 열 번쯤 올릴 수 있어요.
       - 설치 파일을 받을 때 아이폰 Safari에서 GitHub에 로그인해야 해요.
   - **Create repository**를 눌러요.
2. 커밋에 적히는 이메일과 이름을 숨겨요. 공개 저장소라면 꼭 해 두세요.
   - GitHub의 **Settings > Emails**에서 **Keep my email addresses private**를 켜요.
   - 그 아래에 나오는 `…@users.noreply.github.com` 주소를 복사해 둬요.
   - 커밋에는 이름도 함께 적혀요. 실명 대신 GitHub 아이디를 쓰면 돼요.
3. 이 폴더를 GitHub에 올려요.
   - **Claude에게 부탁하기**: 저장소 주소와 noreply 주소를 알려 주고 "올려 줘"라고 하면 돼요.
   - **직접 하기**: 아래 "명령어로 직접 올리기"를 따라 해요.
   - 처음 올릴 때 GitHub 로그인 창이 뜨면 로그인해요.
4. 웹 브라우저에서 내 저장소를 열고 **Actions** 탭을 눌러요.
   - 두 가지 작업이 저절로 시작돼요. 10분 안팎이 걸려요.
     - **아이폰 설치 파일 만들기 (SideStore)**: 설치 파일을 만들어요.
     - **iOS build & test**: 앱이 제대로 계산하는지 테스트해요.
   - **아이폰 설치 파일 만들기 (SideStore)** 줄에 초록색 체크가 뜨면 설치할 수 있어요.
   - **iOS build & test**만 빨간 ✕라면 설치는 할 수 있어요. 그래도 Claude에게 알려 주세요.
   - **아이폰 설치 파일 만들기 (SideStore)**가 빨간 ✕라면 아래 "문제가 생겼을 때"를 봐 주세요.
5. 설치 파일을 받을 주소를 확인해요.
   - **아이폰 설치 파일 만들기 (SideStore)** 줄을 누르면 아래쪽 요약(Summary)에 주소가 나와요.
   - 저장소 오른쪽의 **Releases > 한달 최신 빌드**에도 `Handal.ipa`가 올라가 있어요.
   - 주소 모양: `https://github.com/<내 아이디>/<저장소 이름>/releases/latest/download/Handal.ipa`
   - 이 주소를 메모나 즐겨찾기에 저장해 두면 편해요.

> `Config/Base.xcconfig`의 `BUNDLE_ID_PREFIX`는 그대로 둬도 돼요. SideStore가 뒤에 내 팀 ID를 붙여서 나만의 이름으로 만들어 줘요.
> 바꾸고 싶으면 **처음 설치하기 전에만** 바꾸고, 영어 소문자·숫자·점(.)만 쓰세요. 하이픈(-)을 쓰면 설치 파일 만들기가 실패해요.

### 명령어로 직접 올리기 (선택)

Claude에게 부탁했다면 이 부분은 건너뛰어도 돼요.

1. 파일 탐색기에서 이 폴더를 열고, 위쪽 주소창에 `powershell`을 입력한 뒤 Enter를 눌러요. 이 폴더에서 PowerShell 창이 열려요.
2. 아래 명령을 한 줄씩 입력해요. `<…>` 부분은 내 값으로 바꿔요.

```powershell
git init -b main
```

```powershell
git config user.email "<내 noreply 주소>"
```

```powershell
git config user.name "<내 GitHub 아이디>"
```

```powershell
git add -A
```

```powershell
git commit -m "첫 버전"
```

```powershell
git remote add origin https://github.com/<내 아이디>/<저장소 이름>.git
```

```powershell
git push -u origin main
```

- 저장소 주소는 새로 만든 저장소 화면의 HTTPS 주소를 복사해도 돼요.
- `git config user.email`과 `git config user.name`은 이 폴더에만 적용돼요. 다른 프로젝트의 설정은 바뀌지 않아요.
- 버튼으로 하고 싶으면 [GitHub Desktop](https://desktop.github.com)을 깔아도 돼요. **File > Add local repository**로 이 폴더를 고르면 이미 만든 저장소를 그대로 불러와요.

## 2단계. PC로 SideStore 설치하기 (처음 한 번)

**PC에서**

1. iTunes를 설치해요. Microsoft Store 버전보다 [Apple 웹사이트 버전](https://www.apple.com/itunes/download/win64)을 권장해요.
2. [iloader](https://iloader.app)를 설치해요.
   - [iloader.app](https://iloader.app)이나 [GitHub 릴리스](https://github.com/nab138/iloader/releases)에서만 받으세요. 다른 곳에서 받은 파일은 쓰지 마세요.

**아이폰에서**

3. App Store에서 [LocalDevVPN](https://apps.apple.com/app/localdevvpn/id6755608044)을 설치해요.
   - 아이폰 안에서만 도는 VPN이에요. 설치하거나 새로고침할 때 켜져 있어야 해요.

**PC에 연결해서**

4. 아이폰을 USB로 PC에 연결하고, 아이폰에 뜨는 "이 컴퓨터를 신뢰하겠습니까?"에서 **신뢰**를 눌러요.
5. iloader를 열고 Apple ID로 로그인해요.
6. 아이폰을 고르고 **Install SideStore (Stable)**을 눌러요.

**다시 아이폰에서**

7. **설정 > 일반 > VPN 및 기기 관리**에서 내 Apple ID를 눌러 신뢰해요.
   - iOS 18 이상에서는 "허용 및 재시동" 버튼이 나와요. 암호를 넣으면 돼요.
8. **설정 > 개인정보 보호 및 보안 > 개발자 모드**를 켜요. 아이폰이 다시 시작돼요.
   - 다시 켜진 뒤 "개발자 모드를 켜겠습니까?"가 나오면 **켜기**를 누르고 암호를 넣어요.
9. LocalDevVPN을 열고 **Connect**를 눌러요. VPN 구성 추가를 허용해요.
10. SideStore를 열고 iloader에서 쓴 **같은 Apple ID**로 로그인해요.
11. **My Apps** 탭에서 SideStore 옆의 **7 DAYS**를 눌러 **SideStore부터 새로고침**해요.
    - 인증서를 다시 만들지 물으면 **예**를 눌러요.
    - 이 새로고침을 하기 전에 다른 앱을 설치하지 마세요.

## 3단계. 한달 설치하기

1. 아이폰 **Safari**로 1단계에서 저장한 주소를 열어 `Handal.ipa`를 내려받아요.
   - 파일 앱의 "다운로드" 폴더에 저장돼요.
   - 비공개 저장소라면 먼저 Safari에서 github.com에 로그인해요.
2. **Wi-Fi**와 **LocalDevVPN**이 켜져 있는지 확인해요.
3. SideStore의 **My Apps** 탭에서 왼쪽 위 **+**를 누르고 `Handal.ipa`를 골라요.
   - 버전에 따라 "Choose from Files" 메뉴가 먼저 나올 수 있어요.
   - 설치 확인 창이 나오면 **Install**을 눌러요.
4. **"App Contains Extensions"** 창이 나오면 **Keep App Extensions (Register App ID for Each Extension)**을 골라요.
   - 한달의 위젯이 여기에 들어 있어요.
   - **Remove App Extensions**를 누르면 위젯이 지워져요.
   - **Use Main Profile**은 위젯이 제대로 동작하는지 확인되지 않아서 권하지 않아요.
5. 설치가 끝나면 홈 화면에 **한달**이 생겨요. SideStore 목록에는 "Handal"로 보일 수 있어요.
6. 한달을 열고 **설정 탭 > 정보 > 위젯 연결**이 **연결됨**인지 확인해요.
7. 홈 화면의 빈 곳을 길게 눌러 위젯을 추가해요.
   - iOS 18 이상: 왼쪽 위 **편집 > 위젯 추가**를 눌러요.
   - iOS 17: 왼쪽 위 **+**를 눌러요.
   - 목록에서 "한달"을 찾아 원하는 크기를 골라요.

### 잠금 화면에서 빠른 입력 열기

앱 안의 **설정 탭 > 도움말**에도 같은 방법이 그림과 함께 있어요.

- **시계 아래에서 앱을 열지 않고 바로 적기** (iOS 18.2 이상)
  1. 화면을 켜고, 밀어 올리지 말고 **배경의 빈 곳**을 손가락으로 꾹 눌러요. 아래에 나온 **사용자화**를 누르고, 고르는 화면이 나오면 **잠금 화면**을 골라요.
  2. 시계 아래 위젯 줄을 눌러요. 꽉 찼으면 **−**를 눌러 하나를 빼요.
  3. 목록에서 **단축어**를 누르고, 가운데 그림을 눌러요. 위 빈칸에 바로 놓여요.
  4. 방금 놓인 그림을 누르고 **한달**, **바로 적기**를 차례로 눌러요.
  5. 작은 창을 **X**로 닫고, 오른쪽 위 **완료**를 눌러요.
  6. 쓸 때는 그림을 눌러요. 화면 위쪽에 글자 칸이 뜨면 "점심 12000 아빠"처럼 적고 파란 버튼을 눌러요.
- **맨 아래 버튼으로 바로 적기** (iOS 18.2 이상)
  1. 화면을 켜고, 밀어 올리지 말고 **배경의 빈 곳**을 손가락으로 꾹 눌러요. 아래에 나온 **사용자화**를 누르고, 고르는 화면이 나오면 **잠금 화면**을 골라요.
  2. 손전등이나 카메라 버튼의 **−**를 눌러 빼요.
  3. 빈자리의 **+**를 누르고 **단축어**나 **단축어 실행**을 골라요. (아이폰 버전에 따라 이름이 달라요.)
  4. **선택**을 누르고, **한달**을 누른 다음 **바로 적기**를 눌러요. 안 보이면 한달을 한 번 열었다가 다시 해 보세요.
  5. 빈 곳을 눌러 작은 창을 닫고, 오른쪽 위 **완료**를 눌러요.
  6. 쓸 때는 버튼을 지그시 눌러요. 글자 칸이 뜨면 "점심 12000 아빠"처럼 적고 파란 버튼을 눌러요. 칸을 오래 열어 두면 아이폰이 적은 것을 넘겨주지 못할 때가 있으니, 노란 체크가 붙은 답이 안 뜨면 한달을 열어 확인하고 없으면 다시 적어 주세요.
- **시계 아래에 일정 · 오리 · 기록 위젯 넣기** (iOS 17 이상)
  1. 화면을 켜고, 밀어 올리지 말고 **배경의 빈 곳**을 손가락으로 꾹 눌러요. 아래에 나온 **사용자화**를 누르고, 고르는 화면이 나오면 **잠금 화면**을 골라요.
  2. (iOS 18.2 이상이면 **빠른 입력** 대신 위의 단축어 위젯을 넣는 편이 좋아요.) 시계 아래 위젯 칸을 누르고 목록에서 **한달**을 눌러요. **오늘과 내일 일정**을 누르고, 옆으로 넘기면서 **오리 예산**과 **빠른 입력**을 차례로 눌러요. 칸이 다 찼으면 먼저 빼요.
  3. 일정은 캘린더에 적은 대로 저절로 나와요. **기록**을 누르면 빠른 입력 창이 열리고, 지출을 적고 나오면 오리가 영수증을 먹어요. 오리가 노란색으로 나오는 큰 위젯은 홈 화면에 넣을 수 있어요.
- 제어 센터에도 넣을 수 있어요: 제어 센터를 열고 왼쪽 위 **+ > 제어 항목 추가**에서 **단축어**나 **단축어 실행**을 누르고, 위와 같이 **바로 적기**를 골라요. 빠른 입력 창을 여는 버튼은 같은 목록에 있는 **한달**의 **빠른 입력**이에요.

## 4단계. 7일마다 새로고침

- SideStore는 iOS가 허락할 때 백그라운드에서 스스로 새로고침해요.
  - LocalDevVPN을 켜 두고 Wi-Fi에 연결돼 있어야 해요.
  - **설정 > 일반 > 백그라운드 앱 새로 고침**에서 SideStore를 켜 두세요.
  - iOS가 정하는 때라 꼭 된다는 보장은 없어요.
- 더 확실하게 하려면 단축어 자동화를 만들어요. (선택)
  1. **단축어 앱 > 자동화 > 새로운 자동화 > 특정 시간**에서 매일 같은 시간을 골라요.
  2. SideStore의 **Refresh All Apps**를 넣고 **즉시 실행**으로 저장해요.
- **5~6일에 한 번은 SideStore를 열어** 남은 날짜를 확인해요. 숫자를 누르면 바로 새로고침돼요.
- 7일이 지나면 한달이 열리지 않아요. SideStore에서 새로고침하면 다시 열려요.
- SideStore 자체도 기간이 지나면 열리지 않아요. 그때는 PC의 iloader로 **같은 Apple ID**를 써서 SideStore를 다시 설치해요.

## 앱을 고친 뒤 업데이트하기

1. 업데이트하기 전에 한달의 **설정 탭 > 데이터 > 백업 내보내기**로 백업을 받아 두면 안전해요.
2. 바뀐 내용을 GitHub에 올려요.
   - **Claude에게 부탁하기**: "올려 줘"라고 하면 돼요.
   - **직접 하기**: 이 폴더의 PowerShell에서 아래 세 줄을 차례로 입력해요. `"…"` 안에는 무엇을 바꿨는지 적어요.
     - PowerShell 여는 방법: 파일 탐색기에서 이 폴더를 열고 주소창에 `powershell`을 입력한 뒤 Enter를 눌러요.
     ```powershell
     git add -A
     ```
     ```powershell
     git commit -m "무엇을 바꿨는지 한 줄"
     ```
     ```powershell
     git push
     ```
   - **GitHub Desktop을 쓴다면**: 왼쪽 아래 **Summary** 칸에 한 줄 적고 **Commit … to main**을 누른 뒤, 위쪽의 **Push origin**을 눌러요.
3. Actions가 새 `Handal.ipa`를 만들 때까지 10분쯤 기다려요.
4. 아이폰 **파일 앱 > 다운로드**에 있는 예전 `Handal.ipa`를 먼저 지워요.
   - 지우지 않으면 새 파일 이름 뒤에 숫자가 붙어서 헷갈려요.
5. 3단계처럼 Safari로 받고 SideStore의 **+**로 설치해요.
   - **앱을 지우지 말고 그 위에 설치**하면 데이터가 그대로 남아요.
   - "App Contains Extensions" 창에서는 이번에도 **Keep App Extensions (Register App ID for Each Extension)**을 골라요.
6. **설정 탭 > 정보 > 버전** 괄호 안 숫자로 몇 번째 빌드인지 확인할 수 있어요.

## 데이터를 지키려면

- **한달 앱을 지우지 마세요.** 앱을 지우면 아이폰 안의 데이터도 함께 지워져요.
- **SideStore에는 늘 같은 Apple ID로 로그인하세요.** 다른 Apple ID로 설치하면 다른 앱으로 설치돼서 빈 화면부터 시작해요.
- 첫 설치 뒤에는 `Config/Base.xcconfig`의 `BUNDLE_ID_PREFIX`를 바꾸지 마세요. 바꾸면 새 앱으로 설치돼요.
- 가끔 **설정 탭 > 데이터 > 백업 내보내기**로 파일 앱이나 iCloud Drive에 백업해 두세요.
  - 무슨 일이 생겨도 **백업 불러오기**로 되살릴 수 있어요.

## 문제가 생겼을 때

**Actions에 빨간 ✕가 떴어요**

- 실패한 단계를 눌러 빨간 글씨로 나온 오류를 복사해서 Claude에게 보내 주세요.
- 이 코드는 Mac에서 빌드해 본 적이 없어서, 처음 몇 번은 오류가 날 수 있어요.

**위젯이 비어 보일 때 (위젯 연결: 연결 안 됨)**

1. 최신 `Handal.ipa`로 다시 설치해요. 앱을 지우지 말고 그 위에 설치해요.
2. 설치할 때 **Remove App Extensions**나 **Use Main Profile**을 고르지 않았는지 확인해요.
3. 그래도 안 되면 SideStore의 **설정 > Developer Portal Services**에서 아래를 확인해요. **아무것도 바꾸지 말고 Save도 누르지 마세요.**
   - **App Groups**에 `group.….handal.<팀 ID>` 모양의 그룹이 있는지 봐요.
   - **App IDs**에서 한달 App ID와 위젯 App ID를 각각 눌러, **Associated App Groups**에 그 그룹이 선택돼 있는지 봐요.
   - 이 화면들을 캡처해서 Claude에게 보내 주세요.
   - My Apps에서 한달을 길게 눌러 나오는 정보 화면은 쓰지 마세요. 0.7.0-alpha에서는 팀 ID가 붙기 전 원래 이름을 보여 줘서 확인에 도움이 안 돼요.

**SideStore 로그인이 안 돼요 (503, -22441, -45063 같은 오류)**

공식 문서의 [로그인 오류 안내](https://docs.sidestore.io/docs/troubleshooting/common-issues)에 나온 순서대로 SideStore 설정을 바꿔 봐요.

1. **User Customizations**에서 **On-Device Anisette**를 꺼요.
2. **Anisette Servers**에서 **SideStore (new)**를 골라요.
3. **Enable Auto Rotation**을 꺼요.
4. **Anisette Client Config**에서 **Remote Server Sync**를 누르고 저장해요.
5. **Reset adi.pb**를 눌러요. 헤더는 지우지 말고 남겨 둬요.
6. 다시 로그인해요.

**"No Wi-Fi/VPN" 같은 연결 오류가 나요 (1414, 27 등)**

1. Wi-Fi와 LocalDevVPN이 모두 켜져 있는지 확인해요.
2. 아이폰을 다시 시작하고 LocalDevVPN을 다시 연결해요.
3. 그래도 안 되면 PC의 iloader로 페어링 파일을 다시 넣어요.
4. iOS 26.4 이상에서 오류 27(AFC)이나 연결 오류가 계속되면 [공식 오류 코드 문서](https://docs.sidestore.io/docs/troubleshooting/error-codes)를 보세요.
   - 공식 문서는 이 경우 SideStore nightly 버전을 권해요. iloader에서 nightly로 설치할 수 있어요.

**App ID 한도 오류 (1009)**

- 7일 동안 만들 수 있는 App ID 10개를 다 썼어요.
- 가장 오래된 App ID가 풀릴 때까지 기다려야 해요. 다른 앱을 여러 번 지웠다 설치하지 않으면 생기지 않아요.

## 참고 링크

- SideStore 공식 문서
  - [준비물](https://docs.sidestore.io/docs/installation/prerequisites)
  - [설치](https://docs.sidestore.io/docs/installation/install)
  - [자주 생기는 문제](https://docs.sidestore.io/docs/troubleshooting/common-issues)
  - [오류 코드](https://docs.sidestore.io/docs/troubleshooting/error-codes)
- [SideStore 릴리스 (버전 확인)](https://github.com/SideStore/SideStore/releases)
- [App ID 제한 설명 (AltStore FAQ)](https://faq.altstore.io/altstore-classic/app-ids)
