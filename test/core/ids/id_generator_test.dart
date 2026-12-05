import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/ids/id_generator.dart';

void main() {
  group('IdGenerator (UUIDv7)', () {
    test('gera UUIDv7 valido conforme RFC 9562', () {
      final generator = IdGenerator();
      final id = generator.newUuidV7();

      expect(IdGenerator.isValidUuidV7(id), isTrue);
      expect(id[14], equals('7'));
      expect(['8', '9', 'a', 'b'], contains(id[19].toLowerCase()));
      expect(
        IdGenerator.isValidUuidV7('550e8400-e29b-41d4-a716-446655440000'),
        isFalse,
      );
    });

    test('mantem ordenacao lexicografica crescente entre timestamps distintos', () {
      final generator = IdGenerator();
      final t1 = DateTime.utc(2026, 12, 1, 10, 0, 0);
      final t2 = DateTime.utc(2026, 12, 1, 10, 0, 1);
      final t3 = DateTime.utc(2026, 12, 2, 8, 30, 0);

      final id1 = generator.newUuidV7(timestamp: t1);
      final id2 = generator.newUuidV7(timestamp: t2);
      final id3 = generator.newUuidV7(timestamp: t3);

      expect(id1.compareTo(id2), lessThan(0));
      expect(id2.compareTo(id3), lessThan(0));
    });

    test('mantem ordenacao monotona estrita em chamadas consecutivas rapidas', () {
      final generator = IdGenerator();
      final ids = List<String>.generate(50, (_) => generator.newUuidV7());

      for (var i = 1; i < ids.length; i++) {
        expect(IdGenerator.isValidUuidV7(ids[i]), isTrue);
        expect(ids[i - 1].compareTo(ids[i]), lessThan(0));
      }
    });
  });
}
