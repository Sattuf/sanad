import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'today_screen_test.dart' show FakeDevice, FakeServer, pumpApp, reveal, signedInServer;

// «حسابي»: الاسم والخصوصية والموافقات والتصدير والحذف.

FakeServer accountServer() => signedInServer()
  ..json('GET /api/v1/me', {
    'id': 'u1',
    'displayName': 'سالم',
    'email': 'salem@example.com',
    'emailConfirmed': true,
    'roles': ['Beneficiary'],
    'activeConsents': ['TermsOfService', 'PrivacyPolicy'],
    'hideIdentityUntilBookingConfirmed': false,
    'quietHoursStartHourUtc': null,
    'quietHoursEndHourUtc': null,
  })
  ..json('GET /api/v1/me/consent', [
    {
      'type': 'TermsOfService',
      'accepted': true,
      'acceptedVersion': '1.0',
      'currentVersion': '1.0',
      'needsReacceptance': false,
      'acceptedAtUtc': '2026-10-01T09:00:00Z',
    },
    {'type': 'MarketingCommunication', 'accepted': false, 'acceptedVersion': null, 'currentVersion': '1.0', 'needsReacceptance': false, 'acceptedAtUtc': null},
  ]);

void main() {
  testWidgets('حسابي: الأقسام بنصوص الويب، ولا أثر للحجز ولا للمختصين', (tester) async {
    await pumpApp(tester, location: '/account', server: accountServer(), refreshToken: 'r1');
    expect(find.text('مستفيد'), findsOneWidget);
    expect(find.text('مواعيدك القادمة'), findsNothing);
    await reveal(tester, find.byKey(const ValueKey('link-/journal')));
    for (final gone in ['/bookings', '/recommendations', '/notifications', '/directory']) {
      expect(find.byKey(ValueKey('link-$gone')), findsNothing);
    }
    expect(find.text('من اطّلع على بياناتك؟'), findsNothing);
    expect(find.byKey(const ValueKey('hide-identity')), findsNothing);
  });

  testWidgets('الاسم والخصوصية يُحفظان بالحقول نفسها في الويب', (tester) async {
    final server = accountServer()
      ..json('PATCH /api/v1/me', null, 204)
      ..json('PATCH /api/v1/me/privacy-preferences', null, 204);
    await pumpApp(tester, location: '/account', server: server, refreshToken: 'r1');

    await reveal(tester, find.byKey(const ValueKey('display-name')));
    await tester.enterText(find.byKey(const ValueKey('display-name')), ' سالم أحمد ');
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const ValueKey('save-name')));
    await tester.tap(find.byKey(const ValueKey('save-name')));
    await tester.pumpAndSettle();
    expect(jsonDecode(server.calls('PATCH /api/v1/me').single.data as String), {'displayName': 'سالم أحمد'});

    await reveal(tester, find.byKey(const ValueKey('quiet-hours')));
    await tester.tap(find.byKey(const ValueKey('quiet-hours')));
    await tester.pumpAndSettle();
    expect(find.text('22:00'), findsOneWidget);
    await reveal(tester, find.byKey(const ValueKey('save-privacy')));
    await tester.tap(find.byKey(const ValueKey('save-privacy')));
    await tester.pumpAndSettle();
    expect(jsonDecode(server.calls('PATCH /api/v1/me/privacy-preferences').single.data as String), {
      'hideIdentityUntilBookingConfirmed': false,
      'quietHoursStartHourUtc': 22,
      'quietHoursEndHourUtc': 7,
    });
  });

  testWidgets('الموافقة الاختيارية تُمنح وتُسحب، والإلزامية بلا زر', (tester) async {
    final server = accountServer()..json('POST /api/v1/me/consent', null, 204);
    await pumpApp(tester, location: '/account', server: server, refreshToken: 'r1');
    await reveal(tester, find.byKey(const ValueKey('consent-MarketingCommunication')));
    expect(find.byKey(const ValueKey('consent-TermsOfService')), findsNothing);
    expect(find.text('موافق'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('consent-MarketingCommunication')));
    await tester.pumpAndSettle();
    expect(jsonDecode(server.calls('POST /api/v1/me/consent').single.data as String), {'type': 'MarketingCommunication'});
  });

  testWidgets('تصدير بياناتي: ملف JSON لورقة المشاركة', (tester) async {
    final device = FakeDevice();
    final server = accountServer()
      ..json('POST /api/v1/me/export', {
        'profile': {'displayName': 'سالم'},
      });
    await pumpApp(tester, location: '/account', server: server, refreshToken: 'r1', device: device);
    await reveal(tester, find.byKey(const ValueKey('export')));
    await tester.tap(find.byKey(const ValueKey('export')));
    await tester.pumpAndSettle();
    final file = device.outbound.shared.single;
    expect(file.name, 'sanad-my-data.json');
    expect(file.mimeType, 'application/json');
    expect(jsonDecode(utf8.decode(file.bytes)), {
      'profile': {'displayName': 'سالم'},
    });
  });

  testWidgets('حذف الحساب: العبارة حرفياً، ثم مسح الجلسة والتذكيرات وبيانات الجهاز', (tester) async {
    final device = FakeDevice()..refreshStore.token = 'r1';
    // تذكير صباحي مفعَّل من قبل
    await device.reminders.scheduleDaily(1, 6, 30);
    final server = accountServer()..json('DELETE /api/v1/me', null, 204);
    final prefs = await pumpApp(
      tester,
      location: '/account',
      server: server,
      refreshToken: 'r1',
      device: device,
      prefs: {'sanad.companion.v1': '{}', 'sanad.reminders': '["morning"]'},
    );

    final delete = find.byKey(const ValueKey('delete-account'));
    await reveal(tester, delete);
    expect(tester.widget<FilledButton>(delete).onPressed, isNull);
    await tester.enterText(find.byKey(const ValueKey('delete-confirm')), 'احذف حسابي');
    await tester.pumpAndSettle();
    await reveal(tester, delete);
    await tester.tap(delete);
    await tester.pumpAndSettle();

    expect(jsonDecode(server.calls('DELETE /api/v1/me').single.data as String), {'confirmation': 'احذف حسابي'});
    expect(device.refreshStore.token, isNull);
    expect(device.reminders.scheduled, isEmpty);
    expect(prefs.getString('sanad.companion.v1'), isNull);
    expect(prefs.getString('sanad.reminders'), isNull);
    expect(find.text('صباح الخير'), findsOneWidget);
  });

  testWidgets('بلا جلسة: روابط الحساب بلا دليل ولا حجز، والمسارات القديمة لا تُفتح', (tester) async {
    await pumpApp(tester, location: '/account', server: FakeServer());
    expect(find.byKey(const ValueKey('link-/journal')), findsOneWidget);
    for (final gone in ['/directory', '/bookings', '/recommendations', '/notifications']) {
      expect(find.byKey(ValueKey('link-$gone')), findsNothing);
    }
    // رابط قديم لصفحة محذوفة لا يترك المستخدم أمام شاشة خطأ
    for (final old in ['/recommendations', '/directory', '/bookings/b1', '/providers/p1', '/book/p1', '/conversations/c1', '/notifications']) {
      await pumpApp(tester, location: old, server: FakeServer());
      expect(find.text('صباح الخير'), findsOneWidget, reason: old);
    }
  });
}
