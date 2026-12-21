import 'package:drift/drift.dart' show QueryRow, Variable;

import '../../core/errors/app_failure.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../domain/entities/account_snapshot.dart';
import '../../domain/entities/attachment.dart';
import '../../domain/entities/gallery_item.dart';
import '../../domain/entities/logical_transaction.dart';
import '../../domain/repositories/ledger_queries.dart';
import '../../domain/value_objects/gallery_query.dart';
import '../../domain/value_objects/revision.dart';
import '../../domain/value_objects/transaction_query.dart';
import '../local/app_database.dart' show AppDatabase;
import '../local/dao/ledger_dao.dart';
import 'drift_ledger_repositories.dart';
import 'drift_transaction_filter.dart';

final class DriftLedgerQueries implements LedgerQueries {
  const DriftLedgerQueries(this.database);
  final AppDatabase database;

  Stream<void> _changes() => database
      .customSelect(
        'SELECT 1',
        readsFrom: {
          database.transactions,
          database.transactionCategories,
          database.appSettings,
          database.transactionTags,
          database.tags,
          database.transactionAttachments,
        },
      )
      .watch()
      .map((_) {});

  @override
  Stream<Page<LogicalTransaction>> watchTransactions(TransactionQuery query) =>
      _changes().asyncMap((_) => transactions(query));
  @override
  Future<Page<LogicalTransaction>> transactions(
    TransactionQuery query,
  ) => database.transaction(() async {
    final filter = await buildTransactionFilterSql(database, query);
    final rows = await database
        .customSelect(
          'SELECT t.* FROM transactions t WHERE ${filter.where} ORDER BY t.occurred_at DESC, t.id DESC LIMIT ?',
          variables: [...filter.variables, Variable(query.limit + 1)],
        )
        .get();
    return _page(rows.map(readTransaction).toList(), query.limit, (t) => t);
  });

  @override
  Stream<LogicalTransaction?> watchTransaction(String id) {
    UuidV7.parse(id);
    return database
        .customSelect(
          'SELECT * FROM transactions WHERE id = ?',
          variables: [Variable(id)],
          readsFrom: {database.transactions},
        )
        .watch()
        .map((rows) => rows.isEmpty ? null : readTransaction(rows.single));
  }

  @override
  Stream<List<AccountWithBalance>> watchAccounts(AccountQuery query) =>
      DriftAccountRepository(database).watchHierarchy().map((hierarchy) {
        final rows = <AccountWithBalance>[];
        for (final account in hierarchy.accounts) {
          if (account.kind != 'leaf') continue;
          if (!query.includeHidden && hierarchy.isEffectivelyHidden(account)) {
            continue;
          }
          if (query.ids.isNotEmpty && !query.ids.contains(account.id)) {
            continue;
          }
          final projection = hierarchy.projectionOf(account.id);
          if (projection == null) {
            throw const IntegrityFailure(
              'Leaf account is missing its balance projection.',
            );
          }
          rows.add(AccountWithBalance(account, projection));
        }
        return rows;
      });

  @override
  Stream<Page<AccountPosting>> watchAccountPostings(
    String accountId,
    TransactionQuery query,
  ) => _changes().asyncMap((_) => accountPostings(accountId, query));
  @override
  Future<Page<AccountPosting>> accountPostings(
    String accountId,
    TransactionQuery query,
  ) => database.transaction(() async {
    UuidV7.parse(accountId);
    final filter = await buildTransactionFilterSql(database, query);
    final rows = await database
        .customSelect(
          'SELECT t.*, p.currency_code AS posting_currency, p.delta_minor, p.leg FROM account_postings p JOIN transactions t ON t.id = p.transaction_id WHERE p.account_id = ? AND ${filter.where} ORDER BY t.occurred_at DESC, t.id DESC LIMIT ?',
          variables: [
            Variable(accountId),
            ...filter.variables,
            Variable(query.limit + 1),
          ],
        )
        .get();
    final items = rows.map((row) {
      final t = readTransaction(row);
      return AccountPosting(
        transaction: t,
        accountId: accountId,
        currencyCode: row.read<String>('posting_currency'),
        deltaMinor: row.read<int>('delta_minor'),
        direction: switch (t.details.kind) {
          TransactionKind.opening => PostingDirection.opening,
          TransactionKind.income => PostingDirection.income,
          TransactionKind.expense => PostingDirection.expense,
          TransactionKind.transfer =>
            row.read<String>('leg') == 'counter'
                ? PostingDirection.transferIn
                : PostingDirection.transferOut,
        },
      );
    }).toList();
    return _page(items, query.limit, (p) => p.transaction);
  });

