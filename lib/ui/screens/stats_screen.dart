import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/consumption.dart';
import '../../domain/dates.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';

enum _Period { week, month, year }

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  _Period _period = _Period.month;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ConsumptionBuilder(builder: (context, m) {
        final peak = _peakDay(m);
        return ListView(
          padding: const EdgeInsets.only(bottom: 20),
          children: [
            const ScreenTitle('Statisztika'),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Column(
                children: [
                  _Segmented(value: _period, onChanged: (p) => setState(() => _period = p)),
                  const SizedBox(height: 12),
                  Rise(key: ValueKey(_period), child: _PeriodChart(model: m, period: _period)),
                  const SizedBox(height: 12),
                  Rise(delayMs: 150, child: _MonthlyChart(model: m)),
                  const SizedBox(height: 12),
                  Rise(delayMs: 220, child: _BillsChart(model: m)),
                  const SizedBox(height: 12),
                  Rise(delayMs: 260, child: _WoodCard(model: m)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Rise(
                          delayMs: 300,
                          child: StatTile(
                            label: 'Csúcsnap',
                            value: peak == null ? '—' : Fmt.m3One(peak.used!),
                            unit: 'm³',
                            footer: peak == null ? 'nincs adat' : Fmt.shortDate(peak.day),
                            valueColor: AppColors.warn,
                            valueSize: 22,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Rise(
                          delayMs: 380,
                          child: StatTile(
                            label: 'Gázévben összesen',
                            value: Fmt.m3(m.yearUsed),
                            unit: 'm³',
                            footer: '${Fmt.shortDate(m.yearStart)} óta',
                            valueColor: AppColors.accent,
                            valueSize: 22,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      }),
    );
  }

  DailyUsage? _peakDay(ConsumptionModel m) {
    final days = switch (_period) {
      _Period.week => m.lastDays(7),
      _Period.month => m.lastDays(30),
      _Period.year => m.lastDays(daysBetween(m.yearStart, m.today) + 1),
    };
    DailyUsage? best;
    for (final d in days) {
      if (d.used != null && (best == null || d.used! > best.used!)) best = d;
    }
    return best;
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.value, required this.onChanged});

  final _Period value;
  final ValueChanged<_Period> onChanged;

  @override
  Widget build(BuildContext context) {
    const labels = {_Period.week: 'Hét', _Period.month: 'Hónap', _Period.year: 'Év'};
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface1,
        border: Border.all(color: AppColors.line),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          for (final p in _Period.values) ...[
            if (p != _Period.week) const SizedBox(width: 4),
            Expanded(
              child: Semantics(
                selected: p == value,
                button: true,
                child: Material(
                  color: p == value ? AppColors.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onChanged(p),
                    child: SizedBox(
                      height: 44,
                      child: Center(
                        child: Text(labels[p]!, style: sans(14, weight: FontWeight.w700, color: p == value ? AppColors.onAccent : AppColors.muted)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PeriodChart extends StatelessWidget {
  const _PeriodChart({required this.model, required this.period});

  final ConsumptionModel model;
  final _Period period;

  @override
  Widget build(BuildContext context) {
    final List<BarDatum> bars;
    final String title;
    final String startLabel;
    final String endLabel;
    final String periodName;
    switch (period) {
      case _Period.week || _Period.month:
        final week = period == _Period.week;
        final days = model.lastDays(week ? 7 : 30);
        title = week ? 'Elmúlt 7 nap, naponta' : 'Elmúlt 30 nap, naponta';
        periodName = week ? '7 nap' : '30 nap';
        bars = [
          for (var i = 0; i < days.length; i++)
            BarDatum(
              value: days[i].used,
              recommended: days[i].recommended,
              highlight: i == days.length - 1,
              label: week ? Fmt.weekdayInitials[days[i].day.weekday - 1] : null,
              // Csak a heti nézetben fér ki minden oszlop fölé a napi érték.
              valueLabel: week && days[i].used != null ? Fmt.m3One(days[i].used!) : null,
              wood: days[i].wood != null,
            ),
        ];
        startLabel = Fmt.shortDate(days.first.day);
        endLabel = Fmt.shortDate(days.last.day);
      case _Period.year:
        final weeks = model.weeklyUsageThisYear();
        title = 'Gázév, hetente';
        periodName = 'Gázév eddig';
        bars = [
          for (var i = 0; i < weeks.length; i++)
            BarDatum(
              value: weeks[i].used,
              recommended: weeks[i].recommended,
              highlight: i == weeks.length - 1,
              wood: weeks[i].woodDays > 0,
            ),
        ];
        startLabel = Fmt.shortDate(weeks.first.start);
        endLabel = Fmt.shortDate(weeks.last.end);
    }

    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        children: [
          _CardHeader(title: title, legend: [
            LegendItem(swatch: const DashedLine(color: AppColors.text), label: period == _Period.year ? 'heti keret' : 'napi keret'),
            LegendItem(
              swatch: Container(width: 8, height: 8, decoration: BoxDecoration(color: AppColors.warn, borderRadius: BorderRadius.circular(2))),
              label: 'felette',
            ),
            if (bars.any((b) => b.wood)) const LegendItem(swatch: WoodIcon(size: 11), label: 'fa is'),
          ]),
          const SizedBox(height: 8),
          _PeriodSummary(name: periodName, bars: bars),
          const SizedBox(height: 12),
          UsageBars(height: 146, bars: bars, gap: bars.length > 31 ? 2 : 3, stepDelayMs: bars.length > 31 ? 12 : 25),
          if (period != _Period.week) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [Text(startLabel, style: sans(11, color: AppColors.muted)), Text(endLabel, style: sans(11, color: AppColors.muted))],
            ),
          ],
        ],
      ),
    );
  }
}

/// Az időszak összegzése a diagram fölött: elfogyasztott mennyiség, a keret
/// ugyanazokra a napokra, és a különbség (zöld: megspórolva, borostyán: felette).
/// Csak azokat a napokat/heteket számolja, amelyekre van mért adat.
class _PeriodSummary extends StatelessWidget {
  const _PeriodSummary({required this.name, required this.bars});

  final String name;
  final List<BarDatum> bars;

  @override
  Widget build(BuildContext context) {
    final measured = bars.where((b) => b.value != null);
    if (measured.isEmpty) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Text('$name: nincs mért adat', style: sans(12.5, color: AppColors.muted)),
      );
    }
    final used = measured.fold<double>(0, (s, b) => s + b.value!);
    final keret = measured.fold<double>(0, (s, b) => s + (b.recommended ?? 0));
    final diff = keret - used;
    final saved = diff >= 0;
    return Align(
      alignment: Alignment.centerLeft,
      child: Text.rich(
        TextSpan(style: sans(12.5, color: AppColors.muted), children: [
          TextSpan(text: '$name: '),
          TextSpan(text: '${Fmt.m3(used)} m³', style: mono(12.5, color: AppColors.text)),
          const TextSpan(text: ' · keret: '),
          TextSpan(text: '${Fmt.m3(keret)} m³', style: mono(12.5, color: AppColors.text)),
          const TextSpan(text: ' · '),
          TextSpan(
            text: saved ? '+${Fmt.m3(diff)} m³ megspórolva' : '${Fmt.m3(-diff)} m³ felette',
            style: sans(12.5, weight: FontWeight.w700, color: saved ? AppColors.save : AppColors.warn),
          ),
        ]),
      ),
    );
  }
}

/// Kártyacím jobbra igazított jelmagyarázattal; keskeny kijelzőn tördelődik.
class _CardHeader extends StatelessWidget {
  const _CardHeader({required this.title, required this.legend});

  final String title;
  final List<Widget> legend;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          Text(title, style: sans(15, weight: FontWeight.w700)),
          Wrap(spacing: 10, runSpacing: 4, children: legend),
        ],
      ),
    );
  }
}

/// A gázév eddigi havi számlái (havi diktálás): az oszlop a számla összege, a
/// vonal a teljes havi keret kedvezményes ára. A vonal feletti (borostyán)
/// oszlopok hónapjában a keret feletti rész piaci áron került a számlára.
class _BillsChart extends StatelessWidget {
  const _BillsChart({required this.model});

  final ConsumptionModel model;

  @override
  Widget build(BuildContext context) {
    final bills = model.monthlyBills();
    final total = bills.fold<double>(0, (s, b) => s + b.total);
    final market = bills.fold<double>(0, (s, b) => s + b.marketPart);
    final refund = model.refundSoFar;
    final maxV = bills.fold<double>(0, (m, b) => math.max(m, math.max(b.total, b.keretCost)));
    final top = maxV <= 0 ? 1.0 : maxV;
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        children: [
          _CardHeader(title: 'Havi számlák (gázév)', legend: [
            LegendItem(swatch: Container(width: 14, height: 2, color: AppColors.text), label: 'keret ára'),
            LegendItem(
              swatch: Container(width: 8, height: 8, decoration: BoxDecoration(color: AppColors.warn, borderRadius: BorderRadius.circular(2))),
              label: 'piaci áron is',
            ),
          ]),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(style: sans(12.5, color: AppColors.muted), children: [
                const TextSpan(text: 'Eddig fizetve: '),
                TextSpan(text: Fmt.ft(total), style: mono(12.5, color: AppColors.text)),
                if (market > 0) ...[
                  const TextSpan(text: ' · ebből piaci áron: '),
                  TextSpan(text: Fmt.ft(market), style: mono(12.5, color: AppColors.warn)),
                ],
                if (refund > 0) ...[
                  const TextSpan(text: ' · várhatóan visszajár: '),
                  TextSpan(text: Fmt.ft(refund), style: sans(12.5, weight: FontWeight.w700, color: AppColors.save)),
                ],
              ]),
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < bills.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _BillRow(bill: bills[i], top: top, current: i == bills.length - 1, delayMs: 350 + i * 70),
          ],
        ],
      ),
    );
  }
}

/// Egy hónap sávja: hónapnév, a számla sávja a keret árának jelölőjével, és
/// a teljes összeg forintban.
class _BillRow extends StatelessWidget {
  const _BillRow({required this.bill, required this.top, required this.current, required this.delayMs});

  final MonthBill bill;

  /// A legnagyobb ábrázolt érték (a sáv teljes szélessége).
  final double top;
  final bool current;
  final int delayMs;

  @override
  Widget build(BuildContext context) {
    final over = bill.marketPart > 0;
    final color = over
        ? AppColors.warn
        : current
            ? AppColors.accent
            : AppColors.accent.withValues(alpha: .28 + (bill.total / top) * .3);
    final month = Fmt.monthShort[bill.month.month - 1];
    return Semantics(
      label: '$month: ${Fmt.ft(bill.total)}${current ? ', eddig' : ''}',
      excludeSemantics: true,
      child: Row(
        children: [
          SizedBox(
            width: 38,
            child: Text(month, style: sans(12, weight: current ? FontWeight.w700 : FontWeight.w400, color: current ? AppColors.text : AppColors.muted)),
          ),
          Expanded(
            child: SizedBox(
              height: 20,
              child: LayoutBuilder(builder: (context, c) {
                final w = c.maxWidth;
                return Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.centerLeft,
                  children: [
                    Container(height: 12, decoration: BoxDecoration(color: AppColors.track, borderRadius: BorderRadius.circular(4))),
                    Grow(
                      horizontal: true,
                      delayMs: delayMs,
                      child: Container(
                        width: bill.total <= 0 ? 0 : (bill.total / top * w).clamp(3.0, w),
                        height: 12,
                        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
                      ),
                    ),
                    Positioned(
                      left: (bill.keretCost / top * w).clamp(0.0, w) - 1,
                      top: 0,
                      bottom: 0,
                      child: Container(width: 2, decoration: BoxDecoration(color: AppColors.text, borderRadius: BorderRadius.circular(1))),
                    ),
                  ],
                );
              }),
            ),
          ),
          SizedBox(
            width: 92,
            child: Text(
              Fmt.ft(bill.total),
              textAlign: TextAlign.right,
              style: mono(12, color: over ? AppColors.warn : current ? AppColors.accent : AppColors.text),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fűtés fával a gázévben: fás napok, órák és a becsült megtakarítás a közeli,
/// csak gázos napokhoz képest.
class _WoodCard extends StatelessWidget {
  const _WoodCard({required this.model});

  final ConsumptionModel model;

  @override
  Widget build(BuildContext context) {
    final w = model.yearWoodSavings;
    final muted = sans(12.5, color: AppColors.muted);
    final Widget body;
    if (w.days == 0) {
      body = Text('Még nincs fás nap. A leolvasás rögzítésekor jelölheted, ha aznap fával is fűtöttél.', style: muted);
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(TextSpan(style: muted, children: [
            TextSpan(text: '${w.days} fás nap', style: mono(12.5, color: AppColors.text)),
            if (w.hours > 0) ...[
              const TextSpan(text: ' · '),
              TextSpan(text: Fmt.hours(w.hours), style: mono(12.5, color: AppColors.text)),
            ],
          ])),
          const SizedBox(height: 10),
          if (w.measuredDays == 0)
            Text(
              'A megtakarítás becsléséhez egymást követő napokon kell leolvasni, és a fás nap körül '
              'kell lennie legalább ${ConsumptionModel.woodBaselineMinDays} csak gázos napnak is.',
              style: muted,
            )
          else ...[
            Text('Becsült megtakarítás', style: muted),
            const SizedBox(height: 2),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 10,
              children: [
                Text('≈ ${Fmt.m3One(w.savedM3)} m³', style: mono(24, letterSpacing: -.5, color: w.savedM3 >= 0 ? AppColors.save : AppColors.warn)),
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text('≈ ${Fmt.ft(w.savedFt)}', style: mono(14, color: w.savedFt >= 0 ? AppColors.save : AppColors.warn)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _WoodRow(label: 'Gázos napokon', value: '${Fmt.m3One(w.avgGasDay!)} m³/nap'),
            _WoodRow(label: 'Fás napokon', value: '${Fmt.m3One(w.avgWoodDay!)} m³/nap', color: AppColors.wood),
            if (w.m3PerHour != null) _WoodRow(label: '1 óra fa', value: '≈ ${Fmt.decimal((w.m3PerHour! * 100).round() / 100)} m³ gáz'),
            const SizedBox(height: 8),
            Text(
              '${w.measuredDays} fás nap alapján, a ±${ConsumptionModel.woodBaselineWindow} napon belüli, csak gázos napokhoz mérve. '
              'Csak azok a napok számítanak, amelyek előtti napon is volt leolvasás.',
              style: sans(11, color: AppColors.muted),
            ),
          ],
        ],
      );
    }
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        children: [
          _CardHeader(title: 'Fűtés fával (gázév)', legend: const [LegendItem(swatch: WoodIcon(size: 11), label: 'fás nap')]),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: body),
        ],
      ),
    );
  }
}

class _WoodRow extends StatelessWidget {
  const _WoodRow({required this.label, required this.value, this.color = AppColors.text});

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: sans(12.5, color: AppColors.muted))),
          Text(value, style: mono(12.5, color: color)),
        ],
      ),
    );
  }
}

class _MonthlyChart extends StatelessWidget {
  const _MonthlyChart({required this.model});

  final ConsumptionModel model;

  @override
  Widget build(BuildContext context) {
    final used = model.monthlyUsage();
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        children: [
          _CardHeader(title: 'Havi fogyasztás (gázév)', legend: [
            LegendItem(swatch: Container(width: 14, height: 2, color: AppColors.text), label: 'havi keret'),
          ]),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: Text('felül: elfogyasztott / havi keret, m³', style: sans(11, color: AppColors.muted)),
          ),
          const SizedBox(height: 10),
          UsageBars(
            height: 156,
            gap: 6,
            radius: 6,
            solidRecommended: true,
            baseDelayMs: 300,
            stepDelayMs: 70,
            labelStyle: sans(10, color: AppColors.muted),
            bars: [
              for (var i = 0; i < used.length; i++)
                BarDatum(
                  value: used[i].used,
                  recommended: used[i].recommended,
                  label: Fmt.monthShort[used[i].month.month - 1],
                  valueLabel: Fmt.m3(used[i].used),
                  valueSubLabel: '/${Fmt.m3(used[i].recommended)}',
                  highlight: i == used.length - 1,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
