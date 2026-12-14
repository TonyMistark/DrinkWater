import Foundation

/// 自定义提醒音效：把用户选的音频文件复制进 `sounds` 目录，只留一份。
///
/// 设置里只存文件名；目录可注入，测试用临时目录，不碰真数据。
struct SoundLibrary {
    enum Failure: Error {
        /// 不在 NSSound 能直接播的格式里——先告诉用户，别在后台静默不响。
        case unsupportedFormat
    }

    static let supportedExtensions: Set<String> = ["aiff", "aif", "wav", "mp3", "m4a", "caf"]

    let directory: URL

    init(directory: URL = SoundLibrary.defaultDirectory) {
        self.directory = directory
    }

    static var defaultDirectory: URL {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
                .appendingPathComponent("Library/Application Support", isDirectory: true)
        return base
            .appendingPathComponent("drinkwater", isDirectory: true)
            .appendingPathComponent("sounds", isDirectory: true)
    }

    /// 复制进库，返回落盘后的文件名。再导入一次就覆盖上一份。
    func importSound(from url: URL) throws -> String {
        let ext = url.pathExtension.lowercased()
        guard Self.supportedExtensions.contains(ext) else { throw Failure.unsupportedFormat }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = "custom-sound.\(ext)"
        let target = directory.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: target.path) {
            try FileManager.default.removeItem(at: target)
        }
        try FileManager.default.copyItem(at: url, to: target)
        return name
    }

    /// 设置里记的文件名对应的真实路径；文件被手动删掉就当没设。
    func url(for name: String) -> URL? {
        guard !name.isEmpty else { return nil }
        let file = directory.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    func remove(_ name: String) {
        guard !name.isEmpty else { return }
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
    }
}
