import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../domain/models.dart';

part 'database.g.dart';

/// Napi gázóra-leolvasások; naponta legfeljebb egy.
class Readings extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get day => dateTime().unique()();
  RealColumn get value => real()();
}

/// Napok, amikor a gáz mellett fával is fűtöttünk; `hours`: hány órát ment
/// a fa (opcionális).
@DataClassName('WoodDayRow')
class WoodDays extends Table {
  DateTimeColumn get day => dateTime()();
  RealColumn get hours => real().nullable()();

  @override
  Set<Column> get primaryKey => {day};
}

/// Havi kedvezményes keret MJ-ben (jelleggörbe), `month` 1–12.
class MonthlyTargets extends Table {
  IntColumn get month => integer()();
  RealColumn get value => real()();

  @override
  Set<Column> get primaryKey => {month};
}

/// Kulcs–érték beállítások (lásd [AppSettings]).
class SettingEntries extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [Readings, MonthlyTargets, SettingEntries, WoodDays])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'keklang'));

  /// 1: havi ajánlott értékek m³-ben (a dizájn értékei).
  /// 2: havi kedvezményes keret MJ-ben (hivatalos jelleggörbe).
  /// 3: fás napok ([WoodDays]).
  @override
  int get schemaVersion => 3;

  Future<void> _insertDefaultKeret() => batch((b) {
        b.insertAllOnConflictUpdate(monthlyTargets, [
          for (var i = 0; i < 12; i++) MonthlyTargetsCompanion.insert(month: Value(i + 1), value: defaultMonthlyKeretMJ[i]),
        ]);
      });

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _insertDefaultKeret();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            // A régi m³-es értékek helyett a hivatalos, MJ-ben megadott keret.
            await delete(monthlyTargets).go();
            await _insertDefaultKeret();
          }
          if (from < 3) {
            await m.createTable(woodDays);
          }
        },
      );
}
