import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../entities/category.dart';
import '../ports/id_generator.dart';
import '../ports/ledger_unit_of_work.dart';
import '../value_objects/ledger_commands.dart';
import '../value_objects/settings_policy.dart';
import 'account_service.dart';
import 'ledger_result.dart';

final class LedgerBootstrapService {
  LedgerBootstrapService(this.unitOfWork, {required this.ids});
  final LedgerUnitOfWork unitOfWork;
  final IdGenerator ids;

  Future<bool> isEmpty() => unitOfWork.run((tx) => tx.isEmpty());

  Future<Result<String, LedgerFailure>> createNewLedger(CreateLedger command) =>
      ledgerResult(
        () => unitOfWork.run((tx) async {
          if (!await tx.isEmpty()) {
            throw const RestoreTargetNotEmpty(
              'Creating a ledger requires every business and projection table to be empty.',
            );
          }
          final ledgerId = ids.generate().value;
          const policy = SettingsPolicy();
          final defaults = policy.defaults(
            ledgerId: ledgerId,
            timezone: command.timezone,
            displayCurrency: command.displayCurrency,
          );
          // Validate the whole initial set before the first mutation.
          final encoded = {
            for (final entry in defaults.entries)
              entry.key: policy.encode(
                entry.key,
                entry.value,
                allowIdentity: true,
              ),
          };
          final stamp = tx.prepareMutation([]);
          for (final entry in encoded.entries) {
            await tx.insertSetting(
              ids.generate().value,
              entry.key,
              entry.value,
              1,
              stamp,
            );
          }
          for (final kind in CategoryKind.values) {
            final (parentName, childName) = switch (kind) {
              CategoryKind.income => ('收入', '其他收入'),
              CategoryKind.expense => ('支出', '其他支出'),
              CategoryKind.transfer => ('转账', '账户转账'),
            };
            final parentId = ids.generate().value;
            await tx.insertCategory(
              parentId,
              CategoryDetails(name: parentName, kind: kind),
              stamp,
            );
            await tx.insertCategory(
              ids.generate().value,
              CategoryDetails(name: childName, kind: kind, parentId: parentId),
              stamp,
            );
          }
          if (command.firstAccount != null) {
            await createAccountInTransaction(
              tx,
              ids,
              command.firstAccount!,
              stamp: stamp,
            );
          }
          return ledgerId;
        }),
      );
}
