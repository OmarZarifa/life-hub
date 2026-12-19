import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_hub/features/organizer/journal.dart';
import 'package:life_hub/features/organizer/entry.dart';

void main() {
  test('records persist across instances and deletion', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final store = Journal(dir);
    expect(await store.read(), isEmpty);
    await store.write([Entry('طحين', Kind.shopping).toggle()]);
    expect((await Journal(dir).read()).single.done, isTrue);
    await store.write([]);
    expect(await store.read(), isEmpty);
  });
}
