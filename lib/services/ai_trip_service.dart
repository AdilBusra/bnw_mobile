import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class AiTripService {
  AiTripService({http.Client? client, String? apiKey, String? model})
    : _client = client ?? http.Client(),
      _apiKey = apiKey ?? const String.fromEnvironment('GEMINI_API_KEY'),
      _model = model ?? _defaultModel;

  static const String _defaultModel = 'gemini-3.5-flash-lite';
  static const List<String> _fallbackModels = [
    'gemini-2.5-flash',
    'gemini-2.5-flash-lite',
  ];

  final http.Client _client;
  final String _apiKey;
  final String _model;

  void dispose() => _client.close();

  /// [history] opsional berisi list map: {'role': 'user' | 'model', 'text': '...'}
  Future<String> generateReply({
    required String prompt,
    String? tripContext,
    List<Map<String, String>> history = const [],
  }) async {
    final cleanPrompt = prompt.trim();
    if (cleanPrompt.isEmpty) {
      return 'Silakan ketik pertanyaan seputar trip, jadwal, atau persiapan perjalanan.';
    }

    if (_apiKey.trim().isEmpty) {
      return 'API key Gemini belum diatur. Jalankan aplikasi dengan --dart-define=GEMINI_API_KEY=api_key_kamu untuk mengaktifkan balasan AI.';
    }

    final systemInstruction =
        '''
Kamu adalah asisten perjalanan wisata untuk aplikasi BNW Mobile.
Jawablah dengan ramah, ringkas, dan jelas dalam bahasa Indonesia.
Fokus bantu user soal rekomendasi itinerary, persiapan barang bawaan, estimasi perjalanan, dan info paket trip.
${tripContext != null && tripContext.trim().isNotEmpty ? 'Konteks trip saat ini:\n${tripContext.trim()}' : ''}
''';

    final contents = <Map<String, Object>>[
      for (final msg in history.take(10))
        if ((msg['text'] ?? '').trim().isNotEmpty)
          {
            'role': msg['role'] == 'model' ? 'model' : 'user',
            'parts': [
              {'text': msg['text']!.trim()},
            ],
          },
      {
        'role': 'user',
        'parts': [
          {'text': cleanPrompt},
        ],
      },
    ];

    final modelsToTry = <String>[
      _model,
      for (final fallback in _fallbackModels)
        if (fallback != _model) fallback,
    ];

    http.Response? lastResponse;

    for (final currentModel in modelsToTry) {
      final uri = Uri.https(
        'generativelanguage.googleapis.com',
        '/v1beta/models/$currentModel:generateContent',
        {'key': _apiKey},
      );

      for (int attempt = 0; attempt < 2; attempt++) {
        try {
          final response = await _client
              .post(
                uri,
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode({
                  'system_instruction': {
                    'parts': [
                      {'text': systemInstruction},
                    ],
                  },
                  'contents': contents,
                }),
              )
              .timeout(const Duration(seconds: 20));

          if (response.statusCode == 200) {
            return _extractReplyText(response.body);
          }

          lastResponse = response;
          debugPrint(
            'Gemini [$currentModel] HTTP ${response.statusCode}: ${response.body}',
          );

          // Jika server padat (503) atau rate-limit (429), tunggu sebentar lalu retry
          if (response.statusCode == 503 || response.statusCode == 429) {
            await Future<void>.delayed(
              Duration(milliseconds: 800 * (attempt + 1)),
            );
            continue;
          }

          // Untuk error selain 503/429 (misal 400/403), hentikan retry model ini
          break;
        } on TimeoutException {
          return 'Koneksi ke asisten AI terlalu lama (timeout). Coba kirim ulang sebentar lagi.';
        } on SocketException {
          return 'Tidak ada koneksi internet. Periksa jaringan kamu lalu coba lagi.';
        } on http.ClientException {
          return 'Koneksi ke Gemini API terganggu. Pastikan internet aktif lalu coba lagi.';
        }
      }
    }

    if (lastResponse != null) {
      if (lastResponse.statusCode == 503 || lastResponse.statusCode == 429) {
        return 'Asisten AI sedang menerima banyak permintaan. Tunggu beberapa detik lalu coba kirim ulang ya.';
      }
      final detail = _readApiError(lastResponse.body);
      return detail == null
          ? 'Permintaan ke Gemini gagal (HTTP ${lastResponse.statusCode}).'
          : 'Permintaan ke Gemini gagal (HTTP ${lastResponse.statusCode}): $detail';
    }

    return 'Asisten AI sedang tidak tersedia. Silakan coba beberapa saat lagi.';
  }

  String _extractReplyText(String responseBody) {
    try {
      final data = jsonDecode(responseBody) as Map<String, dynamic>;
      final candidates = data['candidates'] as List<dynamic>?;
      final firstContent =
          candidates?.firstOrNull?['content'] as Map<String, dynamic>?;
      final parts = firstContent?['parts'] as List<dynamic>?;
      final text = parts?.firstOrNull?['text'] as String?;

      if (text == null || text.trim().isEmpty) {
        return 'Belum ada jawaban yang bisa ditampilkan.';
      }
      return text.trim();
    } on FormatException {
      return 'Format respons dari server AI tidak valid.';
    }
  }

  String? _readApiError(String body) {
    try {
      final data = jsonDecode(body);
      if (data is! Map<String, dynamic>) return null;
      final error = data['error'];
      if (error is! Map<String, dynamic>) return null;
      final message = error['message'];
      return message is String && message.trim().isNotEmpty
          ? message.trim()
          : null;
    } on FormatException {
      return null;
    }
  }
}
