import Foundation

/// A dictionary entry returned for single words or short phrases.
public struct DictionaryEntry: Sendable, Equatable, Identifiable {
    public var id: String { "\(partOfSpeech)-\(terms.joined(separator: ","))" }
    public let partOfSpeech: String
    public let terms: [String]

    public init(partOfSpeech: String, terms: [String]) {
        self.partOfSpeech = partOfSpeech
        self.terms = terms
    }
}

/// Structured translation response.
public struct TranslationResult: Sendable, Equatable {
    public let sourceText: String
    public let translatedText: String
    public let detectedSourceLanguage: String?
    public let targetLanguage: TargetLanguage
    public let phonetic: String?
    public let dictionaryEntries: [DictionaryEntry]

    public init(
        sourceText: String,
        translatedText: String,
        detectedSourceLanguage: String?,
        targetLanguage: TargetLanguage,
        phonetic: String? = nil,
        dictionaryEntries: [DictionaryEntry] = []
    ) {
        self.sourceText = sourceText
        self.translatedText = translatedText
        self.detectedSourceLanguage = detectedSourceLanguage
        self.targetLanguage = targetLanguage
        self.phonetic = phonetic
        self.dictionaryEntries = dictionaryEntries
    }
}

/// Errors that can occur during translation.
public enum TranslationError: Error, LocalizedError, Sendable, Equatable {
    case emptyInput
    case invalidURL
    case networkFailure(String)
    case invalidResponseStatus(Int)
    case parseFailure

    public var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "没有可翻译的文本"
        case .invalidURL:
            return "无法构建翻译请求地址"
        case .networkFailure(let message):
            return "网络请求失败：\(message)"
        case .invalidResponseStatus(let status):
            return "翻译服务返回异常状态码：\(status)"
        case .parseFailure:
            return "翻译结果解析失败"
        }
    }
}

/// Pure parser for Google Translate `translate_a/single` JSON payloads.
public enum GoogleTranslateParser {
    public static func parse(
        data: Data,
        sourceText: String,
        targetLanguage: TargetLanguage
    ) throws -> TranslationResult {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [Any],
              let sentences = root.first as? [Any] else {
            throw TranslationError.parseFailure
        }

        var translatedChunks: [String] = []
        var phoneticParts: [String] = []

        for item in sentences {
            guard let tuple = item as? [Any] else { continue }
            if let translatedSegment = tuple.first as? String {
                translatedChunks.append(translatedSegment)
            }
            if tuple.count > 3, let srcPhonetic = tuple[3] as? String, !srcPhonetic.isEmpty {
                phoneticParts.append(srcPhonetic)
            } else if tuple.count > 2, let dstPhonetic = tuple[2] as? String, !dstPhonetic.isEmpty {
                phoneticParts.append(dstPhonetic)
            }
        }

        let translatedText = translatedChunks.joined().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !translatedText.isEmpty else {
            throw TranslationError.parseFailure
        }

        var detectedLanguage: String?
        if root.count > 2, let langCode = root[2] as? String, !langCode.isEmpty {
            detectedLanguage = langCode
        }

        var dictionaryEntries: [DictionaryEntry] = []
        if root.count > 1, let dictBlocks = root[1] as? [Any] {
            for block in dictBlocks {
                guard let dictArray = block as? [Any],
                      let pos = dictArray.first as? String,
                      dictArray.count > 1,
                      let terms = dictArray[1] as? [String],
                      !terms.isEmpty else {
                    continue
                }
                dictionaryEntries.append(
                    DictionaryEntry(partOfSpeech: pos, terms: Array(terms.prefix(6)))
                )
            }
        }

        let phonetic = phoneticParts.isEmpty ? nil : phoneticParts.joined(separator: " ")

        return TranslationResult(
            sourceText: sourceText,
            translatedText: translatedText,
            detectedSourceLanguage: detectedLanguage,
            targetLanguage: targetLanguage,
            phonetic: phonetic,
            dictionaryEntries: dictionaryEntries
        )
    }
}

