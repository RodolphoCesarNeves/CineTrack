import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cinetrack/providers/app_state.dart';
import 'package:cinetrack/screens/sections.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('favorite action updates profile count and list', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await state.ready;

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const MaterialApp(home: MoviesScreen()),
      ),
    );

    expect(state.favorites.length, 2);
    await tester.tap(find.byTooltip('Adicionar aos favoritos').first);
    await tester.pumpAndSettle();

    expect(state.favorites.length, 3);
    expect(find.byTooltip('Remover dos favoritos'), findsOneWidget);
  });
}
