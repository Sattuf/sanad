import Flutter
import UIKit
import UserNotifications

/// مجموعة التطبيق المشتركة مع امتداد الإشعارات (NotificationService): منها يقرأ الامتداد الوضع المتحفّظ.
let sanadAppGroup = "group.app.sanad"

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // التذكيرات المحلية (flutter_local_notifications) تظهر والتطبيق مفتوح، ولمسها يصل إلى Flutter
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // قناة app.sanad/privacy (نظير MainActivity.kt):
    // setNeutralIcon — الوضع المتحفّظ: أيقونة «ملاحظاتي» البديلة (NotesIcon في Assets.xcassets)،
    //   ويُحفظ في مجموعة التطبيق ليكتب امتداد الإشعارات نصاً محايداً والتطبيق مغلق.
    // setSecure — لا مقابل له في iOS؛ الشاشة تُغطّى من Flutter عند الانتقال للخلفية.
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SanadPrivacy") else { return }
    FlutterMethodChannel(name: "app.sanad/privacy", binaryMessenger: registrar.messenger()).setMethodCallHandler { call, result in
      switch call.method {
      case "setNeutralIcon":
        let neutral = (call.arguments as? Bool) ?? false
        UserDefaults(suiteName: sanadAppGroup)?.set(neutral, forKey: "discreet")
        guard UIApplication.shared.supportsAlternateIcons,
              (UIApplication.shared.alternateIconName == "NotesIcon") != neutral else { return result(nil) }
        UIApplication.shared.setAlternateIconName(neutral ? "NotesIcon" : nil) { _ in result(nil) }
      case "setSecure":
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
