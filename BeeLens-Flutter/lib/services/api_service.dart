import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'token_storage.dart';

class ApiService {
  static const String baseUrl = 'https://tealens.trbogen.com';

  // static const String baseUrl = 'http://10.0.2.2:8000';
  static const Duration _timeout = Duration(seconds: 30);

  final TokenStorage _tokenStorage = TokenStorage();

  void debugPrint(String message) {
    if (kDebugMode) {
      print(message);
    }
  }

  final Map<String, Uint8List> _annotatedImageCache = {};
  final Map<String, String> _annotatedMimeCache = {};

  // AUTH
  Future<void> register(
      {required String email, required String password}) async {
    final uri = Uri.parse('$baseUrl/auth/register');
    final res = await http
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'email': email, 'password': password}),
        )
        .timeout(_timeout);

    if (res.statusCode != 200) {
      throw Exception('Register failed: ${res.statusCode} - ${res.body}');
    }
  }

  Future<void> login({required String email, required String password}) async {
    final uri = Uri.parse('$baseUrl/auth/login');
    final res = await http
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'email': email, 'password': password}),
        )
        .timeout(_timeout);

    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final token = data['access_token'] as String?;
      if (token == null || token.isEmpty) {
        throw Exception('Login failed: token missing');
      }
      await _tokenStorage.saveToken(token);
      return;
    }

    throw Exception('Login failed: ${res.statusCode} - ${res.body}');
  }

  Future<void> logout() => _tokenStorage.clearToken();

  Future<bool> isLoggedIn() async {
    final t = await _tokenStorage.getToken();
    return t != null && t.isNotEmpty;
  }

  Future<bool> testConnection() async {
    try {
      debugPrint('🔍 Testing connection to: $baseUrl');

      final response = await http.get(
        Uri.parse('$baseUrl/'),
        headers: {'Content-Type': 'application/json'},
      ).timeout(_timeout);

      debugPrint('✅ Connection test status: ${response.statusCode}');
      debugPrint('📦 Response body: ${response.body}');
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('❌ Connection error: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>> uploadImageForPrediction(File imageFile) async {
    try {
      final token = await _tokenStorage.getToken();
      if (token == null || token.isEmpty) {
        throw Exception('Not logged in. Please login first.');
      }

      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/predict?format=json'),
      );

      request.headers['Authorization'] = 'Bearer $token';

      request.files.add(
        await http.MultipartFile.fromPath('file', imageFile.path),
      );

      final streamedResponse = await request.send().timeout(_timeout);
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(response.body);

        final String? jobId = data['job_id'] as String?;
        final Map<String, dynamic>? annotated =
            data['annotated_image'] as Map<String, dynamic>?;
        if (jobId != null && annotated != null) {
          final String mime = (annotated['mime'] as String?) ?? 'image/jpeg';
          final String? b64 = annotated['base64'] as String?;
          if (b64 != null && b64.isNotEmpty) {
            try {
              final Uint8List bytes = base64.decode(b64);
              _annotatedImageCache[jobId] = bytes;
              _annotatedMimeCache[jobId] = mime;
            } catch (_) {}
          }
        }

        return data;
      } else if (response.statusCode == 401) {
        throw Exception(
            'Unauthorized (token invalid/expired). Please login again.');
      } else {
        throw Exception(
            'Upload failed: ${response.statusCode} - ${response.body}');
      }
    } catch (e) {
      debugPrint('❌ Upload error: $e');
      rethrow;
    }
  }

  Future<http.Response> getResult(String jobId) async {
    try {
      if (_annotatedImageCache.containsKey(jobId)) {
        final bytes = _annotatedImageCache[jobId]!;
        final mime = _annotatedMimeCache[jobId] ?? 'image/jpeg';
        return http.Response.bytes(
          bytes,
          200,
          headers: {'content-type': mime},
        );
      }
      throw Exception(
          'Result not available (no cache). Please re-upload the image.');
    } catch (e) {
      debugPrint('❌ Get result error: $e');
      rethrow;
    }
  }

  Future<File?> downloadResultImage(String jobId, String savePath) async {
    final response = await getResult(jobId);

    if (response.statusCode == 200) {
      final contentType = response.headers['content-type'] ?? '';
      if (contentType.contains('image')) {
        final file = File(savePath);
        await file.writeAsBytes(response.bodyBytes);
        return file;
      }
      return null;
    } else if (response.statusCode == 404) {
      throw Exception('Result not found');
    } else {
      throw Exception('Failed to get result: ${response.statusCode}');
    }
  }
}
