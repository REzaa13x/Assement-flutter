import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_application_1/pages/volunteer_registration_form_page.dart';
import 'package:flutter_application_1/pages/login_page.dart';
import 'package:flutter/services.dart';

void main() {
  const firstReason = 'Saya ingin membantu masyarakat yang membutuhkan.';
  const secondReason = 'Saya ingin mendapatkan pengalaman menjadi relawan.';
  const otherReason = 'Lainnya.';
  const customReason = 'Saya ingin membantu program literasi.';
  const details = 'Saya pernah mendampingi kegiatan membaca bersama anak-anak.';

  setUp(() => SharedPreferences.setMockInitialValues({
        'auth_token': 'test-token',
        'user_data': '{"id":42,"name":"Pendaftar","email":"test@example.test"}'
      }));

  Future<void> selectReason(WidgetTester tester, String reason) async {
    final option = find.widgetWithText(CheckboxListTile, reason);
    await tester.ensureVisible(option);
    await tester.tap(option);
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, {bool fillReasons = true}) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      onGenerateRoute: (_) => MaterialPageRoute(
        settings: const RouteSettings(arguments: {
          'volunteer_campaign_id': 7,
          'volunteer_campaign_title': 'Bakti Sosial'
        }),
        builder: (_) => VolunteerRegistrationFormPage(
            pickCvFile: () async => PlatformFile(
                name: 'resume.pdf',
                size: 20,
                bytes:
                    Uint8List.fromList(utf8.encode('%PDF-1.4 test resume')))),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(DropdownButton<String>));
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tim Lapangan (Fisik)').last);
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.ensureVisible(fields.first);
    await tester.enterText(fields.first, 'Jalan Pendidikan Bandung');
    if (fillReasons) {
      await selectReason(tester, firstReason);
      await selectReason(tester, secondReason);
      await selectReason(tester, otherReason);
      await tester.ensureVisible(fields.at(1));
      await tester.enterText(fields.at(1), customReason);
      await tester.ensureVisible(fields.last);
      await tester.enterText(fields.last, details);
    }
    await tester.ensureVisible(find.text('Klik untuk upload file PDF'));
    await tester.tap(find.text('Klik untuk upload file PDF'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Kirim Pendaftaran'));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'complete registration sends PDF and website fields once then confirms success',
      (tester) async {
    final response = Completer<http.Response>();
    var count = 0;
    await http.runWithClient(() async {
      await open(tester);
      await tester.tap(find.text('Kirim Pendaftaran'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
          tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
          isNull);
      expect(count, 1);
      response
          .complete(http.Response('{"data":{"id":1,"status":"pending"}}', 201));
      await tester.pumpAndSettle();
      expect(find.text('Pendaftaran Berhasil!'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
        () => MockClient((request) async {
              count++;
              expect(request.url.path, '/api/v1/volunteer-applications');
              expect(request.headers['Authorization'], 'Bearer test-token');
              final body = latin1.decode(request.bodyBytes);
              for (final text in [
                'name="volunteer_campaign_id"',
                '7',
                'name="alamat"',
                'Jalan Pendidikan Bandung',
                'name="posisi_dilamar"',
                'Lapangan',
                'name="alasan_bergabung"',
                firstReason,
                secondReason,
                otherReason,
                customReason,
                details,
                'filename="resume.pdf"',
                'application/pdf',
                '%PDF-1.4'
              ]) {
                expect(body, contains(text));
              }
              return response.future;
            }));
  });

  testWidgets(
      'requires a selection and custom text only when Lainnya is selected',
      (tester) async {
    var submissions = 0;
    final submit = find.text('Kirim Pendaftaran');
    await http.runWithClient(() async {
      await open(tester, fillReasons: false);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Pilih minimal satu alasan bergabung.'), findsOneWidget);

      await selectReason(tester, otherReason);
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Tuliskan alasan lainnya.'), findsOneWidget);
      expect(submissions, 0);

      final customField = find.byType(TextFormField).at(1);
      await tester.ensureVisible(customField);
      await tester.enterText(customField, customReason);
      await selectReason(tester, otherReason);
      expect(find.text('Alasan lainnya'), findsNothing);
      await selectReason(tester, firstReason);
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(submissions, 1);
      expect(find.text('Pendaftaran Berhasil!'), findsOneWidget);
    },
        () => MockClient((request) async {
              submissions++;
              final body = latin1.decode(request.bodyBytes);
              expect(body, contains(firstReason));
              expect(body, isNot(contains(customReason)));
              expect(body, isNot(contains('Penjelasan tambahan')));
              return http.Response('{}', 201);
            }));
  });

  testWidgets('expired session opens login and back preserves registration',
      (tester) async {
    await http.runWithClient(() async {
      await open(tester);
      await tester.tap(find.text('Kirim Pendaftaran'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(
          await SharedPreferences.getInstance()
              .then((p) => p.getString('auth_token')),
          isNull);
      Navigator.of(tester.element(find.byType(LoginPage))).pop();
      await tester.pumpAndSettle();
      expect(find.text('resume.pdf'), findsOneWidget);
      expect(find.text('Jalan Pendidikan Bandung'), findsOneWidget);
      expect(
          tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
          isNotNull);
    },
        () => MockClient(
            (_) async => http.Response('{"message":"Unauthenticated."}', 401)));
  });

  testWidgets('API validation error preserves form and permits retry',
      (tester) async {
    await http.runWithClient(() async {
      await open(tester);
      await tester.tap(find.text('Kirim Pendaftaran'));
      await tester.pumpAndSettle();
      expect(find.text('CV tidak valid.'), findsOneWidget);
      expect(find.text('resume.pdf'), findsOneWidget);
      expect(
          tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
          isNotNull);
      expect(tester.takeException(), isNull);
    },
        () => MockClient((_) async => http.Response(
            jsonEncode({
              'errors': {
                'cv': ['CV tidak valid.']
              }
            }),
            422)));
  });
}
