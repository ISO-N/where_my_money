import 'journal.dart';
import 'rates.dart';

enum BalanceSide { assets, liabilities, netWorth }

/// A balance translated into the report currency using the rule appropriate
/// for its side of the balance sheet. Negation is only applied to liability
/// contributions; a positive liability balance is a legitimate overpayment.
class ValuedBalance {
  const ValuedBalance._({
    required this.accountCode,
    required this.targetCode,
    required this.balance,
    required this.converted,
    required this.quote,
  });

  final String accountCode;
  final String targetCode;
  final int balance;
  final int? converted;
  final Quote? quote;

  bool get missing => converted == null;
  bool get convertedFromForeign => quote != null;
}

/// Resolve one account balance without deciding whether the caller wants a
/// current quote or a historical as-of quote. Callers supply that policy
/// through [findQuote].
ValuedBalance valueBalance({
  required String accountCode,
  required int balance,
  required String targetCode,
  required Quote? Function() findQuote,
}) {
  if (balance == 0 || accountCode == targetCode) {
    return ValuedBalance._(
      accountCode: accountCode,
      targetCode: targetCode,
      balance: balance,
      converted: balance,
      quote: null,
    );
  }
  final quote = findQuote();
  if (quote == null) {
    return ValuedBalance._(
      accountCode: accountCode,
      targetCode: targetCode,
      balance: balance,
      converted: null,
      quote: null,
    );
  }
  return ValuedBalance._(
    accountCode: accountCode,
    targetCode: targetCode,
    balance: balance,
    converted: quote.convert(balance),
    quote: quote,
  );
}

bool balanceBelongsTo(BalanceSide side, {required bool liability}) =>
    switch (side) {
      BalanceSide.assets => !liability,
      BalanceSide.liabilities => liability,
      BalanceSide.netWorth => true,
    };

int signedBalance(
  int balance, {
  required bool liability,
  required BalanceSide side,
}) => switch (side) {
  BalanceSide.assets => liability ? 0 : balance,
  BalanceSide.liabilities => liability ? -balance : 0,
  BalanceSide.netWorth => balance,
};

class AccountSummary {
  AccountSummary._(
    this.code,
    this.assets,
    this.liabilities,
    this.positions,
    this.groups,
    this.missing,
    this.dates,
    this.groupNet,
    this.incomplete,
  );

  final String code;
  final int assets, liabilities;
  final Map<String, Position> positions;
  final Map<String, List<String>> groups;
  final Set<String> missing, dates, incomplete;
  final Map<String, int> groupNet;

  factory AccountSummary(Journal data, String? currency) {
    final code = currency ?? data.base;
    final positions = data.positions();
    final groups = <String, List<String>>{};
    final missing = <String>{};
    final dates = <String>{};
    var assets = 0, liabilities = 0;
    final groupNet = <String, int>{};
    final incomplete = <String>{};
    for (final MapEntry(key: id, value: account) in data.accounts.entries) {
      if (currency != null && account.code != currency) continue;
      (groups[account.group] ??= []).add(id);
      if (!account.includeInAssets) continue;
      final valued = valueBalance(
        accountCode: account.code,
        balance: positions[id]!.value,
        targetCode: code,
        findQuote: () => data.quote(account.code),
      );
      if (valued.missing) {
        missing.add(account.code);
        incomplete.add(account.group);
        continue;
      }
      if (valued.quote case final quote?) {
        dates.add('${account.code} ${quote.day}');
      }
      final balance = valued.converted!;
      groupNet[account.group] = (groupNet[account.group] ?? 0) + balance;
      final liability = account.type.isLiability;
      assets += signedBalance(
        balance,
        liability: liability,
        side: BalanceSide.assets,
      );
      liabilities += signedBalance(
        balance,
        liability: liability,
        side: BalanceSide.liabilities,
      );
    }
    return AccountSummary._(
      code,
      assets,
      liabilities,
      Map.unmodifiable(positions),
      Map.unmodifiable(
        groups.map(
          (group, ids) => MapEntry(group, List<String>.unmodifiable(ids)),
        ),
      ),
      Set.unmodifiable(missing),
      Set.unmodifiable(dates),
      Map.unmodifiable(groupNet),
      Set.unmodifiable(incomplete),
    );
  }
}
