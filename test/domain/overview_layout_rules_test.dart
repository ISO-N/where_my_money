import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/overview_dashboard.dart';
import 'package:where_my_money/domain/services/overview_layout_rules.dart';

OverviewLayout layoutOf(List<OverviewComponent> components) =>
    OverviewLayout(components: components);

OverviewComponent component(
  OverviewComponentType type, {
  String? id,
  OverviewHeight height = OverviewHeight.regular,
  Map<String, int> params = const <String, int>{},
}) {
  return OverviewComponent(
    id: id ?? type.name,
    type: type,
    height: height,
    params: params,
  );
}

void main() {
  final today = DateTime.utc(2026, 3, 15);

  group('读取计划推导', () {
    test('空布局不发起任何读取', () {
      final plan = OverviewLayoutRules.plan(
        layout: OverviewLayout.empty,
        today: today,
      );
      expect(plan.needsRead, isFalse);
      expect(plan.kinds, isEmpty);
      expect(plan.recentLimit, 0);
    });

    test('多个组件的需求取并集且只读一次', () {
      final plan = OverviewLayoutRules.plan(
        layout: layoutOf(<OverviewComponent>[
          component(OverviewComponentType.monthOverview),
          component(OverviewComponentType.expenseRanking),
          component(OverviewComponentType.assetsSummary),
        ]),
        today: today,
      );
      expect(plan.kinds, <OverviewDataKind>{
        OverviewDataKind.flowFacts,
        OverviewDataKind.balanceFacts,
      });
      // Both flow components are served by the same facts read.
      expect(plan.needs(OverviewDataKind.flowFacts), isTrue);
    });

    test('依赖闭包补齐净值走势需要的流量事实', () {
      final plan = OverviewLayoutRules.plan(
        layout: layoutOf(<OverviewComponent>[
          component(OverviewComponentType.netWorthTrend),
        ]),
        today: today,
      );
      expect(plan.kinds, <OverviewDataKind>{
        OverviewDataKind.balanceFacts,
        OverviewDataKind.flowFacts,
      });
    });

    test('组件参数折叠进读取范围', () {
      final plan = OverviewLayoutRules.plan(
        layout: layoutOf(<OverviewComponent>[
          component(
            OverviewComponentType.flowTrend,
            params: const <String, int>{'months': 12},
          ),
          component(
            OverviewComponentType.recentTransactions,
            id: 'recent',
            params: const <String, int>{'limit': 10},
          ),
        ]),
        today: today,
      );
      expect(plan.flowTrendMonths, 12);
      expect(plan.startLocalDate, '2025-04-01');
      expect(plan.endLocalDate, '2026-03-31');
      expect(plan.recentLimit, 10);
    });

    test('参数被限制在允许范围内', () {
      final plan = OverviewLayoutRules.plan(
        layout: layoutOf(<OverviewComponent>[
          component(
            OverviewComponentType.flowTrend,
            params: const <String, int>{'months': 999},
          ),
        ]),
        today: today,
      );
      expect(plan.flowTrendMonths, OverviewLayoutRules.maxMonths);
    });

    test('月桶序列以当前月收尾', () {
      final buckets = OverviewLayoutRules.monthBuckets(today: today, months: 3);
      expect(
        <String>[for (final bucket in buckets) bucket.key],
        <String>['2026-01', '2026-02', '2026-03'],
      );
    });
  });

  group('布局归一化', () {
    test('丢弃未知类型、缺少标识与重复标识的组件', () {
      const raw = <String, Object?>{
        'version': 1,
        'components': <Object?>[
          <String, Object?>{'id': 'a', 'type': 'monthOverview'},
          <String, Object?>{'id': '', 'type': 'flowTrend'},
          <String, Object?>{'type': 'flowTrend'},
          <String, Object?>{'id': 'a', 'type': 'assetsSummary'},
          <String, Object?>{'id': 'b', 'type': 'unknownType'},
          <String, Object?>{'id': 'c', 'type': 'assetsSummary'},
        ],
      };
      final layout = OverviewLayout.decode(
        '{"version":1,"components":'
        '[{"id":"a","type":"monthOverview"},'
        '{"id":"","type":"flowTrend"},'
        '{"type":"flowTrend"},'
        '{"id":"a","type":"assetsSummary"},'
        '{"id":"b","type":"unknownType"},'
        '{"id":"c","type":"assetsSummary"}]}',
      )!;
      expect(
        <String>[for (final component in layout.components) component.id],
        <String>['a', 'c'],
      );
      expect(raw['version'], 1);
    });

    test('越界尺寸与参数被限制', () {
      final layout = OverviewLayout.decode(
        '{"version":1,"components":'
        '[{"id":"a","type":"flowTrend","height":"tall",'
        '"params":{"months":999,"limit":0}}]}',
      )!;
      expect(
        layout.components.single.params['months'],
        OverviewLayoutRules.maxMonths,
      );
      expect(layout.components.single.params.containsKey('limit'), isFalse);
      expect(layout.components.single.height, OverviewHeight.tall);
    });

    test('无法解析或更高版本回退默认', () {
      expect(OverviewLayout.decode(null), isNull);
      expect(OverviewLayout.decode(''), isNull);
      expect(OverviewLayout.decode('not json'), isNull);
      expect(OverviewLayout.decode('[]'), isNull);
      expect(OverviewLayout.decode('{"version":99,"components":[]}'), isNull);
    });

    test('等于默认布局时不保留多余数据', () {
      final defaults = OverviewLayout.defaultLayout;
      expect(defaults.isDefault, isTrue);
      expect(defaults.encode(), isNot(contains('collapsed')));
      expect(
        OverviewLayout.empty.copyWith(collapsed: true).encode(),
        contains('collapsed'),
      );
      expect(
        defaults.copyWith(components: const <OverviewComponent>[]).isDefault,
        isFalse,
      );
    });

    test('往返编解码保持顺序、尺寸与参数', () {
      final layout = layoutOf(<OverviewComponent>[
        component(
          OverviewComponentType.flowTrend,
          height: OverviewHeight.tall,
          params: const <String, int>{'months': 12},
        ),
        component(OverviewComponentType.recentTransactions, id: 'recent'),
      ]);
      final decoded = OverviewLayout.decode(layout.encode())!;
      expect(
        <String>[for (final c in decoded.components) c.id],
        <String>['flowTrend', 'recent'],
      );
      expect(decoded.components.first.height, OverviewHeight.tall);
      expect(decoded.components.first.params['months'], 12);
    });
  });

  group('布局编辑', () {
    test('新增组件放在末尾并使用默认参数', () {
      final layout = OverviewLayoutRules.add(
        OverviewLayout.empty,
        OverviewComponentType.flowTrend,
      );
      expect(layout.components.single.id, 'flowTrend');
      expect(layout.components.single.param('months'), 6);
      final again = OverviewLayoutRules.add(
        layout,
        OverviewComponentType.flowTrend,
      );
      expect(
        <String>[for (final component in again.components) component.id],
        <String>['flowTrend', 'flowTrend2'],
      );
    });

    test('复制组件生成独立实例并紧跟在原组件之后', () {
      final layout = OverviewLayoutRules.duplicate(
        OverviewLayout.defaultLayout,
        'month',
      );
      final index = layout.components.indexWhere(
        (OverviewComponent component) => component.id == 'month',
      );
      expect(
        layout.components[index + 1].type,
        OverviewComponentType.monthOverview,
      );
      expect(layout.components[index + 1].id, isNot('month'));
      expect(
        layout.components,
        hasLength(OverviewLayout.defaultLayout.components.length + 1),
      );
    });

    test('上移与下移保持其余组件相对顺序', () {
      final layout = OverviewLayoutRules.move(
        OverviewLayout.defaultLayout,
        'progress',
        -1,
      );
      expect(
        <String>[for (final component in layout.components) component.id],
        <String>[
          'assets',
          'progress',
          'month',
          'ranking',
          'recent',
          'calendar',
        ],
      );
      final boundary = OverviewLayoutRules.move(layout, 'assets', -1);
      expect(boundary.encode(), layout.encode());
    });

    test('删除组件不影响其余顺序', () {
      final layout = OverviewLayoutRules.remove(
        OverviewLayout.defaultLayout,
        'month',
      );
      expect(layout.components, hasLength(5));
      expect(
        layout.components.map((OverviewComponent component) => component.id),
        isNot(contains('month')),
      );
    });

    test('高度档位与参数可在布局里更新', () {
      final tall = OverviewLayoutRules.setHeight(
        OverviewLayout.defaultLayout,
        'assets',
        OverviewHeight.tall,
      );
      expect(tall.components.first.height, OverviewHeight.tall);
      final params = OverviewLayoutRules.setParam(tall, 'assets', 'limit', 999);
      expect(
        params.components.first.params['limit'],
        OverviewLayoutRules.maxLimit,
      );
    });

    test('缺少的组件类型按显示顺序给出', () {
      final missing = OverviewLayoutRules.missingTypes(
        OverviewLayout.defaultLayout,
      );
      expect(missing, isNot(contains(OverviewComponentType.assetsSummary)));
      expect(missing, contains(OverviewComponentType.flowTrend));
      expect(missing, contains(OverviewComponentType.netWorthTrend));
    });
  });
}
