import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'core/theme/app_theme.dart';
import 'providers/app_state.dart';
import 'screens/home_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(ChangeNotifierProvider(create: (_) => AppState(), child: const CineTrackApp()));
}

class CineTrackApp extends StatelessWidget {
  const CineTrackApp({super.key});
  @override
  Widget build(BuildContext context) => Consumer<AppState>(
    builder: (context, state, _) => MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'CineTrack',
      theme: AppTheme.lightFor(Color(state.accentColorValue)),
      darkTheme: AppTheme.darkFor(Color(state.accentColorValue)),
      themeMode: state.themeMode,
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const HomeShell(),
    ),
  );
}
