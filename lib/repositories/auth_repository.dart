import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../models/auth.dart';
import '../services/api_service.dart';
import '../services/profile_service.dart';
import '../services/auth_service.dart';

class AuthRepository {
  // Register user
  static Future<AuthResponse> register({
    required String name,
    required String email,
    required String password,
    String? phone,
    String? birthDate,
  }) async {
    try {
      final response = await ApiService.post('v1/register', {
        'name': name,
        'email': email,
        'password': password,
        'password_confirmation': password,
        'role': 'user',
        if (phone != null) 'phone': phone,
        if (birthDate != null) 'birth_date': birthDate,
      });

      print('Register response status: ${response.statusCode}');

      if (response.statusCode == 201) {
        // Ambil respons dan bersihkan karakter tambahan
        String responseBody = response.body;

        // Cari objek JSON utama di dalam respons
        int startIndex = responseBody.indexOf('{');
        int endIndex = responseBody.lastIndexOf('}');

        if (startIndex != -1 && endIndex != -1 && endIndex >= startIndex) {
          String jsonString = responseBody.substring(startIndex, endIndex + 1);

          try {
            final jsonData = json.decode(jsonString);
            return AuthResponse.fromJson(jsonData);
          } catch (jsonError) {
            print('JSON parsing error: $jsonError');
            throw Exception('Invalid JSON format after extraction');
          }
        } else {
          throw Exception('No valid JSON object found in response');
        }
      } else {
        // Ambil respons dan bersihkan karakter tambahan untuk error response
        String responseBody = response.body;

        // Cari objek JSON utama di dalam respons
        int startIndex = responseBody.indexOf('{');
        int endIndex = responseBody.lastIndexOf('}');

        if (startIndex != -1 && endIndex != -1 && endIndex >= startIndex) {
          String jsonString = responseBody.substring(startIndex, endIndex + 1);

          try {
            final jsonData = json.decode(jsonString);
            return AuthResponse(
              success: false,
              message: jsonData['message'],
              errors: jsonData['errors'] as Map<String, dynamic>?,
            );
          } catch (jsonError) {
            print('JSON parsing error for error response: $jsonError');
            throw Exception('Invalid JSON format after extraction');
          }
        } else {
          throw Exception('No valid JSON object found in error response');
        }
      }
    } catch (e) {
      print('Error in register: $e');
      return AuthResponse(
        success: false,
        message: 'Error registering user: $e',
      );
    }
  }

  // Login menggunakan akun Laravel melalui API DonGiv.
  static Future<AuthResponse> login({
    required String email,
    required String password,
  }) async {
    const invalidResponse =
        'Server DonGiv tidak mengirim sesi login yang valid. Coba lagi.';
    try {
      final response = await ApiService.post(ApiEndpoints.login, {
        'email': email,
        'password': password,
      });
      if (response.statusCode >= 500) {
        return AuthResponse(
          success: false,
          message: 'Server DonGiv sedang bermasalah. Coba lagi nanti.',
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return AuthResponse(success: false, message: invalidResponse);
      }
      if (response.statusCode != 200) {
        final message = decoded['message'];
        final errors = decoded['errors'];
        return AuthResponse(
          success: false,
          message: message is String ? message : null,
          errors: errors is Map<String, dynamic> ? errors : null,
        );
      }
      final result = AuthResponse.fromJson(decoded);
      final user = result.user;
      if (decoded['success'] == false ||
          result.token?.trim().isNotEmpty != true ||
          user == null) {
        return AuthResponse(success: false, message: invalidResponse);
      }
      await ProfileService.saveUserProfile(user);
      return result;
    } on TimeoutException {
      return AuthResponse(
        success: false,
        message: 'Server DonGiv tidak merespons tepat waktu. Coba lagi.',
      );
    } on http.ClientException {
      return AuthResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server DonGiv. '
            'Periksa koneksi internet dan coba lagi.',
      );
    } on FormatException {
      return AuthResponse(success: false, message: invalidResponse);
    } on TypeError {
      return AuthResponse(success: false, message: invalidResponse);
    }
  }

  // Logout user
  static Future<bool> logout({required String? token}) async {
    try {
      if (token == null || token.isEmpty) return true;
      final response = await ApiService.post('v1/logout', {},
          token: token, timeout: const Duration(seconds: 5));

      return response.statusCode == 200 ||
          response.statusCode == 204 ||
          response.statusCode == 401;
    } catch (e) {
      print('Error in logout: $e');
      return false;
    } finally {
      // Local logout must also work offline or after the server expires a token.
      await AuthService.removeToken();
    }
  }

