class CategoryModel {
  late String? categoryId;
  late String? categoryName;
  late int? parentId;

  CategoryModel({this.categoryId, this.categoryName, this.parentId});

  CategoryModel.fromJson(Map<String, dynamic> json) {
    categoryId = json['category_id']?.toString();
    categoryName = json['category_name']?.toString();
    final rawParentId = json['parent_id'];
    parentId = rawParentId is int
        ? rawParentId
        : int.tryParse(rawParentId?.toString() ?? '');
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['category_id'] = categoryId;
    data['category_name'] = categoryName;
    data['parent_id'] = parentId;
    return data;
  }
}
