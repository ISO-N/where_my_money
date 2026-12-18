import '../../core/text/name_normalizer.dart';
import '../entities/tag.dart';

void validateTagDetails(TagDetails details) {
  validateName(details.name);
}
