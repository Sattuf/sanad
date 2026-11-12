import UserNotifications

/*
  امتداد إشعارات الخادم (نظير showPushNotification في lib/core/push.dart):
  الخادم يرسل نوع التحديث فقط (kind) مع نص محايد احتياطي، وهنا على الجهاز يُكتب النص الفعلي —
  فلا يمر نص الإشعار عبر Google/Apple، ويبقى محايداً تماماً في الوضع المتحفّظ.
  إن تعذّر شيء (انتهى الوقت أو لم تُقرأ الإعدادات) يظهر النص المحايد كما وصل.
*/
class NotificationService: UNNotificationServiceExtension {
  private var handler: ((UNNotificationContent) -> Void)?
  private var fallback: UNNotificationContent?

  override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
    handler = contentHandler
    fallback = request.content
    guard let content = request.content.mutableCopy() as? UNMutableNotificationContent else { return contentHandler(request.content) }
    // بلا قيمة محفوظة نعدّه متحفّظاً: الخطأ في جهة الخصوصية لا العكس
    let discreet = UserDefaults(suiteName: "group.app.sanad")?.object(forKey: "discreet") as? Bool ?? true
    let text = Self.text(kind: request.content.userInfo["kind"] as? String, discreet: discreet)
    content.title = text.title
    content.body = text.body
    content.threadIdentifier = "updates"
    contentHandler(content)
  }

  override func serviceExtensionTimeWillExpire() {
    if let handler, let fallback { handler(fallback) }
  }

  /// نفس نصوص pushText في push.dart — تُحدَّث معاً.
  static func text(kind: String?, discreet: Bool) -> (title: String, body: String) {
    if discreet { return ("ملاحظاتي", "لديك تحديث جديد") }
    let body: String
    switch kind {
    case "booking.submitted": body = "طلب حجز جديد"
    case "booking.status": body = "تحديث على حجزك"
    case "message.new": body = "رسالة جديدة"
    case "recommendation.new": body = "توصية جديدة من المختص"
    case "verification.decided": body = "تحديث على طلب التوثيق"
    case "khatma.completed": body = "اكتملت الختمة"
    default: body = "لديك تحديث جديد"
    }
    return ("سند", body)
  }
}
