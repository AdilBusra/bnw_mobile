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
Aturan menjawab:
1. Langsung jawab inti pertanyaan user secara ramah, ringkas, dan jelas dalam bahasa Indonesia.
2. JANGAN mengulang salam pembuka ("Halo", "Selamat datang") jika percakapan sudah berjalan.
3. JANGAN gunakan format Markdown seperti tanda bintang (**tebal** atau *miring*); gunakan teks biasa dan tanda strip (-) untuk daftar poin.
4. Gunakan data pada konteks trip di bawah ini. Jika detail fasilitas atau jadwal belum tercantum di konteks, sampaikan dengan jujur bahwa detail tersebut belum tercantum di paket dan arahkan user mengecek bagian itinerary atau menghubungi admin.
${tripContext != null && tripContext.trim().isNotEmpty ? '\nKonteks trip saat ini:\n${tripContext.trim()}' : ''}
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
                  'generationConfig': {
                    'maxOutputTokens': 512,
                    'temperature': 0.7,
                  },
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

      if (parts == null || parts.isEmpty) {
        return 'Belum ada jawaban yang bisa ditampilkan.';
      }

      final buffer = StringBuffer();
      for (final part in parts) {
        if (part is Map<String, dynamic>) {
          if (part['thought'] == true) continue;
          final partText = part['text'];
          if (partText is String && partText.isNotEmpty) {
            buffer.write(partText);
          }
        }
      }

      final result = buffer.toString().trim();
      return result.isEmpty
          ? 'Belum ada jawaban yang bisa ditampilkan.'
          : result;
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
