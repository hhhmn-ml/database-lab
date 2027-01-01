SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ==========================================================
   文件：sql/11_security.sql   作者：A 组长
   作用：创建应用登录 app_user，只给 EXECUTE 与视图 SELECT 权限，
         不给任何表级增删改查权限（最小权限原则）。
   ========================================================== */

USE TCMOutpatient;
GO

IF SUSER_ID(N'app_user') IS NULL
BEGIN
    CREATE LOGIN app_user WITH PASSWORD = N'App@2024!',
        CHECK_POLICY = OFF, CHECK_EXPIRATION = OFF;
    PRINT N'已创建登录 app_user（密码 App@2024!）';
END
GO

IF USER_ID(N'app_user') IS NULL
    CREATE USER app_user FOR LOGIN app_user;
GO

/* 只允许执行存储过程；视图权限在 24_views.sql 末尾单独授予 */
GRANT EXECUTE ON SCHEMA::dbo TO app_user;
GO

PRINT N'11_security.sql 执行完成：app_user 已就绪（无表权限，仅 EXECUTE）。';
GO