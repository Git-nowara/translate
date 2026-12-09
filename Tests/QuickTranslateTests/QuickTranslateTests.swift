import Foundation
import Testing
@testable import QuickTranslateCore

struct QuickTranslateTests {
    @Test
    func languageDetectorRecommendedTarget() {
        #expect(LanguageDetector.recommendedTarget(for: "Hello, world!") == .simplifiedChinese)
        #expect(LanguageDetector.recommendedTarget(for: "你好，世界！") == .english)
        #expect(LanguageDetector.recommendedTarget(for: "这是一个 Swift 测试") == .english)
        #expect(LanguageDetector.recommendedTarget(for: "Use SwiftUI to build 菜单栏 App") == .simplifiedChinese)
        #expect(LanguageDetector.recommendedTarget(for: "こんにちは世界") == .simplifiedChinese)
    }

    @Test
    func languageDisplayNames() {
        #expect(LanguageDetector.displayName(forCode: "en") == "英文")
        #expect(LanguageDetector.displayName(forCode: "zh-CN") == "简体中文")
        #expect(LanguageDetector.displayName(forCode: "ja") == "日语")
        #expect(LanguageDetector.displayName(forCode: nil) == "自动")
    }

    @Test
    func googleTranslateParserMultiSegmentAndDictionary() throws {
        let json = """
        [
          [
            ["你好，", "Hello, ", null, null, 1],
            ["世界！", "world!", null, "Nǐ hǎo, shìjiè!", 1]
          ],
          [
            ["感叹词", ["你好", "喂"], null, 0.8]
          ],
          "en"
        ]
        """
        let data = Data(json.utf8)
        let result = try GoogleTranslateParser.parse(
            data: data,
            sourceText: "Hello, world!",
            targetLanguage: .simplifiedChinese
        )

        #expect(result.translatedText == "你好，世界！")
        #expect(result.detectedSourceLanguage == "en")
        #expect(result.targetLanguage == .simplifiedChinese)
        #expect(result.phonetic == "Nǐ hǎo, shìjiè!")
        #expect(result.dictionaryEntries.count == 1)
        #expect(result.dictionaryEntries.first?.partOfSpeech == "感叹词")
        #expect(result.dictionaryEntries.first?.terms == ["你好", "喂"])
    }

    @Test
    func googleTranslateParserRejectsInvalidPayload() {
        #expect(throws: TranslationError.parseFailure) {
            try GoogleTranslateParser.parse(
                data: Data("{}".utf8),
                sourceText: "hello",
                targetLanguage: .simplifiedChinese
            )
        }
    }

    @Test
    func makeRequestURL() throws {
        let url = try #require(GoogleTranslateService.makeRequestURL(text: "quick test", target: .simplifiedChinese))
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let queryItems = components.queryItems ?? []
        let items = Dictionary(
            queryItems.map { ($0.name, $0.value ?? "") },
            uniquingKeysWith: { _, latest in latest }
        )
        let dtValues = queryItems.filter { $0.name == "dt" }.compactMap(\.value)

        #expect(components.host == "translate.googleapis.com")
        #expect(items["client"] == "gtx")
        #expect(items["sl"] == "auto")
        #expect(items["tl"] == "zh-CN")
        #expect(items["q"] == "quick test")
        #expect(dtValues == ["t", "bd", "rm"])
    }

    @Test
    func panelPositionerClampingAndFlipping() {
        let visibleFrame = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let panelSize = CGSize(width: 390, height: 240)

        let centerOrigin = PanelPositioner.computeOrigin(
            mouseLocation: CGPoint(x: 500, y: 600),
            panelSize: panelSize,
            visibleFrame: visibleFrame
        )
        #expect(centerOrigin.x == CGFloat(514))
        #expect(centerOrigin.y == CGFloat(346))

        let cornerOrigin = PanelPositioner.computeOrigin(
            mouseLocation: CGPoint(x: 1420, y: 40),
            panelSize: panelSize,
            visibleFrame: visibleFrame
        )
        #expect(cornerOrigin.x == CGFloat(1038))
        #expect(cornerOrigin.y == CGFloat(54))
    }

    @Test
    func hotkeyBindingsEncodeAndFormatCorrectly() throws {
        let presets = HotkeyBinding.presets
        #expect(!presets.isEmpty)
        #expect(presets.first?.binding == HotkeyBinding.defaultBinding)
        #expect(HotkeyBinding.doubleTapOption.shortBadge == "双击 ⌥")
        #expect(HotkeyBinding.doubleTapControl.shortBadge == "双击 ⌃")

        let custom = HotkeyBinding.keyCombo(keyCode: 14, modifiers: 2048) // Option + E
        #expect(custom.shortBadge == "⌥E")
        #expect(custom.displayTitle == "⌥ + E")

        let data = try JSONEncoder().encode(custom)
        let decoded = try JSONDecoder().decode(HotkeyBinding.self, from: data)
        #expect(decoded == custom)

        let modes = TranslationOutputMode.allCases
        #expect(Set(modes.map(\.rawValue)).count == modes.count)
        #expect(modes.first == .smartReplaceOrCopy)
    }
}
