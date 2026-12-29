-- Run by run_tests.sh as sa before the engine tests. APP_PASSWORD comes from the environment (a sqlcmd variable).
IF DB_ID('test') IS NULL CREATE DATABASE test;
GO
IF SUSER_ID('vclods_test') IS NULL CREATE LOGIN vclods_test WITH PASSWORD = '$(APP_PASSWORD)';
GO
USE test;
IF USER_ID('vclods_test') IS NULL CREATE USER vclods_test FOR LOGIN vclods_test;
ALTER ROLE db_owner ADD MEMBER vclods_test;
GO
