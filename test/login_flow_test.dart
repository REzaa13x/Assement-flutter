// Tes integrasi opsional terhadap Laravel dengan akun uji khusus.
// Atur DONGIV_TEST_EMAIL dan DONGIV_TEST_PASSWORD di environment proses,
// bukan di source code, lalu jalankan flutter test test/login_flow_test.dart.
// Override API_BASE_URL dengan --dart-define untuk server pengembangan.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/models/auth.dart';
import 'package:flutter_application_1/repositories/auth_repository.dart';
import 'package:flutter_application_1/services/auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final email = Platform.environment['DONGIV_TEST_EMAIL'] ?? '';
  final correctPassword = Platform.environment['DONGIV_TEST_PASSWORD'] ?? '';
  final skipLive = email.isEmpty || correctPassword.isEmpty;
  const wrongPassword = 'invalid-test-password-not-a-real-credential';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // flutter_test memasang HttpOverrides yang membalas 400 untuk semua
    // request; nonaktifkan agar test bisa benar-benar memanggil Laravel lokal.
    HttpOverrides.global = null;
  });

  test('login dengan kredensial benar mengembalikan token dan user', () async {
    final AuthResponse response = await AuthRepository.login(
      email: email,
      password: correctPassword,
    );

    expect(response.success, isTrue,
        reason: 'Login seharusnya sukses: ${response.message}');
    expect(response.token, isNotNull, reason: 'Token tidak boleh null');
    expect(response.token, isNotEmpty);
    expect(response.user, isNotNull, reason: 'User tidak boleh null');
    expect(response.user!.email, email);
  }, skip: skipLive, timeout: const Timeout(Duration(seconds: 45)));

  test('token tersimpan di AuthService dan dilaporkan sebagai login', () async {
    final AuthResponse response = await AuthRepository.login(
      email: email,
      password: correctPassword,
    );
    expect(response.success, isTrue);

    await AuthService.saveToken(response.token!);
    await AuthService.saveUserData(response.user!.toJson());

    expect(await AuthService.isLoggedIn(), isTrue);
    expect(await AuthService.getToken(), response.token);

    // Data user harus bisa dibaca kembali sebagai JSON (bukan Map.toString())
    final stored = await AuthService.getUserData();
    expect(stored, isNotNull, reason: 'getUserData tidak boleh null');
    expect(stored!['email'], email);
    expect(stored['name'], response.user!.name);
  }, skip: skipLive, timeout: const Timeout(Duration(seconds: 45)));

  test('login dengan password salah gagal dengan pesan yang jelas', () async {
    final AuthResponse response = await AuthRepository.login(
      email: email,
      password: wrongPassword,
    );

    expect(response.success, isFalse);
    expect(response.token, isNull);
    expect(response.message, isNotNull);
  }, skip: skipLive, timeout: const Timeout(Duration(seconds: 45)));

  test('setelah logout, status login kembali false', () async {
    final AuthResponse response = await AuthRepository.login(
      email: email,
      password: correctPassword,
    );
    expect(response.success, isTrue);

    await AuthService.saveToken(response.token!);
    expect(await AuthService.isLoggedIn(), isTrue);

    final tokenBeforeLogout = await AuthService.getToken();
    final loggedOut = await AuthRepository.logout(token: tokenBeforeLogout);
    expect(loggedOut, isTrue, reason: 'Logout harus mengembalikan 200');

    expect(await AuthService.isLoggedIn(), isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('user_profile'), isFalse);
    final oldSession =
        await AuthRepository.getCurrentUser(token: tokenBeforeLogout);
    expect(oldSession.success, isFalse,
        reason: 'Token lama harus ditolak server setelah logout');
  }, skip: skipLive, timeout: const Timeout(Duration(seconds: 45)));
}
