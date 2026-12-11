import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/core/sync/sync_engine.dart';
import 'package:nutrihub/core/sync/sync_remote_gateway.dart';
import 'package:nutrihub/features/auth_privacy/presentation/controllers/auth_privacy_controller.dart';
import 'package:nutrihub/features/body_tracking/data/photo_source.dart';
import 'package:nutrihub/features/custom_foods/data/custom_food_ai_client.dart';
import 'package:nutrihub/features/custom_foods/data/custom_food_repository.dart';
import 'package:nutrihub/features/custom_foods/domain/custom_food_draft.dart';
import 'package:nutrihub/features/custom_foods/domain/custom_food_text_parser.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/profile_goals/presentation/controllers/profile_goals_controller.dart';

/// Alimentos personalizados da pessoa logada, em ordem alfabetica.
final customFoodsProvider = StreamProvider<List<Food>>((ref) {
  final userId = ref.watch(sessionUserIdProvider);
  if (userId == null) {
    return Stream.value(const []);
  }
  return ref.watch(customFoodRepositoryProvider).watchForUser(userId);
});

/// Foto da tabela nutricional: mais resolucao que a foto de progresso para
/// os numeros pequenos continuarem legiveis.
final labelPhotoSourceProvider = Provider<PhotoSource>((ref) {
  return ImagePickerPhotoSource(
    picker: ImagePicker(),
    maxSide: 1600,
    quality: 85,
  );
});

/// Resultado do preenchimento: rascunho e de onde veio.
typedef AiFill = ({CustomFoodDraft draft, bool fromAi});

final class CustomFoodActions {
  CustomFoodActions(this._ref);

  final Ref _ref;
  static const _parser = CustomFoodTextParser();

  String get _userId {
    final userId = _ref.read(sessionUserIdProvider);
    if (userId == null) {
      throw const AppException(
        'Entre na sua conta para cadastrar alimentos.',
        code: 'session_required',
      );
    }
    return userId;
  }

  CustomFoodAiClient get _ai => _ref.read(customFoodAiClientProvider);

  bool get aiAvailable => _ai.isAvailable;

  bool get _online => _ref.read(connectivityControllerProvider).isOnline;

  bool get hasAiConsent =>
      _ref
          .read(authPrivacyControllerProvider)
          .value
          ?.consent
          ?.aiEphemeralProcessingConsent ??
      false;

  /// Motivo para nao chamar a IA agora (ou `null` se pode).
  AppException? aiBlocker() {
    if (!aiAvailable) {
      return const AppException(
        'A leitura por IA precisa do servidor do NutriHub, que não está '
        'configurado. Digite a frase completa ou preencha os campos.',
        code: 'custom_food_ai_unavailable',
      );
    }
    if (!_online) {
      return const AppException(
        'Sem internet agora. Digite a frase completa ou preencha os campos.',
        code: 'custom_food_ai_offline',
      );
    }
    if (!hasAiConsent) {
      return const AppException(
        'Rótulos e falas são lidos por IA de forma efêmera (nada é guardado). '
        'Autorize para usar.',
        code: 'custom_food_ai_consent',
      );
    }
    return null;
  }

  Future<bool> grantAiConsent() {
    return _ref
        .read(authPrivacyControllerProvider.notifier)
        .grantConsent(
          healthDataConsent: true,
          clinicalDisclaimerAck: true,
          aiEphemeralProcessingConsent: true,
        );
  }

  /// Frase digitada/ditada pelo teclado: o parser local resolve a forma
  /// "nome, porcao, valores" offline; o resto vai para a IA quando der.
  Future<AiFill> fromPhrase(String phrase) async {
    final local = _parser.parse(phrase);
    if (local.validate().isEmpty || aiBlocker() != null) {
      if (local.kcal == null && local.servingGrams == null) {
        throw aiBlocker() ??
            const AppException(
              'Não entendi. Diga nome, porção, calorias e macros '
              '(ex.: "pão de mel, 40 gramas, 150 calorias...").',
              code: 'custom_food_phrase_unclear',
            );
      }
      return (draft: local, fromAi: false);
    }
    await _syncConsentFirst();
    final remote = await _ai.parseText(phrase);
    return (draft: local.mergeFrom(remote), fromAi: true);
  }

  Future<AiFill> fromAudio(Uint8List wav) async {
    final blocked = aiBlocker();
    if (blocked != null) {
      throw blocked;
    }
    await _syncConsentFirst();
    return (draft: await _ai.parseAudio(wav), fromAi: true);
  }

  Future<AiFill> fromLabel(Uint8List image) async {
    final blocked = aiBlocker();
    if (blocked != null) {
      throw blocked;
    }
    await _syncConsentFirst();
    return (draft: await _ai.parseLabel(image), fromAi: true);
  }

  Future<Food> save(CustomFoodDraft draft, {String? foodId}) async {
    final repo = _ref.read(customFoodRepositoryProvider);
    final food = foodId == null
        ? await repo.create(_userId, draft)
        : await repo.update(_userId, foodId, draft);
    _flush();
    return food;
  }

  Future<void> delete(String foodId) async {
    await _ref.read(customFoodRepositoryProvider).delete(_userId, foodId);
    _flush();
  }

  void _flush() {
    if (!_ref.read(syncRemoteGatewayProvider).isRemoteConfigured) {
      return;
    }
    unawaited(
      _ref
          .read(syncEngineProvider.notifier)
          .flushPendingOutbox(userId: _userId)
          .then((_) {}, onError: (Object _) {}),
    );
  }

  /// A Edge Function confere o consentimento no servidor: envia a fila antes.
  Future<void> _syncConsentFirst() async {
    if (!_ref.read(syncRemoteGatewayProvider).isRemoteConfigured) {
      return;
    }
    try {
      await _ref
          .read(syncEngineProvider.notifier)
          .flushPendingOutbox(userId: _userId)
          .timeout(const Duration(seconds: 4));
    } on Object {
      // Sem fila enviada, o servidor responde 403 e a tela explica.
    }
  }
}

final customFoodActionsProvider = Provider<CustomFoodActions>(
  CustomFoodActions.new,
);
