import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../settings.dart';

class ApiException implements Exception {
  final String message;
  ApiException(this.message);

  @override
  String toString() => message;
}

class ApiService {
  /// Uploads image bytes and returns the transcribed text.
  /// Works on Android and on the web (no dart:io dependency).
  static Future<String> extractText({
    required Uint8List bytes,
    required String filename,
  }) async {
    final base = await ApiConfig.get();
    final uri = Uri.parse('$base/extract');

    final request = http.MultipartRequest('POST', uri);
    request.files.add(
      http.MultipartFile.fromBytes(
        'file',
        bytes,
        filename: filename,
        contentType: _mediaTypeFor(filename),
      ),
    );

    http.StreamedResponse streamed;
    try {
      streamed = await request.send().timeout(const Duration(seconds: 60));
    } catch (_) {
      throw ApiException(
        'Cannot reach the server at $base.\n'
        'Make sure the backend is running and the URL is correct.',
      );
    }

    final response = await http.Response.fromStream(streamed);

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final text = (data['text'] as String?) ?? '';
      if (text.trim().isEmpty) {
        throw ApiException('The server returned an empty result.');
      }
      return text;
    }

    throw ApiException(_errorDetail(response));
  }

  static MediaType _mediaTypeFor(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.png')) return MediaType('image', 'png');
    if (lower.endsWith('.webp')) return MediaType('image', 'webp');
    return MediaType('image', 'jpeg');
  }

  static String _errorDetail(http.Response response) {
    try {
      final data = jsonDecode(response.body);
      if (data is Map && data['detail'] != null) {
        return data['detail'].toString();
      }
    } catch (_) {
      // fall through to raw body
    }
    final body = response.body.trim();
    return body.isEmpty ? 'Request failed (${response.statusCode}).' : body;
  }
}
