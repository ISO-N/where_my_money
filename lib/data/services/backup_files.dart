import 'package:flutter_file_dialog/flutter_file_dialog.dart';

abstract class BackupFiles {
  const BackupFiles();
  Future<String?> pick();
  Future<bool> save(String source, String name);
}

class DeviceBackupFiles extends BackupFiles {
  const DeviceBackupFiles();
  @override
  Future<String?> pick() => FlutterFileDialog.pickFile(
    params: const OpenFileDialogParams(dialogType: OpenFileDialogType.document),
  );
  @override
  Future<bool> save(String source, String name) async =>
      await FlutterFileDialog.saveFile(
        params: SaveFileDialogParams(sourceFilePath: source, fileName: name),
      ) !=
      null;
}
