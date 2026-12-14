import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:proyecto_app_delivery_gessof/src/models/response_api.dart';

/// Keeps the HTTP status even when a proxy returns HTML or an empty body.
ResponseApi apiResponse(http.Response response) {
  Map<String, dynamic> body = {};
  var valid = response.body.trim().isEmpty;
  try {
    final decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic>) {
      body = decoded;
      valid = true;
    }
  } on FormatException {
    // Status-based alerts still work without a JSON error envelope.
  }
  final success = response.statusCode >= 200 && response.statusCode < 300;
  return ResponseApi(
    success: success && valid && body['success'] != false,
    statusCode: response.statusCode,
    message: body['message']?.toString(),
    error:
        (body['code'] ?? body['error'] ?? (!valid ? 'INVALID_RESPONSE' : null))
            ?.toString(),
    data: body['data'],
    remainingAttempts: (body['remainingAttempts'] as num?)?.toInt(),
    codeRenewed: body['codeRenewed'] as bool?,
    existingTicketId: int.tryParse('${body['existingTicketId']}'),
  );
}

class ApiFailure implements Exception {
  const ApiFailure(this.response);
  final ResponseApi response;

  // Do not expose server details, tokens, URLs or submitted data in UI/logs.
  @override
  String toString() => 'No se pudo completar la solicitud.';
}
