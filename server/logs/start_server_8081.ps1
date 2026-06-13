$env:DB_HOST = 'localhost'
$env:DB_PORT = '5432'
$env:DB_NAME = 'document_archiving'
$env:DB_USER = 'postgres'
$env:DB_PASSWORD = 'ali'
$env:DB_SSL = 'false'
$env:PORT = '8081'
Set-Location 'D:\document_archive_api\server'
dart run bin/server.dart
