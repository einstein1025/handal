import Foundation

/// 이름만 보면 아는 가게·서비스. 아이콘은 앱스토어에 올라온 공식 앱의 것을 쓰고,
/// 앱이 없는 곳은 그 가게 공식 홈페이지에 있는 로고를 쓴다 (`BrandIconStore`).
struct Brand: Identifiable, Hashable, Sendable {
    /// 앱스토어의 앱 번호 (apps.apple.com/kr/app/id…). 앱이 없는 곳은 0보다 작은 수.
    let id: Int
    /// 내용에서 찾을 이름 (소문자). 한글이 든 이름은 띄어쓰기를 무시하고, 영어 이름은 낱말로 떨어져 있을 때만 맞는다.
    let keywords: [String]
    /// 다른 말 속에 흔히 들어 있어서 따로 떨어져 있을 때만 맞는 이름 ("메가 라떼"는 맞고 "오메가3"은 아니다)
    let exact: [String]
    /// 앱을 찾을 앱스토어의 나라. 한국에 앱이 없는 곳(던킨)은 본사의 나라에서 찾는다.
    let country: String
    /// 앱이 없는 곳의 로고 주소. 앱이 있으면 nil.
    let picture: URL?

    private static func app(
        _ id: Int, _ names: String..., exact: [String] = [], country: String = "kr"
    ) -> Brand {
        Brand(id: id, keywords: names, exact: exact, country: country, picture: nil)
    }

    /// 앱이 없는 곳. 번호는 저장하는 파일 이름이 되니, 줄을 지우더라도 다른 곳에 다시 쓰지 않는다.
    private static func site(_ number: Int, _ address: String, _ names: String..., exact: [String] = []) -> Brand {
        Brand(id: -number, keywords: names, exact: exact, country: "kr", picture: URL(string: address))
    }

    static let all: [Brand] = apps + sites

