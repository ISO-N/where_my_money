import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/template.dart';
import '../../../domain/services/schedule_service.dart';
import '../../../domain/value_objects/revision.dart';
import '../../controllers/ledger_controllers.dart';

final scheduleScanControllerProvider =
    NotifierProvider<ScheduleScanController, AsyncValue<ScheduleScanReport>>(
      ScheduleScanController.new,
    );

class ScheduleScanController extends Notifier<AsyncValue<ScheduleScanReport>> {
  bool _running = false;

  @override
  AsyncValue<ScheduleScanReport> build() =>
      const AsyncData(ScheduleScanReport());

  Future<void> scan() async {
    if (_running) return;
    _running = true;
    state = const AsyncLoading();
    try {
      final result = await ref.read(scheduleServiceProvider).scanDue();
      if (!ref.mounted) return;
      state = result.fold(
        success: (value) => AsyncData(value),
        failure: (error) => AsyncError(error, StackTrace.current),
      );
    } finally {
      _running = false;
    }
  }
}

final scheduleActionControllerProvider =
    NotifierProvider<ScheduleActionController, CommandState>(
      ScheduleActionController.new,
    );

class ScheduleActionController extends CommandController {
  Future<OccurrenceActionResult?> retry(Occurrence occurrence) => execute(
    () => ref.read(scheduleServiceProvider).retryOccurrence(occurrence.id),
  );

  Future<bool> skip(Occurrence occurrence) => perform(
    () => ref
        .read(scheduleServiceProvider)
        .skipOccurrence(occurrence.id, Revision(occurrence.metadata.revision)),
  );
}
