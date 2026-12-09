import 'package:blueflame/domain/consumption.dart';
import 'package:blueflame/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// Egyszerű, kerek havi keretek (m³) a számításokhoz: jan–dec, összesen 1 710.
const testTargets = <double>[320, 290, 220, 125, 60, 30, 25, 25, 65, 140, 190, 220];

ConsumptionModel model(List<(DateTime, double)> readings, {DateTime? today, double limit = 1729}) => ConsumptionModel(
      readings: [for (final (d, v) in readings) MeterReading(day: d, value: v)],
      monthlyTargets: testTargets,
      annualLimit: limit,
      today: today ?? DateTime(2026, 10, 4),
      discountPrice: 102,
      marketPrice: 747,
    );

void main() {
  group('gas year', () {
    test('runs from Aug 1 to Jul 31', () {
      expect(gasYearStartFor(DateTime(2026, 10, 4)), DateTime(2026, 8));
      expect(gasYearStartFor(DateTime(2026, 8, 1)), DateTime(2026, 8));
      expect(gasYearStartFor(DateTime(2026, 7, 31)), DateTime(2025, 8));
      expect(gasYearStartFor(DateTime(2027, 3, 5)), DateTime(2026, 8));
      final m = model([], today: DateTime(2027, 3, 5));
      expect(m.yearStart, DateTime(2026, 8));
      expect(m.yearEnd, DateTime(2027, 7, 31));
      expect(m.yearLength, 365);
      expect(m.yearMonths.first, DateTime(2026, 8));
      expect(m.yearMonths.last, DateTime(2027, 7));
    });

    test('only usage inside the current gas year counts', () {
      final m = model([(DateTime(2026, 7, 29), 0), (DateTime(2026, 8, 2), 40)]);
      // 4 nap, napi 10: júl. 30–31. az előző gázév, aug. 1–2. az idei → 20.
      expect(m.yearUsed, closeTo(20, 1e-9));
      expect(m.trackedStart, DateTime(2026, 8));
    });

    test('recommended cumulative starts in August', () {
      final m = model([]);
      expect(m.recommendedCumulative(DateTime(2026, 7, 31)), 0);
      expect(m.recommendedCumulative(DateTime(2026, 8, 31)), closeTo(25, 1e-9));
      expect(m.recommendedCumulative(DateTime(2026, 9, 30)), closeTo(90, 1e-9));
      expect(m.recommendedCumulative(DateTime(2027, 7, 31)), closeTo(1710, 1e-9));
    });

    test('monthly usage lists months from August to the current one', () {
      final m = model([(DateTime(2026, 7, 31), 0), (DateTime(2026, 10, 4), 65)]);
      final months = m.monthlyUsage();
      expect([for (final x in months) x.month.month], [8, 9, 10]);
      expect(months.first.recommended, 25);
      expect(months.fold<double>(0, (s, x) => s + x.used), closeTo(65, 1e-9));
    });

    test('weekly buckets start on Monday and cover the gas year so far', () {
      final m = model([]);
      final weeks = m.weeklyUsageThisYear();
      expect(weeks.first.start, DateTime(2026, 8));
      expect(weeks.last.end, DateTime(2026, 10, 4));
      for (final w in weeks.skip(1)) {
        expect(w.start.weekday, DateTime.monday);
      }
      final recSum = weeks.fold<double>(0, (s, w) => s + w.recommended);
      expect(recSum, closeTo(m.recommendedCumulative(DateTime(2026, 10, 4)), 1e-6));
    });
  });

  group('consumption', () {
    test('no readings: zero usage, no estimate', () {
      final m = model([]);
      expect(m.yearUsed, 0);
      expect(m.dataEnd, isNull);
      expect(m.estimatedYearEnd, isNull);
      expect(m.estimatedCost, isNull);
      expect(m.averageOfLastDays(7), isNull);
    });

    test('a gap between readings is spread evenly over the days', () {
      final m = model([(DateTime(2026, 10, 1), 100), (DateTime(2026, 10, 4), 106)]);
      expect(m.usageOn(DateTime(2026, 10, 1)), isNull);
      expect(m.usageOn(DateTime(2026, 10, 2)), closeTo(2, 1e-9));
      expect(m.usageOn(DateTime(2026, 10, 4)), closeTo(2, 1e-9));
      expect(m.yearUsed, closeTo(6, 1e-9));
      expect(m.averageOfLastDays(7), closeTo(2, 1e-9));
    });

    test('daily spreading is correct across the DST switch', () {
      final m = model([(DateTime(2026, 3, 28), 0), (DateTime(2026, 3, 31), 3)], today: DateTime(2026, 4, 1));
      expect(m.usageOn(DateTime(2026, 3, 29)), closeTo(1, 1e-9));
      expect(m.usageOn(DateTime(2026, 3, 30)), closeTo(1, 1e-9));
      expect(m.usageOn(DateTime(2026, 3, 31)), closeTo(1, 1e-9));
    });

    test('estimate follows recommended shape when on pace', () {
      final m0 = model([]);
      final used = m0.recommendedCumulative(DateTime(2026, 10, 4));
      final m = model([(DateTime(2026, 7, 31), 0), (DateTime(2026, 10, 4), used)]);
      expect(m.paceFactor, closeTo(1, 1e-9));
      expect(m.estimatedYearEnd, closeTo(1710, 1e-6));
      expect(m.estimatedReserve, closeTo(19, 1e-6));
      expect(m.estimatedOverLimit, 0);
    });

    test('estimate scales with the tracked pace', () {
      // Okt. 1–4. között az ajánlott dupláját fogyasztja.
      final m0 = model([]);
      final rec = m0.recommendedCumulative(DateTime(2026, 10, 4)) - m0.recommendedCumulative(DateTime(2026, 9, 30));
      final m = model([(DateTime(2026, 9, 30), 0), (DateTime(2026, 10, 4), rec * 2)]);
      expect(m.paceFactor, closeTo(2, 1e-9));
      final remainingRec = 1710 - m0.recommendedCumulative(DateTime(2026, 10, 4));
      expect(m.estimatedYearEnd, closeTo(rec * 2 + remainingRec * 2, 1e-6));
    });

    test('reading lookup before and after a day', () {
      final m = model([(DateTime(2026, 10, 1), 1), (DateTime(2026, 10, 3), 3)]);
      expect(m.readingBefore(DateTime(2026, 10, 3))!.value, 1);
      expect(m.readingAfter(DateTime(2026, 10, 1))!.value, 3);
      expect(m.readingBefore(DateTime(2026, 10, 1)), isNull);
      expect(m.hasReadingToday, isFalse);
    });
  });

  group('pricing', () {
    const p = GasPricing(limit: 1729, discountPrice: 102, marketPrice: 747);

    test('annual settlement: discounted up to the limit, market price above', () {
      expect(p.costOf(0), 0);
      expect(p.costOf(100), 100 * 102);
      expect(p.costOf(1729), 1729 * 102);
      expect(p.costOf(1829), 1729 * 102 + 100 * 747);
      expect(p.multiplier, closeTo(7.32, .01));
    });

    test('a monthly bill uses the month keret', () {
      expect(p.billFor(100, 107), 100 * 102);
      expect(p.billFor(150, 107), 107 * 102 + 43 * 747);
    });

    test('annual over-limit estimate', () {
      // Okt. 1–4.: napi 20 m³, ami jóval a keret felett van.
      final m = model([(DateTime(2026, 9, 30), 0), (DateTime(2026, 10, 4), 80)]);
      expect(m.costSoFar, 80 * 102);
      expect(m.estimatedOverLimit, greaterThan(0));
      expect(m.estimatedExtraCost, closeTo(m.estimatedOverLimit! * (747 - 102), 1e-6));
      expect(m.estimatedCost, closeTo(p.costOf(m.estimatedYearEnd!), 1e-6));
    });
  });

  group('monthly reading (havi diktálás)', () {
    test('current month within its keret is billed at the discounted price', () {
      // Okt. 1–4.: napi 2 m³ → 8 m³, az októberi keret 140 m³.
      final m = model([(DateTime(2026, 9, 30), 0), (DateTime(2026, 10, 4), 8)]);
      expect(m.monthStart, DateTime(2026, 10));
      expect(m.monthEnd, DateTime(2026, 10, 31));
      expect(m.monthKeret, 140);
      expect(m.monthUsed, closeTo(8, 1e-9));
      expect(m.monthCostSoFar, closeTo(8 * 102, 1e-6));
      final estUsed = m.estimatedCumulative(DateTime(2026, 10, 31))!;
      expect(m.estimatedMonthUsed, closeTo(estUsed, 1e-6));
      expect(m.estimatedMonthCost, closeTo(estUsed * 102, 1e-6));
      expect(m.monthReachesMarketPrice, isFalse);
    });

    test('above the month keret the bill uses the market price, refunded at settlement', () {
      // Okt. 1–4.: 200 m³ a 140 m³-es októberi keret mellett.
      final m = model([(DateTime(2026, 9, 30), 0), (DateTime(2026, 10, 4), 200)]);
      expect(m.monthCostSoFar, closeTo(140 * 102 + 60 * 747, 1e-6));
      expect(m.monthReachesMarketPrice, isTrue);
      // Éves szinten (1 729 m³) bőven belefér: az éves elszámolás mindent kedvezményesen számol.
      expect(m.costSoFar, closeTo(200 * 102, 1e-6));
      expect(m.refundSoFar, closeTo(60 * (747 - 102), 1e-6));
    });

    test('bills add up month by month across the gas year', () {
      // Aug.: 50 m³ (keret 25), szept.: 65 m³ (keret 65), okt. 1–4.: 8 m³.
      final m = model([
        (DateTime(2026, 7, 31), 0),
        (DateTime(2026, 8, 31), 50),
        (DateTime(2026, 9, 30), 115),
        (DateTime(2026, 10, 4), 123),
      ]);
      expect(m.usedInMonth(DateTime(2026, 8)), closeTo(50, 1e-9));
      expect(m.usedInMonth(DateTime(2026, 9)), closeTo(65, 1e-9));
      expect(m.billsSoFar, closeTo((25 * 102 + 25 * 747) + 65 * 102 + 8 * 102, 1e-6));
      expect(m.costSoFar, closeTo(123 * 102, 1e-6));
      expect(m.refundSoFar, closeTo(25 * (747 - 102), 1e-6));
      final bills = m.monthlyBills();
      expect(bills.map((b) => b.month), [DateTime(2026, 8), DateTime(2026, 9), DateTime(2026, 10)]);
      expect(bills[0].marketPart, closeTo(25 * 747, 1e-6));
      expect(bills[0].total, closeTo(25 * 102 + 25 * 747, 1e-6));
      expect(bills[1].marketPart, 0);
      expect(bills[2].total, closeTo(8 * 102, 1e-6));
      expect(bills.fold<double>(0, (s, b) => s + b.total), closeTo(m.billsSoFar, 1e-6));
      expect(m.estimatedBillsTotal, greaterThanOrEqualTo(m.estimatedCost!));
      expect(m.estimatedRefund, greaterThanOrEqualTo(0));
    });

    test('estimated month usage of past months equals the measured usage', () {
      final m = model([(DateTime(2026, 7, 31), 0), (DateTime(2026, 8, 31), 50), (DateTime(2026, 10, 4), 120)]);
      expect(m.estimatedUsedInMonth(DateTime(2026, 8)), closeTo(50, 1e-9));
    });

    test('a reading is priced against what the month has already used', () {
      // Okt. 1–2.: 130 m³, okt. 3–4.: további 20 m³ → 10 m³ még a 140-es kereten belül.
      final m = model([(DateTime(2026, 9, 30), 0), (DateTime(2026, 10, 2), 130), (DateTime(2026, 10, 4), 150)]);
      expect(m.readingCost(DateTime(2026, 10, 2), DateTime(2026, 10, 4), 20), closeTo(10 * 102 + 10 * 747, 1e-6));
      expect(m.readingOverKeret(DateTime(2026, 10, 2), DateTime(2026, 10, 4), 20), closeTo(10, 1e-9));
    });

    test('saved keret counts only tracked days of closed months', () {
      // Szept. 15-től követett; szept. 15–30.: 16 nap × (65/30) keret, 20 m³ fogyott.
      final m = model([(DateTime(2026, 9, 14), 0), (DateTime(2026, 9, 30), 20), (DateTime(2026, 10, 4), 30)]);
      expect(m.hasClosedTrackedMonth, isTrue);
      expect(m.savedKeret, closeTo(16 * 65 / 30 - 20, 1e-9));
    });

    test('saved keret is negative after an over-keret month', () {
      final m = model([(DateTime(2026, 8, 31), 0), (DateTime(2026, 9, 30), 100), (DateTime(2026, 10, 4), 110)]);
      expect(m.savedKeret, closeTo(65 - 100, 1e-9));
    });

    test('savings to date: closed months plus the current month so far', () {
      // Szept.: 40 m³ a 65-ös keretből (+25); okt. 1–4.: 30 m³, a 4 napra jutó keret 140×4/31.
      final m = model([(DateTime(2026, 8, 31), 0), (DateTime(2026, 9, 30), 40), (DateTime(2026, 10, 4), 70)]);
      expect(m.savedKeret, closeTo(25, 1e-9));
      expect(m.monthSavedToDate, closeTo(140 * 4 / 31 - 30, 1e-9));
      expect(m.savedToDate, closeTo(25 + 140 * 4 / 31 - 30, 1e-9));
      expect(m.monthRemainingKeret, closeTo(110, 1e-9));
      expect(m.availableThisMonth, closeTo(110 + 25, 1e-9));
      expect(m.monthOverKeret, 0);
      expect(m.monthOverCovered, 0);
    });

    test('over the month keret: the reserve covers it and the difference is refunded', () {
      // Szept.: +25 m³ tartalék; okt. 1–4.: 150 m³ a 140-es keret mellett → 10 m³ felette.
      final m = model([(DateTime(2026, 8, 31), 0), (DateTime(2026, 9, 30), 40), (DateTime(2026, 10, 4), 190)]);
      expect(m.monthOverKeret, closeTo(10, 1e-9));
      expect(m.monthOverCovered, closeTo(10, 1e-9));
      expect(m.monthRemainingKeret, 0);
      expect(m.availableThisMonth, closeTo(25, 1e-9));
      // A becslés ennél többet is túlléphet, de a visszatérítés legfeljebb a tartalékig jár.
      expect(m.estimatedMonthOverCovered, lessThanOrEqualTo(25 + 1e-9));
      expect(m.estimatedMonthRefund, closeTo(m.estimatedMonthOverCovered * (747 - 102), 1e-6));
    });

    test('no reserve: nothing covers the over-keret part', () {
      final m = model([(DateTime(2026, 9, 30), 0), (DateTime(2026, 10, 4), 150)]);
      expect(m.savedKeret, 0);
      expect(m.monthOverCovered, 0);
      expect(m.estimatedMonthRefund, 0);
    });

    test('no closed tracked month yet: nothing saved', () {
      final m = model([(DateTime(2026, 10, 1), 0), (DateTime(2026, 10, 4), 10)]);
      expect(m.hasClosedTrackedMonth, isFalse);
      expect(m.savedKeret, 0);
    });

    test('no data this month: zero so far, estimate from the pace', () {
      final m = model([(DateTime(2026, 8, 31), 0), (DateTime(2026, 9, 30), 60)]);
      expect(m.monthUsed, 0);
      expect(m.monthCostSoFar, 0);
      expect(m.estimatedMonthUsed, greaterThan(0));
    });
  });

  group('settings and official keret', () {
    test('the official monthly keret adds up to the annual limit', () {
      expect(defaultMonthlyKeretMJ.fold<double>(0, (s, v) => s + v), defaultAnnualLimitMJ);
    });

    test('MJ values are converted with the heating value', () {
      const d = AppSettings();
      expect(d.annualLimit, closeTo(63645 / 34.8, 1e-9));
      expect(d.marketPrice, closeTo(22.002 * 34.8, 1e-9));
      final s = AppSettings.fromMap({
        AppSettings.kHeatingValue: '36',
        AppSettings.kDiscountPrice: '110',
        AppSettings.kMarketPriceMJ: '25',
      });
      expect(s.annualLimit, closeTo(63645 / 36, 1e-9));
      expect(s.pricing.discountPrice, 110);
      expect(s.pricing.marketPrice, closeTo(25 * 36, 1e-9));
    });

    test('invalid stored numbers fall back to the defaults', () {
      final s = AppSettings.fromMap({AppSettings.kHeatingValue: '0', AppSettings.kAnnualLimitMJ: 'abc'});
      expect(s.heatingValue, 34.8);
      expect(s.annualLimitMJ, 63645);
    });
  });

  group('wood heating', () {
    // Okt. 28. → nov. 1. négynapos időszak (napi 10), utána napi leolvasás:
    // gázos napokon 10, a fás nov. 5–6-án 4 m³.
    ConsumptionModel woodModel(List<WoodDay> wood) => ConsumptionModel(
          readings: [
            for (final (d, v) in [
              (DateTime(2026, 10, 28), 1000.0),
              (DateTime(2026, 11, 1), 1040.0),
              (DateTime(2026, 11, 2), 1050.0),
              (DateTime(2026, 11, 3), 1060.0),
              (DateTime(2026, 11, 4), 1070.0),
              (DateTime(2026, 11, 5), 1074.0),
              (DateTime(2026, 11, 6), 1078.0),
              (DateTime(2026, 11, 7), 1088.0),
              (DateTime(2026, 11, 8), 1098.0),
              (DateTime(2026, 11, 9), 1108.0),
              (DateTime(2026, 11, 10), 1118.0),
            ])
              MeterReading(day: d, value: v),
          ],
          woodDays: wood,
          monthlyTargets: testTargets,
          annualLimit: 1729,
          today: DateTime(2026, 11, 10),
          discountPrice: 102,
          marketPrice: 747,
        );

    final wood = [
      WoodDay(day: DateTime(2026, 11, 5), hours: 8),
      WoodDay(day: DateTime(2026, 11, 6)),
      // Több napos leolvasási időszakba esik: számoljuk, de nem becsülünk rá.
      WoodDay(day: DateTime(2026, 10, 30), hours: 5),
    ];

    test('savings are measured against nearby gas-only days', () {
      final m = woodModel(wood);
      expect(m.gasBaselineFor(DateTime(2026, 11, 5)), closeTo(10, 1e-9));
      final s = m.yearWoodSavings;
      expect(s.days, 3);
      expect(s.hours, 13);
      expect(s.measuredDays, 2);
      expect(s.savedM3, closeTo(12, 1e-9));
      // Novemberben 78 m³ fogyott, +12 is a 190-es keretben marad: kedvezményes ár.
      expect(s.savedFt, closeTo(12 * 102, 1e-6));
      expect(s.avgWoodDay, closeTo(4, 1e-9));
      expect(s.avgGasDay, closeTo(10, 1e-9));
      // Csak a nov. 5-i (8 órás) nap számít: 6 m³ / 8 óra.
      expect(s.m3PerHour, closeTo(.75, 1e-9));
    });

    test('saved gas is valued by the annual settlement, not the monthly bill', () {
      final m = ConsumptionModel(
        readings: [
          for (var d = 1; d <= 20; d++) MeterReading(day: DateTime(2026, 11, d), value: d * 12.0 - (d >= 10 ? 8 : 0)),
        ],
        woodDays: [WoodDay(day: DateTime(2026, 11, 10))],
        monthlyTargets: testTargets,
        annualLimit: 1729,
        today: DateTime(2026, 11, 20),
        discountPrice: 102,
        marketPrice: 747,
      );
      // A havi keret (190) felett van, de az éves (1729) kereten belül: kedvezményes ár.
      final s = m.yearWoodSavings;
      expect(s.savedM3, closeTo(8, 1e-9));
      expect(s.savedFt, closeTo(8 * 102, 1e-6));
    });

    test('no baseline without enough gas-only days', () {
      final m = woodModel([
        for (var d = 2; d <= 10; d++) WoodDay(day: DateTime(2026, 11, d)),
      ]);
      final s = m.yearWoodSavings;
      expect(s.days, 9);
      expect(s.measuredDays, 0);
      expect(s.savedM3, 0);
      expect(s.avgWoodDay, isNull);
    });

    test('daily and weekly breakdowns carry the wood marks', () {
      final m = woodModel(wood);
      final days = m.lastDays(7);
      expect([for (final d in days) d.wood != null], [false, true, true, false, false, false, false]);
      expect(days[1].wood!.hours, 8);
      final week = m.weeklyUsageThisYear().firstWhere((w) => w.start == DateTime(2026, 11, 2));
      expect(week.woodDays, 2);
    });
  });
}