    private static let apps: [Brand] = [
        // 구독
        app(544_007_664, "유튜브", "유투브", "youtube"),
        app(1_017_492_454, "유튜브뮤직", "유투브뮤직", "youtube music"),
        app(363_590_051, "넷플릭스", "넷플", "netflix"),
        app(324_684_580, "스포티파이", "spotify"),
        app(1_446_075_923, "디즈니플러스", "디즈니+", "disney+", "disney plus"),
        app(400_101_401, "tving", "티빙이용권", "티빙구독", "티빙결제", exact: ["티빙"]),
        app(987_782_077, "웨이브", "wavve"),
        app(1_096_493_180, "왓챠", "watcha"),
        app(1_536_885_649, "쿠팡플레이"),
        app(1_169_440_095, "라프텔", "laftel"),
        app(6_448_311_069, "챗gpt", "챗지피티", "chatgpt", "chat gpt", "gpt", "openai", "쳇지피티", exact: ["지피티"]),
        app(6_473_753_684, "클로드", "claude"),
        app(415_597_317, "melon", "멜론이용권", "멜론구독", "멜론스트리밍", "멜론정기", "멜론티켓", exact: ["멜론"]),
        app(858_266_085, "지니뮤직"),
        app(1_108_187_390, "애플뮤직", "apple music"),
        app(1_232_780_281, "노션", "notion"),
        app(1_451_784_328, "구글원", "google one"),
        app(284_815_942, "구글", "google"),
        app(6_477_489_729, "제미나이", "제미니", "gemini"),
        app(897_446_215, "캔바", "canva"),
        app(570_060_128, "듀오링고", "duolingo"),
        app(1_213_788_923, "밀리의서재"),
        app(338_813_698, "리디북스", "ridi", exact: ["리디"]),
        app(315_795_555, "네이버웹툰", "웹툰"),
        app(736_602_666, "카카오웹툰"),
        app(616_643_813, "카카오페이지"),
        app(495_369_748, "스팀게임", "스팀월렛", "steam"),
        // 쇼핑
        app(393_499_958, "네이버", "naver"),
        app(454_434_967, "쿠팡", "로켓와우", "coupang"),
        app(1_003_139_529, "무신사", "musinsa"),
        app(789_634_744, "29cm"),
        app(1_084_960_428, "에이블리"),
        app(976_131_101, "지그재그"),
        app(1_490_580_239, "kream"),
        app(730_814_188, "유니클로", "uniqlo"),
        app(873_779_010, "올리브영", "올영"),
        app(1_070_715_498, "다이소"),
        app(397_938_216, "11번가"),
        app(340_330_132, "g마켓", "지마켓", "gmarket"),
        app(786_135_420, "쓱닷컴", "ssg"),
        app(436_672_029, "알리익스프레스", "aliexpress", exact: ["알리"]),
        app(1_641_486_558, "테무", "temu"),
        app(1_018_769_995, "당근마켓", "당근거래", "당근페이", exact: ["당근"]),
        app(395_672_275, "번개장터", exact: ["번장"]),
        app(1_452_164_827, "이케아", "ikea"),
        app(1_008_236_892, "오늘의집"),
        app(464_243_977, "교보문고"),
        app(670_116_327, "메가스터디", "메가패스", "메가인강", "메가강의", "메가교재", "메가모의고사", "메가수학", "메가국어", "메가영어", "메가러셀"),
        app(360_051_536, "예스24", "yes24"),
        app(365_898_918, "알라딘"),
        // 배달·예약
        app(378_084_485, "배민", "배달의민족"),
        app(1_445_504_255, "쿠팡이츠", "coupang eats", "쿠팡잇츠"),
        app(543_831_532, "요기요"),
        app(1_598_850_912, "땡겨요"),
        app(1_355_591_390, "먹깨비"),
        app(1_530_874_203, "배달특급"),
        app(1_485_193_566, "캐치테이블"),
        app(1_388_891_287, "테이블링"),
        app(1_350_702_018, "패스오더"),
        app(376_313_183, "해피포인트"),
        app(1_476_336_782, "해피오더"),
        // 카페
        app(466_682_252, "스타벅스", "스벅", "starbucks"),
        app(1_473_428_031, "메가커피", "메가mgc", "메가엠지씨", "메가엠지시", "mega coffee", "megacoffee", "메가아아", "메가아메", "메가라떼", "메가리카노", exact: ["메가"]),
        app(6_742_086_811, "컴포즈", "콤포즈", "compose coffee"),
        app(1_129_166_701, "이디야", "ediya"),
        app(1_225_957_208, "투썸", "twosome"),
        app(1_423_434_541, "빽다방", "백다방"),
        app(956_138_792, "할리스", "hollys"),
        app(1_631_064_511, "더벤티"),
        app(1_486_263_787, "매머드커피", "메머드커피", "매머드익스프레스", "메머드익스프레스", exact: ["매머드", "메머드"]),
        app(1_482_718_354, "커피빈", "coffee bean"),
        app(1_017_265_117, "폴바셋", "폴바샛", "paul bassett"),
        app(977_866_910, "탐앤탐스", "탐엔탐스", exact: ["탐탐"]),
        app(1_319_211_939, "바나프레소"),
        app(6_443_460_235, "텐퍼센트커피", "텐퍼센트"),
        app(6_760_605_739, "하삼동커피", "하삼동"),
        app(6_740_890_603, "감성커피"),
        app(6_798_114_115, "만랩커피", "만렙커피"),
        app(1_668_786_566, "더리터"),
        app(1_544_726_070, "아임일리터"),
        app(6_744_308_615, "우지커피"),
        app(6_752_681_348, "백억커피"),
        app(6_751_829_604, exact: ["커피베이"]),
        app(1_545_107_785, "카페봄봄"),
        app(1_498_737_615, "카페게이트"),
        app(6_800_228_937, "카페인중독"),
        app(6_737_788_391, "하이오커피"),
        app(1_642_465_716, "매스커피"),
        app(6_802_936_283, "청자다방"),
        app(1_328_689_871, "비트커피"),
        app(6_754_361_112, "카페베네"),
        app(1_489_151_960, "드롭탑", "드랍탑"),
        app(1_097_036_744, "달콤커피"),
        app(6_446_664_151, "테라로사"),
        app(1_437_734_675, "아티제"),
        app(6_471_039_130, "팀홀튼", "팀호튼", "팀홀턴", "tim hortons"),
        app(1_609_639_566, "네스프레소", "nespresso"),
        app(6_480_482_864, "브런치빈"),
        app(1_470_923_540, "요거프레소"),
        app(1_644_057_230, "쥬씨"),
        app(1_557_809_323, "공차"),
        app(1_472_491_247, "아마스빈"),
        app(6_657_979_598, "차백도"),
        app(1_056_813_463, "던킨", "dunkin", "덩킨", country: "us"),
        app(1_440_573_734, "블루보틀", "블루바틀", "blue bottle", "bluebottle", exact: ["블보"], country: "us"),
        app(6_745_142_753, "벌크커피"),
        app(448_122_894, "스무디킹", "smoothie king", country: "us"),
        // 빵·디저트
        app(1_604_719_290, "파리바게뜨", "파리바게트", "빠리바게뜨", "빠리바게트", "파리바케트", "파리바케뜨", exact: ["파바", "빠바"]),
        app(6_443_870_180, "뚜레쥬르", "뚜레주르", "뜌레쥬르"),
        app(6_742_874_436, "배스킨라빈스", "베스킨라빈스", "배스킨", "베스킨", "baskin", exact: ["배라", "베라"]),
        app(1_634_633_788, "성심당"),
        app(6_754_139_782, "설빙"),
        app(6_450_559_213, "요아정", "요거트아이스크림의정석"),
        app(1_611_306_390, "디저트39"),
        app(6_757_827_395, "와플대학"),
        app(1_507_841_523, "빌리엔젤"),
        app(6_744_206_080, "브레댄코"),
        app(1_471_995_206, "안스베이커리"),
        app(6_471_373_949, "뚜쥬루"),
        app(6_757_993_139, exact: ["사과당"]),
        app(6_743_470_000, exact: ["고망고"]),
        app(6_748_970_977, "빨라쪼"),
        app(482_752_836, "크리스피크림", "크리스피도넛", "크리스피도너츠", "krispy kreme", country: "us"),
        app(733_359_914, "앤티앤스", "앤티엔스", "안티앤스", "auntie anne's", "auntie annes", "엔티앤스", "엔티엔스", country: "us"),
        app(1_463_017_559, "하겐다즈", "하겐다스", "하겐다츠", "haagen dazs"),
        // 버거·샌드위치
        app(1_217_507_712, "맥도날드", "맥도널드", "맥날", "mcdonald", "맥모닝", "맥딜리버리"),
        app(1_017_567_032, "버거킹", "burger king"),
        app(939_521_328, "롯데리아", "롯데잇츠", exact: ["롯리"]),
        app(6_475_806_498, "맘스터치", "맘터"),
        app(1_255_799_839, "kfc", "케이에프씨"),
        app(1_576_782_382, "노브랜드버거"),
        app(6_484_162_840, "프랭크버거"),
        app(6_758_772_033, "파파이스", "popeyes"),
        app(6_740_196_427, "왓더버거"),
        app(6_822_975_626, "다운타우너"),
        app(6_763_393_160, "치폴레", "chipotle"),
        app(1_516_736_468, "서브웨이", "써브웨이", "subway"),
        app(6_743_387_178, "퀴즈노스"),
        app(6_744_918_541, "지미존스"),
        app(6_739_762_348, "이삭토스트", "이삭베이글", exact: ["이삭"]),
        app(6_747_328_830, "에그드랍", "에그드롭", "egg drop"),
        app(317_279_545, "쉐이크쉑", "셰이크쉑", "쉑쉑", "shake shack", country: "us"),
        app(683_336_616, "파이브가이즈", "five guys"),
        app(497_387_361, "타코벨", "taco bell", country: "us"),
        // 치킨·피자
        app(6_463_020_512, "bbq", "비비큐"),
        app(6_740_256_361, "bhc", "비에이치씨"),
        app(1_540_029_579, "교촌"),
        app(6_444_176_130, "굽네"),
        app(1_541_274_219, "네네치킨", exact: ["네네"]),
        app(1_660_491_555, "처갓집양념", "처갓집치킨", "처가집양념", "처가집치킨", "처갓집슈프림", "처갓집후라이드"),
        app(1_560_262_136, "멕시카나"),
        app(6_444_139_679, "푸라닭"),
        app(6_767_444_742, "자담치킨", exact: ["자담"]),
        app(6_478_199_855, "노랑통닭"),
        app(6_754_001_698, "호식이두마리", "호식이치킨", exact: ["호식이"]),
        app(6_448_499_435, "또래오래"),
        app(6_447_659_189, "바른치킨"),
        app(6_740_794_373, "기영이숯불", "기영이치킨"),
        app(1_631_965_959, "꾸브라꼬"),
        app(1_637_753_055, "순살만공격"),
        app(6_450_942_457, "치킨플러스"),
        app(6_739_276_696, "맛닭꼬"),
        app(6_798_938_676, "후라이드참잘하는집", "후참잘"),
        app(1_597_703_930, "아주커"),
        app(1_604_116_811, "범프리카"),
        app(371_008_429, "도미노피자", "도미노", "domino"),
        app(393_761_209, "피자헛", "pizza hut"),
        app(6_749_885_445, "미스터피자"),
        app(488_012_198, "파파존스", "papa johns"),
        app(1_051_191_835, "피자알볼로", "알볼로"),
        app(6_451_103_932, "반올림피자"),
        app(6_739_410_815, "노모어피자"),
        app(6_466_751_605, "7번가피자"),
        app(6_754_239_181, "부어치킨"),
        // 밥집·분식
        app(1_169_325_100, "본죽", exact: ["본도시락", "본설렁탕"]),
        app(1_190_023_113, "엽기떡볶이", "동대문엽기", "엽떡"),
        app(6_478_897_187, exact: ["두찜"]),
        app(1_667_708_740, "삼첩분식"),
        app(1_592_017_042, "땅스부대찌개", "땅스"),
        app(1_612_359_050, "스쿨푸드"),
        app(1_613_880_559, "얌샘"),
        app(6_502_722_509, "인생아구찜"),
        app(1_668_282_553, "동궁찜닭"),
        app(6_817_645_719, "샤브올데이"),
        app(6_465_872_138, "쿠우쿠우"),
        app(410_254_248, "아웃백", "outback"),
        app(6_742_396_381, "애슐리"),
        app(976_523_892, "매드포갈릭"),
        app(6_821_247_813, "강강술래"),
        app(6_748_287_961, "슬로우캘리"),
        app(6_755_097_227, "샐러리아"),
        app(1_619_246_842, "훅트포케"),
        app(6_748_004_029, "라돌이마라탕"),
        app(6_743_470_847, "신전떡볶이", "신전떡", "신전로제", "신전치즈", "신전김밥", exact: ["신전"]),
        app(551_682_016, "스시로", "sushiro", country: "jp"),
        app(6_475_017_506, "하이디라오", "haidilao"),
        app(1_565_500_072, "샐러디", "salady"),
        app(6_503_237_968, "포케올데이"),
        // 편의점·마트
        app(426_644_449, "gs25", "gs 25", "지에스25", "gs편의점", "지에스편의점", exact: ["gs"]),
        app(573_144_133, "cu", "씨유편의점", exact: ["씨유"]),
        app(1_253_773_772, "세븐일레븐", "7-eleven"),
        app(1_636_816_705, "이마트24", "emart24"),
        app(397_728_319, "이마트", "emart"),
        app(503_522_370, "하이마트"),
        app(429_151_787, "홈플러스", "홈플"),
        app(1_080_244_833, "마켓컬리", "컬리장보기", exact: ["컬리"]),
        app(1_477_024_315, "코스트코", "costco", exact: ["코스코"]),
        app(6_447_296_984, "롯데마트"),
        // 교통·여행
        app(981_110_422, "카카오t", "카카오택시"),
        app(1_470_361_790, "티머니"),
        app(1_000_558_562, "코레일", "ktx"),
        app(1_350_286_957, "srt"),
        app(436_731_843, "야놀자"),
        app(884_043_462, "여기어때"),
        app(401_626_263, "에어비앤비", "airbnb", "에어비엔비"),
        // 영화·통신
        app(6_738_896_323, "cgv"),
        app(601_280_722, "롯데시네마", exact: ["롯시"]),
        app(894_443_858, "메가박스", exact: ["메박"]),
        app(428_872_117, "skt", "sk텔레콤"),
        app(355_838_434, "kt"),
        app(945_578_864, "유플러스", "lgu+", "lg u+", "u+"),
    ]

