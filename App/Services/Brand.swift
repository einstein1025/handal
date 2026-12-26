import Foundation

/// 이름만 보면 아는 가게·서비스. 아이콘은 앱스토어에 올라온 공식 앱의 것을 쓴다 (`BrandIconStore`).
struct Brand: Identifiable, Hashable, Sendable {
    /// 앱스토어의 앱 번호 (apps.apple.com/kr/app/id…)
    let id: Int
    /// 내용에서 찾을 이름 (소문자). 한글이 든 이름은 띄어쓰기를 무시하고, 영어 이름은 낱말로 떨어져 있을 때만 맞는다.
    let keywords: [String]

    private init(_ id: Int, _ keywords: String...) {
        self.id = id
        self.keywords = keywords
    }

    static let all: [Brand] = [
        // 구독
        Brand(544_007_664, "유튜브", "유투브", "youtube"),
        Brand(1_017_492_454, "유튜브뮤직", "유투브뮤직", "youtube music"),
        Brand(363_590_051, "넷플릭스", "넷플", "netflix"),
        Brand(324_684_580, "스포티파이", "spotify"),
        Brand(1_446_075_923, "디즈니플러스", "디즈니+", "disney+", "disney plus"),
        Brand(400_101_401, "티빙", "tving"),
        Brand(987_782_077, "웨이브", "wavve"),
        Brand(1_096_493_180, "왓챠", "watcha"),
        Brand(1_536_885_649, "쿠팡플레이"),
        Brand(1_169_440_095, "라프텔", "laftel"),
        Brand(6_448_311_069, "챗gpt", "챗지피티", "chatgpt", "chat gpt", "gpt", "openai"),
        Brand(6_473_753_684, "클로드", "claude"),
        Brand(415_597_317, "멜론", "melon"),
        Brand(858_266_085, "지니뮤직"),
        Brand(1_108_187_390, "애플뮤직", "apple music"),
        Brand(1_232_780_281, "노션", "notion"),
        Brand(1_451_784_328, "구글원", "google one"),
        Brand(897_446_215, "캔바", "canva"),
        Brand(570_060_128, "듀오링고", "duolingo"),
        Brand(1_213_788_923, "밀리의서재"),
        Brand(338_813_698, "리디", "ridi"),
        Brand(315_795_555, "네이버웹툰", "웹툰"),
        Brand(616_643_813, "카카오페이지"),
        Brand(495_369_748, "스팀게임", "스팀월렛", "steam"),
        // 쇼핑
        Brand(393_499_958, "네이버", "naver"),
        Brand(454_434_967, "쿠팡", "로켓와우", "coupang"),
        Brand(1_003_139_529, "무신사", "musinsa"),
        Brand(789_634_744, "29cm"),
        Brand(1_084_960_428, "에이블리"),
        Brand(976_131_101, "지그재그"),
        Brand(1_490_580_239, "kream"),
        Brand(730_814_188, "유니클로", "uniqlo"),
        Brand(873_779_010, "올리브영", "올영"),
        Brand(1_070_715_498, "다이소"),
        Brand(397_938_216, "11번가"),
        Brand(340_330_132, "g마켓", "지마켓", "gmarket"),
        Brand(786_135_420, "쓱닷컴", "ssg"),
        Brand(436_672_029, "알리익스프레스", "aliexpress"),
        Brand(1_641_486_558, "테무", "temu"),
        Brand(1_018_769_995, "당근"),
        Brand(395_672_275, "번개장터", "번장"),
        Brand(1_452_164_827, "이케아", "ikea"),
        Brand(1_008_236_892, "오늘의집"),
        Brand(464_243_977, "교보문고"),
        Brand(360_051_536, "예스24", "yes24"),
        Brand(365_898_918, "알라딘"),
        // 먹거리
        Brand(378_084_485, "배민", "배달의민족"),
        Brand(1_445_504_255, "쿠팡이츠", "coupang eats"),
        Brand(543_831_532, "요기요"),
        Brand(466_682_252, "스타벅스", "스벅", "starbucks"),
        Brand(1_473_428_031, "메가커피", "메가엠지씨", "메가mgc"),
        Brand(6_742_086_811, "컴포즈"),
        Brand(1_129_166_701, "이디야"),
        Brand(1_225_957_208, "투썸"),
        Brand(1_423_434_541, "빽다방"),
        Brand(956_138_792, "할리스"),
        Brand(1_557_809_323, "공차"),
        Brand(1_604_719_290, "파리바게뜨", "파리바게트", "파바"),
        Brand(6_443_870_180, "뚜레쥬르", "뚜레주르"),
        Brand(6_742_874_436, "배스킨라빈스", "베스킨라빈스", "배라"),
        Brand(1_217_507_712, "맥도날드", "맥날"),
        Brand(1_017_567_032, "버거킹"),
        Brand(939_521_328, "롯데리아", "롯데잇츠"),
        Brand(6_475_806_498, "맘스터치", "맘터"),
        Brand(1_516_736_468, "서브웨이", "써브웨이"),
        // 편의점·마트
        Brand(426_644_449, "gs25", "gs 25", "지에스25"),
        Brand(573_144_133, "cu", "씨유"),
        Brand(1_253_773_772, "세븐일레븐", "7-eleven"),
        Brand(1_636_816_705, "이마트24", "emart24"),
        Brand(397_728_319, "이마트", "emart"),
        Brand(429_151_787, "홈플러스", "홈플"),
        Brand(1_080_244_833, "컬리"),
        // 교통·여행
        Brand(981_110_422, "카카오t", "카카오택시"),
        Brand(1_470_361_790, "티머니"),
        Brand(1_000_558_562, "코레일", "ktx"),
        Brand(1_350_286_957, "srt"),
        Brand(436_731_843, "야놀자"),
        Brand(884_043_462, "여기어때"),
        Brand(401_626_263, "에어비앤비", "airbnb"),
        // 영화·통신
        Brand(6_738_896_323, "cgv"),
        Brand(601_280_722, "롯데시네마"),
        Brand(894_443_858, "메가박스"),
        Brand(428_872_117, "skt", "sk텔레콤"),
        Brand(355_838_434, "kt"),
        Brand(945_578_864, "유플러스", "lgu+", "lg u+", "u+"),
    ]

    /// 내용에 든 이름 가운데 가장 긴 것 ("유튜브 뮤직"은 유튜브가 아니라 유튜브 뮤직). 없으면 nil.
    static func named(in title: String) -> Brand? {
        let key = title as NSString
        if let known = cache.object(forKey: key) {
            return known.intValue < 0 ? nil : all[known.intValue]
        }
        let spaced = title.precomposedStringWithCanonicalMapping.lowercased()
        let joined = spaced.filter { !$0.isWhitespace }
        var best: (length: Int, index: Int)? = nil
        for (index, brand) in all.enumerated() {
            for word in brand.keywords where word.count > (best?.length ?? 0) {
                let isEnglish = word.allSatisfy { $0.isASCII }
                let isFound = isEnglish ? hasWord(word, in: spaced) : joined.contains(word)
                if isFound {
                    best = (word.count, index)
                }
            }
        }
        cache.setObject(NSNumber(value: best?.index ?? -1), forKey: key)
        return best.map { all[$0.index] }
    }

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
