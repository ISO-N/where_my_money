import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';

import 'data/repositories/money_repository.dart';
import 'ui/core/theme.dart';
import 'ui/features/home/home.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.store, this.autoBackup = true});
  final MoneyRepository? store;
  final bool autoBackup;
  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return MaterialApp(
      title: kDebugMode ? 'WMM Debug' : 'Where My Money',
      debugShowCheckedModeBanner: false,
      theme: moneyTheme(
        brightness: Brightness.light,
        reducedMotion: reducedMotion,
      ),
      darkTheme: moneyTheme(
        brightness: Brightness.dark,
        reducedMotion: reducedMotion,
      ),
      themeMode: ThemeMode.system,
      themeAnimationDuration: reducedMotion
          ? Duration.zero
          : const Duration(milliseconds: 200),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('zh', 'CN')],
      home: store == null
          ? const _Startup()
          : MoneyHome(store!, autoBackup: autoBackup),
    );
  }
}

class _Startup extends StatefulWidget {
  const _Startup();
  @override
  State<_Startup> createState() => _StartupState();
}

class _StartupState extends State<_Startup> {
  late Future<MoneyRepository> opening = open();
  MoneyRepository? _repository;

  Future<MoneyRepository> open() async {
    final repository = await MoneyRepository.open();
    if (mounted) {
      _repository = repository;
    } else {
      await repository.close();
    }
    return repository;
  }

  @override
  void dispose() {
    unawaited(_repository?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<MoneyRepository>(
    future: opening,
    builder: (context, snapshot) {
      if (snapshot.hasData) return MoneyHome(snapshot.data!);
      return Scaffold(
        body: Center(
          child: snapshot.hasError
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('无法打开本地账本'),
                    if (snapshot.error is FormatException)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                        child: Text(
                          '本地记录格式或账务校验失败，请保留数据并从备份恢复后重试。',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => setState(() => opening = open()),
                      child: const Text('重试'),
                    ),
                  ],
                )
              : const CircularProgressIndicator(),
        ),
      );
    },
  );
}
