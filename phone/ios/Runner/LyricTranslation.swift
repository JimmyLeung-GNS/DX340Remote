import Foundation
import NaturalLanguage
#if canImport(Translation)
import Translation
#endif

enum LyricTranslation {
    /// Only previously installed language pairs. No network fallback, prompt
    /// to download languages or persistence of translations by Remote.
    static func translated(_ lines: [String], target: String) async -> [String]? {
        #if canImport(Translation) && compiler(>=6.2)
        if #available(iOS 26.0, *), ["zh-Hant", "en"].contains(target),
           (1...600).contains(lines.count), lines.allSatisfy({ $0.utf16.count <= 768 }),
           lines.reduce(0, { $0 + $1.utf8.count }) <= 65536 {
            let recognizer = NLLanguageRecognizer()
            recognizer.processString(lines.joined(separator: "\n"))
            guard let detected = recognizer.dominantLanguage, detected != .undetermined else { return nil }
            let source = Locale.Language(identifier: detected.rawValue)
            let destination = Locale.Language(identifier: target)
            guard detected.rawValue != target,
                  await LanguageAvailability().status(from: source, to: destination) == .installed else { return nil }
            let session = TranslationSession(installedSource: source, target: destination)
            var translated = Array(repeating: "", count: lines.count)
            let indices = lines.indices.filter { !lines[$0].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            for start in stride(from: 0, to: indices.count, by: 20) {
                guard !Task.isCancelled else { return nil }
                let batch = indices[start..<min(start + 20, indices.count)]
                let requests = batch.map { TranslationSession.Request(sourceText: lines[$0], clientIdentifier: String($0)) }
                guard let responses = try? await session.translations(from: requests),
                      responses.count == batch.count else { return nil }
                for response in responses {
                    guard let id = response.clientIdentifier, let index = Int(id),
                          batch.contains(index), translated[index].isEmpty, !response.targetText.isEmpty else { return nil }
                    translated[index] = response.targetText
                }
            }
            return translated
        }
        #endif
        return nil
    }
}
