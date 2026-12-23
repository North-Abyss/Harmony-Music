import 'package:flutter_test/flutter_test.dart';
import 'package:harmonymusic/services/downloader.dart';

void main() {
  test('buildSafeFileStem omits null/empty artist suffix', () {
    expect(Downloader.buildSafeFileStem('Midnight Run', null), 'Midnight Run');
    expect(Downloader.buildSafeFileStem('Midnight Run', '   '), 'Midnight Run');
    expect(
      Downloader.buildSafeFileStem('Midnight Run', 'The Artist'),
      'Midnight Run (The Artist)',
    );
  });

  test('buildSafeFileStem strips invalid/control chars and caps length', () {
    final cleaned = Downloader.buildSafeFileStem(
      'Track: *Live* [HQ]?!\n/\\|...',
      'A/B"C',
    );
    expect(cleaned, isNot(contains(':')));
    expect(cleaned, isNot(contains('*')));
    expect(cleaned, isNot(contains('[')));
    expect(cleaned, isNot(contains('\n')));
    expect(cleaned, isNot(contains('/')));

    final longName = Downloader.buildSafeFileStem('A' * 220, 'B' * 50);
    expect(longName.length, lessThanOrEqualTo(150));
    expect(Downloader.buildSafeFileStem('   ???   ', ''), 'track');
  });
}
