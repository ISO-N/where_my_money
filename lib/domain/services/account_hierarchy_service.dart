import '../../core/errors/app_failure.dart';
import '../entities/account.dart';
import '../entities/account_snapshot.dart';
import '../entities/valuation.dart';
import 'valuation_service.dart';

final class AccountGroupBalanceSummary {
  const AccountGroupBalanceSummary({
    required this.liveChildCount,
    required this.statisticsChildCount,
    required this.byOriginalCurrency,
    required this.valued,
  });

  final int liveChildCount;
  final int statisticsChildCount;
  final Map<String, BigInt> byOriginalCurrency;
  final ValuedAmount valued;
}

AccountGroupBalanceSummary summarizeAccountGroupBalance({
  required AccountHierarchy hierarchy,
  required Account group,
  required ValuationService valuation,
  required ValuationSnapshot quotes,
}) {
  if (!group.isGroup || group.parentId != null) {
    throw const ValidationFailure(
      'Aggregate balance requires a top-level group account.',
      field: 'account',
    );
  }
  final children = hierarchy.childrenOf(group.id);
  final items = <ValuationItem>[];
  final originals = <String, BigInt>{};
  var statisticsCount = 0;
  for (final child in children) {
    if (!child.isLeaf) {
      throw const IntegrityFailure('A group child must be a leaf account.');
    }
    final projection = hierarchy.projectionOf(child.id);
    if (projection == null) {
      throw const IntegrityFailure(
        'A live group child is missing its balance projection.',
      );
    }
    if (child.details.includeInStatistics) statisticsCount++;
    final amount = BigInt.from(projection.balanceMinor);
    originals[child.details.currencyCode] =
        (originals[child.details.currencyCode] ?? BigInt.zero) + amount;
    items.add(
      ValuationItem(
        itemId: child.id,
        currency: child.details.currencyCode,
        amountMinor: amount,
      ),
    );
  }
  return AccountGroupBalanceSummary(
    liveChildCount: children.length,
    statisticsChildCount: statisticsCount,
    byOriginalCurrency: Map.unmodifiable(originals),
    valued: valuation.value(items, quotes),
  );
}
