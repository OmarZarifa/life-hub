import 'package:path_provider/path_provider.dart';

import 'features/organizer/journal.dart';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = SharedPreferencesAsync();
  const key = 'language';
  String? current;
  try {
    current = await store.getString(key);
  } on Exception {
    // A missing preference store should not block startup.
  }
  runApp(
    LifeHubApp(
      initialLanguage: current,
      journal: Journal(await getApplicationDocumentsDirectory()),
      saveLanguage: (code) => store.setString(key, code),
    ),
  );
}