  // Get current user profile
  static Future<AuthResponse> getCurrentUser({required String? token}) async {
    if (token == null || token.isEmpty) {
      return AuthResponse(
        success: false,
        message: 'Authentication token is required',
      );
    }

    try {
      final response = await ApiService.get('v1/me', token: token);

      if (response.statusCode == 200) {
        try {
          final jsonData = json.decode(response.body);
          return AuthResponse.fromJson(jsonData);
        } catch (jsonError) {
          print('JSON parsing error: $jsonError');
          throw Exception('Invalid JSON response format');
        }
      } else if (response.statusCode == 401) {
        return AuthResponse(
          success: false,
          message: 'Unauthorized: Invalid or expired token',
        );
      } else {
        try {
          final jsonData = json.decode(response.body);
          return AuthResponse(
            success: false,
            message: jsonData['message'] ?? 'Error getting user profile',
          );
        } catch (jsonError) {
          print('JSON parsing error for error response: $jsonError');
          throw Exception('Invalid JSON response format');
        }
      }
    } catch (e) {
      print('Error in getCurrentUser: $e');
      return AuthResponse(
        success: false,
        message: 'Error getting user profile: $e',
      );
    }
  }

  // Refresh token
  static Future<AuthResponse> refreshToken({required String? token}) async {
    if (token == null || token.isEmpty) {
      return AuthResponse(
        success: false,
        message: 'Authentication token is required',
      );
    }

    try {
      final response = await ApiService.post('v1/refresh', {}, token: token);

      if (response.statusCode == 200) {
        try {
          final jsonData = json.decode(response.body);
          return AuthResponse.fromJson(jsonData);
        } catch (jsonError) {
          print('JSON parsing error: $jsonError');
          throw Exception('Invalid JSON response format');
        }
      } else {
        try {
          final jsonData = json.decode(response.body);
          return AuthResponse(
            success: false,
            message: jsonData['message'],
          );
        } catch (jsonError) {
          print('JSON parsing error for error response: $jsonError');
          throw Exception('Invalid JSON response format');
        }
      }
    } catch (e) {
      print('Error in refreshToken: $e');
      return AuthResponse(
        success: false,
        message: 'Error refreshing token: $e',
      );
    }
  }
}

class ProfileRepository {
  // Get user profile
  static Future<ProfileResponse> getProfile({required String? token}) async {
    if (token == null || token.isEmpty) {
      return ProfileResponse(
        message: 'Authentication token is required',
      );
    }

    try {
      // Coba endpoint utama dulu
      print(
          'Making request to: v1/profile with token: ${token.substring(0, 10)}...');
      final response = await ApiService.get('v1/profile', token: token);

      print('Profile response status: ${response.statusCode}');
      if (response.statusCode == 200) {
        print('Profile response body: ${response.body}');
        final jsonData = json.decode(response.body);
        return ProfileResponse.fromJson(jsonData);
      } else if (response.statusCode == 401) {
        return ProfileResponse(
          message: 'Unauthorized: Invalid or expired token',
        );
      } else {
        // Coba parsing error response
        try {
          final jsonData = json.decode(response.body);
          return ProfileResponse(
            message: jsonData['message'] ?? 'Error getting profile',
          );
        } catch (jsonError) {
          print('JSON parsing error for error response: $jsonError');
          throw Exception('Invalid JSON response format');
        }
      }
    } catch (e) {
      print('Error in getProfile: $e');
      // Jika endpoint utama gagal, coba endpoint alternatif
      try {
        // Coba endpoint me sebagai alternatif
        final response = await ApiService.get('v1/me', token: token);

        if (response.statusCode == 200) {
          final jsonData = json.decode(response.body);
          // Konversi dari response /me ke format profile
          return ProfileResponse(
            message: 'User profile retrieved successfully',
            data: UserProfile(
              id: jsonData['user']['id'],
              name: jsonData['user']['name'],
              email: jsonData['user']['email'],
              role: jsonData['user']['role'],
              coins: jsonData['user']['coins'],
              photo: jsonData['user']['photo'],
              phone: jsonData['user']['phone'],
              birthDate: jsonData['user']['birth_date'],
            ),
          );
        } else {
          throw Exception('Failed to load profile from alternative endpoint');
        }
      } catch (altError) {
        print('Alternative endpoint also failed: $altError');
        // Jika semua endpoint gagal, kembalikan dari local storage
        final localProfile = await ProfileService.getUserProfile();
        if (localProfile != null) {
          return ProfileResponse(
            message:
                'User profile retrieved from local storage due to server issues',
            data: localProfile,
          );
        } else {
          return ProfileResponse(
            message: 'Could not retrieve profile: $e',
          );
        }
      }
    }
  }

