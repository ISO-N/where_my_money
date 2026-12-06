import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/database/ledger_database_exceptions.dart';
import '../data/database/ledger_database_opener.dart';
import '../domain/models/ledger_failure.dart';
import '../ui/core/widgets.dart';
import 'ledger_shell.dart';
import 'ledger_store.dart';

/// Opens the ledger and shows loading, failure and ready states.
class LedgerBootstrap extends StatefulWidget {
  const LedgerBootstrap({super.key, required this.openLedger});

  final Future<LedgerStore> Function() openLedger;

  @override
  State<LedgerBootstrap> createState() => _LedgerBootstrapState();
}

class _LedgerBootstrapState extends State<LedgerBootstrap> {
  LedgerStore? _store;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    final store = _store;
    if (store != null) {
      store.close();
    }
    super.dispose();
  }

  Future<void> _open() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final store = await widget.openLedger();
      if (!mounted) {
        await store.close();
        return;
      }
      setState(() {
        _store = store;
        _loading = false;
      });
      // Scanning starts only after the ledger opened and every migration
      // committed. A failed pass keeps the ledger usable and stays retryable
      // through the next startup, resume or due timer trigger.
      unawaited(store.scheduler.runOnce());
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.account_balance_wallet, size: 56),
              const SizedBox(height: 16),
              Text(
                'Where My Money',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 24),
              const CircularProgressIndicator(),
              const SizedBox(height: 12),
              const Text('正在打开账本…'),
            ],
          ),
        ),
      );
    }

    final store = _store;
    if (store != null) {
      return LedgerShell(store: store);
    }

    final error = _error;
    if (error is LedgerVersionTooNewException) {
      return Scaffold(
        appBar: AppBar(title: const Text('需要升级应用')),
        body: ErrorView(
          message: '该账本由更高版本的应用创建，当前版本无法打开。',
          details: <String>[
            '账本版本：${error.fileVersion}，当前支持：${error.supportedVersion}',
            '原账本数据已保留。请升级应用后重试。',
          ],
          onRetry: _open,
        ),
      );
    }
    if (error is LedgerOpenException) {
      return Scaffold(
        appBar: AppBar(title: const Text('账本打开失败')),
        body: ErrorView(
          message: error.message,
          details: const <String>['原账本文件已保留，解决问题后可重新尝试。'],
          onRetry: _open,
        ),
      );
    }
    if (error is LedgerFailure) {
      return Scaffold(
        appBar: AppBar(title: const Text('账本打开失败')),
        body: ErrorView(message: error.message, onRetry: _open),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('账本打开失败')),
      body: ErrorView(message: '无法打开本地账本，请重试。', onRetry: _open),
    );
  }
}
