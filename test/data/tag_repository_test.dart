import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/ledger_failure.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';

import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;

  setUp(() async {
    ledger = await openTestLedger();
  });

  tearDown(() => ledger.close());

  Future<int> createGroup(String name) =>
      ledger.store.tags.createGroup(TagGroupDraft(name: name));

  Future<int> createTag(int groupId, String name) =>
      ledger.store.tags.createTag(TagDraft(groupId: groupId, name: name));

  test('creates groups and tags with counts and management order', () async {
    final work = await createGroup('工作');
    final scene = await createGroup('场景');
    final trip = await createTag(work, '出差');
    final private = await createTag(work, '私人');
    final meetup = await createTag(scene, '聚会');

    final groups = await ledger.store.tags.loadGroups();
    expect(groups.map((summary) => summary.group.name), <String>['工作', '场景']);
    expect(groups.map((summary) => summary.tagCount), <int>[2, 1]);

    final tags = await ledger.store.tags.loadTags();
    expect(tags.map((tag) => tag.id), <int>[trip, private, meetup]);
    expect(tags.first.groupName, '工作');
    expect(tags.first.sortOrder, 0);
    expect(tags[1].sortOrder, 1);

    final found = await ledger.store.tags.findTag(meetup);
    expect(found?.name, '聚会');
    expect(found?.groupName, '场景');
    expect(await ledger.store.tags.findTag(9999), isNull);

    final sceneTags = await ledger.store.tags.loadTags(groupId: scene);
    expect(sceneTags.map((tag) => tag.id), <int>[meetup]);
    final workTags = await ledger.store.tags.loadTags(groupId: work);
    expect(workTags.map((tag) => tag.id), <int>[trip, private]);
  });

  test('renames groups and tags while keeping identity', () async {
    final group = await createGroup('工作');
    final tag = await createTag(group, '出差');

    await ledger.store.tags.updateGroup(group, ' 出行 ');
    await ledger.store.tags.updateTag(
      tag,
      TagUpdate(groupId: group, name: '走访'),
    );

    final groups = await ledger.store.tags.loadGroups();
    expect(groups.single.group.name, '出行');
    final found = await ledger.store.tags.findTag(tag);
    expect(found?.id, tag);
    expect(found?.name, '走访');
  });

  test('names are unique across the whole ledger and match NFC', () async {
    final work = await createGroup('工作');
    final scene = await createGroup('场景');
    await createTag(work, '出差');
    await ledger.store.tags.setTagHidden(
      (await ledger.store.tags.loadTags()).single.id,
      true,
    );

    await expectLater(
      ledger.store.tags.createTag(TagDraft(groupId: scene, name: ' 出差 ')),
      throwsA(
        isA<LedgerFailure>()
            .having(
              (failure) => failure.kind,
              'kind',
              LedgerFailureKind.validation,
            )
            .having(
              (failure) => failure.fieldErrors['name'],
              'fieldErrors[name]',
              contains('同名'),
            ),
      ),
    );
    await expectLater(
      ledger.store.tags.createTag(TagDraft(groupId: scene, name: 'Cafe\u0301')),
      completes,
    );
    await expectLater(
      ledger.store.tags.createTag(TagDraft(groupId: scene, name: 'Caf\u00e9')),
      throwsA(isA<LedgerFailure>()),
    );

    // Group names use their own naming scope, so a tag may share the name.
    await expectLater(
      ledger.store.tags.createTag(TagDraft(groupId: work, name: '场景')),
      completes,
    );
    await expectLater(
      ledger.store.tags.createTag(TagDraft(groupId: work, name: '场景')),
      throwsA(isA<LedgerFailure>()),
    );
  });

  test('case variants are distinct names', () async {
    final group = await createGroup('工作');
    await createTag(group, 'Work');
    await expectLater(createTag(group, 'work'), completes);
  });

  test('editing keeps its own name without a duplicate error', () async {
    final group = await createGroup('工作');
    final tag = await createTag(group, '出差');
    await ledger.store.tags.updateTag(
      tag,
      TagUpdate(groupId: group, name: '出差'),
    );
    await ledger.store.tags.updateGroup(group, '工作');
    expect((await ledger.store.tags.findTag(tag))?.name, '出差');
  });

  test('empty names are rejected for groups and tags', () async {
    await expectLater(createGroup('   '), throwsA(isA<LedgerFailure>()));
    final group = await createGroup('工作');
    await expectLater(createTag(group, '  '), throwsA(isA<LedgerFailure>()));
  });

  test('creating a tag fails when its group was deleted', () async {
    final group = await createGroup('工作');
    await ledger.store.tags.deleteGroup(group);
    await expectLater(
      createTag(group, '出差'),
      throwsA(
        isA<LedgerFailure>()
            .having(
              (failure) => failure.kind,
              'kind',
              LedgerFailureKind.validation,
            )
            .having(
              (failure) => failure.fieldErrors['groupId'],
              'fieldErrors[groupId]',
              isNotNull,
            ),
      ),
    );
  });

  test('group counts include hidden tags', () async {
    final group = await createGroup('工作');
    final tag = await createTag(group, '出差');
    await ledger.store.tags.setTagHidden(tag, true);
    final groups = await ledger.store.tags.loadGroups();
    expect(groups.single.tagCount, 1);
    expect((await ledger.store.tags.loadTags()).single.hidden, isTrue);
    await ledger.store.tags.setTagHidden(tag, false);
    expect((await ledger.store.tags.loadTags()).single.hidden, isFalse);
  });

  test('findGroup returns the stored group', () async {
    final group = await createGroup('工作');
    final found = await ledger.store.tags.findGroup(group);
    expect(found?.name, '工作');
    expect(found?.nameKey, '工作');
    expect(await ledger.store.tags.findGroup(999), isNull);
  });
}
