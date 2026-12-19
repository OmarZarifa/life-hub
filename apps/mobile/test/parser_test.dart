import 'package:flutter_test/flutter_test.dart';
import 'package:life_hub/features/organizer/entry.dart';
import 'package:life_hub/features/organizer/parser.dart';

void main() {
  final now = DateTime(2026, 12, 31);
  test('separates a purchase after a school call without punctuation', () {
    final entries = Parser().parse(
      'بكره عندي موعد ما عند الدكتور ولازم ادق للمدرسه اساله اسال عن شو لازم جيب وبعدها اشتري طحين',
      now,
    );
    expect(entries.map((x) => x.kind), [Kind.event, Kind.task, Kind.shopping]);
    expect(entries[1].title, endsWith('شو لازم جيب'));
    expect(entries.last.title, 'طحين');
  });
  test('mixed Arabic capture and year boundary', () {
    final entries = Parser().parse(
      'لازم أشتري كيلوين طحين وحليب، وعندي موعد بالسفارة بكرا الساعة تسعة الصبح، ولازم أتصل بالشركة',
      now,
    );
    expect(entries.map((x) => x.kind), [
      Kind.shopping,
      Kind.shopping,
      Kind.event,
      Kind.task,
    ]);
    expect(entries.first.title, 'كيلوين طحين');
    expect(entries[2].due, DateTime(2027, 1, 1, 9));
    expect(Entry.fromJson(entries[2].toJson()).due, entries[2].due);
  });
  test('Swedish, English and ambiguous time', () {
    expect(Parser().parse('Jag måste köpa mjölk och ägg', now), hasLength(2));
    expect(Parser().parse('appointment tomorrow at 9', now).single.due, isNull);
    expect(
      Parser().parse('möte imorgon kl 15:30', now).single.due,
      DateTime(2027, 1, 1, 15, 30),
    );
    expect(Parser().parse('passport in drawer', now).single.kind, Kind.note);
  });
}