    /// 공식 앱이 없는 곳 (2026-12-27 에 주소와 그림을 하나씩 확인했다)
    private static let sites: [Brand] = [
        site(1, "https://www.pascucci.it/wp-content/uploads/2020/10/Pascucci-logo-VETT-bianco-1.png", "파스쿠찌", "파스쿠치", "파스꾸찌", "pascucci"),
        site(2, "https://coffeebanhada.com/image/touch.png", "커피에반하다", exact: ["커반"]),
        site(3, "https://cdn.imweb.me/thumbnail/20250131/8c5d3a6a2f1e2.png", "노티드", "knotted"),
        site(4, "https://www.londonbagelmuseum.com/assets/img/logo-lbm.png", "런던베이글", "런베뮤", "london bagel", exact: ["런베"]),
        site(5, "https://media-cdn.getbento.com/accounts/aac54e83843a71c1c10dba8b3a8771f3/media/images/67408favicon_sdb.png", "슈퍼두퍼", "수퍼두퍼", "super duper"),
        site(6, "https://burgerry.co.kr/w/skin/images/header_logo1_red.png", exact: ["버거리"]),
        site(7, "https://www.60chicken.com/img/logo.png", "60계", "육십계"),
        site(8, "https://cdn.imweb.me/thumbnail/20240111/766af6e39d381.png", "땅땅치킨"),
        site(9, "https://ecimg.cafe24img.com/pg2696b65764996061/etang3651/web/upload/oppadak/intro/intro_logo.png", "오븐에빠진닭", exact: ["오빠닭"]),
        site(10, "https://gopizza.kr/images/seo/favicon3_120.png", "gopizza", exact: ["고피자"]),
        site(11, "https://www.pizzamaru.co.kr/img/logo_300x300.jpg", "피자마루"),
        site(12, "https://file.pncg.co.kr/favicon.png", "피자나라", "치킨공주", "피나치공"),
        site(13, "https://www.redcappizza.com/resources/img/favicon_114.png", "빨간모자피자"),
        site(14, "https://cdn.imweb.me/upload/S2026050825a29df0f2ee4/5fc1b5c698e15.png", "배떡로제", exact: ["배떡"]),
        site(15, "https://youngdabang.com/img/common/bi_new_251209.png", "청년다방"),
        site(16, "https://cdn.imweb.me/thumbnail/20260831/fc8fbc2e09fe5.png", "신참떡볶이"),
        site(17, "https://www.gimgane.co.kr/img/common/box_insta_thumbnail.jpg", "김가네"),
        site(18, "https://www.teacherkim.co.kr/images/franchise/img_store_logo.png", "바르다김선생", "김선생김밥"),
        site(19, "https://wonandone.co.kr/images/ogthum/bossam.png", "원할머니보쌈", "원할머니족발", exact: ["원할머니"]),
        site(20, "https://www.boseunghall.com/assets/apple-touch-icon.png", "보승회관"),
        site(21, "https://www.keunmam.co.kr/image/gate/gate_img1.png", "큰맘할매", "큰맘순대국"),
        site(22, "https://www.yoogane.co.kr/upload/siteset/%EC%9C%A0%EA%B0%80%EB%84%A4%20%EA%B3%B5%EC%8B%9D%20%EB%A1%9C%EA%B3%A0.png", "유가네닭갈비", exact: ["유가네"]),
        site(23, "https://xn--w39at6wpzax3i7sdctt.kr/apple-icon-180x180.png", "명륜진사", "진사갈비"),
        site(24, "https://hanampig.co.kr/img/favicon/apple-icon.png", "하남돼지집", exact: ["하남돼지"]),
        site(25, "https://tudari.co.kr/wp-content/uploads/2024/09/Logo_Circle01.png", "투다리"),
        site(26, "https://hanshinpocha.com/wp-content/uploads/2022/02/cropped-%ED%95%9C%EC%8B%A0%ED%8F%AC%EC%B0%A8_%ED%8C%8C%EB%B9%84%EC%BD%98.png", "한신포차"),
        site(27, "https://udon0410.com/wp-content/uploads/2021/12/%EC%97%AD%EC%A0%84%EC%9A%B0%EB%8F%99_%ED%8C%8C%EB%B9%84%EC%BD%98.png", "역전우동"),
        site(28, "https://www.cheiljemyunso.co.kr/brand-assets/favicons/Cheil_512.png", "제일제면소"),
        site(29, "https://cdn.imweb.me/thumbnail/20250109/0c3022b08fbda.png", "백소정"),
        site(30, "https://misoya.co.kr/image/og-misoya.jpg", "misoya", exact: ["미소야"]),
        site(31, "https://chunlimalatang.com/wp-content/uploads/2024/03/cropped-%EC%9E%90%EC%82%B0-14%EC%B6%98%EB%A6%AC%EB%A7%88%EB%9D%BC%ED%83%95-%EB%A1%9C%EA%B3%A0-512.png", "춘리마라"),
        site(32, "https://www.ivips.co.kr/brand-assets/favicons/Vips_512.png", "빕스", "vips"),
        site(33, "https://www.italiantheplace.co.kr/brand-assets/favicons/TheP_512.png", exact: ["더플레이스"]),
        site(34, "https://www.icloud.com/system/icloud.com/current/favicons/default-favicon-light-180x180.png", "아이클라우드", "icloud"),
    ]

