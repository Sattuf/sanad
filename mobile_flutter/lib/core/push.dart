import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'session.dart';

/*
  إشعارات الخادم (FCM): «قبل الشيخ حجزك»، «رسالة جديدة» — تصل والتطبيق مغلق.
  - الإعداد من --dart-define (لا google-services.json في المستودع): بلا قيم لا يبدأ Firebase ولا يُطلب شيء،
    ويعمل التطبيق كما كان. راجع docs/flutter-beta-checklist.md.
  - الخادم يرسل نوع الإشعار فقط، بلا عنوان ولا نص؛ التطبيق يكتب النص بنفسه، فيحترم الوضع المتحفّظ
    («ملاحظاتي» وأيقونة محايدة) ولا يمر أي نص عبر Google.
*/

const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
const _appId = String.fromEnvironment('FIREBASE_APP_ID');
const _senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
// تطبيق iOS في مشروع Firebase نفسه له معرّف ومفتاح مختلفان (من GoogleService-Info.plist: GOOGLE_APP_ID وAPI_KEY)
const _iosApiKey = String.fromEnvironment('FIREBASE_IOS_API_KEY');
const _iosAppId = String.fromEnvironment('FIREBASE_IOS_APP_ID');

/// إعداد Firebase للمنصة الحالية إن مُرّر كاملاً، وإلا null (الإشعارات معطّلة).
FirebaseOptions? get firebaseOptions => firebaseOptionsFor(defaultTargetPlatform);

@visibleForTesting
FirebaseOptions? firebaseOptionsFor(TargetPlatform platform) {
  final ios = platform == TargetPlatform.iOS;
  final apiKey = ios ? _iosApiKey : _apiKey;
  final appId = ios ? _iosAppId : _appId;
  if (apiKey.isEmpty || appId.isEmpty || _senderId.isEmpty || _projectId.isEmpty) return null;
  return FirebaseOptions(
    apiKey: apiKey,
    appId: appId,
    messagingSenderId: _senderId,
    projectId: _projectId,
    iosBundleId: ios ? 'app.sanad' : null,
  );
}

/// نص الإشعار الظاهر: عام دائماً، ومحايد تماماً في الوضع المتحفّظ.
({String title, String body}) pushText(String? kind, {required bool discreet}) {
  if (discreet) return (title: 'ملاحظاتي', body: 'لديك تحديث جديد');
  final body = switch (kind) {
    'khatma.completed' => 'اكتملت الختمة',
    _ => 'لديك تحديث جديد',
  };
  return (title: 'سند', body: body);
}

/// يعرض الإشعار من رسالة الخادم (أندرويد). يعمل في العزلة الخلفية أيضاً (التطبيق مغلق)، فيقرأ الوضع المتحفّظ من التخزين مباشرة.
/// في iOS لا يُستدعى: الإشعار يصل من APNs بنص محايد، وامتداد ios/NotificationService يكتب النص نفسه على الجهاز.
Future<void> showPushNotification(RemoteMessage message) async {
  final prefs = await SharedPreferences.getInstance();
  final discreet = prefs.getString('sanad.discreet') == 'true';
  final text = pushText(message.data['kind'] as String?, discreet: discreet);
  final plugin = FlutterLocalNotificationsPlugin();
  await plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
    ),
  );
  await plugin.show(
    id: message.messageId.hashCode & 0x7fffffff,
    title: text.title,
    body: text.body,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        'updates',
        'التحديثات',
        channelDescription: 'إتمام الختمة الجماعية وما يخص حسابك',
        importance: Importance.high,
        priority: Priority.high,
        icon: discreet ? 'ic_stat_notes' : null,
      ),
      iOS: const DarwinNotificationDetails(threadIdentifier: 'updates'),
    ),
    // صفحة الإشعارات تعرض التفاصيل وروابطها، فلا حاجة لمسار من الخادم هنا
    payload: '/today',
  );
}

@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  final options = firebaseOptions;
  if (options == null) return;
  await Firebase.initializeApp(options: options);
  await showPushNotification(message);
}

/// يبدأ Firebase ومعالج الخلفية إن كان الإعداد موجوداً. في المقدمة لا إشعار: الصفحات تتحدّث لحظياً (SignalR).
Future<bool> initPush() async {
  final options = firebaseOptions;
  if (options == null || kIsWeb) return false;
  await Firebase.initializeApp(options: options);
  FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
  return true;
}

