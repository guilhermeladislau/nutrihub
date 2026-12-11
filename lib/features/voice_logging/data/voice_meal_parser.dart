import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/config/supabase_config.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/sync/sync_remote_gateway.dart';
import 'package:nutrihub/features/voice_logging/domain/voice_meal.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Interpretacao remota da fala (Edge Function `parse-voice-meal` + Gemini).
abstract interface class RemoteVoiceMealParser {
  bool get isAvailable;

  /// [wav]: audio WAV 16 kHz mono, so em memoria.
  Future<VoiceMealDraft> parseAudio(Uint8List wav, VoiceParseContext context);

  Future<VoiceMealDraft> parseText(String text, VoiceParseContext context);
}

/// Sem Supabase configurado: so o parser local de texto funciona.
final class NoRemoteVoiceMealParser implements RemoteVoiceMealParser {
  const NoRemoteVoiceMealParser();

  @override
  bool get isAvailable => false;

  static const _unavailable = AppException(
    'A interpretação por voz precisa da conexão com o servidor do NutriHub.',
    code: 'voice_unavailable',
  );

  @override
  Future<VoiceMealDraft> parseAudio(Uint8List wav, VoiceParseContext context) {
    throw _unavailable;
  }

  @override
  Future<VoiceMealDraft> parseText(String text, VoiceParseContext context) {
    throw _unavailable;
  }
}

final class SupabaseVoiceMealParser implements RemoteVoiceMealParser {
  SupabaseVoiceMealParser({this._client, this._timeout = _defaultTimeout});

  static const functionName = 'parse-voice-meal';
  static const _defaultTimeout = Duration(seconds: 15);

  final SupabaseClient? _client;
  final Duration _timeout;

  SupabaseClient get _resolved => _client ?? Supabase.instance.client;

  @override
  bool get isAvailable => true;

  @override
  Future<VoiceMealDraft> parseAudio(Uint8List wav, VoiceParseContext context) {
    return _invoke({
      ...context.toJson(),
      'audio_base64': base64Encode(wav),
      'audio_mime': 'audio/wav',
    });
  }

  @override
  Future<VoiceMealDraft> parseText(String text, VoiceParseContext context) {
    return _invoke({...context.toJson(), 'text': text});
  }

  Future<VoiceMealDraft> _invoke(Map<String, Object?> body) async {
    final FunctionResponse response;
    try {
      response = await _resolved.functions
          .invoke(functionName, body: body)
          .timeout(_timeout);
    } on TimeoutException {
      throw const AppException(
        'O servidor demorou para responder. Tente de novo ou digite a refeição.',
        code: 'voice_timeout',
      );
    } on FunctionException catch (error) {
      throw mapFunctionError(error.status, error.details);
    } on Object {
      throw const AppException(
        'Sem conexão com o servidor agora. Digite a refeição para registrar offline.',
        code: 'voice_unreachable',
      );
    }
    return draftFromResponse(response.data);
  }

  /// Corpo da resposta da Edge Function -> rascunho.
  static VoiceMealDraft draftFromResponse(Object? data) {
    final decoded = data is String ? jsonDecode(data) : data;
    final meal = decoded is Map ? decoded['meal'] : null;
    if (meal is! Map) {
      throw const AppException(
        'Não entendi a refeição. Tente falar de novo, item por item.',
        code: 'voice_invalid_response',
      );
    }
    return VoiceMealDraft.fromJson(
      meal.cast<String, Object?>(),
      source: VoiceDraftSource.gemini,
    );
  }

  static AppException mapFunctionError(int status, Object? details) {
    final code = details is Map ? details['error'] as String? : null;
    return switch ((status, code)) {
      (403, _) => const AppException(
        'Para usar a voz, autorize o processamento efêmero por IA na Privacidade.',
        code: 'voice_consent_required',
      ),
      (401, _) => const AppException(
        'Entre na sua conta online para usar a voz.',
        code: 'voice_unauthorized',
      ),
      (413, _) => const AppException(
        'A gravação ficou longa demais. Fale até uns 30 segundos por vez.',
        code: 'voice_too_long',
      ),
      (503, _) => const AppException(
        'A voz ainda não foi configurada no servidor.',
        code: 'voice_unavailable',
      ),
      (504, _) => const AppException(
        'A IA demorou para responder. Tente de novo ou digite a refeição.',
        code: 'voice_timeout',
      ),
      _ => const AppException(
        'Não consegui interpretar agora. Tente de novo ou digite a refeição.',
        code: 'voice_error',
      ),
    };
  }
}

final remoteVoiceMealParserProvider = Provider<RemoteVoiceMealParser>((ref) {
  final SupabaseConfig config = ref.watch(supabaseConfigProvider);
  return config.isConfigured
      ? SupabaseVoiceMealParser()
      : const NoRemoteVoiceMealParser();
});
