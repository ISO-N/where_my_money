import '../entities/ledger_data_volume.dart';

abstract interface class LedgerDataVolumeReader {
  Future<LedgerDataVolume> loadVolume();
}

abstract interface class LedgerResetStore {
  Future<void> clearAllAndVerify();
}
