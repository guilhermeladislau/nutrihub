import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/voice_logging/presentation/controllers/voice_log_controller.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

/// Fluxo completo: captura -> confirmacao -> SnackBar com o resultado.
Future<void> startVoiceLogging(
  BuildContext context,
  WidgetRef ref, {
  DateTime? day,
  String? slotId,
}) async {
  ref
      .read(voiceCaptureControllerProvider.notifier)
      .prepare(day: day, slotId: slotId);
  final review = await showModalBottomSheet<VoiceReview>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    // Cobre a barra de navegacao do shell (o teclado sobe junto).
    useRootNavigator: true,
    builder: (_) => const VoiceCaptureSheet(),
  );
  if (review == null || !context.mounted) {
    return;
  }
  final count = await context.push<int>('/voice-confirm', extra: review);
  if (count != null && count > 0 && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          count == 1 ? '1 item salvo por voz' : '$count itens salvos por voz',
        ),
      ),
    );
  }
}

/// Segurar para falar (ou tocar para comecar/parar) e campo de texto como
/// alternativa que funciona offline.
class VoiceCaptureSheet extends ConsumerStatefulWidget {
  const VoiceCaptureSheet({super.key});

  @override
  ConsumerState<VoiceCaptureSheet> createState() => _VoiceCaptureSheetState();
}

class _VoiceCaptureSheetState extends ConsumerState<VoiceCaptureSheet> {
  final _text = TextEditingController();
  Timer? _ticker;
  bool _holding = false;

  @override
  void dispose() {
    _ticker?.cancel();
    _text.dispose();
    super.dispose();
  }

  VoiceCaptureController get _controller =>
      ref.read(voiceCaptureControllerProvider.notifier);

  Future<void> _start() async {
    await _controller.startRecording();
    if (ref.read(voiceCaptureControllerProvider).isRecording) {
      _ticker = Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => mounted ? setState(() {}) : null,
      );
    }
  }

  Future<void> _finish() async {
    _ticker?.cancel();
    final review = await _controller.stopAndInterpret();
    if (review != null && mounted) {
      Navigator.of(context).pop(review);
    }
  }

  Future<void> _submitText() async {
    FocusScope.of(context).unfocus();
    final review = await _controller.submitText(_text.text);
    if (review != null && mounted) {
      Navigator.of(context).pop(review);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(voiceCaptureControllerProvider);
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final elapsed = state.recordingStartedAt == null
        ? Duration.zero
        : DateTime.now().difference(state.recordingStartedAt!);
    final seconds = elapsed.inSeconds;

    final micLabel = switch (state.phase) {
      VoiceCapturePhase.recording =>
        _holding ? 'Solte para enviar' : 'Toque para enviar',
      VoiceCapturePhase.interpreting => 'Entendendo a refeição…',
      _ => 'Segure para falar',
    };

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          key: const Key('voice_capture_sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Registrar por voz',
              style: AppTextStyles.condensedHeader(context, fontSize: 22),
            ),
            const SizedBox(height: 4),
            Text(
              'Ex.: "no almoço comi 100 g de arroz, uma concha de feijão e '
              'um bife grelhado". Você revisa tudo antes de salvar.',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            Center(
              child: GestureDetector(
                onLongPressStart: (_) {
                  _holding = true;
                  unawaited(_start());
                },
                onLongPressEnd: (_) {
                  _holding = false;
                  unawaited(_finish());
                },
                child: _MicButton(
                  isRecording: state.isRecording,
                  isBusy: state.isBusy,
                  onTap: state.isBusy
                      ? null
                      : () =>
                            unawaited(state.isRecording ? _finish() : _start()),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              micLabel,
              key: const Key('voice_mic_label'),
              textAlign: TextAlign.center,
              style: AppTextStyles.condensedHeader(
                context,
                fontSize: 14,
                color: state.isRecording
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              ),
            ),
            if (state.isRecording)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SignalLamp(color: tokens.signalAmber),
                  const SizedBox(width: 6),
                  Text(
                    '0:${seconds.toString().padLeft(2, '0')}',
                    style: AppTextStyles.tabularNumber(context, fontSize: 16),
                  ),
                  const SizedBox(width: 12),
                  TextButton(
                    key: const Key('voice_cancel_button'),
                    onPressed: () {
                      _ticker?.cancel();
                      unawaited(_controller.cancelRecording());
                    },
                    child: const Text('Cancelar'),
                  ),
                ],
              ),
            if (state.isBusy) ...[
              const SizedBox(height: 10),
              const LinearProgressIndicator(),
            ],
            if (state.phase == VoiceCapturePhase.error) ...[
              const SizedBox(height: 14),
              _VoiceNotice(
                message: state.errorMessage ?? '',
                action: state.needsAiConsent
                    ? FilledButton.tonal(
                        key: const Key('voice_grant_ai_consent'),
                        onPressed: () =>
                            unawaited(_controller.grantAiConsent()),
                        child: const Text('Autorizar IA efêmera'),
                      )
                    : null,
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(child: Divider(color: tokens.ruleColor, thickness: 1)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    'ou digite',
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(child: Divider(color: tokens.ruleColor, thickness: 1)),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('voice_text_field'),
              controller: _text,
              minLines: 1,
              maxLines: 3,
              maxLength: 600,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => unawaited(_submitText()),
              decoration: InputDecoration(
                hintText: 'almoço: 100 g de arroz, 1 concha de feijão…',
                counterText: '',
                suffixIcon: IconButton(
                  key: const Key('voice_text_submit'),
                  tooltip: 'Interpretar',
                  onPressed: state.isBusy
                      ? null
                      : () => unawaited(_submitText()),
                  icon: const Icon(Icons.arrow_forward_rounded),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MicButton extends StatelessWidget {
  const _MicButton({
    required this.isRecording,
    required this.isBusy,
    required this.onTap,
  });

  final bool isRecording;
  final bool isBusy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final tokens = ConcourseThemeTokens.of(context);
    return Semantics(
      button: true,
      label: isRecording ? 'Parar gravação e enviar' : 'Gravar refeição',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: isRecording ? 104 : 92,
        height: isRecording ? 104 : 92,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isRecording ? colorScheme.primary : tokens.recessedCell,
          border: Border.all(
            color: isRecording ? colorScheme.primary : tokens.strongRuleColor,
            width: 2,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('voice_mic_button'),
            onTap: onTap,
            child: Center(
              child: isBusy
                  ? const SizedBox.square(
                      dimension: 28,
                      child: CircularProgressIndicator(strokeWidth: 3),
                    )
                  : Icon(
                      isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                      size: 40,
                      color: isRecording
                          ? colorScheme.onPrimary
                          : colorScheme.primary,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VoiceNotice extends StatelessWidget {
  const _VoiceNotice({required this.message, this.action});

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    return Container(
      key: const Key('voice_error_message'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.recessedCell,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: tokens.ruleColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: SignalLamp(color: tokens.signalAmber),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
          if (action != null) ...[
            const SizedBox(height: 10),
            Align(alignment: Alignment.centerRight, child: action),
          ],
        ],
      ),
    );
  }
}
