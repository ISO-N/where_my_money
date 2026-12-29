import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../data/repositories/app_update_repository.dart';

class UpdateViewModel extends ChangeNotifier {
  UpdateViewModel(this.repository) {
    repository.addListener(_changed);
  }
  final AppUpdateRepository repository;
  Timer? _poll;

  void _changed() => notifyListeners();

  void setActive(bool active) {
    _poll?.cancel();
    _poll = null;
    if (!active) return;
    unawaited(repository.refreshDownload());
    _poll = Timer.periodic(const Duration(seconds: 1), (_) {
      if (repository.download?.active == true) {
        unawaited(repository.refreshDownload());
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    repository.removeListener(_changed);
    super.dispose();
  }
}