/// لمس إشعار الخادم في iOS يفتح «اليوم» (في أندرويد يمر اللمس بالإشعار المحلي وحمولته).
/// يُستدعى بعد [initPush]: إشعار فتح التطبيق من الإغلاق، ثم كل لمس والتطبيق في الخلفية.
Future<void> listenPushOpens(void Function(String route) open) async {
  if (defaultTargetPlatform != TargetPlatform.iOS) return;
  FirebaseMessaging.onMessageOpenedApp.listen((_) => open('/today'));
  if (await FirebaseMessaging.instance.getInitialMessage() != null) open('/today');
}

/// رمز الجهاز من FCM — خلف واجهة لتُستبدل في الاختبارات.
abstract class PushTokens {
  Future<bool> requestPermission();
  Future<String?> token();
  Stream<String> get onRefresh;
  Future<void> delete();
}

class FirebasePushTokens implements PushTokens {
  FirebaseMessaging get _fm => FirebaseMessaging.instance;

  @override
  Future<bool> requestPermission() async {
    final s = await _fm.requestPermission();
    return s.authorizationStatus == AuthorizationStatus.authorized || s.authorizationStatus == AuthorizationStatus.provisional;
  }

  /*
    getToken وonTokenRefresh وdeleteToken مُهمَلة في firebase_messaging 17 لصالح register() وonRegistered وunregister()،
    لكن البديل يعيد «معرّف تثبيت Firebase» (FID) للإرسال المباشر، لا رمز FCM الذي يرسل إليه الخادم الآن
    (FcmSender يبني Message.Token بالرمز عبر Firebase Admin). الانتقال إليه بلا تغيير الخادم يجعل كل إشعار يفشل بصمت،
    والدوال القديمة ما زالت تعمل في 17. فنُبقيها صراحةً هنا وحدها حتى يُعتمد الإرسال بالـ FID على الخادم ويُختبر بمفاتيح حقيقية.
  */
  @override
  // ignore: deprecated_member_use
  Future<String?> token() => _fm.getToken();

  @override
  // ignore: deprecated_member_use
  Stream<String> get onRefresh => _fm.onTokenRefresh;

  @override
  // ignore: deprecated_member_use
  Future<void> delete() => _fm.deleteToken();
}

/// null حين لا إعداد لـ Firebase: كل ما يخص الإشعارات يصبح بلا أثر.
final pushTokensProvider = Provider<PushTokens?>((ref) => firebaseOptions == null ? null : FirebasePushTokens());

/// تسجيل رمز الجهاز للحساب الداخل، وإزالته عند الخروج.
class PushRegistration {
  PushRegistration(this.ref);
  final Ref ref;
  StreamSubscription<String>? _refresh;
  String? _current;

  String get _platform => defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  Future<void> _put(String token) async {
    _current = token;
    await ref.read(apiProvider).put<Object?>('/api/v1/me/push-devices', body: {'token': token, 'platform': _platform});
  }

  /// بعد الدخول، وعند فتح التطبيق بجلسة قائمة. أي فشل (لا إذن، لا شبكة) لا يمنع شيئاً.
  Future<void> register() async {
    final tokens = ref.read(pushTokensProvider);
    if (tokens == null) return;
    try {
      if (!await tokens.requestPermission()) return;
      final token = await tokens.token();
      if (token == null) return;
      await _put(token);
      _refresh ??= tokens.onRefresh.listen((t) => _put(t).catchError((_) {}));
    } catch (_) {
      // تُعاد المحاولة عند الفتح التالي
    }
  }

  /// قبل إبطال الجلسة (الطلب يحتاجها)، ثم يُبطل الرمز على الجهاز نفسه.
  Future<void> unregister() async {
    final tokens = ref.read(pushTokensProvider);
    if (tokens == null) return;
    await _refresh?.cancel();
    _refresh = null;
    try {
      final token = _current ?? await tokens.token();
      if (token != null) await ref.read(apiProvider).post<Object?>('/api/v1/me/push-devices/remove', body: {'token': token});
    } catch (_) {
      // بلا شبكة: حذف الرمز محلياً يكفي، فيرفضه FCM ويحذفه الخادم عند أول إرسال
    }
    _current = null;
    await tokens.delete().catchError((_) {});
  }
}

final pushRegistrationProvider = Provider<PushRegistration>(PushRegistration.new);
