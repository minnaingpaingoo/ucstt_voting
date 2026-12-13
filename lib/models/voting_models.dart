/// Pads numeric segments so codes like 'CO2' sort before 'CO10'.
String naturalCodeSortKey(String s) => s.replaceAllMapped(
      RegExp(r'\d+'),
      (m) => m.group(0)!.padLeft(6, '0'),
    );

class CategoryModel {
  final String id;
  final String name;
  final String code;

  const CategoryModel({
    required this.id,
    required this.name,
    this.code = '',
  });

  factory CategoryModel.fromMap(String id, Map<String, dynamic> data) {
    return CategoryModel(
      id: id,
      name: (data['CategoryName'] as String?) ??
          (data['Name'] as String?) ??
          id,
      code: (data['CategoryCode'] as String?) ??
          (data['Code'] as String?) ??
          '',
    );
  }

  Map<String, dynamic> toMap() => {
        'Id': id,
        'Name': name,
        'Code': code,
      };
}

class SelectionModel {
  final String id;
  final String name;
  final String code;
  final String image;
  final String details;
  final bool isVisible;
  final bool isActive;
  final int votes;

  const SelectionModel({
    required this.id,
    required this.name,
    required this.code,
    this.image = '',
    this.details = '',
    this.isVisible = true,
    this.isActive = true,
    this.votes = 0,
  });

  factory SelectionModel.fromMap(String id, Map<String, dynamic> data) {
    return SelectionModel(
      id: id,
      name: (data['Name'] as String?) ?? '',
      code: (data['Code'] as String?) ?? '',
      image: (data['Image'] as String?) ?? '',
      details: (data['Details'] as String?) ?? '',
      isVisible: (data['isVisible'] as bool?) ?? true,
      isActive: (data['isActive'] as bool?) ?? true,
      votes: (data['Votes'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toMap() => {
        'Id': id,
        'Name': name,
        'Code': code,
        'Image': image,
        'Details': details,
        'isVisible': isVisible,
        'isActive': isActive,
        'Votes': votes,
      };
}

class JudgeModel {
  final String uid;
  final String name;
  final String email;
  final List<String> assignedCategories;

  const JudgeModel({
    required this.uid,
    required this.name,
    required this.email,
    this.assignedCategories = const [],
  });

  factory JudgeModel.fromMap(String uid, Map<String, dynamic> data) {
    return JudgeModel(
      uid: uid,
      name: (data['name'] as String?) ?? (data['Name'] as String?) ?? '',
      email: (data['email'] as String?) ?? (data['Email'] as String?) ?? '',
      assignedCategories:
          List<String>.from(data['assignedCategories'] as List? ?? const []),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'email': email.trim().toLowerCase(),
        'role': 'judge',
        'assignedCategories': assignedCategories,
      };
}
