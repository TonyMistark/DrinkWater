import Foundation
import Testing
@testable import DrinkWater

/// 下载换源：GitHub 直链被卡时借道镜像，镜像排在别的源之后。
@Suite("更新下载换源")
struct UpdateMirrorTests {
    private func asset(_ url: String, name: String = "drinkwater-1.0.0.dmg") -> UpdateAsset {
        UpdateAsset(url: URL(string: url)!, name: name, byteCount: 2_300_000)
    }

    @Test("GitHub 直链补出镜像，文件名与大小不变")
    func mirrorsGitHubAsset() {
        let original = asset("https://github.com/o/r/releases/download/v1.0.0/drinkwater-1.0.0.dmg")
        let mirrors = UpdateMirror.mirrored(original)

        #expect(mirrors.count == UpdateMirror.prefixes.count)
        for (mirror, prefix) in zip(mirrors, UpdateMirror.prefixes) {
            #expect(mirror.url.absoluteString == prefix + original.url.absoluteString)
            #expect(mirror.name == original.name)
            #expect(mirror.byteCount == original.byteCount)
        }
    }

    @Test("不是 GitHub 的源不镜像")
    func leavesOtherHostsAlone() {
        let gitee = asset("https://gitee.com/o/r/releases/download/v1.0.0/drinkwater-1.0.0.dmg")
        #expect(UpdateMirror.mirrored(gitee).isEmpty)
    }

    @Test("队列：各源原样在前，镜像在后，重复地址只下一次")
    func queuePutsMirrorsLast() {
        let gitee = asset("https://gitee.com/o/r/releases/download/v1.0.0/drinkwater-1.0.0.dmg")
        let github = asset("https://github.com/o/r/releases/download/v1.0.0/drinkwater-1.0.0.dmg")
        let queue = UpdateMirror.queue([gitee, github, github])

        #expect(queue.count == 2 + UpdateMirror.prefixes.count)
        #expect(queue[0].url == gitee.url)
        #expect(queue[1].url == github.url)
        #expect(queue[2].url.absoluteString.hasPrefix("https://ghfast.top/https://github.com/"))
        #expect(Set(queue.map(\.url)).count == queue.count, "同一个地址不该试两遍")
    }
}

@Suite("发布源配置")
struct UpdateSourceConfigurationTests {
    @Test("默认两条源：Gitee 在前，GitHub 在后")
    func listsBothSources() {
        let sources = UpdateChecker.Configuration.default.sources
        #expect(sources.map(\.name) == ["Gitee", "GitHub"])
        #expect(sources[0].endpoint.absoluteString == "https://gitee.com/api/v5/repos/Micestark/drink-water/releases/latest")
        #expect(sources[1].endpoint.absoluteString == "https://api.github.com/repos/TonyMistark/DrinkWater/releases/latest")
    }

    @Test("Gitee 的 release 页地址靠模板拼——它的 JSON 不带 html_url")
    func giteePageTemplate() {
        let gitee = UpdateChecker.Configuration.default.sources[0]
        #expect(gitee.page(forTag: "v0.3.8")?.absoluteString == "https://gitee.com/Micestark/drink-water/releases/tag/v0.3.8")
    }
}

// MARK: - 真机验证（要联网，默认跳过）

/// `DW_NETWORK_TESTS=1 swift test --filter 真机` 才跑：拿 GitHub 上的最新
/// release，再从镜像把同一个 dmg 取回来，核对字节数。CI 不设这个环境变量。
@Suite("更新下载换源（真机）")
struct UpdateMirrorLiveTests {
    @Test("主源卡死时，整条队列仍然能拿到文件", .enabled(if: ProcessInfo.processInfo.environment["DW_NETWORK_TESTS"] == "1"))
    func queueSurvivesDeadPrimary() async throws {
        let (data, _) = try await URLSession.shared.data(
            from: URL(string: "https://api.github.com/repos/TonyMistark/DrinkWater/releases/latest")!
        )
        let parsed = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let json = try #require(parsed)
        let listed = json["assets"] as? [[String: Any]]
        let assets = try #require(listed)
        let picked = assets.first { ($0["name"] as? String)?.hasSuffix(".dmg") == true }
        let dmg = try #require(picked)
        let rawURL = dmg["browser_download_url"] as? String
        let url = try #require(rawURL.flatMap(URL.init(string:)))
        let expected = try #require(dmg["size"] as? Int)

        // 直链在这台机器上通常一个字节都不给：这一趟真实走的是「主源失败 → 换镜像」
        let installer = await UpdateInstaller(steps: UpdateInstaller.productionSteps())
        let start = Date()
        let file = try await installer.downloadFirst([UpdateAsset(url: url, name: "latest.dmg", byteCount: expected)]) { _ in }
        defer { try? FileManager.default.removeItem(at: file) }
        let size = try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int
        #expect(size == expected)
        #expect(Date().timeIntervalSince(start) < 120, "失败要快速，不能把用户晾在那儿")
    }

    @Test("镜像能把 GitHub 的附件原样取回", .enabled(if: ProcessInfo.processInfo.environment["DW_NETWORK_TESTS"] == "1"))
    func mirrorFetchesSameFile() async throws {
        let (data, _) = try await URLSession.shared.data(
            from: URL(string: "https://api.github.com/repos/TonyMistark/DrinkWater/releases/latest")!
        )
        let parsed = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let json = try #require(parsed)
        let listed = json["assets"] as? [[String: Any]]
        let assets = try #require(listed)
        let picked = assets.first { ($0["name"] as? String)?.hasSuffix(".dmg") == true }
        let dmg = try #require(picked)
        let rawURL = dmg["browser_download_url"] as? String
        let url = try #require(rawURL.flatMap(URL.init(string:)))
        let expected = try #require(dmg["size"] as? Int)

        let asset = UpdateAsset(url: url, name: "latest.dmg", byteCount: expected)
        let mirrored = try #require(UpdateMirror.mirrored(asset).first)

        let file = try await UpdateInstaller.download(mirrored.url) { _ in }
        defer { try? FileManager.default.removeItem(at: file) }
        let size = try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int
        #expect(size == expected, "镜像取回的文件必须和主源一样大")
    }
}
