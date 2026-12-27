import Foundation

/// 소리 나는 대로 한글로 적은 이름을 사람들이 평소에 쓰는 이름으로 바꾼다 (사용자 요청 2026-12-28).
///
///     "지에스이십오"     → "GS25"
///     "씨유 도시락"      → "CU 도시락"
///     "엘지유플러스"     → "LG유플러스"
///
/// 한글로 쓰는 게 자연스러운 이름(유튜브, 스타벅스, 넷플릭스)은 목록에 넣지 않아서 그대로 남는다.
enum ShopName {
    /// 바꿀 말이 없으면 그대로 돌려준다
    static func natural(_ text: String) -> String {
        // 목록에 있는 글자로 시작하는 낱말이 없으면 살펴볼 것도 없다
        guard mayContain(text), let regex else { return text }
        let source = text.precomposedStringWithCanonicalMapping as NSString
        var result = source as String
        let whole = NSRange(location: 0, length: source.length)
        for match in regex.matches(in: result, range: whole).reversed() {
            let written = source.substring(with: match.range).lowercased().filter { !$0.isWhitespace }
            guard let name = names[written] else { continue }
            result = (result as NSString).replacingCharacters(in: match.range, with: name)
        }
        return result
    }

    // MARK: - Names

    /// 뒤에 다른 말이 붙어도 되는 이름 ("지에스칼텍스" → "GS칼텍스"). 빈칸은 띄어 써도 되고 붙여 써도 되는 자리.
    private static let joinable: [(name: String, spellings: [String])] = [
        // 편의점·마트
        ("GS25", ["지에스 25", "지에스 이십오", "지에스 이오", "쥐에스 25", "쥐에스 이십오", "gs 25", "gs 이십오"]),
        ("GS", ["지에스", "쥐에스", "gs"]),
        ("CU", ["cu"]),
        ("이마트24", ["이마트 이십사", "이마트 24"]),
        ("B마트", ["비마트", "b마트"]),
        // 먹거리
        ("KFC", ["케이에프씨", "케이에프시", "kfc"]),
        ("BBQ", ["비비큐", "bbq"]),
        ("BHC", ["비에이치씨", "비에이치시", "bhc"]),
        ("60계", ["육십계"]),
        ("7번가", ["칠번가"]),
        ("디저트39", ["디저트 삼구", "디저트 삼십구"]),
        ("메가MGC", ["메가 엠지씨", "메가 엠지시", "메가 mgc"]),
        ("CJ", ["씨제이", "cj"]),
        // 쇼핑
        ("G마켓", ["지마켓", "g마켓"]),
        ("11번가", ["십일 번가", "11 번가"]),
        ("29CM", ["29씨엠", "이구씨엠", "이십구씨엠", "29센치", "29센티", "29cm"]),
        ("SSG", ["에스에스지", "ssg"]),
        ("W컨셉", ["더블유 컨셉", "w 컨셉"]),
        ("SSF샵", ["에스에스에프 샵", "ssf 샵"]),
        ("LF몰", ["엘에프 몰", "lf몰"]),
        ("MLB", ["엠엘비", "mlb"]),
        ("H&M", ["에이치앤엠", "에이치엔엠", "h&m"]),
        ("ABC마트", ["에이비씨 마트", "에이비시 마트", "abc 마트"]),
        ("NC백화점", ["엔씨 백화점", "nc 백화점"]),
        ("AK플라자", ["에이케이 플라자", "ak 플라자"]),
        // 교통·영화
        ("KTX", ["케이티 엑스", "ktx"]),
        ("SRT", ["에스알티", "srt"]),
        ("ITX", ["아이티엑스", "itx"]),
        ("GTX", ["지티엑스", "gtx"]),
        ("CGV", ["씨지브이", "시지브이", "씨지비", "cgv"]),
        // 통신·은행·방송
        ("KT&G", ["케이티앤지", "케이티엔지", "kt&g"]),
        ("KT", ["케이티", "kt"]),
        ("SKT", ["에스케이티", "skt"]),
        ("SK", ["에스케이", "sk"]),
        ("LG", ["엘지", "lg"]),
        ("NHN", ["엔에이치엔", "nhn"]),
        ("NH", ["엔에이치", "nh"]),
        ("KB", ["케이비", "kb"]),
        ("IBK", ["아이비케이", "ibk"]),
        ("BC카드", ["비씨카드", "bc카드"]),
        ("DB손해보험", ["디비손해보험", "db손해보험"]),
        ("LH", ["엘에이치"]),
        ("GSAT", ["지에스에이티"]),
        ("BTS", ["비티에스", "bts"]),
        ("NCT", ["엔시티", "nct"]),
        ("K리그", ["케이리그", "k리그"]),
        ("KBO", ["케이비오", "kbo"]),
        ("KBL", ["케이비엘", "kbl"]),
        ("KBS", ["케이비에스", "kbs"]),
        ("MBC", ["엠비씨", "mbc"]),
        ("SBS", ["에스비에스", "sbs"]),
        ("EBS", ["이비에스", "ebs"]),
        ("JTBC", ["제이티비씨", "jtbc"]),
        ("tvN", ["티비엔"]),
        // 서비스·물건
        ("챗GPT", ["챗 지피티", "쳇 지피티", "챗 gpt", "쳇 gpt"]),
        ("ChatGPT", ["chat gpt"]),
        ("GPT", ["gpt"]),
        ("애플TV", ["애플 티비", "애플 티브이", "애플 tv"]),
        ("PC방", ["피시방", "피씨방", "pc방"]),
        ("PC", ["pc"]),
        ("PT", ["pt"]),
        ("TV", ["tv"]),
        ("ATM", ["atm"]),
        ("USB", ["usb"]),
    ]