    /// 가게 이름과 글자가 같지만 다른 뜻인 말
    private static let others = [
        "당근 케이크", "당근케이크", "당근 주스", "당근주스", "알로에 베라", "교촌마을", "야구글러브", "웨이브 펌", "웨이브펌", "웨이브 파마", "웨이브파마",
        "ssg 랜더스", "ssg랜더스", "당근 케익", "당근 쥬스", "당근 라페", "당근 김밥", "웨이브 세팅", "웨이브 셋팅", "웨이브 머리", "웨이브 고데기",
        "웨이브세팅", "웨이브셋팅", "웨이브머리", "웨이브고데기", "컬리 펌", "컬리 파마", "교촌 마을", "교촌한옥", "교촌 한옥", "신전 입장", "신전 투어",
        "신전 티켓", "gs 칼텍스", "gs 주유", "gs 샵", "gs 홈쇼핑", "gs 더프레시", "gs 더 프레시", "gs 자이", "kt&g",
        "gs shop", "gs 셀프", "gs 기름", "gs 세차", "gs 충전", "gs 건설", "gs 아트", "주유 gs", "주유소 gs", "기름 gs", "포도 씨유", "해바라기 씨유",
    ]

    /// 내용에 든 이름 가운데 가장 긴 것 ("유튜브 뮤직"은 유튜브가 아니라 유튜브 뮤직). 없으면 nil.
    static func named(in title: String) -> Brand? {
        let key = title as NSString
        if let known = cache.object(forKey: key) {
            return known.intValue < 0 ? nil : all[known.intValue]
        }
        var spaced = title.precomposedStringWithCanonicalMapping.lowercased()
        for other in others {
            spaced = spaced.replacingOccurrences(of: other, with: ",")
        }
        var words = Set(spaced.split { !$0.isLetter && !$0.isNumber }.map(String.init))
        // "메가에서"는 "메가"로도 본다
        words.formUnion(words.filter { $0.hasSuffix("에서") }.map { String($0.dropLast(2)) })
        // 띄어 쓴 이름("메가 커피")은 낱말의 처음부터 이어질 때만 맞는다. "선배 민지"는 배민이 아니다
        let parts: [String] = spaced.split(whereSeparator: { $0.isWhitespace }).map { String($0) }
        let tails: [String] = parts.indices.map { parts[$0...].joined(separator: "") }
        var best: (length: Int, index: Int)? = nil
        for letter in Set(spaced) {
            for name in names[letter] ?? [] {
                // 긴 이름이 먼저, 길이가 같으면 목록에서 앞선 곳
                if let best, (best.length, -best.index) >= (name.length, -name.index) { continue }
                let isFound: Bool
                switch name.kind {
                case .exact:
                    isFound = words.contains(name.word)
                case .english:
                    isFound = hasWord(name.word, in: spaced)
                case .korean:
                    isFound = parts.contains { $0.contains(name.word) } || tails.contains { $0.hasPrefix(name.word) }
                }
                if isFound { best = (name.length, name.index) }
            }
        }
        cache.setObject(NSNumber(value: best?.index ?? -1), forKey: key)
        return best.map { all[$0.index] }
    }

