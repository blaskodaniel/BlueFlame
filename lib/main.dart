import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'core/reminders.dart';
import 'core/theme.dart';
import 'providers.dart';
import 'router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'hu';
  await initializeDateFormatting('hu');
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  final reminders = ReminderService.instance;
  await reminders.init();
  // Az emlékeztetőre koppintva a rögzítés képernyő nyílik meg.
  reminders.onOpen = () => router.push(recordLocation());
  final launched = await reminders.launchedFromNotification();
  runApp(const ProviderScope(child: KeklangApp()));
  if (launched) WidgetsBinding.instance.addPostFrameCallback((_) => router.push(recordLocation()));
}

class KeklangApp extends ConsumerStatefulWidget {
  const KeklangApp({super.key});

  @override
  ConsumerState<KeklangApp> createState() => _KeklangAppState();
}

class _KeklangAppState extends ConsumerState<KeklangApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Leolvasás mentése vagy a beállítás változása után újraütemezünk, hogy
    // aznap már ne jöjjön emlékeztető.
    ref.listenManual(reminderInputsProvider, (_, _) => _syncReminder(), fireImmediately: true);
    // Visszatéréskor is: közben új nap kezdődhetett.
    _lifecycle = AppLifecycleListener(onResume: _syncReminder);
  }

  void _syncReminder() {
    final inputs = ref.read(reminderInputsProvider);
    if (inputs == null) return;
    ReminderService.instance.sync(enabled: inputs.enabled, minutes: inputs.minutes, lastReading: inputs.lastReading);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Kékláng',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      routerConfig: router,
      locale: const Locale('hu'),
      supportedLocales: const [Locale('hu')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}