    /// 짧아서 다른 말에 흔히 들어 있는 이름. 따로 떨어져 있거나 토씨만 붙었을 때만 바꾼다 ("포도씨유"는 그대로)
    private static let alone: [(name: String, spellings: [String])] = [
        ("CU", ["씨유"]),
        ("BBQ", ["비비 큐"]),
        ("NC", ["엔씨"]),
        ("SK-II", ["에스케이투", "sk-ii"]),
        ("카카오T", ["카카오 티", "카카오 t"]),
        ("PC방", ["피시 방", "피씨 방"]),
        ("GPT", ["지피티"]),
        ("PC", ["피씨"]),
        ("PT", ["피티"]),
        ("TV", ["티비", "티브이"]),
        ("ATM", ["에이티엠"]),
        ("USB", ["유에스비"]),
    ]

    /// 앞부분만 같은 다른 말. 그대로 둔다
    private static let others = [
        "에스케이프", "케이티 페리", "케이티 쌤", "케이티 선생", "엘지비티", "엔에이치케이", "포도 씨유", "해바라기 씨유",
    ]

    // MARK: - Finding

    /// 적은 말(소문자, 띄어쓰기 없이) → 쓸 이름
    private static let names: [String: String] = {
        var result: [String: String] = [:]
        for (name, spellings) in joinable + alone {
            for spelling in spellings {
                result[spelling.filter { $0 != " " }] = name
            }
        }
        return result
    }()

    private static let firstLetters = Set((joinable + alone).flatMap { $0.spellings }.compactMap { $0.first })

    /// "강남cu"처럼 한글 뒤에 붙은 영어도 있어서, 영어와 숫자는 어디에 있든 살펴본다
    private static func mayContain(_ text: String) -> Bool {
        var isStart = true
        for character in text.precomposedStringWithCanonicalMapping.lowercased() {
            if (isStart || character.isASCII) && firstLetters.contains(character) { return true }
            isStart = !character.isLetter && !character.isNumber
        }
        return false
    }

    /// 긴 말부터 견준다 ("케이티엑스"가 "케이티"보다 먼저)
    private static let regex: NSRegularExpression? = {
        let afterAlone = #"(?=$|[^가-힣A-Za-z0-9]|편의점|택시|(?:에서|에|으로|로|이랑|랑|하고|은|는|이|가|을|를|도|의)(?![가-힣]))"#
        var pieces: [(length: Int, pattern: String)] = []
        let groups: [(spellings: [String], ending: String)] = [
            (joinable.flatMap { $0.spellings } + others, ""),
            (alone.flatMap { $0.spellings }, afterAlone),
        ]
        for group in groups {
            for spelling in group.spellings {
                guard let first = spelling.first, let last = spelling.last else { continue }
                let front = first.isASCII ? "(?<![A-Za-z0-9])" : "(?<![가-힣A-Za-z0-9])"
                let back = last.isNumber ? "(?![0-9])" : (last.isASCII ? "(?![A-Za-z])" : "")
                let letters = spelling.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }
                pieces.append((spelling.count, front + letters.joined(separator: #"\s?"#) + back + group.ending))
            }
        }
        let pattern = pieces.sorted { $0.length > $1.length }.map { $0.pattern }.joined(separator: "|")
        return try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }()
}
