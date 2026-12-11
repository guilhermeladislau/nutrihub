import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/core/sync/sync_engine.dart';
import 'package:nutrihub/core/sync/sync_remote_gateway.dart';
import 'package:nutrihub/features/auth_privacy/presentation/controllers/auth_privacy_controller.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/meal_diary/domain/meal_models.dart';
import 'package:nutrihub/features/meal_diary/presentation/controllers/diary_providers.dart';
import 'package:nutrihub/features/voice_logging/data/food_voice_resolver.dart';
import 'package:nutrihub/features/voice_logging/data/voice_meal_parser.dart';
import 'package:nutrihub/features/voice_logging/data/voice_memory_repository.dart';
import 'package:nutrihub/features/voice_logging/data/voice_recorder.dart';
import 'package:nutrihub/features/voice_logging/domain/meal_text_parser.dart';
import 'package:nutrihub/features/voice_logging/domain/voice_meal.dart';
import 'package:nutrihub/features/voice_logging/domain/wav_encoder.dart';
import 'package:nutrihub/shared/time/local_day.dart';

/// Refeicao interpretada e associada, pronta para a tela de confirmacao.
final class VoiceReview {
  const VoiceReview({
    required this.draft,
    required this.items,
    required this.day,
    required this.slotId,
    this.notice,
  });

  final VoiceMealDraft draft;
  final List<ResolvedVoiceItem> items;
  final DateTime day;
  final String slotId;

  /// Aviso leve (ex.: interpretado offline).
  final String? notice;
}

enum VoiceCapturePhase { idle, recording, interpreting, error }

final class VoiceCaptureState {
  const VoiceCaptureState({
    this.phase = VoiceCapturePhase.idle,
    this.errorMessage,
    this.errorCode,
    this.recordingStartedAt,
  });

  final VoiceCapturePhase phase;
  final String? errorMessage;
  final String? errorCode;
  final DateTime? recordingStartedAt;

  bool get isRecording => phase == VoiceCapturePhase.recording;

  bool get isBusy => phase == VoiceCapturePhase.interpreting;

  bool get needsAiConsent => errorCode == 'voice_consent_required';
}

/// Captura (voz ou texto) -> interpretacao -> associacao ao catalogo.
class VoiceCaptureController extends Notifier<VoiceCaptureState> {
  VoiceRecorder? _recorder;

  /// Dia/refeicao de onde o usuario abriu a captura (diario ou Home).
  DateTime? _contextDay;
  String? _contextSlotId;

  /// Minimo de fala para valer a pena enviar (evita toques acidentais).
  static const minSpeech = Duration(milliseconds: 600);

  @override
  VoiceCaptureState build() {
    ref.onDispose(() {
      final recorder = _recorder;
      _recorder = null;
      if (recorder != null) {
        unawaited(recorder.dispose());
      }
    });
    return const VoiceCaptureState();
  }

  void prepare({DateTime? day, String? slotId}) {
    _contextDay = day;
    _contextSlotId = slotId;
    state = const VoiceCaptureState();
  }

  /// Voz depende do servidor: disponivel, online e com consentimento de IA.
  bool get remoteAvailable =>
      ref.read(remoteVoiceMealParserProvider).isAvailable;

  bool get _online => ref.read(connectivityControllerProvider).isOnline;

  bool get _aiConsent =>
      ref
          .read(authPrivacyControllerProvider)
          .value
          ?.consent
          ?.aiEphemeralProcessingConsent ??
      false;

  String get _userId {
    final userId = ref
        .read(authPrivacyControllerProvider)
        .value
        ?.session
        ?.userId;
    if (userId == null) {
      throw const AppException('Sessão expirada.', code: 'no_session');
    }
    return userId;
  }

  Future<void> startRecording() async {
    if (state.isRecording || state.isBusy) {
      return;
    }
    final blocked = _remoteBlocker();
    if (blocked != null) {
      _fail(blocked);
      return;
    }
    final recorder = _recorder ??= ref.read(voiceRecorderFactoryProvider)();
    try {
      await recorder.start();
      state = VoiceCaptureState(
        phase: VoiceCapturePhase.recording,
        recordingStartedAt: DateTime.now(),
      );
    } on AppException catch (error) {
      _fail(error);
    }
  }

  Future<void> cancelRecording() async {
    if (!state.isRecording) {
      return;
    }
    await _recorder?.cancel();
    state = const VoiceCaptureState();
  }

  Future<VoiceReview?> stopAndInterpret() async {
    final recorder = _recorder;
    if (!state.isRecording || recorder == null) {
      return null;
    }
    final wav = await recorder.stop();
    if (WavEncoder.pcm16Duration(wav.length - 44) < minSpeech) {
      _fail(
        const AppException(
          'Não ouvi nada. Segure o botão enquanto fala.',
          code: 'voice_too_short',
        ),
      );
      return null;
    }
    state = const VoiceCaptureState(phase: VoiceCapturePhase.interpreting);
    try {
      await _syncConsentFirst();
      final draft = await ref
          .read(remoteVoiceMealParserProvider)
          .parseAudio(wav, await _parseContext());
      return await _review(draft);
    } on AppException catch (error) {
      _fail(error);
      return null;
    }
  }

