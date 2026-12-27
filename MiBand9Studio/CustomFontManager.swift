import Foundation
import SwiftUI
import UIKit
import CoreText

struct FontOption: Identifiable, Hashable, Codable {
    let id: String
    let displayName: String
    let postScriptName: String?
    let fileName: String?
    var isCustom: Bool { postScriptName != nil }

    static let builtInOptions: [FontOption] = [
        FontOption(id: "system-rounded", displayName: "Mặc định (Bo tròn)", postScriptName: nil, fileName: nil),
        FontOption(id: "system-default", displayName: "Hệ thống (San Francisco)", postScriptName: nil, fileName: nil),
        FontOption(id: "system-mono", displayName: "Monospaced", postScriptName: nil, fileName: nil),
        FontOption(id: "system-serif", displayName: "Serif", postScriptName: nil, fileName: nil)
    ]
}

enum CustomFontError: LocalizedError {
    case invalidFontFile
    case registrationFailed

    var errorDescription: String? {
        switch self {
        case .invalidFontFile:
            return "File không phải là font chữ hợp lệ (.ttf / .otf)."
        case .registrationFailed:
            return "Không thể đăng ký font chữ vào hệ thống."
        }
    }
}

@MainActor
final class CustomFontManager: ObservableObject {
    static let shared = CustomFontManager()

    @Published private(set) var customFonts: [FontOption] = []

    private let fontsDirectory: URL
    private let metadataURL: URL

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        fontsDirectory = appSupport.appendingPathComponent("CustomFonts", isDirectory: true)
        metadataURL = fontsDirectory.appendingPathComponent("fonts.json")
        try? FileManager.default.createDirectory(at: fontsDirectory, withIntermediateDirectories: true)
        loadAndRegisterAll()
    }

    var allOptions: [FontOption] {
        FontOption.builtInOptions + customFonts
    }

    func displayName(for key: String?) -> String {
        guard let key else { return FontOption.builtInOptions[0].displayName }
        return allOptions.first(where: { $0.id == key })?.displayName ?? key
    }

    func importFont(from sourceURL: URL) throws -> FontOption {
        let scoped = sourceURL.startAccessingSecurityScopedResource()
        defer { if scoped { sourceURL.stopAccessingSecurityScopedResource() } }

        let data = try Data(contentsOf: sourceURL)
        guard let provider = CGDataProvider(data: data as CFData),
              let cgFont = CGFont(provider),
              let psName = cgFont.postScriptName as String? else {
            throw CustomFontError.invalidFontFile
        }

        let ext = sourceURL.pathExtension.isEmpty ? "ttf" : sourceURL.pathExtension
        let safeName = "\(psName.replacingOccurrences(of: " ", with: "_")).\(ext)"
        let destURL = fontsDirectory.appendingPathComponent(safeName)
        try data.write(to: destURL, options: .atomic)

        var cfError: Unmanaged<CFError>?
        if !CTFontManagerRegisterFontsForURL(destURL as CFURL, .process, &cfError) {
            // Ignore if already registered
            let nsErr = cfError?.takeRetainedValue() as Error?
            let code = (nsErr as NSError?)?.code
            if code != CTFontManagerError.alreadyRegistered.rawValue {
                throw CustomFontError.registrationFailed
            }
        }

        let baseDisplay = cgFont.fullName as String? ?? sourceURL.deletingPathExtension().lastPathComponent
        let option = FontOption(id: psName, displayName: baseDisplay, postScriptName: psName, fileName: safeName)

        if !customFonts.contains(where: { $0.id == option.id }) {
            customFonts.append(option)
            saveMetadata()
        }
        return option
    }

    func deleteFont(_ option: FontOption) {
        guard option.isCustom else { return }
        if let fileName = option.fileName {
            let url = fontsDirectory.appendingPathComponent(fileName)
            CTFontManagerUnregisterFontsForURL(url as CFURL, .process, nil)
            try? FileManager.default.removeItem(at: url)
        }
        customFonts.removeAll { $0.id == option.id }
        saveMetadata()
    }

    private func loadAndRegisterAll() {
        guard let data = try? Data(contentsOf: metadataURL),
              let saved = try? JSONDecoder().decode([FontOption].self, from: data) else {
            return
        }
        var valid: [FontOption] = []
        for item in saved {
            if let fileName = item.fileName {
                let url = fontsDirectory.appendingPathComponent(fileName)
                if FileManager.default.fileExists(atPath: url.path) {
                    CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
                    valid.append(item)
                }
            }
        }
        customFonts = valid
    }

    private func saveMetadata() {
        if let data = try? JSONEncoder().encode(customFonts) {
            try? data.write(to: metadataURL, options: .atomic)
        }
    }

    nonisolated static func uiFont(for key: String?, size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let k = key ?? "system-rounded"
        switch k {
        case "system-rounded":
            let base = UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
            if let desc = base.fontDescriptor.withDesign(.rounded) {
                return UIFont(descriptor: desc, size: size)
            }
            return base
        case "system-default":
            return UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        case "system-mono":
            return UIFont.monospacedSystemFont(ofSize: size, weight: weight)
        case "system-serif":
            let base = UIFont.systemFont(ofSize: size, weight: weight)
            if let desc = base.fontDescriptor.withDesign(.serif) {
                return UIFont(descriptor: desc, size: size)
            }
            return base
        default:
            if let custom = UIFont(name: k, size: size) {
                return custom
            }
            return UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        }
    }

    static func swiftUIFont(for key: String?, size: CGFloat, weight: Font.Weight) -> Font {
        let k = key ?? "system-rounded"
        switch k {
        case "system-rounded":
            return .system(size: size, weight: weight, design: .rounded)
        case "system-default":
            return .system(size: size, weight: weight, design: .default)
        case "system-mono":
            return .system(size: size, weight: weight, design: .monospaced)
        case "system-serif":
            return .system(size: size, weight: weight, design: .serif)
        default:
            return .custom(k, size: size)
        }
    }
}
