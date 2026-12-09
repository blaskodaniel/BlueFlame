import 'package:blueflame/data/database.dart';
import 'package:blueflame/main.dart';
import 'package:blueflame/providers.dart';
import 'package:blueflame/router.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUpAll(() async {
    Intl.defaultLocale = 'hu';
    await initializeDateFormatting('hu');
  });

  testWidgets('every screen renders with sample data', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final db = AppDatabase(NativeDatabase.memory());
    final container = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(db),
      todayProvider.overrideWithValue(DateTime(2026, 10, 4)),
      appVersionProvider.overrideWith((ref) async => '0.1.0 (1)'),
    ]);
    final repo = container.read(repositoryProvider);
    var value = 14000.0;
    for (var d = DateTime(2026, 9, 1); d.isBefore(DateTime(2026, 10, 4)); d = DateTime(d.year, d.month, d.day + 1)) {
      await repo.saveReading(d, value);
      // Fás napokon (minden 5.) kevesebb gáz fogy.
      final wood = d.day % 5 == 0;
      if (wood) await repo.setWoodDay(d, wood: true, hours: 8);
      value += wood ? 1.5 : 3.5;
    }

    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const KeklangApp()));
    await tester.pumpAndSettle();
    expect(find.text('Kékláng'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Megtakarítás'), 200);
    expect(find.text('Megtakarítás'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Gázköltség'), 200);
    expect(find.text('Gázköltség'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Mai állás rögzítése'), 200);
    expect(find.text('Mai állás rögzítése'), findsOneWidget);
    expect(tester.takeException(), isNull);

    for (final (location, text) in [
      ('/statisztika', 'Havi fogyasztás (gázév)'),
      ('/limit', 'Gázár'),
      ('/havi-ertekek','Havi keretek összesen'),
      ('/beallitasok', 'Kékláng 0.1.0 (1)'),
      ('/elozmenyek', 'Még nincs leolvasás'),
      ('/rogzites', 'Új leolvasás'),
    ]) {
      router.go(location);
      await tester.pumpAndSettle();
      expect(find.text(text), findsWidgets, reason: location);
      expect(tester.takeException(), isNull, reason: location);
    }

    // A rögzítés az előző állással van kitöltve; fás napnak jelölve, órákkal
    // mentjük, és megjelenik a mai sor.
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'óra'), '7,5');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mentés'));
    await tester.pumpAndSettle();
    final m = container.read(consumptionProvider).value!;
    expect(m.hasReadingToday, isTrue);
    expect(m.woodOn(DateTime(2026, 10, 4))?.hours, 7.5);

    // A statisztikán ott a fás kártya a becsült megtakarítással.
    router.go('/statisztika');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Becsült megtakarítás'), 200);
    expect(find.text('Fűtés fával (gázév)'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // A havi értékek a Beállításokból is elérhetők, és a vissza gomb oda tér vissza.
    router.go('/beallitasok');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Havi kedvezményes keretek beállítása'));
    await tester.pumpAndSettle();
    expect(find.text('Havi keretek összesen'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Beállítások'), findsWidgets);
    expect(find.text('Havi keretek összesen'), findsNothing);

    // A memóriabeli adatbázist nem zárjuk le: a db.close() a teszt szimulált
    // idejében végtelenül várna, és a teszt végén úgyis megszűnik.
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    // A leállított adatfolyamok takarító időzítőinek lefuttatása.
    await tester.pump(const Duration(milliseconds: 1));
  });
}
