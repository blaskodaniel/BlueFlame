import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import 'charts.dart';
import 'common.dart';

/// A havi kedvezményes keret (jelleggörbe) kártyája: összeg, a limithez mért
/// eltérés, és a hónapok oszlopai gázév sorrendben, az aktuális hónap kiemelve.
/// A Limit oldalon és a Havi keret szerkesztőjében is ez látszik.
class KeretCurveCard extends StatelessWidget {
  const KeretCurveCard({
    super.key,
    required this.valuesM3,
    required this.order,
    required this.currentIndex,
    required this.heatingValue,
    required this.annualLimit,
    this.title = 'Havi keretek összesen',
  });

  /// Havi keret m³-ben, naptári hónap szerint indexelve (0 = január).
  final List<double> valuesM3;

  /// A hónapok megjelenítési sorrendje (gázév: augusztustól júliusig).
  final List<int> order;
  final int currentIndex;
  final double heatingValue;

  /// Az éves keret m³-ben.
  final double annualLimit;
  final String title;

  @override
  Widget build(BuildContext context) {
    final sum = valuesM3.fold<double>(0, (s, v) => s + v);
    final free = annualLimit - sum;
    return Panel(
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: sans(13, color: AppColors.muted)),
                    Text.rich(TextSpan(children: [
                      TextSpan(text: Fmt.m3(sum), style: mono(34, letterSpacing: -1, height: 1.15)),
                      TextSpan(text: ' m³', style: sans(14, color: AppColors.muted)),
                    ])),
                    Text('${Fmt.m3(sum * heatingValue)} MJ · ${Fmt.decimal(heatingValue)} MJ/m³', style: sans(12, color: AppColors.muted)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('limit ${Fmt.m3(annualLimit)} m³', style: sans(12, color: AppColors.muted)),
                  Text('havi átlag ${Fmt.m3(annualLimit / 12)} m³', style: sans(12, color: AppColors.muted)),
                  if (free.round() != 0)
                    Text(
                      free > 0 ? '${Fmt.m3(free)} m³-rel a limit alatt' : '${Fmt.m3(-free)} m³-rel a limit felett',
                      style: sans(12, weight: FontWeight.w700, color: free > 0 ? AppColors.accent : AppColors.warn),
                    )
                  else
                    Text('= az éves limit', style: sans(12, weight: FontWeight.w700, color: AppColors.accent)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          UsageBars(
            height: 60,
            gap: 5,
            radius: 4,
            showRecommended: false,
            baseDelayMs: 150,
            stepDelayMs: 50,
            valueLabelSize: 9,
            labelStyle: sans(10, color: AppColors.muted),
            bars: [
              for (final i in order)
                BarDatum(value: valuesM3[i], label: Fmt.monthInitials[i], valueLabel: Fmt.m3(valuesM3[i]), highlight: i == currentIndex),
            ],
          ),
        ],
      ),
    );
  }
}
