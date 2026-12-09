import CoreGraphics
import CoreText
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
    func googleClients5AndMyMemoryParsers() throws {
        let clients5PairJSON = Data(#"[["你好世界","en"]]"#.utf8)
        let pairResult = try GoogleClients5Parser.parse(
            data: clients5PairJSON,
            sourceText: "Hello world",
            targetLanguage: .simplifiedChinese
        )
        #expect(pairResult.translatedText == "你好世界")
        #expect(pairResult.detectedSourceLanguage == "en")

        let clients5FlatJSON = Data(#"["Hello world"]"#.utf8)
        let flatResult = try GoogleClients5Parser.parse(
            data: clients5FlatJSON,
            sourceText: "你好世界",
            targetLanguage: .english
        )
        #expect(flatResult.translatedText == "Hello world")

        let myMemoryJSON = Data(#"{"responseData":{"translatedText":"您好，QuickTranslate"},"responseStatus":200}"#.utf8)
        let mmResult = try MyMemoryParser.parse(
            data: myMemoryJSON,
            sourceText: "Hello QuickTranslate",
            detectedSourceLanguage: "en",
            targetLanguage: .simplifiedChinese
        )
        #expect(mmResult.translatedText == "您好，QuickTranslate")
        #expect(mmResult.detectedSourceLanguage == "en")

        #expect(LanguageDetector.detectSourceCode(for: "Hello QuickTranslate", target: .simplifiedChinese) == "en")
        #expect(LanguageDetector.detectSourceCode(for: "这是一个简体中文测试", target: .english) == "zh-CN")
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
        #expect(HotkeyBinding.defaultOCRBinding.shortBadge == "⌥R")
        #expect(!HotkeyBinding.ocrPresets.isEmpty)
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

    @Test
    func ocrExtractsRenderedEnglishTextAndRejectsBlankImage() async throws {
        let textImage = try #require(renderTextImage("Hello QuickTranslate"))
        let recognized = try await OCRTextExtractor.recognizeText(in: textImage)
        #expect(recognized.localizedCaseInsensitiveContains("Hello"))
        #expect(recognized.localizedCaseInsensitiveContains("QuickTranslate"))

        let blankImage = try #require(renderTextImage(nil))
        await #expect(throws: OCRError.noTextFound) {
            _ = try await OCRTextExtractor.recognizeText(in: blankImage)
        }
    }

    private func renderTextImage(_ text: String?) -> CGImage? {
        let width = 640
        let height = 160
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        if let text {
            let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 42, nil)
            let attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 0, green: 0, blue: 0, alpha: 1)
            ]
            let attrString = NSAttributedString(string: text, attributes: attributes)
            let line = CTLineCreateWithAttributedString(attrString)
            context.textPosition = CGPoint(x: 40, y: 60)
            CTLineDraw(line, context)
        }

        return context.makeImage()
    }
}
