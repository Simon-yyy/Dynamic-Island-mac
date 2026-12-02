import Foundation
import Combine

/// 更新流程的状态机，设置页照着画。
enum UpdatePhase {
    case idle
    case checking
    case upToDate(String)        // 已是最新（带上远端版本号）
    case available(FeedEntry)    // 发现新版本
    case downloading
    case failed(String)
}

/// 全局面板状态。SwiftUI 视图只读这里，控制器改这里。
final class IslandModel: ObservableObject {

    enum Tab: String, CaseIterable {
        case status = "状态"
        case pet = "宠物"
        case settings = "设置"
    }

    // 形态
    @Published var expanded = false
    @Published var tab: Tab = .status

    // 时钟
    @Published var now = Date()

    // 指标
    @Published var cpu: Double = 0
    @Published var memUsed: UInt64 = 0
    @Published var memTotal: UInt64 = 1
    @Published var memPercent: Double = 0
    @Published var battery = Metrics.Battery()
    @Published var uptimeText = "—"

    // 天气
    @Published var weather = WeatherInfo.placeholder
    @Published var weatherEnabled = true
    @Published var weatherRefreshing = false

    // 媒体
    @Published var nowPlaying = NowPlaying()

    // 蓝牙（只为状态页那张电量卡）
    @Published var btDevices: [BTDevice] = []

    // 设置
    @Published var launchAtLogin = false

    // 更新
    @Published var updatePhase: UpdatePhase = .idle

    // 完整性自检（异步填，nil 表示还没跑完）
    @Published var guardState: GuardState?

    private var ticker: AnyCancellable?
    private var weatherTicker: AnyCancellable?
    private var mediaTicker: AnyCancellable?
    private var cancellables = Set<AnyCancellable>()

    private let clockFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f
    }()
    private let dateFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 EEE"
        return f
    }()

    var clockText: String { clockFmt.string(from: now) }
    var dateText: String { dateFmt.string(from: now) }

    // MARK: - 生命周期

    func start() {
        tick()

        ticker = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] d in
                self?.now = d
                self?.tick()
            }

        mediaTicker = Timer.publish(every: 3, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.refreshMedia() }

        weatherTicker = Timer.publish(every: 900, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.refreshWeather() }

        refreshWeather()
        refreshMedia()
        launchAtLogin = LoginItem.isEnabled
    }

    func stop() {
        ticker?.cancel(); weatherTicker?.cancel(); mediaTicker?.cancel()
    }

    // MARK: - 每秒

    private func tick() {
        // CPU 首次调用只为建立基线，返回 0
        cpu = Metrics.cpuPercent()
        let mem = Metrics.memory()
        memUsed = mem.usedBytes
        memTotal = max(1, mem.totalBytes)
        memPercent = mem.percent
        battery = Metrics.battery()
        uptimeText = Metrics.formatUptime(Metrics.uptimeSeconds())

        // 蓝牙只在状态页展开时读，结果页内缓存 60 秒，不会每秒拉一次 system_profiler
        if expanded, tab == .status {
            let list = BluetoothInfo.cachedDevices()
            if list != btDevices { btDevices = list }
        }
    }

    // MARK: - 天气

    func refreshWeather() {
        guard weatherEnabled, !weatherRefreshing else { return }
        weatherRefreshing = true
        Task { [weak self] in
            guard let self = self else { return }
            guard let place = await WeatherService.locate() else {
                await MainActor.run { self.weatherRefreshing = false }
                Log.w("weather", "定位失败")
                return
            }
            let info = await WeatherService.fetch(place: place)
            await MainActor.run {
                if info.ok {
                    self.weather = info
                    Log.i("weather", "\(info.city) \(info.tempC)° \(info.wx.title)")
                } else {
                    Log.w("weather", "双源都失败，保留旧值")
                }
                self.weatherRefreshing = false
            }
        }
    }

    // MARK: - 媒体

    func refreshMedia() {
        Task { [weak self] in
            let np = await Media.shared.refresh()
            await MainActor.run { self?.nowPlaying = np }
        }
    }

    // MARK: - 交互

    func toggleExpanded() {
        expanded.toggle()
        Log.i("ui", expanded ? "展开" : "收起")
    }

    func collapse() {
        guard expanded else { return }
        expanded = false
        Log.i("ui", "收起（失焦）")
    }

    // MARK: - 更新

    func checkUpdate() {
        if case .checking = updatePhase { return }
        updatePhase = .checking
        Task { [weak self] in
            guard let self = self else { return }
            do {
                let entry = try await Updater.shared.fetch()
                await MainActor.run {
                    if Updater.isNewer(entry.version, than: Updater.shared.currentVersion) {
                        self.updatePhase = .available(entry)
                        Log.i("upd", "发现新版本 v\(entry.version)（当前 v\(Updater.shared.currentVersion)）")
                    } else {
                        self.updatePhase = .upToDate(entry.version)
                        Log.i("upd", "已是最新 v\(entry.version)")
                    }
                }
            } catch {
                let msg = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                await MainActor.run {
                    self.updatePhase = .failed(msg)
                    Log.w("upd", "检查失败：\(msg)")
                }
            }
        }
    }

    func installUpdate(_ entry: FeedEntry) {
        updatePhase = .downloading
        Task { [weak self] in
            guard let self = self else { return }
            do {
                let zip = try await Updater.shared.download(entry)
                try Updater.shared.install(zip: zip)   // 内部会让 App 退出，脚本随后替换并重启
            } catch {
                let msg = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                await MainActor.run {
                    self.updatePhase = .failed(msg)
                    Log.w("upd", "安装失败：\(msg)")
                }
            }
        }
    }
}
