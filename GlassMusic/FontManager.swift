import SwiftUI
import UIKit
import CoreText

/// 全局字体管理：把用户上传的 ttf/otf 复制到 Documents/Fonts 并动态注册，App 重启后自动重新注册
enum FontManager {
    static let storedFontNameKey = "glass.globalFont"
    static let storedGreetingFontNameKey = "glass.homeGreetingFont"

    /// 已导入的自定义字体记录
    struct CustomFontRecord: Codable, Identifiable, Hashable {
        var id: String { postScriptName }
        let postScriptName: String
        let displayName: String
        let fileName: String
    }

    private static let recordsKey = "glass.customFonts.v1"

    /// 已导入的字体列表（支持导入多个字体并切换）
    static var customFonts: [CustomFontRecord] {
        get {
            guard let data = UserDefaults.standard.data(forKey: recordsKey),
                  let list = try? JSONDecoder().decode([CustomFontRecord].self, from: data) else { return [] }
            return list
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: recordsKey)
            }
        }
    }

    private static var cachedInstalledFontName: String? = UserDefaults.standard.string(forKey: storedFontNameKey)

    static var installedFontName: String? {
        get { cachedInstalledFontName }
        set {
            cachedInstalledFontName = newValue
            UserDefaults.standard.set(newValue, forKey: storedFontNameKey)
        }
    }

    static var greetingFontName: String? {
        get { UserDefaults.standard.string(forKey: storedGreetingFontNameKey) }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue, forKey: storedGreetingFontNameKey)
            } else {
                UserDefaults.standard.removeObject(forKey: storedGreetingFontNameKey)
            }
        }
    }

    private static var fontsDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Fonts", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static var greetingFontsDirectory: URL {
        let dir = fontsDirectory.appendingPathComponent("Greeting", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 启动时重新注册已安装的字体（覆盖安装后 Documents 保留，字体继续生效）
    static func reinstallIfNeeded() {
        var list = customFonts
        if let files = try? FileManager.default.contentsOfDirectory(at: fontsDirectory, includingPropertiesForKeys: nil) {
            for file in files where ["ttf", "otf", "ttc"].contains(file.pathExtension.lowercased()) {
                guard let name = register(file) else { continue }
                if !list.contains(where: { $0.postScriptName == name }) {
                    list.append(CustomFontRecord(
                        postScriptName: name,
                        displayName: file.deletingPathExtension().lastPathComponent,
                        fileName: file.lastPathComponent
                    ))
                }
            }
            // 清理文件已丢失的记录
            let existing = Set(files.map { $0.lastPathComponent })
            list = list.filter { existing.contains($0.fileName) }
        }
        customFonts = list
        if let active = installedFontName, !list.contains(where: { $0.postScriptName == active }) {
            installedFontName = nil
        }
        if greetingFontName != nil,
           let files = try? FileManager.default.contentsOfDirectory(at: greetingFontsDirectory, includingPropertiesForKeys: nil) {
            for file in files where ["ttf", "otf", "ttc"].contains(file.pathExtension.lowercased()) {
                register(file)
            }
        }
    }

    /// 安装用户选择的字体文件（保留已导入的其它字体，可随时切换），返回注册成功后的字体名
    @discardableResult
    static func install(from sourceURL: URL) -> String? {
        let ext = sourceURL.pathExtension.lowercased()
        guard ["ttf", "otf", "ttc"].contains(ext) else { return nil }
        let file = fontsDirectory.appendingPathComponent("\(UUID().uuidString).\(ext)")
        guard (try? FileManager.default.copyItem(at: sourceURL, to: file)) != nil else { return nil }
        guard let name = register(file) else {
            try? FileManager.default.removeItem(at: file)
            return nil
        }
        var list = customFonts.filter { $0.postScriptName != name }
        list.append(CustomFontRecord(
            postScriptName: name,
            displayName: sourceURL.deletingPathExtension().lastPathComponent,
            fileName: file.lastPathComponent
        ))
        customFonts = list
        installedFontName = name
        return name
    }

    /// 切换正在使用的字体（nil 表示系统字体）
    static func selectFont(_ name: String?) {
        installedFontName = name
    }

    /// 删除一个已导入的字体
    static func remove(_ record: CustomFontRecord) {
        let file = fontsDirectory.appendingPathComponent(record.fileName)
        try? FileManager.default.removeItem(at: file)
        customFonts = customFonts.filter { $0.fileName != record.fileName }
        if installedFontName == record.postScriptName {
            installedFontName = nil
        }
    }

    /// 导出当前选中字体信息（字体名 + 字体文件数据 + 扩展名），供配置备份使用
    static func exportFontData() -> (name: String, data: Data, fileExtension: String)? {
        guard let selected = installedFontName else { return nil }
        guard let record = customFonts.first(where: { $0.postScriptName == selected }) else { return nil }
        let file = fontsDirectory.appendingPathComponent(record.fileName)
        let ext = file.pathExtension.lowercased()
        let safeExt = ["ttf", "otf", "ttc"].contains(ext) ? ext : "ttf"
        guard let data = try? Data(contentsOf: file) else { return nil }
        return (selected, data, safeExt)
    }

    /// 从备份恢复字体：清空旧字体 → 按原扩展名写回字体文件 → 重新注册
    @discardableResult
    static func restoreFont(name: String, data: Data, fileExtension: String = "ttf") -> Bool {
        clear()
        let normalizedExt = fileExtension.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let ext = ["ttf", "otf", "ttc"].contains(normalizedExt) ? normalizedExt : "ttf"
        let file = fontsDirectory.appendingPathComponent("glass-restored-font.\(ext)")
        do {
            try data.write(to: file, options: .atomic)
        } catch {
            return false
        }
        guard let registered = register(file) else { return false }
        customFonts = [CustomFontRecord(
            postScriptName: registered,
            displayName: name.isEmpty ? "恢复的字体" : name,
            fileName: file.lastPathComponent
        )]
        installedFontName = registered
        return true
    }

    static func clear() {
        installedFontName = nil
        customFonts = []
        if let files = try? FileManager.default.contentsOfDirectory(at: fontsDirectory, includingPropertiesForKeys: nil) {
            for f in files { try? FileManager.default.removeItem(at: f) }
        }
    }

    /// 安装仅用于主页问候语的字体，不影响全局字体。
    @discardableResult
    static func installGreeting(from sourceURL: URL) -> String? {
        let file = greetingFontsDirectory.appendingPathComponent(sourceURL.lastPathComponent)
        if let files = try? FileManager.default.contentsOfDirectory(at: greetingFontsDirectory, includingPropertiesForKeys: nil) {
            for f in files { try? FileManager.default.removeItem(at: f) }
        }
        guard (try? FileManager.default.copyItem(at: sourceURL, to: file)) != nil else { return nil }
        guard let name = register(file) else { return nil }
        greetingFontName = name
        return name
    }

    static func clearGreeting() {
        greetingFontName = nil
        if let files = try? FileManager.default.contentsOfDirectory(at: greetingFontsDirectory, includingPropertiesForKeys: nil) {
            for f in files { try? FileManager.default.removeItem(at: f) }
        }
    }

    @discardableResult
    private static func register(_ url: URL) -> String? {
        // 用 Data 读取避免安全作用域/CGDataProvider(url:) 兼容问题，iOS 上更稳
        guard let data = try? Data(contentsOf: url) else { return nil }
        guard let provider = CGDataProvider(data: data as CFData), let font = CGFont(provider) else { return nil }
        var error: Unmanaged<CFError>?
        let registered = CTFontManagerRegisterGraphicsFont(font, &error)
        guard let name = font.postScriptName as String? else { return nil }
        if registered { return name }
        // 相同字体可能已经注册过，系统里可用即视为成功
        return UIFont(name: name, size: 12) != nil ? name : nil
    }
}

