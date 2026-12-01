-- هذا الملف يحتوي على إنشاء الجداول والفهارس الأساسية للنظام.

CREATE TABLE IF NOT EXISTS users (
    id UUID PRIMARY KEY,
    full_name VARCHAR(150) NOT NULL,
    username VARCHAR(100) UNIQUE NOT NULL,
    password_hash TEXT NOT NULL,
    role VARCHAR(50) NOT NULL CHECK (role IN ('admin', 'accountant', 'viewer')),
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS journals (
    id UUID PRIMARY KEY,
    fiscal_year INTEGER NOT NULL,
    month INTEGER NOT NULL CHECK (month BETWEEN 1 AND 12),
    journal_number INTEGER NOT NULL,
    document_title VARCHAR(200),
    document_type VARCHAR(50) NOT NULL CHECK (document_type IN ('مستند صرف', 'مستند قيد')),
    document_number VARCHAR(100) NOT NULL,
    document_date DATE NOT NULL,
    amount NUMERIC(18,2) NOT NULL CHECK (amount > 0),
    details TEXT,
    created_at TIMESTAMP DEFAULT NOW(),
    created_by UUID REFERENCES users(id),
    deleted_at TIMESTAMP,
    deleted_by UUID REFERENCES users(id)
);

ALTER TABLE journals
ADD COLUMN IF NOT EXISTS document_title VARCHAR(200);

ALTER TABLE journals
ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMP;

ALTER TABLE journals
ADD COLUMN IF NOT EXISTS deleted_by UUID REFERENCES users(id);

CREATE TABLE IF NOT EXISTS attachments (
    id UUID PRIMARY KEY,
    journal_id UUID NOT NULL REFERENCES journals(id) ON DELETE CASCADE,
    file_name TEXT NOT NULL,
    file_path TEXT NOT NULL,
    file_type TEXT,
    file_size BIGINT,
    uploaded_at TIMESTAMP DEFAULT NOW(),
    uploaded_by UUID REFERENCES users(id)
);

CREATE TABLE IF NOT EXISTS audit_logs (
    id UUID PRIMARY KEY,
    user_id UUID REFERENCES users(id),
    action VARCHAR(100) NOT NULL,
    table_name VARCHAR(100),
    record_id UUID,
    description TEXT,
    created_at TIMESTAMP DEFAULT NOW()
);

-- تفاصيل التغيير: القيم قبل وبعد العملية، وعنوان الجهاز اللي نفذها.
ALTER TABLE audit_logs
ADD COLUMN IF NOT EXISTS old_values JSONB;

ALTER TABLE audit_logs
ADD COLUMN IF NOT EXISTS new_values JSONB;

ALTER TABLE audit_logs
ADD COLUMN IF NOT EXISTS ip_address VARCHAR(45);

CREATE INDEX IF NOT EXISTS idx_audit_logs_created_at ON audit_logs(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_logs_record_id ON audit_logs(record_id);

CREATE INDEX IF NOT EXISTS idx_users_username ON users(username);
CREATE INDEX IF NOT EXISTS idx_journals_fiscal_year ON journals(fiscal_year);
CREATE INDEX IF NOT EXISTS idx_journals_month ON journals(month);
CREATE INDEX IF NOT EXISTS idx_journals_document_type ON journals(document_type);
CREATE INDEX IF NOT EXISTS idx_journals_document_date ON journals(document_date);
CREATE INDEX IF NOT EXISTS idx_journals_deleted_at ON journals(deleted_at);
CREATE INDEX IF NOT EXISTS idx_attachments_journal_id ON attachments(journal_id);
CREATE INDEX IF NOT EXISTS idx_audit_logs_user_id ON audit_logs(user_id);
CREATE INDEX IF NOT EXISTS idx_audit_logs_table_name ON audit_logs(table_name);

-- منع تكرار رقم المستند مع نوعه داخل نفس السنة المالية.
-- الفهرس جزئي (WHERE deleted_at IS NULL) حتى لا تمنع المستندات المحذوفة إعادة استخدام الرقم.
CREATE UNIQUE INDEX IF NOT EXISTS uq_journals_document_per_year
ON journals (fiscal_year, document_type, document_number)
WHERE deleted_at IS NULL;

-- توحيد النص العربي للبحث: يحذف التشكيل والتطويل، ويوحد أشكال الألف والتاء المربوطة
-- والياء والهمزات، ويحول الأرقام الهندية (٠-٩) إلى عربية (0-9).
-- IMMUTABLE لأن نفس المدخل يعطي دائماً نفس الناتج، وهذا يسمح باستخدامها في الفهارس مستقبلاً.
-- ملاحظة: يجب ألا يحتوي جسم الدالة على فاصلة منقوطة لأن مشغل الـ schema يقسم الملف عليها.
CREATE OR REPLACE FUNCTION normalize_ar(input TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
PARALLEL SAFE
AS $fn$
  SELECT translate(
    regexp_replace(lower(COALESCE(input, '')), '[ً-ٰٟـ]', '', 'g'),
    'أإآٱىةؤئ٠١٢٣٤٥٦٧٨٩',
    'اااايهوي0123456789'
  )
$fn$;

-- القوائم المرجعية: التبويبات والمصارف.
-- is_active بدل الحذف: العنصر المعطَّل يختفي من قوائم الاختيار
-- لكنه يبقى ظاهراً في المستندات القديمة المرتبطة به.
CREATE TABLE IF NOT EXISTS classifications (
    id UUID PRIMARY KEY,
    code VARCHAR(50) NOT NULL,
    name VARCHAR(200) NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT NOW(),
    created_by UUID REFERENCES users(id)
);

CREATE TABLE IF NOT EXISTS banks (
    id UUID PRIMARY KEY,
    code VARCHAR(100),
    name VARCHAR(200) NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT NOW(),
    created_by UUID REFERENCES users(id)
);

-- رمز التبويب فريد، واسم المصرف فريد (بدون اعتبار حالة الأحرف والمسافات).
CREATE UNIQUE INDEX IF NOT EXISTS uq_classifications_code ON classifications (LOWER(TRIM(code)));
CREATE UNIQUE INDEX IF NOT EXISTS uq_banks_name ON banks (LOWER(TRIM(name)));

-- حقلان اختياريان في المستند. المفتاح الأجنبي يمنع على مستوى القاعدة
-- ربط مستند بعنصر غير موجود، أو حذف عنصر مستخدم في مستند.
ALTER TABLE journals
ADD COLUMN IF NOT EXISTS classification_id UUID REFERENCES classifications(id);

ALTER TABLE journals
ADD COLUMN IF NOT EXISTS bank_id UUID REFERENCES banks(id);

CREATE INDEX IF NOT EXISTS idx_journals_classification_id ON journals(classification_id);
CREATE INDEX IF NOT EXISTS idx_journals_bank_id ON journals(bank_id);

-- بيانات الصك: خاصة بمستند الصرف فقط.
ALTER TABLE journals
ADD COLUMN IF NOT EXISTS cheque_number VARCHAR(100);

ALTER TABLE journals
ADD COLUMN IF NOT EXISTS cheque_date DATE;

-- قاعدة على مستوى القاعدة: مستند القيد لا يحمل بيانات صك،
-- ورقم الصك وتاريخه يأتيان معاً أو لا يأتيان.
-- DROP ثم ADD لأن PostgreSQL لا يدعم ADD CONSTRAINT IF NOT EXISTS.
ALTER TABLE journals DROP CONSTRAINT IF EXISTS chk_journals_cheque;

ALTER TABLE journals ADD CONSTRAINT chk_journals_cheque CHECK (
    (cheque_number IS NULL AND cheque_date IS NULL)
    OR (
        document_type = 'مستند صرف'
        AND cheque_number IS NOT NULL
        AND cheque_date IS NOT NULL
    )
);
