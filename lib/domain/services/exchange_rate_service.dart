import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/ids/id_generator.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../entities/exchange_rate.dart';
import '../ports/ledger_unit_of_work.dart';
import '../repositories/exchange_rate_repository.dart';
import '../value_objects/currency.dart';
import '../value_objects/ledger_validation.dart';
import '../value_objects/manual_rate.dart';
import '../value_objects/positive_rational.dart';
import '../value_objects/revision.dart';
import 'ledger_result.dart';

final class ExchangeRateService {
  const ExchangeRateService(
    this.unitOfWork, {
    required this.ids,
    required this.reads,
  });
  final LedgerUnitOfWork unitOfWork;
  final IdGenerator ids;
  final ExchangeRateRepository reads;

  Future<List<ExchangeRate>> list({bool includeDeleted = false}) =>
      reads.list(includeDeleted: includeDeleted);
  Stream<List<ExchangeRate>> watch({bool includeDeleted = false}) =>
      reads.watch(includeDeleted: includeDeleted);
  Future<ExchangeRate?> get(String id) {
    UuidV7.parse(id);
    return reads.get(id);
  }

  Future<Result<String, LedgerFailure>> saveManual(
    ManualRate command,
  ) => ledgerResult(
    () => unitOfWork.run((tx) async {
      Currency(command.baseCurrency);
      Currency(command.quoteCurrency);
      if (command.baseCurrency == command.quoteCurrency ||
          command.source != 'manual') {
        throw const ValidationFailure(
          'Only manual quotes for distinct currencies are accepted.',
          field: 'rate',
        );
      }
      if (command.quotedAt < 0 ||
          command.note.runes.length > 1000 ||
          command.note.contains(String.fromCharCode(0)) ||
          command.sourceRef?.contains(String.fromCharCode(0)) == true) {
        throw const ValidationFailure(
          'Invalid quote timestamp, note or source reference.',
          field: 'rate',
        );
      }
      final ratio = PositiveRational.parse(command.decimalRate);
      if (command.id == null && command.expectedRevision != null) {
        throw const ValidationFailure(
          'Updating a quote requires its ID.',
          field: 'id',
        );
      }
      final id = command.id ?? ids.generate().value;
      UuidV7.parse(id);
      final old = await tx.exchangeRate(id);
      final expected = command.expectedRevision;
      if (expected == null && old != null || expected != null && old == null) {
        throw const RevisionConflict('Quote has changed or no longer exists.');
      }
      if (old != null) requireRevision(old.metadata, expected!);
      final stamp = tx.prepareMutation([if (old != null) old.metadata]);
      final next = ExchangeRate(
        metadata:
            old?.metadata ??
            RowMetadata(
              id: id,
              createdAt: stamp.timeMs,
              updatedAt: stamp.timeMs,
              revision: 1,
            ),
        baseCurrency: command.baseCurrency,
        quoteCurrency: command.quoteCurrency,
        ratio: ratio,
        quotedAt: command.quotedAt,
        source: 'manual',
        sourceRef: command.sourceRef,
        note: command.note,
      );
      if (old == null) {
        await tx.insertExchangeRate(next, stamp);
      } else {
        await tx.updateExchangeRate(next, expected!, stamp);
      }
      return id;
    }),
  );

  Future<Result<void, LedgerFailure>> delete(String id, Revision expected) =>
      ledgerResult(
        () => unitOfWork.run((tx) async {
          UuidV7.parse(id);
          final old = await tx.exchangeRate(id);
          if (old == null) throw const RevisionConflict('Quote is missing.');
          requireRevision(old.metadata, expected);
          await tx.deleteExchangeRate(
            old,
            expected,
            tx.prepareMutation([old.metadata]),
          );
        }),
      );
}