  @override
  Stream<GalleryPage> watchGallery(GalleryQuery query) =>
      _changes().asyncMap((_) => gallery(query));

  @override
  Future<GalleryPage> gallery(GalleryQuery query) =>
      database.transaction(() async {
        final filter = await buildTransactionFilterSql(
          database,
          query.filter,
          includeCursor: false,
        );
        final clauses = [
          filter.where,
          'a.deleted_at IS NULL',
          'a.purged_at IS NULL',
        ];
        final variables = <Variable<Object>>[...filter.variables];
        final cursor = query.cursor;
        if (cursor != null) {
          clauses.add(
            '(t.occurred_at < ? OR (t.occurred_at = ? AND '
            '(t.id < ? OR (t.id = ? AND (a.sort_order > ? OR '
            '(a.sort_order = ? AND a.id > ?))))))',
          );
          variables.addAll([
            Variable(cursor.occurredAt),
            Variable(cursor.occurredAt),
            Variable(cursor.transactionId),
            Variable(cursor.transactionId),
            Variable(cursor.sortOrder),
            Variable(cursor.sortOrder),
            Variable(cursor.attachmentId),
          ]);
        }
        final rows = await database
            .customSelect(
              'SELECT t.*, '
              'a.id AS attachment_id, '
              'a.original_name AS attachment_original_name, '
              'a.media_type AS attachment_media_type, '
              'a.byte_length AS attachment_byte_length, '
              'a.sha256 AS attachment_sha256, '
              'a.width_px AS attachment_width_px, '
              'a.height_px AS attachment_height_px, '
              'a.sort_order AS attachment_sort_order, '
              'a.purged_at AS attachment_purged_at, '
              'a.created_at AS attachment_created_at, '
              'a.updated_at AS attachment_updated_at, '
              'a.deleted_at AS attachment_deleted_at, '
              'a.revision AS attachment_revision, '
              '(SELECT COUNT(*) FROM transaction_attachments c '
              'WHERE c.transaction_id = t.id AND c.deleted_at IS NULL) '
              'AS live_attachment_count '
              'FROM transactions t '
              'JOIN transaction_attachments a ON a.transaction_id = t.id '
              'WHERE ${clauses.join(' AND ')} '
              'ORDER BY t.occurred_at DESC, t.id DESC, '
              'a.sort_order ASC, a.id ASC LIMIT ?',
              variables: [...variables, Variable(query.limit + 1)],
            )
            .get();
        final more = rows.length > query.limit;
        final items = rows.take(query.limit).map(_readGalleryItem).toList();
        final last = items.isEmpty ? null : items.last;
        return GalleryPage(
          items,
          more && last != null
              ? GalleryCursor(
                  occurredAt: last.transaction.details.occurredAt,
                  transactionId: last.transaction.id,
                  sortOrder: last.attachment.sortOrder,
                  attachmentId: last.attachment.id,
                )
              : null,
        );
      });

  GalleryItem _readGalleryItem(QueryRow row) {
    final transaction = readTransaction(row);
    return GalleryItem(
      transaction: transaction,
      attachment: Attachment(
        metadata: RowMetadata(
          id: row.read<String>('attachment_id'),
          createdAt: row.read<int>('attachment_created_at'),
          updatedAt: row.read<int>('attachment_updated_at'),
          deletedAt: row.readNullable<int>('attachment_deleted_at'),
          revision: row.read<int>('attachment_revision'),
        ),
        transactionId: transaction.id,
        originalName: row.read<String>('attachment_original_name'),
        mediaType: row.read<String>('attachment_media_type'),
        byteLength: row.read<int>('attachment_byte_length'),
        sha256: row.read<String>('attachment_sha256'),
        widthPx: row.read<int>('attachment_width_px'),
        heightPx: row.read<int>('attachment_height_px'),
        sortOrder: row.read<int>('attachment_sort_order'),
        purgedAt: row.readNullable<int>('attachment_purged_at'),
      ),
      liveAttachmentCount: row.read<int>('live_attachment_count'),
    );
  }

  Page<T> _page<T>(
    List<T> rows,
    int limit,
    LogicalTransaction Function(T) transaction,
  ) {
    final more = rows.length > limit;
    final items = rows.take(limit).toList();
    final last = items.isEmpty ? null : transaction(items.last);
    return Page(
      items,
      more && last != null
          ? TransactionCursor(last.details.occurredAt, last.id)
          : null,
    );
  }
}
