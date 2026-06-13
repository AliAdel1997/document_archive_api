# DEPLOY TASK STEPS

هذا الملف هو checklist عملي للمطور حتى لا ينسى خطوات التسليم.

## 1. فحص بيئة المطور

تأكد أن عندك:

- Flutter SDK
- Dart SDK
- PostgreSQL tools عند الحاجة للاختبار
- PowerShell

## 2. بناء نسخة التسليم

من جذر المشروع:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File ".\deploy\scripts\build-customer-package.ps1" -ProjectRoot "D:\document_archive_api"
```

هذا السكربت يقوم بـ:

- إيقاف أي نسخة شغالة من التطبيق
- إيقاف أي نسخة شغالة من الـ API
- بناء الـ API كملف exe
- بناء تطبيق Flutter Desktop كنسخة Release
- نسخ الملفات النهائية إلى `deploy\api` و `deploy\app`
- تجهيز ملفات SQL داخل `deploy\sql`

## 3. التأكد من الملفات بعد البناء

تأكد من وجود:

```text
deploy\api\document_archiving_server.exe
deploy\api\.env.example
deploy\app\document_archive_api.exe
deploy\sql\001_customer_database_setup.sql
deploy\sql\002_seed_data.sql
```

## 4. ماذا أنسخ للزبون؟

انسخ **مجلد `deploy` بالكامل**.

لا تنسخ:

- `server\`
- `lib\`
- `test\`
- أي source code

## 5. تجهيز السيرفر عند الزبون

نفترض أن النسخة نُسخت إلى:

```text
D:\document_archive_api\deploy
```

### 5.1 إنشاء قاعدة البيانات وتشغيل SQL

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\document_archive_api\deploy\scripts\install-database.ps1" -InstallRoot "D:\document_archive_api\deploy" -DatabasePassword "PASSWORD_HERE"
```

إذا كان `psql` غير معروف:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\document_archive_api\deploy\scripts\install-database.ps1" -InstallRoot "D:\document_archive_api\deploy" -DatabasePassword "PASSWORD_HERE" -PsqlPath "C:\Program Files\PostgreSQL\16\bin\psql.exe"
```

### 5.2 إنشاء ملف `.env`

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\document_archive_api\deploy\scripts\create-api-env.ps1" -InstallRoot "D:\document_archive_api\deploy" -DatabasePassword "PASSWORD_HERE" -AdminUsername "admin" -AdminPassword "Admin@12345"
```

### 5.3 التشغيل اليدوي الأول

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\document_archive_api\deploy\scripts\start-api.ps1" -InstallRoot "D:\document_archive_api\deploy"
```

### 5.4 فحص صحة الـ API

```powershell
Invoke-WebRequest -Uri "http://127.0.0.1:8081/health" -UseBasicParsing
```

## 6. تشغيل API تلقائياً مع Windows

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\document_archive_api\deploy\scripts\install-api-autostart.ps1" -InstallRoot "D:\document_archive_api\deploy"
```

## 7. فتح الـ Firewall

```powershell
New-NetFirewallRule -DisplayName "Document Archive API 8081" -Direction Inbound -Protocol TCP -LocalPort 8081 -Action Allow
```

## 8. ربط الأجهزة الفرعية بالسيرفر

على جهاز المستخدم:

1. انسخ مجلد `deploy\app`
2. شغل:

```text
document_archive_api.exe
```

3. من شاشة الدخول افتح إعدادات الاتصال
4. اكتب:

```text
http://192.168.1.10:8081
```

5. اضغط فحص الاتصال ثم احفظ

## 9. أوامر إدارة الـ API

تشغيل يدوي:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\document_archive_api\deploy\scripts\start-api.ps1" -InstallRoot "D:\document_archive_api\deploy"
```

تشغيل تلقائي:

```powershell
Start-ScheduledTask -TaskName "DocumentArchiveAPI"
```

إيقاف:

```powershell
Stop-ScheduledTask -TaskName "DocumentArchiveAPI"
Get-Process -Name "document_archiving_server" -ErrorAction SilentlyContinue | Stop-Process -Force
```

إعادة تشغيل:

```powershell
Stop-ScheduledTask -TaskName "DocumentArchiveAPI"
Get-Process -Name "document_archiving_server" -ErrorAction SilentlyContinue | Stop-Process -Force
Start-ScheduledTask -TaskName "DocumentArchiveAPI"
```

إلغاء التشغيل التلقائي:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\document_archive_api\deploy\scripts\uninstall-api-autostart.ps1" -InstallRoot "D:\document_archive_api\deploy"
```

## 10. Backup و Restore

تفعيل backup يومي الساعة 02:00:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\document_archive_api\deploy\scripts\install-backup-task.ps1" -InstallRoot "D:\document_archive_api\deploy" -DailyAt "02:00"
```

تشغيل backup يدوي:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\document_archive_api\deploy\scripts\run-database-backup.ps1" -InstallRoot "D:\document_archive_api\deploy"
```

استرجاع backup:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\document_archive_api\deploy\scripts\restore-database-backup.ps1" -InstallRoot "D:\document_archive_api\deploy" -BackupFile "D:\document_archive_api\deploy\api\backups\backup_YYYYMMDD_HHMMSS.sql"
```

تفاصيل أكثر:
راجع [BACKUP_AND_RESTORE.md](/d:/document_archive_api/deploy/docs/BACKUP_AND_RESTORE.md)
