# Backup And Restore

## مكان النسخ الاحتياطية

النسخ الاحتياطية تحفظ افتراضياً داخل:

```text
deploy\api\backups
```

## تشغيل backup يدوي

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\document_archive_api\deploy\scripts\run-database-backup.ps1" -InstallRoot "D:\document_archive_api\deploy"
```

## تفعيل backup يومي

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\document_archive_api\deploy\scripts\install-backup-task.ps1" -InstallRoot "D:\document_archive_api\deploy" -DailyAt "02:00"
```

## إلغاء backup التلقائي

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\document_archive_api\deploy\scripts\uninstall-backup-task.ps1"
```

## استرجاع backup

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\document_archive_api\deploy\scripts\restore-database-backup.ps1" -InstallRoot "D:\document_archive_api\deploy" -BackupFile "D:\document_archive_api\deploy\api\backups\backup_YYYYMMDD_HHMMSS.sql"
```

## ملاحظة

إذا أردت استبدال بيانات قاعدة موجودة بالكامل، استخدم:

```powershell
-RecreateDatabase
```

فقط عندما تكون متأكد لأن هذا الإجراء يزيل القاعدة الحالية ويعيد إنشائها.
