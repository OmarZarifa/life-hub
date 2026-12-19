import 'package:flutter_test/flutter_test.dart';
import 'package:life_hub/features/organizer/entry.dart';
import 'package:life_hub/features/assistant/memory.dart';

void main() {
  test('recall ranks matching notes and excludes completed groceries', () {
    final data = [
      Entry('طحين', Kind.shopping),
      Entry('بيض', Kind.shopping, done: true),
      Entry('جواز السفر بالدرج', Kind.note),
    ];
    expect(
      recall('وين حطيت جواز سفري؟', data).single.title,
      'جواز السفر بالدرج',
    );
    expect(recall('what should I buy?', data).single.title, 'طحين');
    expect(recall('nycklar', data), isEmpty);
  });
}
