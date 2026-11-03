import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models.dart';
import '../../providers.dart';
import '../widgets/common.dart';
import '../widgets/keret_curve.dart';
import '../widgets/motion.dart';

/// A havi kedvezményes keret (jelleggörbe) szerkesztése m³-ben.
///
/// A keret MJ-ben tárolódik; a mezők a fűtőértékkel átszámolt, kerekített
/// m³-t mutatják. Csak az átírt hónapok kapnak új MJ-értéket, így a hivatalos
/// értékek nem torzulnak a kerekítéstől.
class MonthlyScreen extends ConsumerStatefulWidget {
  const MonthlyScreen({super.key});

  @override
  ConsumerState<MonthlyScreen> createState() => _MonthlyScreenState();
}

class _MonthlyScreenState extends ConsumerState<MonthlyScreen> {
  final _controllers = List.generate(12, (_) => TextEditingController());
  bool _loaded = false;

  /// A betöltött (vagy visszaállított) MJ-értékek és a hozzájuk tartozó mezőszövegek.
  List<double> _mj = [...defaultMonthlyKeretMJ];
  List<String> _initialText = List.filled(12, '');

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  /// A mezők szerinti MJ-értékek: az át nem írt hónapok az eredeti MJ-t tartják.
  List<double> _effectiveMJ(double heatingValue) => [
        for (var i = 0; i < 12; i++)
          _controllers[i].text == _initialText[i] ? _mj[i] : (double.tryParse(_controllers[i].text) ?? 0) * heatingValue,
      ];

  void _fill(List<double> mj, double heatingValue) {
    _mj = [...mj];
    _initialText = [for (final v in mj) (v / heatingValue).round().toString()];
    for (var i = 0; i < 12; i++) {
      _controllers[i].text = _initialText[i];
    }
  }

  Future<void> _save(double heatingValue) async {
    await ref.read(repositoryProvider).saveMonthlyTargets(_effectiveMJ(heatingValue));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Havi keret mentve')));
    _close();
  }

  void _close() => context.canPop() ? context.pop() : context.go('/beallitasok');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ConsumptionBuilder(builder: (context, m) {
          final hv = m.heatingValue;
          if (!_loaded) {
            _fill(ref.read(monthlyTargetsProvider).value ?? defaultMonthlyKeretMJ, hv);
            _loaded = true;
          }
          final mj = _effectiveMJ(hv);
          final values = [for (final v in mj) v / hv];
          final current = m.today.month - 1;
          // Gázév sorrend: augusztustól júliusig (naptári hónap indexek).
          final order = [for (final mo in m.yearMonths) mo.month - 1];
          return Column(
            children: [
              BackHeader(title: 'Havi kedvezményes keret', subtitle: 'Jelleggörbe, augusztustól júliusig (m³)', onBack: _close),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  children: [
                    Rise(
                      child: KeretCurveCard(
                        valuesM3: values,
                        order: order,
                        currentIndex: current,
                        heatingValue: hv,
                        annualLimit: m.annualLimit,
                      ),
                    ),
                    const SizedBox(height: 12),
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 171 / 60,
                      children: [
                        for (final (pos, i) in order.indexed)
                          Rise(
                            delayMs: 100 + pos * 45,
                            child: _MonthField(
                              name: Fmt.monthNames[i],
                              controller: _controllers[i],
                              current: i == current,
                              onChanged: () => setState(() {}),
                            ),
                          ),
                      ],
                    ),
                    Center(
                      child: TextButton(
                        onPressed: () => setState(() => _fill(defaultMonthlyKeretMJ, hv)),
                        style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                        child: Text('Hivatalos értékek visszaállítása', style: sans(14, color: AppColors.muted)),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: PrimaryButton(label: 'Mentés', onPressed: () => _save(hv)),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _MonthField extends StatelessWidget {
  const _MonthField({required this.name, required this.controller, required this.current, required this.onChanged});

  final String name;
  final TextEditingController controller;
  final bool current;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0x1AFFFFFF)));
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
      decoration: BoxDecoration(
        color: AppColors.surface1,
        border: Border.all(color: current ? AppColors.accent : AppColors.line),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          // A mértékegység (m³) a fejlécben szerepel, így a hónapnév teljes hosszában elfér.
          Expanded(
            child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(13.5, weight: FontWeight.w700, color: current ? AppColors.accent : AppColors.text)),
          ),
          SizedBox(
            width: 60,
            height: 44,
            child: Semantics(
              label: '$name kedvezményes kerete m³-ben',
              child: TextField(
                controller: controller,
                onChanged: (_) => onChanged(),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                textAlign: TextAlign.right,
                style: mono(17),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                  filled: true,
                  fillColor: AppColors.surface2,
                  enabledBorder: border,
                  focusedBorder: border.copyWith(borderSide: const BorderSide(color: AppColors.accent, width: 1.5)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
