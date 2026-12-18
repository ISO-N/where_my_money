import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../entities/category.dart';
import '../ports/id_generator.dart';
import '../ports/ledger_unit_of_work.dart';
import '../value_objects/ledger_commands.dart';
import '../value_objects/settings_policy.dart';
import 'account_service.dart';
import 'ledger_result.dart';

final class _PresetChild {
  const _PresetChild(this.name, this.iconKey);
  final String name;
  final String iconKey;
}

final class _PresetCategory {
  const _PresetCategory({
    required this.kind,
    required this.name,
    required this.iconKey,
    required this.colorArgb,
    required this.children,
  });
  final CategoryKind kind;
  final String name;
  final String iconKey;
  final int colorArgb;
  final List<_PresetChild> children;
}

const List<_PresetCategory> _categoryPresets = [
  _PresetCategory(
    kind: CategoryKind.expense,
    name: '餐饮',
    iconKey: 'food',
    colorArgb: 0xFFFF8F00,
    children: [_PresetChild('三餐', 'food'), _PresetChild('饮品零食', 'cafe')],
  ),
  _PresetCategory(
    kind: CategoryKind.expense,
    name: '交通',
    iconKey: 'transport',
    colorArgb: 0xFF1E88E5,
    children: [
      _PresetChild('公共交通', 'transport'),
      _PresetChild('打车加油', 'taxi_fuel'),
    ],
  ),
  _PresetCategory(
    kind: CategoryKind.expense,
    name: '购物',
    iconKey: 'shopping',
    colorArgb: 0xFFD81B60,
    children: [
      _PresetChild('日用百货', 'shopping'),
      _PresetChild('服饰数码', 'fashion_tech'),
    ],
  ),
  _PresetCategory(
    kind: CategoryKind.expense,
    name: '居住',
    iconKey: 'housing',
    colorArgb: 0xFF6D4C41,
    children: [
      _PresetChild('房租物业', 'housing'),
      _PresetChild('水电网费', 'utilities'),
    ],
  ),
  _PresetCategory(
    kind: CategoryKind.expense,
    name: '医疗健康',
    iconKey: 'health',
    colorArgb: 0xFFE53935,
    children: [_PresetChild('看病买药', 'health')],
  ),
  _PresetCategory(
    kind: CategoryKind.expense,
    name: '娱乐社交',
    iconKey: 'leisure',
    colorArgb: 0xFF8E24AA,
    children: [
      _PresetChild('休闲娱乐', 'entertainment'),
      _PresetChild('人情往来', 'gifts'),
    ],
  ),
  _PresetCategory(
    kind: CategoryKind.expense,
    name: '其他支出',
    iconKey: 'other',
    colorArgb: 0xFF757575,
    children: [_PresetChild('杂项', 'other')],
  ),
  _PresetCategory(
    kind: CategoryKind.income,
    name: '工作收入',
    iconKey: 'work',
    colorArgb: 0xFF4CAF50,
    children: [_PresetChild('工资薪金', 'salary'), _PresetChild('奖金补贴', 'gifts')],
  ),
  _PresetCategory(
    kind: CategoryKind.income,
    name: '投资理财',
    iconKey: 'investment_income',
    colorArgb: 0xFF00897B,
    children: [_PresetChild('利息分红', 'dividend')],
  ),
  _PresetCategory(
    kind: CategoryKind.income,
    name: '其他收入',
    iconKey: 'refund',
    colorArgb: 0xFF546E7A,
    children: [_PresetChild('退款/杂项', 'refund')],
  ),
  _PresetCategory(
    kind: CategoryKind.transfer,
    name: '资金流转',
    iconKey: 'transfer',
    colorArgb: 0xFF3949AB,
    children: [
      _PresetChild('账户互转', 'transfer'),
      _PresetChild('信用卡还款', 'repayment'),
    ],
  ),
  _PresetCategory(
    kind: CategoryKind.transfer,
    name: '其他转账',
    iconKey: 'other',
    colorArgb: 0xFF5E35B1,
    children: [_PresetChild('杂项转账', 'transfer')],
  ),
];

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
          final rootOrders = <CategoryKind, int>{};
          for (final preset in _categoryPresets) {
            final rootSortOrder = rootOrders[preset.kind] ?? 0;
            rootOrders[preset.kind] = rootSortOrder + 1;
            final parentId = ids.generate().value;
            await tx.insertCategory(
              parentId,
              CategoryDetails(
                name: preset.name,
                kind: preset.kind,
                iconKey: preset.iconKey,
                colorArgb: preset.colorArgb,
                sortOrder: rootSortOrder,
              ),
              stamp,
            );
            for (
              var childIndex = 0;
              childIndex < preset.children.length;
              childIndex++
            ) {
              final child = preset.children[childIndex];
              await tx.insertCategory(
                ids.generate().value,
                CategoryDetails(
                  name: child.name,
                  kind: preset.kind,
                  parentId: parentId,
                  iconKey: child.iconKey,
                  colorArgb: preset.colorArgb,
                  sortOrder: childIndex,
                ),
                stamp,
              );
            }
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
