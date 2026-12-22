import 'package:shared_preferences/shared_preferences.dart';

import 'features/organizer/labels.dart';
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

class _LifeHubAppState extends State<LifeHubApp> with WidgetsBindingObserver {
  final capture = ValueNotifier<String>('');
  @override
  Future<bool> didPushRouteInformation(RouteInformation info) async {
    if (info.uri.scheme != 'lifehub' || info.uri.host != 'capture') {
      return false;
    }
    capture.value = '';
    capture.value = info.uri.toString();
    return true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    capture.dispose();
    super.dispose();
  }

  late String code = widget.initialLanguage ?? '';
  ThemeMode mode = ThemeMode.system;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.journal != null) loadTheme();
  }

  Future<void> loadTheme() async {
    try {
      final value = await SharedPreferencesAsync().getBool('night');
      if (mounted && value != null) {
        setState(() => mode = value ? ThemeMode.dark : ThemeMode.light);
      }
    } catch (_) {}
  }

  ThemeData palette(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final colors = ColorScheme.fromSeed(
      seedColor: const Color(0xff087667),
      brightness: brightness,
    );
    return ThemeData(
      colorScheme: colors,
      useMaterial3: true,
      scaffoldBackgroundColor: Color(dark ? 0xff101c1b : 0xfff5f8f6),
      cardTheme: CardThemeData(
        color: Color(dark ? 0xff1a2928 : 0xffffffff),
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colors.outlineVariant.withValues(alpha: .42)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: colors.surface,
        indicatorColor: colors.primaryContainer,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(56, 48)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'LifeHub',
    theme: palette(Brightness.light),
    darkTheme: palette(Brightness.dark),
    themeMode: mode,
    initialRoute: '/',
    locale: code.isEmpty ? null : Locale(code),
    supportedLocales: const [Locale('en'), Locale('ar'), Locale('sv')],
    localizationsDelegates: Strings.localizationsDelegates,
    routes: {'/': homePage},
    onGenerateInitialRoutes: (_) => [
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/'),
        builder: homePage,
      ),
    ],
  );
  Widget homePage(BuildContext context) {
    final strings = Strings.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.layers_rounded),
            SizedBox(width: 8),
            Text(
              'LifeHub',
              style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -.8),
            ),
          ],
        ),
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: strings.label('تبديل المظهر', 'Switch theme', 'Byt tema'),
            icon: Icon(
              Theme.of(context).brightness == Brightness.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
            onPressed: () async {
              final dark = Theme.of(context).brightness != Brightness.dark;
              setState(() => mode = dark ? ThemeMode.dark : ThemeMode.light);
              if (widget.journal != null) {
                await SharedPreferencesAsync().setBool('night', dark);
              }
            },
          ),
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
      body: Organizer(journal: widget.journal, capture: capture),
    );
  }
}