/// 全局字体快捷入口：已上传字体时全局使用自定义字体，否则回退系统字体（支持 design 回退）
enum GlassFont {
    static let scaleKey = "glass.fontScale"

    /// 全局字号缩放（0.85 ~ 1.3），在动态字体之外由用户自行调节
    static var scale: CGFloat {
        let raw = UserDefaults.standard.double(forKey: scaleKey)
        guard raw > 0 else { return 1 }
        return min(1.3, max(0.85, CGFloat(raw)))
    }

    static func appFont(_ size: CGFloat, _ weight: Font.Weight = .regular, _ design: Font.Design = .default) -> Font {
        let scaled = size * scale
        if let name = FontManager.installedFontName {
            return .custom(name, size: scaled)
        }
        return .system(size: scaled, weight: weight, design: design)
    }

    static func greetingFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        if let name = FontManager.greetingFontName {
            return .custom(name, size: size * scale)
        }
        return appFont(size, weight)
    }

    /// UIKit 版字体（UITextField 等 SwiftUI 不覆盖的控件用）
    static func appUIFont(_ size: CGFloat, _ weight: UIFont.Weight = .regular) -> UIFont {
        let scaled = size * scale
        if let name = FontManager.installedFontName {
            return UIFont(name: name, size: scaled) ?? .systemFont(ofSize: scaled, weight: weight)
        }
        return .systemFont(ofSize: scaled, weight: weight)
    }
}