    private struct Name {
        enum Kind { case korean, english, exact }

        let word: String
        let length: Int
        let kind: Kind
        /// `all` 에서의 자리
        let index: Int
    }

    /// 첫 글자 → 그 글자로 시작하는 이름들. 내용에 없는 글자로 시작하는 이름은 살펴보지 않아서 빠르다
    private static let names: [Character: [Name]] = {
        var result: [Character: [Name]] = [:]
        for (index, brand) in all.enumerated() {
            for word in brand.keywords {
                guard let first = word.first else { continue }
                let kind: Name.Kind = word.allSatisfy { $0.isASCII } ? .english : .korean
                result[first, default: []].append(Name(word: word, length: word.count, kind: kind, index: index))
            }
            for word in brand.exact {
                guard let first = word.first else { continue }
                result[first, default: []].append(Name(word: word, length: word.count, kind: .exact, index: index))
            }
        }
        return result
    }()

    /// 목록을 넘길 때마다 같은 이름을 다시 찾지 않는다
    private static let cache = NSCache<NSString, NSNumber>()

    /// "cu" 가 "focus" 안에서 걸리지 않게 앞뒤가 영어 글자가 아닐 때만
    private static func hasWord(_ word: String, in text: String) -> Bool {
        var start = text.startIndex
        while let range = text.range(of: word, range: start..<text.endIndex) {
            let before: Character = range.lowerBound > text.startIndex ? text[text.index(before: range.lowerBound)] : " "
            let after: Character = range.upperBound < text.endIndex ? text[range.upperBound] : " "
            if !isEnglishLetter(before) && !isEnglishLetter(after) { return true }
            start = range.upperBound
        }
        return false
    }

    private static func isEnglishLetter(_ character: Character) -> Bool {
        character.isASCII && character.isLetter
    }
}
