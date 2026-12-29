import 'package:image_picker/image_picker.dart';

enum PhotoSource { camera, gallery }

class ReceiptPhotoService {
  const ReceiptPhotoService();

  Future<String?> pick(PhotoSource source) async {
    final image = await ImagePicker().pickImage(
      source: source == PhotoSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxWidth: 2560,
      maxHeight: 2560,
    );
    return image?.path;
  }
}
