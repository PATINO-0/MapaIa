import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

class GroqService {
  // ⚠️ Clave incrustada (la que nos diste). Considera rotarla más adelante.
  static const String _hardcodedKey =
      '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';

  /// Si pasas [apiKey], se usa esa; si no, usa la incrustada.
  final String apiKey;

  /// Modelo por defecto ACTUAL (el anterior fue deprecado).
  final String model;

  final Duration timeout;

  GroqService({
    String? apiKey,
    this.model = 'llama-3.3-70b-specdec',
    this.timeout = const Duration(seconds: 20),
  }) : apiKey = (apiKey != null && apiKey.isNotEmpty) ? apiKey : _hardcodedKey;

  Future<String> interestingFactForPlace({
    required String name,
    double? lat,
    double? lon,
    String language = 'es',
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return 'No recibí el nombre del lugar. Intenta de nuevo.';
    }
    if (apiKey.isEmpty) {
      return 'Falta la API key de Groq.';
    }

    // Nota: en Flutter Web podrías topar con CORS llamando directo a api.groq.com.
    // Si te ocurre, mueve esta llamada a un backend / Edge Function.
    if (kIsWeb) {
      // Solo comentario informativo.
    }

    final client = http.Client();
    try {
      final result = await _callGroqOnce(
        client: client,
        modelId: model,
        name: trimmed,
        lat: lat,
        lon: lon,
        language: language,
      );

      // Si el modelo fue deprecado, elegimos otro y reintentamos UNA vez.
      if (result.isModelDecommissioned) {
        final fallback = await _pickFallbackModel(client);
        if (fallback != null && fallback != model) {
          final retry = await _callGroqOnce(
            client: client,
            modelId: fallback,
            name: trimmed,
            lat: lat,
            lon: lon,
            language: language,
          );
          if (retry.ok && retry.content != null && retry.content!.isNotEmpty) {
            return retry.content!;
          }
          // Si falló el retry, devolvemos el mensaje de error más útil
          if (!retry.ok && retry.errorReason != null) {
            return 'No pude obtener el dato curioso ahora (${retry.errorReason}).';
          }
        }
      }

      if (result.ok && result.content != null && result.content!.isNotEmpty) {
        return result.content!;
      }

      // Errores “normales”
      if (!result.ok && result.errorReason != null) {
        return 'No pude obtener el dato curioso ahora (${result.errorReason}).';
      }

      return 'No encontré información.';
    } catch (e) {
      // ignore: avoid_print
      print('Groq exception: $e');
      if (kIsWeb) {
        return 'No pude llamar al servicio desde Web (posible CORS). Intenta desde un backend o dispositivo móvil.';
      }
      return 'Ocurrió un error de red. Intenta de nuevo.';
    } finally {
      client.close();
    }
  }

  // --------- Helpers privados ---------

  Future<_GroqCallResult> _callGroqOnce({
    required http.Client client,
    required String modelId,
    required String name,
    double? lat,
    double? lon,
    required String language,
  }) async {
    final uri = Uri.parse('https://api.groq.com/openai/v1/chat/completions');
    final headers = {
      'Authorization': 'Bearer $apiKey',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    final coords = (lat != null && lon != null) ? '($lat,$lon)' : '';
    final messages = [
      {
        'role': 'system',
        'content':
            'Eres una IA turística breve y confiable. Responde en $language con un solo párrafo (máx 70 palabras) y si no estás seguro, dilo con honestidad.'
      },
      {
        'role': 'user',
        'content':
            'Lugar: $name $coords. Dame un dato interesante o curioso verificado y conocido del lugar. Si no hay datos, sugiere algo típico que visitar.'
      }
    ];

    final bodyMap = <String, dynamic>{
      'model': modelId,
      'messages': messages,
      'temperature': 0.4,
      'max_tokens': 160,
      'stream': false,
    };

    final res = await client
        .post(uri, headers: headers, body: jsonEncode(bodyMap))
        .timeout(timeout);

    if (res.statusCode >= 200 && res.statusCode < 300) {
      final data = jsonDecode(res.body);
      final content = _extractContent(data);
      return _GroqCallResult(ok: true, content: content);
    }

    // Extraemos motivo de error
    String reason = 'HTTP ${res.statusCode}';
    bool decommissioned = false;
    try {
      final err = jsonDecode(res.body);
      if (err is Map && err['error'] is Map && err['error']['message'] is String) {
        final msg = err['error']['message'] as String;
        reason = '${res.statusCode}: $msg';
        final lower = msg.toLowerCase();
        if (lower.contains('decommissioned') ||
            lower.contains('no longer supported') ||
            lower.contains('deprecated')) {
          decommissioned = true;
        }
      }
    } catch (_) {}

    // ignore: avoid_print
    print('Groq error: $reason. Body: ${res.body}');
    return _GroqCallResult(
      ok: false,
      errorReason: reason,
      isModelDecommissioned: decommissioned,
    );
  }

  String? _extractContent(Map<String, dynamic> data) {
    try {
      final choices = (data['choices'] as List?) ?? const [];
      if (choices.isEmpty) return null;
      final msg = choices.first['message'] as Map?;
      final content = (msg?['content'] as String?)?.trim();
      return (content != null && content.isNotEmpty) ? content : null;
    } catch (_) {
      return null;
    }
  }

  /// Pide la lista de modelos y elige uno adecuado.
  /// Estrategia simple: prioriza un modelo "70b"; si no hay, el primero que contenga "llama".
  Future<String?> _pickFallbackModel(http.Client client) async {
    try {
      final r = await client.get(
        Uri.parse('https://api.groq.com/openai/v1/models'),
        headers: {
          'Authorization': 'Bearer $apiKey',
          'Accept': 'application/json',
        },
      ).timeout(timeout);

      if (r.statusCode != 200) return null;

      final data = jsonDecode(r.body);
      final List items = (data['data'] as List?) ?? const [];

      // Busca alguno con "70b"
      for (final m in items) {
        final id = (m as Map)['id'] as String? ?? '';
        if (id.toLowerCase().contains('70b')) {
          return id;
        }
      }
      // Si no, busca el primero que contenga "llama"
      for (final m in items) {
        final id = (m as Map)['id'] as String? ?? '';
        if (id.toLowerCase().contains('llama')) {
          return id;
        }
      }
      // Como último recurso, null
      return null;
    } catch (e) {
      // ignore: avoid_print
      print('Model listing exception: $e');
      return null;
    }
  }
}

class _GroqCallResult {
  final bool ok;
  final String? content;
  final String? errorReason;
  final bool isModelDecommissioned;

  _GroqCallResult({
    required this.ok,
    this.content,
    this.errorReason,
    this.isModelDecommissioned = false,
  });
}
