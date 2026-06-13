# Document Archiving Server

هذا المجلد يحتوي على RESTful API بسيط وواضح مبني بـ `Dart + Shelf + PostgreSQL`.

## شرح الملفات

- `bin/server.dart`: نقطة تشغيل الخادم وتجميع routes والـ middleware و CORS.
- `database/schema.sql`: إنشاء الجداول والفهارس المطلوبة للنظام.
- `database/database.dart`: فتح اتصال PostgreSQL وتطبيق الـ schema.
- `models/user.dart`: نموذج المستخدم.
- `models/journal.dart`: نموذج اليومية المالية.
- `models/attachment.dart`: نموذج المرفق.
- `routes/auth_routes.dart`: مسارات تسجيل الدخول.
- `routes/journal_routes.dart`: مسارات اليوميات.
- `routes/attachment_routes.dart`: مسارات المرفقات.
- `services/auth_service.dart`: التحقق من المستخدم وإنشاء JWT وإنشاء admin افتراضي.
- `services/journal_service.dart`: CRUD اليوميات والفلاتر والبحث.
- `services/attachment_service.dart`: رفع الملفات وقراءة المرفقات وحذفها.
- `middlewares/auth_middleware.dart`: التحقق من Bearer token.
- `utils/response_helper.dart`: توحيد JSON responses ورسائل الخطأ.
- `utils/validators.dart`: التحقق من البيانات.
- `uploads/`: حفظ الملفات المرفوعة داخل القرص وليس داخل PostgreSQL.

## متطلبات التشغيل

- PostgreSQL يعمل محلياً أو على خادم يمكن الوصول له.
- قاعدة بيانات باسم `document_archiving`.
- Dart SDK 3.9 أو أحدث.

## متغيرات البيئة الاختيارية

يمكنك تشغيل الخادم بالقيم الافتراضية أو تحديد القيم التالية:

```powershell $env:DB_HOST="localhost"
$env:DB_PORT="5432"
$env:DB_NAME="document_archiving"
$env:DB_USER="postgres"
$env:DB_PASSWORD="ali"
$env:DB_SSL="false"
$env:PORT="8081"
$env:JWT_SECRET="ضع-هنا-سراً-طويلاً-وعشوائياً"
$env:ADMIN_USERNAME="admin"
$env:ADMIN_PASSWORD="admin123"
$env:ADMIN_FULL_NAME="مدير النظام"
```

## التشغيل

من داخل مجلد `server`:

```powershell
dart pub get
dart run bin/server.dart
```

عند أول تشغيل وإذا كان جدول `users` فارغاً سيتم إنشاء المستخدم الإداري الأولي:

- `username`: من `ADMIN_USERNAME` أو `admin`
- `password`: من `ADMIN_PASSWORD` أو كلمة قوية يتم توليدها وطباعتها في سجل التشغيل
- `full_name`: من `ADMIN_FULL_NAME` أو `مدير النظام`
- `role: admin`

مهم:
- غيّر `JWT_SECRET` قبل التسليم الفعلي للنظام.
- لا تعتمد على كلمات مرور افتراضية ثابتة في بيئة العمل.

## الصلاحيات الحالية

- `admin`: عرض، إضافة، تعديل، حذف اليوميات والمرفقات.
- `accountant`: عرض، إضافة، تعديل، ورفع المرفقات.
- `viewer`: عرض اليوميات والمرفقات وتنزيلها فقط.

## أمثلة curl

### تسجيل الدخول

```bash
curl -X POST http://localhost:8081/auth/login \
  -H "Content-Type: application/json" \
  -d "{\"username\":\"admin\",\"password\":\"YOUR_STRONG_PASSWORD\"}"
```

### جلب اليوميات

```bash
curl "http://localhost:8081/journals?fiscalYear=2026&month=6&search=حاسوب&page=1&pageSize=20" \
  -H "Authorization: Bearer YOUR_TOKEN"
```

### إنشاء يومية

```bash
curl -X POST http://localhost:8081/journals \
  -H "Authorization: Bearer YOUR_TOKEN" \
  -H "Content-Type: application/json" \
  -d "{
    \"fiscalYear\": 2026,
    \"month\": 6,
    \"journalNumber\": 125,
    \"documentType\": \"مستند صرف\",
    \"documentNumber\": \"452\",
    \"documentDate\": \"2026-06-10\",
    \"amount\": 1500000,
    \"details\": \"شراء أجهزة حاسوب\"
  }"
```

### تحديث يومية

```bash
curl -X PUT http://localhost:8081/journals/JOURNAL_ID \
  -H "Authorization: Bearer YOUR_TOKEN" \
  -H "Content-Type: application/json" \
  -d "{
    \"fiscalYear\": 2026,
    \"month\": 6,
    \"journalNumber\": 125,
    \"documentType\": \"مستند قيد\",
    \"documentNumber\": \"452\",
    \"documentDate\": \"2026-06-10\",
    \"amount\": 1500000,
    \"details\": \"تعديل التفاصيل\"
  }"
```

### حذف يومية

```bash
curl -X DELETE http://localhost:8081/journals/JOURNAL_ID \
  -H "Authorization: Bearer YOUR_TOKEN"
```

### رفع مرفقات

```bash
curl -X POST http://localhost:8081/journals/JOURNAL_ID/attachments \
  -H "Authorization: Bearer YOUR_TOKEN" \
  -F "files=@C:/files/document.pdf" \
  -F "files=@C:/files/image.jpg"
```

### عرض مرفقات اليومية

```bash
curl http://localhost:8081/journals/JOURNAL_ID/attachments \
  -H "Authorization: Bearer YOUR_TOKEN"
```

### تنزيل مرفق

```bash
curl http://localhost:8081/attachments/ATTACHMENT_ID/download \
  -H "Authorization: Bearer YOUR_TOKEN" \
  --output attachment.bin
```

### حذف مرفق

```bash
curl -X DELETE http://localhost:8081/attachments/ATTACHMENT_ID \
  -H "Authorization: Bearer YOUR_TOKEN"
```
