import '../entities/category.dart';

abstract interface class CategoryRepository {
  Future<Category?> get(CategoryId id);
  Future<List<Category>> list();
  Stream<List<Category>> watch();
}
