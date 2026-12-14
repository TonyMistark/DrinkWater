import Foundation
import Testing

@testable import DrinkWater

/// 自定义音效：只认能直接播的格式，复制进库、能按名字找回、删干净。
/// 全部跑在临时目录里，绝不碰用户真正的 sounds 目录。
@Suite("自定义音效")
struct SoundLibraryTests {
    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("drinkwater-sound-\(UUID().uuidString)", isDirectory: true)
    }

    private func sourceFile(extension ext: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("drinkwater-source-\(UUID().uuidString).\(ext)")
        try Data([0x00, 0x01, 0x02]).write(to: url)
        return url
    }

    @Test("导入：复制进库，返回的文件名能再找回原文件")
    func importCopiesIntoLibrary() throws {
        let library = SoundLibrary(directory: temporaryDirectory())
        let source = try sourceFile(extension: "wav")
        defer { try? FileManager.default.removeItem(at: source) }

        let name = try library.importSound(from: source)
        #expect(name == "custom-sound.wav")

        let stored = library.url(for: name)
        #expect(stored != nil)
        #expect(try Data(contentsOf: #require(stored)) == (try Data(contentsOf: source)))
    }

    @Test("导入：同名再导入一次是覆盖，不是叠加")
    func importOverwritesPreviousSound() throws {
        let library = SoundLibrary(directory: temporaryDirectory())
        let first = try sourceFile(extension: "aiff")
        let second = try sourceFile(extension: "aiff")
        defer {
            try? FileManager.default.removeItem(at: first)
            try? FileManager.default.removeItem(at: second)
        }

        let name = try library.importSound(from: first)
        _ = try library.importSound(from: second)

        let stored = try Data(contentsOf: #require(library.url(for: name)))
        #expect(stored == (try Data(contentsOf: second)))
    }

    @Test("不支持的格式：直接拒绝，库里不留文件")
    func unsupportedFormatIsRejected() throws {
        let directory = temporaryDirectory()
        let library = SoundLibrary(directory: directory)
        let source = try sourceFile(extension: "txt")
        defer { try? FileManager.default.removeItem(at: source) }

        #expect(throws: SoundLibrary.Failure.self) {
            try library.importSound(from: source)
        }
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }

    @Test("删除：库里找不到文件时安静返回 nil")
    func removeClearsSound() throws {
        let library = SoundLibrary(directory: temporaryDirectory())
        let source = try sourceFile(extension: "mp3")
        defer { try? FileManager.default.removeItem(at: source) }

        let name = try library.importSound(from: source)
        library.remove(name)
        #expect(library.url(for: name) == nil)
        #expect(library.url(for: "") == nil)
    }
}
