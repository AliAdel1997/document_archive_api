import 'package:flutter/material.dart';

/// وصف نوع قائمة مرجعية في الواجهة (يقابل LookupConfig في الخادم).
class LookupKind {
  const LookupKind({
    required this.basePath,
    required this.title,
    required this.singular,
    required this.codeLabel,
    required this.codeRequired,
    required this.icon,
  });

  final String basePath;

  /// اسم القائمة بالجمع: "التبويبات".
  final String title;

  /// اسم العنصر بالمفرد: "التبويب".
  final String singular;

  final String codeLabel;
  final bool codeRequired;
  final IconData icon;

  static const classifications = LookupKind(
    basePath: '/classifications',
    title: 'التبويبات',
    singular: 'التبويب',
    codeLabel: 'رمز التبويب',
    codeRequired: true,
    icon: Icons.account_tree_outlined,
  );

  static const banks = LookupKind(
    basePath: '/banks',
    title: 'المصارف',
    singular: 'المصرف',
    codeLabel: 'رقم الحساب',
    codeRequired: false,
    icon: Icons.account_balance_outlined,
  );
}

/// عنصر واحد في قائمة مرجعية (تبويب أو مصرف).
class LookupItem {
  const LookupItem({
    required this.id,
    required this.code,
    required this.name,
    required this.isActive,
    this.usageCount = 0,
  });

  final String id;
  final String code;
  final String name;
  final bool isActive;
  final int usageCount;

  /// النص المعروض في القوائم: "2-1-1 - رواتب الموظفين" أو الاسم فقط.
  String get label => code.isEmpty ? name : '$code - $name';

  factory LookupItem.fromJson(Map<String, dynamic> json) {
    return LookupItem(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      isActive: json['isActive'] != false,
      usageCount: int.tryParse(json['usageCount']?.toString() ?? '') ?? 0,
    );
  }
}
