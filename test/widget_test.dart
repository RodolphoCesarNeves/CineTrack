import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:cinetrack/main.dart';
import 'package:cinetrack/providers/app_state.dart';
void main() {
  testWidgets('renders five primary tabs', (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider(create:(_)=>AppState(),child:const CineTrackApp()));
    expect(find.text('Assistir'),findsOneWidget);
    expect(find.text('Filmes'),findsOneWidget);
    expect(find.text('Explorar'),findsOneWidget);
    expect(find.text('Listas'),findsOneWidget);
    expect(find.text('Perfil'),findsOneWidget);
  });
}
