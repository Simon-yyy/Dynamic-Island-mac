import Foundation
import Security

/// 更新清单验签用的公钥。
/// 与 Windows 客户端 `Updater.PublicKeyXml` 是同一对 RSA-2048 密钥 —— 一套密钥签两个平台，
/// 所以任何一端被换包都会立刻被发现。
///
/// 公钥以 RSAPublicKey（PKCS#1）DER 交给 Security 框架，DER 在运行时按
/// modulus/exponent 现拼，不依赖任何外部文件。
enum FeedKey {

    // 由发布脚本从 Updater.cs 原样注入，不要手改
    static let modulusB64 = "v8hu2FFgKZ9BQOoPXP/0T6FQZ0tNcz3XYre64GDXR+C4QPgCh2r+hqUYuhPtocFYXmh2E3pF5JaF0KHHr0xeC94XgYSc9GPBPb9F3OsurzqC0fNBg8kyxN3V9M/EV2vg650InxzHsyyrJulyuwC8V1FuCHQxGVvqYIE3+qq0744RvNbMkIzRB52liebvGb1Jtrv5R+2V8nNOtpx10mHA8fnbEziin/YbIqlOQFFAk3E7ieS5CP5kvzKIvDE6+lzy2luxTl68W5YWRsqOKd3Dr2rI+Jf6SFsQV8/vJfpD7KFaJuv2dhjI5tcum2mPZNk/h/ijBne3uVBhgxgkV35N5Q=="
    static let exponentB64 = "AQAB"

    private static var cached: SecKey?

    static var secKey: SecKey? {
        if let k = cached { return k }
        guard let modulus = Data(base64Encoded: modulusB64),
              let exponent = Data(base64Encoded: exponentB64) else {
            Log.e("upd", "公钥 base64 解不开")
            return nil
        }
        let der = pkcs1(modulus: modulus, exponent: exponent)
        let attrs: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPublic
        ]
        var error: Unmanaged<CFError>?
        guard let key = SecKeyCreateWithData(der as CFData, attrs as CFDictionary, &error) else {
            Log.e("upd", "公钥构造失败：\(String(describing: error?.takeRetainedValue()))")
            return nil
        }
        cached = key
        return key
    }

    /// RSAPublicKey ::= SEQUENCE { modulus INTEGER, publicExponent INTEGER }
    /// 注意 INTEGER 是带符号大端：最高位为 1 时必须补一个 0x00，否则会被当成负数。
    private static func pkcs1(modulus: Data, exponent: Data) -> Data {
        var body = Data()
        body.append(derInteger(modulus))
        body.append(derInteger(exponent))

        var out = Data([0x30])
        out.append(derLength(body.count))
        out.append(body)
        return out
    }

    private static func derInteger(_ raw: Data) -> Data {
        var bytes = raw
        while bytes.count > 1 && bytes.first == 0 { bytes.removeFirst() }
        if let first = bytes.first, first & 0x80 != 0 {
            bytes.insert(0, at: 0)
        }
        var out = Data([0x02])
        out.append(derLength(bytes.count))
        out.append(bytes)
        return out
    }

    private static func derLength(_ n: Int) -> Data {
        if n < 0x80 { return Data([UInt8(n)]) }
        var bytes: [UInt8] = []
        var v = n
        while v > 0 {
            bytes.insert(UInt8(v & 0xFF), at: 0)
            v >>= 8
        }
        var out = Data([0x80 | UInt8(bytes.count)])
        out.append(contentsOf: bytes)
        return out
    }
}
