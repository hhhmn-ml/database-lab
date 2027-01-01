SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ==========================================================
   文件：sql/12_proc_account.sql   作者：A 组长
   作用：sp_Login / sp_CreateAccount / sp_ChangePassword
   安全要点：密码只存 SHA2_256 哈希 + 随机盐；连续 5 次失败锁定 15 分钟。
   ========================================================== */

USE TCMOutpatient;
GO

/* ---------- 登录 ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Login
    @Username NVARCHAR(50),
    @Password NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @UserID INT, @Hash VARBINARY(32), @Salt VARBINARY(16),
            @Role NVARCHAR(20), @DisplayName NVARCHAR(50), @DoctorID INT,
            @IsActive BIT, @LockUntil DATETIME2(0);

    SELECT @UserID = UserID, @Hash = PwdHash, @Salt = PwdSalt, @Role = RoleCode,
           @DisplayName = DisplayName, @DoctorID = DoctorID,
           @IsActive = IsActive, @LockUntil = LockUntil
    FROM dbo.UserAccount
    WHERE Username = @Username;

    IF @UserID IS NULL
        THROW 50001, N'账号或密码错误', 1;

    IF @IsActive = 0
        THROW 50001, N'账号已停用', 1;

    IF @LockUntil IS NOT NULL AND @LockUntil > SYSDATETIME()
        THROW 50002, N'账号已锁定，请 15 分钟后再试', 1;

    IF HASHBYTES('SHA2_256', @Salt + CONVERT(VARBINARY(200), @Password)) <> @Hash
    BEGIN
        UPDATE dbo.UserAccount
        SET FailCount = FailCount + 1,
            LockUntil = CASE WHEN FailCount + 1 >= 5
                             THEN DATEADD(MINUTE, 15, SYSDATETIME())
                             ELSE LockUntil END
        WHERE UserID = @UserID;
        THROW 50001, N'账号或密码错误', 1;
    END

    UPDATE dbo.UserAccount SET FailCount = 0, LockUntil = NULL WHERE UserID = @UserID;

    SELECT @UserID AS UserID, @Username AS Username, @Role AS RoleCode,
           @DisplayName AS DisplayName, @DoctorID AS DoctorID;
END
GO

/* ---------- 新建账号（管理员用） ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_CreateAccount
    @Username NVARCHAR(50),
    @Password NVARCHAR(100),
    @RoleCode NVARCHAR(20),
    @DisplayName NVARCHAR(50),
    @DoctorID INT = NULL,
    @Operator NVARCHAR(50) = N'system'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @Username IS NULL OR LTRIM(RTRIM(@Username)) = N''
        THROW 50001, N'用户名不能为空', 1;
    IF LEN(@Password) < 6
        THROW 50001, N'密码至少 6 位', 1;
    IF EXISTS (SELECT 1 FROM dbo.UserAccount WHERE Username = @Username)
        THROW 50003, N'用户名已存在', 1;

    DECLARE @Salt VARBINARY(16) = CRYPT_GEN_RANDOM(16);

    INSERT INTO dbo.UserAccount (Username, PwdHash, PwdSalt, RoleCode, DisplayName, DoctorID)
    VALUES (@Username,
            HASHBYTES('SHA2_256', @Salt + CONVERT(VARBINARY(200), @Password)),
            @Salt, @RoleCode, @DisplayName, @DoctorID);

    SELECT CAST(SCOPE_IDENTITY() AS INT) AS UserID;
END
GO

/* ---------- 修改密码 ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_ChangePassword
    @UserID INT,
    @OldPassword NVARCHAR(100),
    @NewPassword NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF LEN(@NewPassword) < 6
        THROW 50001, N'新密码至少 6 位', 1;

    DECLARE @Salt VARBINARY(16);
    SELECT @Salt = PwdSalt FROM dbo.UserAccount WHERE UserID = @UserID;
    IF @Salt IS NULL
        THROW 50001, N'账号不存在', 1;

    IF NOT EXISTS (
        SELECT 1 FROM dbo.UserAccount
        WHERE UserID = @UserID
          AND PwdHash = HASHBYTES('SHA2_256', @Salt + CONVERT(VARBINARY(200), @OldPassword)))
        THROW 50001, N'原密码错误', 1;

    DECLARE @NewSalt VARBINARY(16) = CRYPT_GEN_RANDOM(16);
    UPDATE dbo.UserAccount
    SET PwdHash = HASHBYTES('SHA2_256', @NewSalt + CONVERT(VARBINARY(200), @NewPassword)),
        PwdSalt = @NewSalt,
        FailCount = 0, LockUntil = NULL
    WHERE UserID = @UserID;

    SELECT N'密码已修改' AS Message;
END
GO

PRINT N'12_proc_account.sql 执行完成。';
GO