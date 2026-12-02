import Foundation

/// 天气分类。对应 Windows 版的 13 种动效枚举（动效在第二批实现，
/// 这一层只负责「归类」，保证动效接上时不用改取数逻辑）。
enum Wx: String, CaseIterable {
    case clear          // 晴
    case partly         // 多云
    case cloudy         // 阴
    case fog            // 雾
    case lightRain      // 小雨
    case rain           // 中雨
    case heavyRain      // 大雨
    case storm          // 暴雨
    case thunder        // 雷雨
    case lightSnow      // 小雪
    case snow           // 中雪
    case heavySnow      // 大雪
    case typhoon        // 台风

    var title: String {
        switch self {
        case .clear:     return "晴"
        case .partly:    return "多云"
        case .cloudy:    return "阴"
        case .fog:       return "雾"
        case .lightRain: return "小雨"
        case .rain:      return "中雨"
        case .heavyRain: return "大雨"
        case .storm:     return "暴雨"
        case .thunder:   return "雷雨"
        case .lightSnow: return "小雪"
        case .snow:      return "中雪"
        case .heavySnow: return "大雪"
        case .typhoon:   return "台风"
        }
    }

    /// SF Symbols 图标名
    var symbol: String {
        switch self {
        case .clear:     return "sun.max.fill"
        case .partly:    return "cloud.sun.fill"
        case .cloudy:    return "cloud.fill"
        case .fog:       return "cloud.fog.fill"
        case .lightRain: return "cloud.drizzle.fill"
        case .rain:      return "cloud.rain.fill"
        case .heavyRain: return "cloud.heavyrain.fill"
        case .storm:     return "cloud.bolt.rain.fill"
        case .thunder:   return "cloud.bolt.fill"
        case .lightSnow: return "cloud.snow.fill"
        case .snow:      return "snowflake"
        case .heavySnow: return "wind.snow"
        case .typhoon:   return "tornado"
        }
    }
}

struct WeatherInfo {
    var city: String = ""
    var tempC: Int = 0
    var wx: Wx = .clear
    var updated: Date = .distantPast
    var ok: Bool = false

    static let placeholder = WeatherInfo()
}

/// 取数：open-meteo 主源（无需 key）+ wttr.in 备源。
/// 与 Windows 版保持一致的双源策略：主源失败才走备源，任一成功即用。
enum WeatherService {

    // WMO 天气代码 → 分类
    static func classify(wmo code: Int) -> Wx {
        switch code {
        case 0:                 return .clear
        case 1, 2:              return .partly
        case 3:                 return .cloudy
        case 45, 48:            return .fog
        case 51, 53, 55, 56, 57: return .lightRain
        case 61, 80:            return .lightRain
        case 63, 81, 66, 67:    return .rain
        case 65, 82:            return .heavyRain
        case 71, 77, 85:        return .lightSnow
        case 73:                return .snow
        case 75, 86:            return .heavySnow
        case 95:                return .thunder
        case 96, 99:            return .storm
        default:                return .partly
        }
    }

    /// 中文描述 → 分类（wttr.in 备源用）
    static func classify(chinese text: String) -> Wx {
        let t = text
        if t.contains("台风") || t.contains("飓风") { return .typhoon }
        if t.contains("雷") { return .thunder }
        if t.contains("暴雨") { return .storm }
        if t.contains("大雪") { return .heavySnow }
        if t.contains("中雪") { return .snow }
        if t.contains("雪") || t.contains("冰") { return .lightSnow }
        if t.contains("大雨") || t.contains("阵雨") && t.contains("强") { return .heavyRain }
        if t.contains("中雨") { return .rain }
        if t.contains("雨") || t.contains("毛毛") { return .lightRain }
        if t.contains("雾") || t.contains("霾") { return .fog }
        if t.contains("阴") { return .cloudy }
        if t.contains("云") { return .partly }
        if t.contains("晴") { return .clear }
        return .partly
    }

    // MARK: - 定位（IP 粗定位，无需授权弹窗）

    struct Place {
        var lat: Double
        var lon: Double
        var city: String
    }

    static func locate() async -> Place? {
        struct IPWho: Decodable {
            let success: Bool?
            let latitude: Double?
            let longitude: Double?
            let city: String?
        }
        if let url = URL(string: "https://ipwho.is/") {
            if let p = await getJSON(url, as: IPWho.self),
               let lat = p.latitude, let lon = p.longitude {
                return Place(lat: lat, lon: lon, city: p.city ?? "本地")
            }
        }

        struct IPApi: Decodable {
            let latitude: Double?
            let longitude: Double?
            let city: String?
        }
        if let url = URL(string: "https://ipapi.co/json/") {
            if let p = await getJSON(url, as: IPApi.self),
               let lat = p.latitude, let lon = p.longitude {
                return Place(lat: lat, lon: lon, city: p.city ?? "本地")
            }
        }
        return nil
    }

    // MARK: - 取天气

    static func fetch(place: Place) async -> WeatherInfo {
        if let main = await fetchOpenMeteo(place: place) { return main }
        if let backup = await fetchWttr(city: place.city) { return backup }
        return WeatherInfo.placeholder
    }

    private static func fetchOpenMeteo(place: Place) async -> WeatherInfo? {
        struct Current: Decodable {
            let temperature_2m: Double?
            let weather_code: Int?
        }
        struct Resp: Decodable {
            let current: Current?
        }
        let urlStr = String(format:
            "https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f&current=temperature_2m,weather_code&timezone=auto",
            place.lat, place.lon)
        guard let url = URL(string: urlStr),
              let resp = await getJSON(url, as: Resp.self),
              let cur = resp.current,
              let t = cur.temperature_2m else { return nil }

        var info = WeatherInfo()
        info.city = place.city
        info.tempC = Int(t.rounded())
        info.wx = classify(wmo: cur.weather_code ?? 2)
        info.updated = Date()
        info.ok = true
        return info
    }

    private static func fetchWttr(city: String) async -> WeatherInfo? {
        struct Nearest: Decodable {
            struct Area: Decodable {
                struct Desc: Decodable { let value: String? }
                let areaName: [Desc]?
            }
            struct Condition: Decodable {
                struct Desc: Decodable { let value: String? }
                let temp_C: String?
                let weatherDesc: [Desc]?
            }
            let nearest_area: [Area]?
            let current_condition: [Condition]?
        }
        guard let encoded = city.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://wttr.in/\(encoded)?format=j1&lang=zh") else { return nil }
        guard let r = await getJSON(url, as: Nearest.self),
              let cur = r.current_condition?.first,
              let tempStr = cur.temp_C, let temp = Int(tempStr) else { return nil }

        var info = WeatherInfo()
        info.city = r.nearest_area?.first?.areaName?.first?.value ?? city
        info.tempC = temp
        info.wx = classify(chinese: cur.weatherDesc?.first?.value ?? "")
        info.updated = Date()
        info.ok = true
        return info
    }

    // MARK: - 工具

    private static func getJSON<T: Decodable>(_ url: URL, as type: T.Type) async -> T? {
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("灵动岛/2.0 (macOS)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            Log.w("weather", "请求失败 \(url.host ?? "?")：\(error.localizedDescription)")
            return nil
        }
    }
}
