import AppIntents
import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let kayitci = engineBridge.pluginRegistry.registrar(forPlugin: "Telefon") {
      Telefon.ornek.bagla(kayitci.messenger())
    }
  }
}

/// lib/telefon.dart'ın iPhone tarafı: son kullanma tarihi bildirimleri ve Siri ile açma.
class Telefon {
  static let ornek = Telefon()
  private var kanal: FlutterMethodChannel?
  private var bekleyen: String?

  func bagla(_ messenger: FlutterBinaryMessenger) {
    let k = FlutterMethodChannel(name: "urun_okuyucu/telefon", binaryMessenger: messenger)
    k.setMethodCallHandler { [weak self] cagri, sonuc in
      switch cagri.method {
      case "acilis":  // uygulama Siri ile mi açıldı?
        sonuc(self?.bekleyen)
        self?.bekleyen = nil
      case "ekranAcik":  // kamera açıkken ekran kendiliğinden kilitlenmesin
        UIApplication.shared.isIdleTimerDisabled = cagri.arguments as? Bool ?? false
        sonuc(nil)
      case "izin":
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { oldu, _ in
          DispatchQueue.main.async { sonuc(oldu) }
        }
      case "bildirimler":
        self?.kur(cagri.arguments as? [[String: Any]] ?? [])
        sonuc(nil)
      default:
        sonuc(FlutterMethodNotImplemented)
      }
    }
    kanal = k
  }

  /// Siri'den gelen istek: uygulama açıksa hemen, açılıyorsa Flutter hazır olup sorunca iletilir.
  func istek(_ ad: String) {
    bekleyen = ad
    kanal?.invokeMethod("istek", arguments: ad) { [weak self] yanit in
      if yanit as? Bool == true { self?.bekleyen = nil }
    }
  }

  private func kur(_ liste: [[String: Any]]) {
    let merkez = UNUserNotificationCenter.current()
    merkez.removeAllPendingNotificationRequests()
    for b in liste {
      guard let metin = b["metin"] as? String, let yil = b["yil"] as? Int, let ay = b["ay"] as? Int,
        let gun = b["gun"] as? Int
      else { continue }
      let icerik = UNMutableNotificationContent()
      icerik.title = "Son kullanma tarihi"
      icerik.body = metin
      icerik.sound = .default
      let zaman = DateComponents(year: yil, month: ay, day: gun, hour: 10)
      let tetik = UNCalendarNotificationTrigger(dateMatching: zaman, repeats: false)
      merkez.add(UNNotificationRequest(identifier: UUID().uuidString, content: icerik, trigger: tetik))
    }
  }
}

struct UrunOkuIntent: AppIntent {
  static var title: LocalizedStringResource = "Ürün oku"
  static var openAppWhenRun: Bool = true

  @MainActor
  func perform() async throws -> some IntentResult {
    Telefon.ornek.istek("oku")
    return .result()
  }
}

struct UrunKisayollari: AppShortcutsProvider {
  @AppShortcutsBuilder
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: UrunOkuIntent(),
      phrases: [
        "\(.applicationName) ile ürün oku",
        "\(.applicationName) ile oku",
        "\(.applicationName) kamerayı aç",
      ])
  }
}