  /// Texto digitado: Gemini quando possivel, parser local como plano B.
  Future<VoiceReview?> submitText(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || state.isBusy) {
      return null;
    }
    state = const VoiceCaptureState(phase: VoiceCapturePhase.interpreting);
    try {
      final context = await _parseContext();
      VoiceMealDraft? draft;
      String? notice;
      if (_remoteBlocker() == null) {
        try {
          await _syncConsentFirst();
          draft = await ref
              .read(remoteVoiceMealParserProvider)
              .parseText(trimmed, context);
        } on AppException {
          notice = 'Interpretado no aparelho (servidor indisponível).';
        }
      }
      draft ??= const LocalMealTextParser().parse(trimmed, context);
      if (draft.items.isEmpty) {
        throw const AppException(
          'Não encontrei alimentos na frase. Ex.: "almoço: 100 g de arroz e '
          '1 concha de feijão".',
          code: 'voice_no_items',
        );
      }
      return await _review(draft, notice: notice);
    } on AppException catch (error) {
      _fail(error);
      return null;
    }
  }

  /// Registra o consentimento de IA efemera (novo registro LGPD) e limpa o
  /// erro para a pessoa tentar de novo.
  Future<bool> grantAiConsent() async {
    final ok = await ref
        .read(authPrivacyControllerProvider.notifier)
        .grantConsent(
          healthDataConsent: true,
          clinicalDisclaimerAck: true,
          aiEphemeralProcessingConsent: true,
        );
    if (ok) {
      state = const VoiceCaptureState();
    }
    return ok;
  }

  /// Salva a refeicao revisada e memoriza as escolhas para a proxima fala.
  Future<int> save({
    required DateTime day,
    required String slotId,
    required List<ResolvedVoiceItem> items,
  }) async {
    final resolved = [
      for (final i in items)
        if (i.serving != null) i,
    ];
    if (resolved.isEmpty) {
      return 0;
    }
    final count = await ref
        .read(diaryActionsProvider)
        .addVoiceMeal(
          day: day,
          slotId: slotId,
          items: [
            for (final i in resolved)
              (MealItem.fromServing(i.serving!), i.isEstimated),
          ],
        );
    await ref.read(voiceMemoryRepositoryProvider).remember(_userId, [
      for (final i in resolved)
        (
          foodQuery: i.spoken.foodQuery,
          foodId: i.serving!.food.id,
          portionUnitKey: i.serving!.portion.unitKey,
        ),
    ]);
    return count;
  }

  /// Escolha manual de um item nao encontrado.
  ResolvedVoiceItem replaceWith(ResolvedVoiceItem item, Serving serving) {
    return ResolvedVoiceItem(
      spoken: item.spoken,
      candidates: [serving.food, ...item.candidates]
          .fold<List<Food>>([], (acc, f) {
            if (!acc.any((a) => a.id == f.id)) {
              acc.add(f);
            }
            return acc;
          })
          .take(FoodVoiceResolver.maxCandidates)
          .toList(),
      serving: serving,
      isEstimated: false,
      fromMemory: false,
    );
  }

  AppException? _remoteBlocker() {
    if (!remoteAvailable) {
      return const AppException(
        'A voz precisa do servidor do NutriHub, que não está configurado. '
        'Digite a refeição abaixo: funciona offline.',
        code: 'voice_unavailable',
      );
    }
    if (!_online) {
      return const AppException(
        'Sem internet agora. Digite a refeição abaixo: funciona offline.',
        code: 'voice_offline',
      );
    }
    if (!_aiConsent) {
      return const AppException(
        'A voz é interpretada por IA de forma efêmera (o áudio não é guardado). '
        'Autorize para usar.',
        code: 'voice_consent_required',
      );
    }
    return null;
  }

  /// O servidor confere o consentimento: envia a fila antes de pedir a IA.
  Future<void> _syncConsentFirst() async {
    if (!ref.read(syncRemoteGatewayProvider).isRemoteConfigured) {
      return;
    }
    try {
      await ref
          .read(syncEngineProvider.notifier)
          .flushPendingOutbox(userId: _userId)
          .timeout(const Duration(seconds: 4));
    } on Object {
      // A Edge Function devolve 403 se o consentimento ainda nao chegou.
    }
  }

  Future<VoiceParseContext> _parseContext() async {
    final slots = await ref.read(mealSlotsProvider.future);
    return VoiceParseContext(
      now: ref.read(diaryClockProvider)(),
      slots: [
        for (final s in slots)
          if (s.isEnabled)
            (key: s.key, name: s.name, defaultTime: s.defaultTime),
      ],
    );
  }

  Future<VoiceReview> _review(VoiceMealDraft draft, {String? notice}) async {
    final userId = _userId;
    // Primeiro uso do app pode ser pela voz: garante o catalogo carregado.
    await ref.read(foodCatalogReadyProvider.future);
    final items = await ref
        .read(foodVoiceResolverProvider)
        .resolve(userId, draft);
    final slots = await ref.read(mealSlotsProvider.future);
    final now = ref.read(diaryClockProvider)();
    final today = LocalDay.of(now);

    MealSlot? slot;
    if (draft.slotKey != null) {
      slot = slots.where((s) => s.key == draft.slotKey).firstOrNull;
    }
    slot ??= slots.where((s) => s.id == _contextSlotId).firstOrNull;
    slot ??= DefaultMealSlots.suggestFor(now, slots) ?? slots.first;

    final day = draft.dayOffset != 0
        ? LocalDay.addDays(today, draft.dayOffset)
        : (_contextDay == null ? today : LocalDay.of(_contextDay!));

    state = const VoiceCaptureState();
    return VoiceReview(
      draft: draft,
      items: items,
      day: day,
      slotId: slot.id,
      notice: notice,
    );
  }

  void _fail(AppException error) {
    state = VoiceCaptureState(
      phase: VoiceCapturePhase.error,
      errorMessage: error.message,
      errorCode: error.code,
    );
  }
}

final voiceCaptureControllerProvider =
    NotifierProvider<VoiceCaptureController, VoiceCaptureState>(
      VoiceCaptureController.new,
    );
