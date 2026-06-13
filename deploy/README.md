# Deploy Package

هذا المجلد مخصص لتجهيز **نسخة تسليم نهائية** لنظام:

`document_archive_api`

الهدف من هذا الـ deploy:

- تسليم **Desktop App** كنسخة Release
- تسليم **Backend API** كملف `exe`
- عدم تسليم **source code**
- تجهيز PostgreSQL و Backup و Autostart بشكل واضح

## الهيكل

```text
deploy/
  api/
  app/
  sql/
  scripts/
  logs/
  docs/
  DEPLOY_TASK_STEPS.md
  NOTICE.md
```

## من أين أبدأ؟

1. كمطور اقرأ:
   [DEPLOY_TASK_STEPS.md](/d:/document_archive_api/deploy/DEPLOY_TASK_STEPS.md)

2. إذا تريد تعليمات الزبون مباشرة اقرأ:
   [README_CUSTOMER_INSTALL.md](/d:/document_archive_api/deploy/docs/README_CUSTOMER_INSTALL.md)

3. إذا تريد backup و restore فقط:
   [BACKUP_AND_RESTORE.md](/d:/document_archive_api/deploy/docs/BACKUP_AND_RESTORE.md)

## مبدأ التسليم

الذي يُسلَّم للزبون هو:

- `deploy\api`
- `deploy\app`
- `deploy\sql`
- `deploy\scripts`
- `deploy\logs`
- `deploy\docs`
- `deploy\DEPLOY_TASK_STEPS.md`
- `deploy\NOTICE.md`

ولا يتم تسليم:

- مجلد `lib`
- مجلد `server` كسورس
- ملفات Dart أو Flutter الأصلية
