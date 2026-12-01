/// هذا الملف يحتوي على تحقق بسيط للمدخلات القادمة من الـ API.
class Validators {
  /// نوع المستند الذي يحمل بيانات صك. ثابت واحد بدل تكرار النص العربي:
  /// خطأ إملائي في نسخة واحدة كان سيكسر المقارنة بصمت.
  static const String paymentDocumentType = 'مستند صرف';
  static const Set<String> allowedDocumentTypes = {
    paymentDocumentType,
    'مستند قيد',
  };
  static const Set<String> allowedUserRoles = {
    'admin',
    'accountant',
    'viewer',
  };

  /// يتحقق من بيانات تسجيل الدخول.
  static List<String> validateLoginBody(Map<String, dynamic> body) {
    final errors = <String>[];

    final username = body['username']?.toString().trim() ?? '';
    final password = body['password']?.toString().trim() ?? '';

    if (username.isEmpty) {
      errors.add('اسم المستخدم مطلوب');
    }

    if (password.isEmpty) {
      errors.add('كلمة المرور مطلوبة');
    }

    return errors;
  }

  /// يتحقق من بيانات اليومية قبل الإنشاء أو التحديث.
  static final _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  /// يتحقق إن النص معرّف UUID صالح.
  static bool isUuid(String value) => _uuidPattern.hasMatch(value);

  static List<String> validateJournalBody(Map<String, dynamic> body) {
    final errors = <String>[];

    final fiscalYear = _toInt(body['fiscalYear']);
    final month = _toInt(body['month']);
    final journalNumber = _toInt(body['journalNumber']);
    final documentTitle = body['documentTitle']?.toString().trim() ?? '';
    final documentType = body['documentType']?.toString().trim() ?? '';
    final documentNumber = body['documentNumber']?.toString().trim() ?? '';
    final documentDate = body['documentDate']?.toString().trim() ?? '';
    final amount = _toNum(body['amount']);

    if (fiscalYear == null) {
      errors.add('fiscalYear مطلوب');
    }

    if (month == null) {
      errors.add('month مطلوب');
    } else if (month < 1 || month > 12) {
      errors.add('month يجب أن يكون بين 1 و 12');
    }

    if (journalNumber == null) {
      errors.add('journalNumber مطلوب');
    }

    if (documentTitle.isEmpty) {
      errors.add('documentTitle مطلوب');
    } else if (documentTitle.length > 200) {
      errors.add('documentTitle يجب ألا يتجاوز 200 حرف');
    }

    if (documentType.isEmpty) {
      errors.add('documentType مطلوب');
    } else if (!allowedDocumentTypes.contains(documentType)) {
      errors.add('documentType يجب أن يكون مستند صرف أو مستند قيد');
    }

    if (documentNumber.isEmpty) {
      errors.add('documentNumber مطلوب');
    }

    if (documentDate.isEmpty) {
      errors.add('documentDate مطلوب');
    } else if (DateTime.tryParse(documentDate) == null) {
      errors.add('documentDate غير صالح');
    }

    if (amount == null) {
      errors.add('amount مطلوب');
    } else if (amount <= 0) {
      errors.add('amount يجب أن يكون أكبر من صفر');
    }

    // بيانات الصك: لمستند الصرف فقط، اختيارية، لكن الرقم والتاريخ معاً أو لا شيء.
    if (documentType == paymentDocumentType) {
      final chequeNumber = body['chequeNumber']?.toString().trim() ?? '';
      final chequeDate = body['chequeDate']?.toString().trim() ?? '';

      if (chequeNumber.length > 100) {
        errors.add('رقم الصك يجب ألا يتجاوز 100 حرف');
      }
      if (chequeDate.isNotEmpty &&
          (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(chequeDate) ||
              DateTime.tryParse(chequeDate) == null)) {
        errors.add('تاريخ الصك غير صالح');
      }
      if (chequeNumber.isNotEmpty && chequeDate.isEmpty) {
        errors.add('تاريخ الصك مطلوب عند إدخال رقم الصك');
      }
      if (chequeDate.isNotEmpty && chequeNumber.isEmpty) {
        errors.add('رقم الصك مطلوب عند إدخال تاريخ الصك');
      }
    }

    // الحقلان اختياريان، لكن إن أُرسلا يجب أن يكونا معرّفاً صالحاً.
    for (final key in ['classificationId', 'bankId']) {
      final value = body[key]?.toString().trim() ?? '';
      if (value.isNotEmpty && !_uuidPattern.hasMatch(value)) {
        errors.add('$key غير صالح');
      }
    }

    return errors;
  }

