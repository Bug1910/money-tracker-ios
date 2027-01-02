// 角色：記帳時的「這裡是哪條路」。打開記帳畫面取一次目前位置，換成街道名稱。
// 只留街道文字，不存座標。拿不到（拒絕、逾時、沒網路、只給模糊位置）就當作沒有，永遠不擋儲存。
import CoreLocation
import Foundation
import MapKit

final class LocationProvider: NSObject, ObservableObject, CLLocationManagerDelegate {
    enum State: Equatable {
        case idle
        case locating
        case found(String)
        case unavailable
    }

    @Published private(set) var state: State = .idle

    /// 已經查到的街道；還在查或查不到是 nil
    var street: String? {
        if case .found(let name) = state { return name }
        return nil
    }

    private static let timeoutSeconds: Double = 5
    private let manager = CLLocationManager()
    private var requested = false
    private var timeout: DispatchWorkItem?
    /// 查詢物件要留著，放掉了回呼就不會來
    private var lookup: AnyObject?
    /// 畫面關了還在等結果的人（補寫剛存的那一筆）
    private var waiter: ((String?) -> Void)?
    /// 有人在等的時候自己留住自己，畫面放掉這個物件回呼照樣收得到；查完就放開
    private var keepAlive: LocationProvider?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func start() {
        guard state == .idle else { return }
        state = .locating
        proceed()
    }

    /// 查詢中才收：有結果、查不到或逾時時呼叫一次（查不到給 nil）
    func whenResolved(_ handler: @escaping (String?) -> Void) {
        guard state == .locating else { return }
        waiter = handler
        keepAlive = self
        // 還沒開始計時（等授權中）也要有期限，才不會一直留著
        if timeout == nil { startTimeout() }
    }

    private func startTimeout() {
        let work = DispatchWorkItem { [weak self] in self?.finish(nil) }
        timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + LocationProvider.timeoutSeconds, execute: work)
    }

    private func proceed() {
        guard state == .locating else { return }
        switch manager.authorizationStatus {
        case .notDetermined:
            // 系統詢問視窗開著的時間不算逾時
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            if requested { return }
            // 只給模糊位置時誤差以公里計，寫下去的街道是錯的
            if manager.accuracyAuthorization == .reducedAccuracy {
                finish(nil)
                return
            }
            requested = true
            if timeout == nil { startTimeout() }
            manager.requestLocation()
        default:
            finish(nil)
        }
    }

    private func finish(_ name: String?) {
        guard state == .locating else { return }
        timeout?.cancel()
        let cleaned: String = CardPayment.clean(name)
        state = cleaned.isEmpty ? .unavailable : .found(cleaned)
        let handler: ((String?) -> Void)? = waiter
        waiter = nil
        handler?(street)
        keepAlive = nil
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        proceed()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard state == .locating, lookup == nil, let location = locations.last else { return }
        reverse(location)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(nil)
    }

    private func reverse(_ location: CLLocation) {
        let locale = Locale(identifier: "zh_TW")
        if #available(iOS 26.0, *) {
            guard let request = MKReverseGeocodingRequest(location: location) else {
                finish(nil)
                return
            }
            request.preferredLocale = locale
            lookup = request
            request.getMapItems { [weak self] items, _ in
                // 新版只給整串地址，街道要自己切出來
                let address = items?.first?.address
                let name: String? = StreetName.parse(address?.shortAddress) ?? StreetName.parse(address?.fullAddress)
                DispatchQueue.main.async { self?.finish(name) }
            }
        } else {
            let geocoder = CLGeocoder()
            lookup = geocoder
            geocoder.reverseGeocodeLocation(location, preferredLocale: locale) { [weak self] places, _ in
                let name: String? = places?.first?.thoroughfare
                DispatchQueue.main.async { self?.finish(name) }
            }
        }
    }
}

/// 從台灣的中文地址切出「○○路（○段）」；切不出來回 nil（寧可不記，也不記整串地址）
enum StreetName {
    static func parse(_ raw: String?) -> String? {
        guard let raw = raw else { return nil }
        // 後面還要接得出至少兩個字的路名才剝掉行政區，才不會把「○村路」「○市路」這類路名剝壞
        let street: String = "(?=\\p{Han}{2,}(?:大道|路|街))"
        let prefixes: [String] = [
            "^[0-9０-９]+",
            "^(?:台灣|臺灣)",
            "^\\p{Han}{2}[縣市]" + street,
            "^\\p{Han}{1,3}?(?:區|鄉(?!區)|鎮(?!區)|市(?!區))" + street,
            "^\\p{Han}{1,4}?[里村]" + street,
            "^[0-9０-９]+鄰"
        ]
        let separators = CharacterSet(charactersIn: ",，、 \n\t")
        for piece in raw.components(separatedBy: separators) {
            var text: String = piece
            for pattern in prefixes {
                text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
            }
            if let range = text.range(of: "^\\p{Han}+?(?:大道|路|街)(?:[一二三四五六七八九十0-9]{1,3}段)?", options: .regularExpression) {
                return String(text[range])
            }
        }
        return nil
    }
}
