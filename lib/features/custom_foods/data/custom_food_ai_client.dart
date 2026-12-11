import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/config/supabase_config.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/sync/sync_remote_gateway.dart';
import 'package:nutrihub/features/custom_foods/domain/custom_food_draft.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// IA do cadastro (Edge Function `parse-custom-food` + Gemini 2.5 Flash):
/// fala/texto livre ou foto da tabela nutricional ANVISA -> rascunho.
abstract interface class CustomFoodAiClient {
  bool get isAvailable;

  Future<CustomFoodDraft> parseText(String text);

  Future<CustomFoodDraft> parseAudio(Uint8List wav);

  /// [image]: JPEG da tabela nutricional, so em memoria (nao e guardada).
  Future<CustomFoodDraft> parseLabel(Uint8List image, {String mime});
}

final class NoCustomFoodAiClient implements CustomFoodAiClient {
  const NoCustomFoodAiClient();

  static const _unavailable = AppException(
    'A leitura por IA precisa do servidor do NutriHub, que não está '
    'configurado. Preencha os campos ou dite a frase completa.',
    code: 'custom_food_ai_unavailable',
  );

  @override
  bool get isAvailable => false;

  @override
  Future<CustomFoodDraft> parseText(String text) => throw _unavailable;

  @override
  Future<CustomFoodDraft> parseAudio(Uint8List wav) => throw _unavailable;

  @override
  Future<CustomFoodDraft> parseLabel(Uint8List image, {String mime = ''}) =>
      throw _unavailable;
}

final class SupabaseCustomFoodAiClient implements CustomFoodAiClient {
  SupabaseCustomFoodAiClient({this._client, this._timeout = _defaultTimeout});

  static const functionName = 'parse-custom-food';
  static const _defaultTimeout = Duration(seconds: 20);

  final SupabaseClient? _client;
  final Duration _timeout;

  SupabaseClient get _resolved => _client ?? Supabase.instance.client;

  @override
  bool get isAvailable => true;

  @override
  Future<CustomFoodDraft> parseText(String text) =>
      _invoke({'mode': 'text', 'text': text});

  @override
  Future<CustomFoodDraft> parseAudio(Uint8List wav) => _invoke({
    'mode': 'audio',
    'audio_base64': base64Encode(wav),
    'audio_mime': 'audio/wav',
  });

  @override
  Future<CustomFoodDraft> parseLabel(
    Uint8List image, {
    String mime = 'image/jpeg',
  }) => _invoke({
    'mode': 'label',
    'image_base64': base64Encode(image),
    'image_mime': mime,
  });

  Future<CustomFoodDraft> _invoke(Map<String, Object?> body) async {
    final FunctionResponse response;
    try {
      response = await _resolved.functions
          .invoke(functionName, body: body)
          .timeout(_timeout);
    } on TimeoutException {
      throw const AppException(
        'A IA demorou para responder. Tente de novo ou preencha à mão.',
        code: 'custom_food_ai_timeout',
      );
    } on FunctionException catch (error) {
      throw mapFunctionError(error.status);
    } on Object {
      throw const AppException(
        'Sem conexão com o servidor agora. Preencha os campos à mão.',
        code: 'custom_food_ai_unreachable',
      );
    }
    return draftFromResponse(response.data);
  }

  static CustomFoodDraft draftFromResponse(Object? data) {
    final decoded = data is String ? jsonDecode(data) : data;
    final food = decoded is Map ? decoded['food'] : null;
    if (food is! Map) {
      throw const AppException(
        'Não consegui ler os valores. Tente outra foto ou preencha à mão.',
        code: 'custom_food_ai_invalid',
      );
    }
    return CustomFoodDraft.fromJson(Map<String, dynamic>.from(food));
  }

  static AppException mapFunctionError(int status) {
    return switch (status) {
      403 => const AppException(
        'Para ler rótulos e falas com IA, autorize o processamento efêmero.',
        code: 'custom_food_ai_consent',
      ),
      401 => const AppException(
        'Entre na sua conta online para usar a leitura por IA.',
        code: 'custom_food_ai_unauthorized',
      ),
      413 => const AppException(
        'A foto ficou grande demais. Aproxime da tabela e tente de novo.',
        code: 'custom_food_ai_too_large',
      ),
      422 => const AppException(
        'Não encontrei uma tabela nutricional na foto. Enquadre só a tabela.',
        code: 'custom_food_ai_no_label',
      ),
      503 => const AppException(
        'A leitura por IA ainda não foi configurada no servidor.',
        code: 'custom_food_ai_unavailable',
      ),
      _ => const AppException(
        'Não consegui ler agora. Tente de novo ou preencha à mão.',
        code: 'custom_food_ai_error',
      ),
    };
  }
}

final customFoodAiClientProvider = Provider<CustomFoodAiClient>((ref) {
  final SupabaseConfig config = ref.watch(supabaseConfigProvider);
  return config.isConfigured
      ? SupabaseCustomFoodAiClient()
      : const NoCustomFoodAiClient();
});
