import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/exchange_rate.dart';
import '../../../domain/value_objects/manual_rate.dart';
import '../../../domain/value_objects/revision.dart';
import '../../controllers/ledger_controllers.dart';

final exchangeRateControllerProvider =
    NotifierProvider<ExchangeRateController, CommandState>(
      ExchangeRateController.new,
    );

class ExchangeRateController extends CommandController {
  Future<String?> save(ManualRate command) =>
      execute(() => ref.read(exchangeRateServiceProvider).saveManual(command));

  Future<bool> delete(ExchangeRate rate) => perform(
    () => ref
        .read(exchangeRateServiceProvider)
        .delete(rate.id, Revision(rate.metadata.revision)),
  );
}
