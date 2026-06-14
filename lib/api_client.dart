import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiClient {
  static Future apiGet({
    bool https = true,
    Map<String, dynamic> parameters = const {},
    Duration timeout = const Duration(seconds: 30),
    required String baseUrl,
    required String urlExtension,
    bool rawString = false,
    bool rawBytes = false,
  }) async {
    Uri uri;
    if (https) {
      uri = Uri.https(baseUrl, urlExtension, parameters);
    } else {
      uri = Uri.http(baseUrl, urlExtension, parameters);
    }

    http.Response response = await http.get(uri).timeout(timeout);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (rawBytes) {
        return response.bodyBytes;
      }

      if (rawString) {
        return response.body;
      }

      return json.decode(response.body);
    }

    throw ApiHttpException(urlExtension, parameters, response.statusCode, response.body);
  }
}

class ApiHttpException implements Exception {
  final String urlExtension;
  final Map<String, dynamic> urlParams;
  final int statusCode;
  String response;

  ApiHttpException(this.urlExtension, this.urlParams, this.statusCode, this.response);

  @override
  String toString() {
    return 'HttpException{urlExtension: $urlExtension, urlParams: $urlParams, statusCode: $statusCode, response: $response}';
  }
}
