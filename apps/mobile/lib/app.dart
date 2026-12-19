import 'features/organizer/organizer.dart';
import 'features/organizer/journal.dart';

import 'package:material_ui/material_ui.dart';

import 'l10n/generated/strings.dart';

class LifeHubApp extends StatefulWidget {
  const LifeHubApp({
    super.key,
    this.initialLanguage,
    this.journal,
    required this.saveLanguage,
  });
  final String? initialLanguage;
  final Journal? journal;
  final Future<void> Function(String) saveLanguage;

  @override
  State<LifeHubApp> createState() => _LifeHubAppState();
}

class _LifeHubAppState extends State<LifeHubApp> {
  late String code = widget.initialLanguage ?? '';
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'LifeHub',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff07695d)),
      scaffoldBackgroundColor: const Color(0xfff6f8f6),
    ),
    locale: code.isEmpty ? null : Locale(code),
    supportedLocales: const [Locale('en'), Locale('ar'), Locale('sv')],
    localizationsDelegates: Strings.localizationsDelegates,
    home: Builder(
      builder: (context) {
        final strings = Strings.of(context)!;
        return Scaffold(
          appBar: AppBar(
            title: const Text('LifeHub'),
            backgroundColor: Colors.transparent,
            actions: [
              PopupMenuButton<String>(
                tooltip: strings.language,
                icon: const Icon(Icons.language),
                initialValue: code,
                onSelected: (value) async {
                  try {
                    await widget.saveLanguage(value);
                    if (mounted) setState(() => code = value);
                  } on Exception {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(strings.error)));
                    }
                  }
                },
                itemBuilder: (_) => [
                  for (final entry in {
                    '': strings.device,
                    'ar': 'العربية',
                    'en': 'English',
                    'sv': 'Svenska',
                  }.entries)
                    PopupMenuItem<String>(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
              ),
            ],
          ),
          body: Organizer(journal: widget.journal),
        );
      },
    ),
  );
}