/// Pure parser for Google `clients5.google.com/translate_a/t` (`client=dict-chrome-ex`) responses.
/// Supports both `[[translated, detectedLang], ...]` and `[translated, ...]`.
public enum GoogleClients5Parser {
    public static func parse(
        data: Data,
        sourceText: String,
        targetLanguage: TargetLanguage
    ) throws -> TranslationResult {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [Any],
              !root.isEmpty else {
            throw TranslationError.parseFailure
        }

        var chunks: [String] = []
        var detectedLanguage: String?

        for element in root {
            if let pair = element as? [Any], let segment = pair.first as? String {
                chunks.append(segment)
                if detectedLanguage == nil, pair.count > 1, let lang = pair[1] as? String, !lang.isEmpty {
                    detectedLanguage = lang
                }
            } else if let segment = element as? String {
                chunks.append(segment)
            }
        }

        let translatedText = chunks.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !translatedText.isEmpty else {
            throw TranslationError.parseFailure
        }

        return TranslationResult(
            sourceText: sourceText,
            translatedText: translatedText,
            detectedSourceLanguage: detectedLanguage,
            targetLanguage: targetLanguage
        )
    }
}

/// Pure parser for MyMemory `api.mymemory.translated.net/get` JSON responses.
public enum MyMemoryParser {
    public static func parse(
        data: Data,
        sourceText: String,
        detectedSourceLanguage: String,
        targetLanguage: TargetLanguage
    ) throws -> TranslationResult {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let responseData = root["responseData"] as? [String: Any],
              let translatedRaw = responseData["translatedText"] as? String else {
            throw TranslationError.parseFailure
        }

        if let status = root["responseStatus"] as? Int, status != 200 {
            throw TranslationError.invalidResponseStatus(status)
        }

        let translatedText = translatedRaw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !translatedText.isEmpty else {
            throw TranslationError.parseFailure
        }

        return TranslationResult(
            sourceText: sourceText,
            translatedText: translatedText,
            detectedSourceLanguage: detectedSourceLanguage,
            targetLanguage: targetLanguage
        )
    }
}

/// Multi-provider keyless translation client with automatic fallback (`clients5` -> `gtx` -> `MyMemory`).
public final class GoogleTranslateService: Sendable {
    private let session: URLSession

    private static let githubInsightsGlossary: [String: String] = [
        "pulse": "活跃度概览",
        "traffic": "流量",
        "insights": "数据洞察",
        "unique visitors": "独立访客",
        "popular content": "热门内容",
        "referring sites": "引荐来源",
        "code frequency": "代码频率",
        "dependency graph": "依赖关系图",
        "contributors": "贡献者",
        "clones": "克隆次数",
        "views": "浏览量",
        "stars": "星标",
        "forks": "派生仓库",
        "watchers": "关注者",
        "commits": "提交记录",
        "pull requests": "拉取请求",
        "issues": "议题",
        "discussions": "讨论"
    ]

