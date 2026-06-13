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
    created_by UUID REFERENCES users(id)
);

ALTER TABLE journals
ADD COLUMN IF NOT EXISTS document_title VARCHAR(200);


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

CREATE INDEX IF NOT EXISTS idx_users_username ON users(username);
CREATE INDEX IF NOT EXISTS idx_journals_fiscal_year ON journals(fiscal_year);
CREATE INDEX IF NOT EXISTS idx_journals_month ON journals(month);
CREATE INDEX IF NOT EXISTS idx_journals_document_type ON journals(document_type);
CREATE INDEX IF NOT EXISTS idx_journals_document_date ON journals(document_date);
CREATE INDEX IF NOT EXISTS idx_attachments_journal_id ON attachments(journal_id);
CREATE INDEX IF NOT EXISTS idx_audit_logs_user_id ON audit_logs(user_id);
CREATE INDEX IF NOT EXISTS idx_audit_logs_table_name ON audit_logs(table_name);
