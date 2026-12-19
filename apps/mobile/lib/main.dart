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
      saveLanguage: (code) => store.setString(key, code),
    ),
  );
}