    public init(timeoutInterval: TimeInterval = 8) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeoutInterval
        config.timeoutIntervalForResource = timeoutInterval
        self.session = URLSession(configuration: config)
    }

    public static func makeRequestURL(text: String, target: TargetLanguage) -> URL? {
        var components = URLComponents(string: "https://translate.googleapis.com/translate_a/single")
        components?.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: "auto"),
            URLQueryItem(name: "tl", value: target.rawValue),
            URLQueryItem(name: "dt", value: "t"),
            URLQueryItem(name: "dt", value: "bd"),
            URLQueryItem(name: "dt", value: "rm"),
            URLQueryItem(name: "q", value: text)
        ]
        return components?.url
    }

    public static func makeClients5RequestURL(text: String, target: TargetLanguage) -> URL? {
        var components = URLComponents(string: "https://clients5.google.com/translate_a/t")
        components?.queryItems = [
            URLQueryItem(name: "client", value: "dict-chrome-ex"),
            URLQueryItem(name: "sl", value: "auto"),
            URLQueryItem(name: "tl", value: target.rawValue),
            URLQueryItem(name: "q", value: text)
        ]
        return components?.url
    }

    public static func makeMyMemoryRequestURL(
        text: String,
        sourceCode: String,
        target: TargetLanguage
    ) -> URL? {
        var components = URLComponents(string: "https://api.mymemory.translated.net/get")
        components?.queryItems = [
            URLQueryItem(name: "q", value: text),
            URLQueryItem(name: "langpair", value: "\(sourceCode)|\(target.rawValue)")
        ]
        return components?.url
    }

    public func translate(text: String, target: TargetLanguage? = nil) async throws -> TranslationResult {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw TranslationError.emptyInput
        }

        let resolvedTarget = target ?? LanguageDetector.recommendedTarget(for: trimmed)

        // GitHub Insights labels are product concepts; prefer their UI meaning over
        // generic dictionary senses when a user selects a standalone label.
        if resolvedTarget == .simplifiedChinese,
           let term = Self.githubInsightsGlossary[trimmed.lowercased()] {
            return TranslationResult(
                sourceText: trimmed,
                translatedText: term,
                detectedSourceLanguage: "en",
                targetLanguage: resolvedTarget
            )
        }
        var lastError: Error = TranslationError.parseFailure

        // 1. Primary: Google clients5 dict-chrome-ex (less prone to 429 than gtx).
        do {
            return try await translateViaClients5(text: trimmed, target: resolvedTarget)
        } catch {
            lastError = error
        }

        // 2. Fallback 1: Google translate_a/single gtx.
        do {
            return try await translateViaGTX(text: trimmed, target: resolvedTarget)
        } catch {
            lastError = error
        }

        // 3. Fallback 2: MyMemory keyless API (supports up to ~500 chars per call).
        if trimmed.utf8.count <= 480 {
            do {
                return try await translateViaMyMemory(text: trimmed, target: resolvedTarget)
            } catch {
                lastError = error
            }
        }

        throw lastError
    }

    private func translateViaClients5(text: String, target: TargetLanguage) async throws -> TranslationResult {
        guard let url = Self.makeClients5RequestURL(text: text, target: target) else {
            throw TranslationError.invalidURL
        }
        let data = try await fetchData(from: url)
        return try GoogleClients5Parser.parse(data: data, sourceText: text, targetLanguage: target)
    }

    private func translateViaGTX(text: String, target: TargetLanguage) async throws -> TranslationResult {
        guard let url = Self.makeRequestURL(text: text, target: target) else {
            throw TranslationError.invalidURL
        }
        let data = try await fetchData(from: url)
        return try GoogleTranslateParser.parse(data: data, sourceText: text, targetLanguage: target)
    }

    private func translateViaMyMemory(text: String, target: TargetLanguage) async throws -> TranslationResult {
        let sourceCode = LanguageDetector.detectSourceCode(for: text, target: target)
        let safeSource = sourceCode.lowercased() == target.rawValue.lowercased()
            ? (target == .english ? "zh-CN" : "en")
            : sourceCode

        guard let url = Self.makeMyMemoryRequestURL(text: text, sourceCode: safeSource, target: target) else {
            throw TranslationError.invalidURL
        }
        let data = try await fetchData(from: url)
        return try MyMemoryParser.parse(
            data: data,
            sourceText: text,
            detectedSourceLanguage: safeSource,
            targetLanguage: target
        )
    }

    private func fetchData(from url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
            forHTTPHeaderField: "User-Agent"
        )

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw TranslationError.networkFailure(error.localizedDescription)
        }

        if let httpResponse = response as? HTTPURLResponse, !(200...299).contains(httpResponse.statusCode) {
            throw TranslationError.invalidResponseStatus(httpResponse.statusCode)
        }
        return data
    }
}
