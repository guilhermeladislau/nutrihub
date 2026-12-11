import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/features/voice_logging/data/voice_meal_parser.dart';
import 'package:nutrihub/features/voice_logging/domain/voice_meal.dart';
import 'package:nutrihub/features/voice_logging/domain/wav_encoder.dart';

void main() {
  test('WAV 16 kHz mono: cabecalho RIFF valido e duracao', () {
    final pcm = Uint8List(32000); // 1 s
    final wav = WavEncoder.wrapPcm16(pcm);
    final header = ByteData.sublistView(wav, 0, 44);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(header.getUint16(22, Endian.little), 1);
    expect(header.getUint32(24, Endian.little), 16000);
    expect(header.getUint32(40, Endian.little), 32000);
    expect(wav.length, 44 + 32000);
    expect(WavEncoder.pcm16Duration(32000), const Duration(seconds: 1));
  });

  test('resposta da Edge Function vira rascunho do Gemini', () {
    final draft = SupabaseVoiceMealParser.draftFromResponse({
      'meal': {
        'transcript': 'jantei arroz',
        'day_offset': -1,
        'slot_key': 'dinner',
        'items': [
          {'spoken_name': 'arroz', 'food_query': 'arroz'},
        ],
      },
      'model': 'gemini-flash-latest',
      'latency_ms': 900,
    });
    expect(draft.source, VoiceDraftSource.gemini);
    expect(draft.dayOffset, -1);
    expect(draft.items.single.hasStatedQuantity, isFalse);
  });

  test('erros da Edge Function viram mensagens claras', () {
    expect(
      SupabaseVoiceMealParser.mapFunctionError(403, {
        'error': 'ai_consent_required',
      }).code,
      'voice_consent_required',
    );
    expect(
      SupabaseVoiceMealParser.mapFunctionError(413, null).code,
      'voice_too_long',
    );
    expect(
      SupabaseVoiceMealParser.mapFunctionError(500, null).code,
      'voice_error',
    );
    expect(
      () => SupabaseVoiceMealParser.draftFromResponse({'erro': 1}),
      throwsA(isA<Object>()),
    );
  });
}
