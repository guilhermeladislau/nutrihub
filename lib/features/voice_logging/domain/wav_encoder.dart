import 'dart:typed_data';

/// Embrulha PCM 16 bits little-endian num WAV (RIFF) em memoria.
abstract final class WavEncoder {
  static Uint8List wrapPcm16(
    Uint8List pcm, {
    int sampleRate = 16000,
    int channels = 1,
  }) {
    const bitsPerSample = 16;
    final byteRate = sampleRate * channels * bitsPerSample ~/ 8;
    final blockAlign = channels * bitsPerSample ~/ 8;
    final dataLength = pcm.length - pcm.length % blockAlign;
    final header = ByteData(44)
      ..setUint32(0, 0x52494646) // RIFF
      ..setUint32(4, 36 + dataLength, Endian.little)
      ..setUint32(8, 0x57415645) // WAVE
      ..setUint32(12, 0x666d7420) // "fmt "
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little) // PCM
      ..setUint16(22, channels, Endian.little)
      ..setUint32(24, sampleRate, Endian.little)
      ..setUint32(28, byteRate, Endian.little)
      ..setUint16(32, blockAlign, Endian.little)
      ..setUint16(34, bitsPerSample, Endian.little)
      ..setUint32(36, 0x64617461) // data
      ..setUint32(40, dataLength, Endian.little);
    return (BytesBuilder(copy: false)
          ..add(header.buffer.asUint8List())
          ..add(Uint8List.sublistView(pcm, 0, dataLength)))
        .takeBytes();
  }

  /// Duracao de um PCM 16 bits mono.
  static Duration pcm16Duration(int bytes, {int sampleRate = 16000}) {
    return Duration(microseconds: bytes * 1000000 ~/ (sampleRate * 2));
  }
}
