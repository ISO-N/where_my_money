import 'package:material_ui/material_ui.dart';

import '../data/platform/ledger_platform.dart';
import '../ui/core/theme.dart';
import 'ledger_bootstrap.dart';
import 'ledger_store.dart';

/// Root application widget.
///
/// Widget tests inject [openLedger] to open an in-memory ledger with a fixed
/// clock instead of the Android platform channel.
class WhereMyMoneyApp extends StatelessWidget {
  const WhereMyMoneyApp({super.key, this.openLedger});

  final Future<LedgerStore> Function()? openLedger;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Where My Money',
      debugShowCheckedModeBanner: false,
      theme: buildLedgerTheme(),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const <Locale>[Locale('zh', 'CN'), Locale('en', 'US')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: LedgerBootstrap(
        openLedger:
            openLedger ??
            () => LedgerStore.open(platform: MethodChannelLedgerPlatform()),
      ),
    );
  }
}
