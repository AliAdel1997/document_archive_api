# Customer Install Guide

هذا الملف يشرح تنصيب النظام على جهاز الزبون بدون الحاجة لمعرفة السورس.

## 1. الملفات المطلوبة

يجب أن يتوفر مجلد `deploy` ويحتوي على:

- `api`
- `app`
- `sql`
- `scripts`
- `logs`
- `docs`

## 2. على جهاز السيرفر

### 2.1 تثبيت PostgreSQL

ثبت PostgreSQL وخذ كلمة مرور مستخدم `postgres`.

### 2.2 تجهيز قاعدة البيانات

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\document_archive_api\deploy\scripts\install-database.ps1" -InstallRoot "D:\document_archive_api\deploy" -DatabasePassword "PASSWORD_HERE"
```

### 2.3 إنشاء ملف `.env`

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\document_archive_api\deploy\scripts\create-api-env.ps1" -InstallRoot "D:\document_archive_api\deploy" -DatabasePassword "PASSWORD_HERE" -AdminUsername "admin" -AdminPassword "Admin@12345"
```

### 2.4 تشغيل الـ API

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\document_archive_api\deploy\scripts\start-api.ps1" -InstallRoot "D:\document_archive_api\deploy"
```

### 2.5 تفعيل التشغيل التلقائي

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\document_archive_api\deploy\scripts\install-api-autostart.ps1" -InstallRoot "D:\document_archive_api\deploy"
```

### 2.6 فتح المنفذ

```powershell
New-NetFirewallRule -DisplayName "Document Archive API 8081" -Direction Inbound -Protocol TCP -LocalPort 8081 -Action Allow
```

## 3. على أجهزة المستخدمين

انسخ فقط مجلد `app` ثم شغّل:

```text
document_archive_api.exe
```

ومن إعدادات الاتصال اكتب عنوان السيرفر مثل:

```text
http://192.168.1.10:8081
```