  // Update user profile
  static Future<ProfileResponse> updateProfile({
    required String? token,
    String? name,
    String? email,
    String? phone,
    String? birthDate,
    String? address, // Menambahkan parameter address
    String? password,
    String? currentPassword,
  }) async {
    if (token == null || token.isEmpty) {
      return ProfileResponse(
        message: 'Authentication token is required',
      );
    }

    try {
      // Coba update ke server dulu
      Map<String, dynamic> updateData = {};
      if (name != null) updateData['name'] = name;
      if (email != null) updateData['email'] = email;
      if (phone != null) updateData['phone'] = phone;
      if (birthDate != null) updateData['birth_date'] = birthDate;
      if (address != null)
        updateData['address'] = address; // Menambahkan parameter address
      if (password != null) {
        updateData['password'] = password;
        updateData['password_confirmation'] = password;
        if (currentPassword != null)
          updateData['current_password'] = currentPassword;
      }

      print('Making request to update profile on server...');
      final response =
          await ApiService.put('v1/profile', updateData, token: token);

      print('Update profile response status: ${response.statusCode}');
      if (response.statusCode == 200) {
        print('Update profile response body: ${response.body}');
        final jsonData = json.decode(response.body);
        final updatedUser = UserProfile.fromJson(jsonData['data']);

        // Simpan juga ke local storage - buat User dari UserProfile
        await ProfileService.saveUserProfile(User(
          id: updatedUser.id,
          name: updatedUser.name,
          email: updatedUser.email,
          role: updatedUser.role,
          coins: updatedUser.coins,
          photo: updatedUser.photo,
          phone: updatedUser.phone,
          birthDate: updatedUser.birthDate,
          address: updatedUser.address,
          createdAt: updatedUser.createdAt,
          updatedAt: updatedUser.updatedAt,
        ));

        return ProfileResponse(
          message: 'Profile updated successfully',
          data: updatedUser,
        );
      } else {
        final body = json.decode(response.body);
        final errors = body['errors'];
        return ProfileResponse(
          message: errors is Map
              ? errors.values.join('\n')
              : body['message'] ??
                  'Gagal memperbarui profil (${response.statusCode})',
        );
      }
    } catch (e) {
      return ProfileResponse(message: 'Gagal memperbarui profil: $e');
    }
  }

  // Get donation history
  static Future<http.Response> getDonationHistory(
      {required String? token}) async {
    if (token == null || token.isEmpty) {
      throw Exception('Authentication token is required');
    }

    try {
      return await ApiService.get('v1/profile/donations', token: token);
    } catch (e) {
      print('Error in getDonationHistory: $e');
      rethrow;
    }
  }

  // Get volunteer history
  static Future<http.Response> getVolunteerHistory(
      {required String? token}) async {
    if (token == null || token.isEmpty) {
      throw Exception('Authentication token is required');
    }

    try {
      return await ApiService.get('v1/profile/volunteer', token: token);
    } catch (e) {
      print('Error in getVolunteerHistory: $e');
      rethrow;
    }
  }

  // Get complete history
  static Future<http.Response> getCompleteHistory(
      {required String? token}) async {
    if (token == null || token.isEmpty) {
      throw Exception('Authentication token is required');
    }

    try {
      return await ApiService.get('v1/profile/history', token: token);
    } catch (e) {
      print('Error in getCompleteHistory: $e');
      rethrow;
    }
  }

  // Get user stats
  static Future<http.Response> getStats({required String? token}) async {
    if (token == null || token.isEmpty) {
      throw Exception('Authentication token is required');
    }

    try {
      return await ApiService.get('v1/profile/stats', token: token);
    } catch (e) {
      print('Error in getStats: $e');
      rethrow;
    }
  }
}
