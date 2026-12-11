import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/features/voice_logging/domain/wav_encoder.dart';
import 'package:record/record.dart';

/// Gravacao da fala. O audio fica so em memoria (nenhum arquivo e criado).
abstract interface class VoiceRecorder {
  Future<void> start();

  /// Para e devolve o WAV 16 kHz mono.
  Future<Uint8List> stop();

  Future<void> cancel();

  /// Nivel de 0 a 1 para o indicador visual.
  Stream<double> levels();

  Future<void> dispose();
}

final class RecordVoiceRecorder implements VoiceRecorder {
  RecordVoiceRecorder({AudioRecorder? recorder})
    : _recorder = recorder ?? AudioRecorder();

  static const sampleRate = 16000;

  /// Teto de 30 s (~960 KB): falas longas sao cortadas, nao recusadas.
  static const maxBytes = sampleRate * 2 * 30;

  final AudioRecorder _recorder;
  final BytesBuilder _buffer = BytesBuilder(copy: false);
  StreamSubscription<Uint8List>? _subscription;
  Completer<void>? _done;

  @override
  Future<void> start() async {
    final allowed = await _recorder.hasPermission();
    if (!allowed) {
      throw const AppException(
        'Libere o microfone nas configurações do aparelho ou digite a refeição.',
        code: 'mic_permission_denied',
      );
    }
    _buffer.clear();
    final done = Completer<void>();
    _done = done;
    try {
      final stream = await _recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: sampleRate,
          numChannels: 1,
          autoGain: true,
          noiseSuppress: true,
        ),
      );
      _subscription = stream.listen(
        (chunk) {
          if (_buffer.length < maxBytes) {
            _buffer.add(chunk);
          }
        },
        onDone: () {
          if (!done.isCompleted) {
            done.complete();
          }
        },
        cancelOnError: true,
      );
    } on Object {
      throw const AppException(
        'O microfone não está disponível neste aparelho. Digite a refeição.',
        code: 'mic_unavailable',
      );
    }
  }

  @override
  Future<Uint8List> stop() async {
    await _recorder.stop();
    await _done?.future.timeout(const Duration(seconds: 2), onTimeout: () {});
    await _subscription?.cancel();
    _subscription = null;
    final pcm = _buffer.takeBytes();
    return WavEncoder.wrapPcm16(pcm, sampleRate: sampleRate);
  }

  @override
  Future<void> cancel() async {
    await _recorder.cancel();
    await _subscription?.cancel();
    _subscription = null;
    _buffer.clear();
  }

  @override
  Stream<double> levels() {
    return _recorder
        .onAmplitudeChanged(const Duration(milliseconds: 120))
        .map((a) => ((a.current + 50) / 50).clamp(0.0, 1.0));
  }

  @override
  Future<void> dispose() async {
    await _subscription?.cancel();
    _buffer.clear();
    await _recorder.dispose();
  }
}

/// Fabrica do gravador (substituida nos testes).
final voiceRecorderFactoryProvider = Provider<VoiceRecorder Function()>((ref) {
  return RecordVoiceRecorder.new;
});
