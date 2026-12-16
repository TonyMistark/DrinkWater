import Foundation

/// 下载镜像：GitHub 的 release 附件在国内常被卡住。
///
/// 现象很有欺骗性——`api.github.com` 一查就中（0.6 秒），点下载却一个字节
/// 不动：真正的文件在 `release-assets.githubusercontent.com` 上，那一段链路
/// 经常连得上但不给数据。2026-12 在深圳家宽实测：直链 25 秒 0 B/s，下面这些
/// 反代前缀都在一秒内出数据。
///
/// 所以主源失败后不急着报错，先借道镜像把同一个文件取回来。前缀后面直接
/// 接原始 `https://github.com/...` 地址。
enum UpdateMirror {
    static let prefixes = [
        "https://ghfast.top/",
        "https://gh-proxy.com/",
    ]

    /// 只给 GitHub 的 release 附件加镜像；别的源（将来的 Gitee）原样不动。
    static func mirrored(_ asset: UpdateAsset) -> [UpdateAsset] {
        guard asset.url.host?.hasSuffix("github.com") == true else { return [] }
        return prefixes.compactMap { prefix in
            URL(string: prefix + asset.url.absoluteString).map {
                UpdateAsset(url: $0, name: asset.name, byteCount: asset.byteCount)
            }
        }
    }

    /// 下载顺序：各源原样在前，镜像在后，地址去重。
    /// 另一个源（将来的 Gitee）比第三方反代可信，所以先试完它再借道。
    static func queue(_ assets: [UpdateAsset]) -> [UpdateAsset] {
        var seen = Set<String>()
        var result: [UpdateAsset] = []
        for asset in assets + assets.flatMap(mirrored) where seen.insert(asset.url.absoluteString).inserted {
            result.append(asset)
        }
        return result
    }
}
