import 'package:daylight/core/services/analytics_service.dart';
import 'package:daylight/core/services/app_logger.dart';
import 'package:daylight/core/services/hashing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Hashing.sha256Hex (FIPS 180-4 vectors)', () {
    test('empty string', () {
      expect(Hashing.sha256Hex(''), 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
    });
    test('abc', () {
      expect(Hashing.sha256Hex('abc'), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
    });
    test('two-block message', () {
      expect(Hashing.sha256Hex('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq'),
          '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1');
    });
    test('55/56/64-byte boundaries and unicode', () {
      // Cross-checked with Python hashlib.
      expect(Hashing.sha256Hex('a' * 55), '9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318');
      expect(Hashing.sha256Hex('a' * 56), 'b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a');
      expect(Hashing.sha256Hex('a' * 64), 'ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb');
      expect(Hashing.sha256Hex('Daylight ☀'), hasLength(64));
    });
  });

  group('Hashing.fnv1a32', () {
    test('reference values', () {
      expect(Hashing.fnv1a32(''), 0x811c9dc5);
      expect(Hashing.fnv1a32('a'), 0xe40c292c);
      expect(Hashing.fnv1a32('foobar'), 0xbf9cf968);
    });
  });

  group('AppLogger.redact', () {
    test('removes emails, tokens and JWTs', () {
      final out = AppLogger.redact(
          'user jane.doe@example.com purchaseToken=abcdefghijklmnopqrstuvwxyz0123456789ABCDEFGHIJ '
          'Bearer xyz123 eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.sig');
      expect(out, isNot(contains('jane.doe')));
      expect(out, isNot(contains('abcdefghijklmnop')));
      expect(out, isNot(contains('xyz123')));
      expect(out, isNot(contains('eyJ')));
      expect(out, contains('<email>'));
    });
    test('keeps ordinary text', () {
      expect(AppLogger.redact('Sync failed for table habits (3 items)'), 'Sync failed for table habits (3 items)');
    });
  });

  group('AnalyticsSanitizer', () {
    test('drops PII keys, emails and free text; keeps numbers/flags/enums', () {
      final out = AnalyticsSanitizer.sanitize({
        'email': 'a@b.co',
        'count': 3,
        'premium': true,
        'screen': 'habits',
        'source': 'someone@example.com',
        'title': 'Read 20 pages',
        'note': 'x',
        'bad key': 1,
        'free_text': 'this has spaces and is user text',
      });
      expect(out, {'count': 3, 'premium': 1, 'screen': 'habits'});
    });
  });
}
