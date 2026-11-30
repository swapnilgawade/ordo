import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/share/exporter.dart';
import 'package:ordo/share/share_service.dart';

void main() {
  final items = [
    (name: 'The Godfather', note: ''),
    (name: 'Heat, 1995', note: 'Mann said "hi"\nsecond line'),
    (name: '=HYPERLINK("x")', note: ''),
  ];

  test('text export numbers the items', () {
    final text = Exporter.toText('Best films', items);
    expect(
      text,
      startsWith('Best films\n\n1. The Godfather\n2. Heat, 1995 (Mann said'),
    );
    expect(text, contains('3. =HYPERLINK'));
  });

  test('CSV export quotes and escapes cells', () {
    final csv = Exporter.toCsv(items).split('\r\n');
    expect(csv[0], 'rank,name,note');
    expect(csv[1], '1,The Godfather,');
    expect(csv[2], '2,"Heat, 1995","Mann said ""hi""\nsecond line"');
    expect(csv[3], '3,"\'=HYPERLINK(""x"")",');
  });

  test('file names are safe', () {
    expect(
      Exporter.fileName('Best films of 2026!', 'csv'),
      'best-films-of-2026.csv',
    );
    expect(Exporter.fileName('???', 'png'), 'ordo-list.png');
  });

  test('share tokens are long and random', () {
    final a = ShareService.newToken(), b = ShareService.newToken();
    expect(a.length, 22);
    expect(a, isNot(b));
    expect(ShareService.linkFor('abc'), 'https://ordo.app/?s=abc');
  });
}