  /// يتحقق من بيانات إنشاء المستخدم.
  static List<String> validateCreateUserBody(Map<String, dynamic> body) {
    final errors = _validateCommonUserFields(body);
    final password = body['password']?.toString() ?? '';

    if (password.trim().isEmpty) {
      errors.add('password مطلوبة');
    } else if (password.trim().length < 8) {
      errors.add('password يجب أن تكون 8 أحرف على الأقل');
    }

    return errors;
  }

  /// يتحقق من بيانات تحديث المستخدم.
  static List<String> validateUpdateUserBody(Map<String, dynamic> body) {
    final errors = _validateCommonUserFields(body);
    final password = body['password']?.toString() ?? '';

    if (password.trim().isNotEmpty && password.trim().length < 8) {
      errors.add('password يجب أن تكون 8 أحرف على الأقل إذا أُرسلت');
    }

    return errors;
  }

  /// يتحقق من بيانات تغيير كلمة المرور.
  static List<String> validateChangePasswordBody(Map<String, dynamic> body) {
    final errors = <String>[];
    final currentPassword = body['currentPassword']?.toString() ?? '';
    final newPassword = body['newPassword']?.toString() ?? '';
    final confirmPassword = body['confirmPassword']?.toString() ?? '';

    if (currentPassword.trim().isEmpty) {
      errors.add('currentPassword مطلوبة');
    }

    if (newPassword.trim().isEmpty) {
      errors.add('newPassword مطلوبة');
    } else if (newPassword.trim().length < 8) {
      errors.add('newPassword يجب أن تكون 8 أحرف على الأقل');
    }

    if (confirmPassword.trim().isEmpty) {
      errors.add('confirmPassword مطلوبة');
    } else if (newPassword != confirmPassword) {
      errors.add('تأكيد كلمة المرور غير مطابق');
    }

    return errors;
  }

  /// يتحقق من الحقول المشتركة للمستخدمين.
  static List<String> _validateCommonUserFields(Map<String, dynamic> body) {
    final errors = <String>[];
    final fullName = body['fullName']?.toString().trim() ?? '';
    final username = body['username']?.toString().trim() ?? '';
    final role = body['role']?.toString().trim() ?? '';

    if (fullName.isEmpty) {
      errors.add('fullName مطلوب');
    }

    if (username.isEmpty) {
      errors.add('username مطلوب');
    } else if (username.length < 3) {
      errors.add('username يجب أن يكون 3 أحرف على الأقل');
    }

    if (role.isEmpty) {
      errors.add('role مطلوب');
    } else if (!allowedUserRoles.contains(role)) {
      errors.add('role غير صالح');
    }

    if (body.containsKey('isActive') && body['isActive'] is! bool) {
      errors.add('isActive يجب أن تكون true أو false');
    }

    return errors;
  }

  /// يحول القيمة إلى int إذا أمكن.
  static int? _toInt(dynamic value) {
    if (value == null) {
      return null;
    }

    if (value is int) {
      return value;
    }

    return int.tryParse(value.toString());
  }

  /// يحول القيمة إلى رقم إذا أمكن.
  static num? _toNum(dynamic value) {
    if (value == null) {
      return null;
    }

    if (value is num) {
      return value;
    }

    return num.tryParse(value.toString());
  }
}
