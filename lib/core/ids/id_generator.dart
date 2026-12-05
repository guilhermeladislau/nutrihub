import 'dart:math';

import 'package:uuid/data.dart';
import 'package:uuid/uuid.dart';
import 'package:uuid/validation.dart';

/// Gerador de identificadores `UUIDv7` ordenaveis cronologicamente no cliente.
///
/// Permite criar registros 100% offline sem risco de colisao com o Postgres
/// remoto quando a sincronizacao ocorrer.
final class IdGenerator {
  IdGenerator({Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  static final RegExp _uuidV7Regex = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  final Uuid _uuid;
  final Random _random = Random.secure();

  int _lastTimestampMs = -1;
  int _monotonicSeq = 0;

  /// Gera um novo UUIDv7 valido segundo a RFC 9562.
  ///
  /// Quando [timestamp] nao e informado, garante monotonicidade estrita mesmo
  /// para multiplas chamadas dentro do mesmo milissegundo usando os 12 bits
  /// de `rand_a` como contador sequencial.
  String newUuidV7({DateTime? timestamp}) {
    if (timestamp != null) {
      return _uuid.v7(
        config: V7Options(timestamp.toUtc().millisecondsSinceEpoch, null),
      );
    }

    var nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    if (nowMs < _lastTimestampMs) {
      nowMs = _lastTimestampMs;
    }

    if (nowMs == _lastTimestampMs) {
      _monotonicSeq++;
      if (_monotonicSeq > 0x0FFF) {
        nowMs++;
        _monotonicSeq = 0;
      }
    } else {
      _lastTimestampMs = nowMs;
      // Comeca na metade baixa para permitir milhares de incrementos no mesmo ms
      _monotonicSeq = _random.nextInt(0x0400);
    }
    _lastTimestampMs = nowMs;

    final randomBytes = List<int>.generate(10, (_) => _random.nextInt(256));
    randomBytes[0] = (randomBytes[0] & 0xF0) | ((_monotonicSeq >> 8) & 0x0F);
    randomBytes[1] = _monotonicSeq & 0xFF;

    return _uuid.v7(config: V7Options(nowMs, randomBytes));
  }

  /// Verifica se [id] e um UUIDv7 valido conforme RFC 9562 (versao 7 e
  /// variante `10xx`).
  static bool isValidUuidV7(String id) {
    if (!_uuidV7Regex.hasMatch(id)) {
      return false;
    }
    return UuidValidation.isValidUUID(
      fromString: id,
      validationMode: ValidationMode.strictRFC9562,
    );
  }
}
