import XCTest
@testable import DrinkWater

/// Gitee 的 release JSON 比 GitHub 少东西：没有 `html_url`、没有 `draft`、
/// 附件没有 `size`。这里钉住「少字段也能读出 dmg 和页面地址」，
/// 免得哪天 Gitee 改一下字段，应用就静默看不见新版本。
final class GiteeReleaseJSONTests: XCTestCase {
    /// 真机抓的 v0.3.9（去掉了正文和作者头像等无关字段）。
    private let json = """
    {"id":1461849,"tag_name":"v0.3.9","target_commitish":"main","prerelease":false,
     "name":"v0.3.9","body":"常用量一键记录",
     "assets":[
       {"browser_download_url":"https://gitee.com/Micestark/drink-water/releases/download/v0.3.9/drinkwater-0.3.9.dmg","name":"drinkwater-0.3.9.dmg"},
       {"browser_download_url":"https://gitee.com/Micestark/drink-water/archive/refs/tags/v0.3.9.zip","name":"v0.3.9.zip"},
       {"browser_download_url":"https://gitee.com/Micestark/drink-water/archive/refs/tags/v0.3.9.tar.gz","name":"v0.3.9.tar.gz"}
     ]}
    """

    private func decode() throws -> RemoteRelease {
        try JSONDecoder().decode(RemoteRelease.self, from: Data(json.utf8))
    }

    func testDecodesWithoutOptionalFields() throws {
        let release = try decode()
        XCTAssertEqual(release.tagName, "v0.3.9")
        XCTAssertNil(release.htmlURL)
        XCTAssertFalse(release.draft)
        XCTAssertFalse(release.prerelease)
    }

    func testPicksTheDmgAndSkipsSourceArchives() throws {
        let asset = try XCTUnwrap(try decode().asset)
        XCTAssertEqual(asset.name, "drinkwater-0.3.9.dmg")
        XCTAssertTrue(asset.url.absoluteString.hasSuffix("/v0.3.9/drinkwater-0.3.9.dmg"))
        // 没给体积：记成 -1，界面据此不显示大小，而不是显示 0 B
        XCTAssertEqual(asset.byteCount, -1)
    }

    func testPageAddressFallsBackToTemplate() throws {
        let source = UpdateChecker.Configuration.default.sources[0]
        let updateSource = try decode().updateSource(on: source)
        XCTAssertEqual(updateSource.releaseURL.absoluteString,
                       "https://gitee.com/Micestark/drink-water/releases/tag/v0.3.9")
        XCTAssertEqual(updateSource.name, "Gitee")
    }
}
