SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ==========================================================
   文件：sql/13_proc_register.sql   作者：A 组长
   作用：sp_SavePatient / sp_Register / sp_CancelRegister / sp_GetScheduleRemain
   并发要点：挂号对排班行加 UPDLOCK 行锁，配合 UQ_Reg_ScheduleSeq 唯一约束，
             两个窗口同时抢最后几个号也不会超挂。
   ========================================================== */

USE TCMOutpatient;
GO

/* ---------- 患者建档（含基本校验） ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_SavePatient
    @PatientName NVARCHAR(50),
    @Gender NCHAR(1),
    @BirthDate DATE = NULL,
    @Phone NVARCHAR(20),
    @IDCard NVARCHAR(18) = NULL,
    @Allergy NVARCHAR(200) = NULL,
    @History NVARCHAR(500) = NULL,
    @Operator NVARCHAR(50) = N''
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @PatientName IS NULL OR LTRIM(RTRIM(@PatientName)) = N''
        THROW 50001, N'患者姓名不能为空', 1;
    IF @Gender NOT IN (N'男', N'女')
        THROW 50001, N'性别只能填“男”或“女”', 1;
    IF @Phone IS NULL OR LTRIM(RTRIM(@Phone)) = N''
        THROW 50001, N'联系电话不能为空', 1;
    IF @IDCard IS NOT NULL AND @IDCard <> N''
       AND EXISTS (SELECT 1 FROM dbo.Patient WHERE IDCard = @IDCard)
        THROW 50003, N'该身份证号已建档，请直接查询患者', 1;

    INSERT INTO dbo.Patient (PatientName, Gender, BirthDate, Phone, IDCard, Allergy, History)
    VALUES (@PatientName, @Gender, @BirthDate, @Phone,
            NULLIF(@IDCard, N''), NULLIF(@Allergy, N''), NULLIF(@History, N''));

    SELECT CAST(SCOPE_IDENTITY() AS INT) AS PatientID;
END
GO

/* ---------- 挂号（核心：号源不超挂） ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Register
    @PatientID INT,
    @ScheduleID INT,
    @Operator NVARCHAR(50) = N'挂号员',
    @PayMethod NVARCHAR(10) = N'现金'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Patient WHERE PatientID = @PatientID)
        THROW 50001, N'患者不存在，请先建档', 1;
    IF @PayMethod NOT IN (N'现金', N'微信', N'支付宝', N'银行卡', N'医保')
        THROW 50001, N'支付方式非法', 1;

    DECLARE @TotalNo INT, @UsedNo INT, @SeqNo INT, @RegFee DECIMAL(8,2),
            @RegID INT, @RegTime DATETIME2(0);

    BEGIN TRAN;
    BEGIN TRY
        /* 加 UPDLOCK + ROWLOCK：同一排班同一时刻只允许一个会话取号 */
        SELECT @TotalNo = s.TotalNo, @UsedNo = s.UsedNo, @RegFee = d.RegFee
        FROM dbo.Schedule s WITH (UPDLOCK, ROWLOCK)
        JOIN dbo.Doctor d ON d.DoctorID = s.DoctorID
        WHERE s.ScheduleID = @ScheduleID;

        IF @TotalNo IS NULL
            THROW 50001, N'排班不存在', 1;
        IF @UsedNo >= @TotalNo
            THROW 50003, N'该时段号源已挂满', 1;

        /* 号序取该排班历史最大值+1：已退号的号序不回收，避免与历史记录冲突 */
        SELECT @SeqNo = ISNULL(MAX(SeqNo), 0) + 1
        FROM dbo.Registration
        WHERE ScheduleID = @ScheduleID;

        SET @RegTime = SYSDATETIME();
        SET @Operator = ISNULL(NULLIF(LTRIM(RTRIM(@Operator)), N''), N'挂号员');
        EXEC sys.sp_set_session_context @key = N'operator', @value = @Operator;

        INSERT INTO dbo.Registration (PatientID, ScheduleID, SeqNo, RegTime, RegFee)
        VALUES (@PatientID, @ScheduleID, @SeqNo, @RegTime, @RegFee);
        SET @RegID = CAST(SCOPE_IDENTITY() AS INT);

        UPDATE dbo.Schedule SET UsedNo = UsedNo + 1 WHERE ScheduleID = @ScheduleID;

        /* 挂号费当场收取，单独记一条缴费单（费用类型：挂号费） */
        INSERT INTO dbo.Payment (PayType, RegID, PrescID, Receivable, Received, PayMethod, PayTime, Cashier)
        VALUES (N'挂号费', @RegID, NULL, @RegFee, @RegFee, @PayMethod, @RegTime, @Operator);

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH

    SELECT @RegID AS RegID, @SeqNo AS SeqNo;
END
GO

/* ---------- 退号（退号源 + 退挂号费） ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_CancelRegister
    @RegID INT,
    @Operator NVARCHAR(50) = N'挂号员',
    @PayMethod NVARCHAR(10) = N'现金'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @PayMethod NOT IN (N'现金', N'微信', N'支付宝', N'银行卡', N'医保')
        THROW 50001, N'支付方式非法', 1;

    DECLARE @Status NVARCHAR(10), @ScheduleID INT, @RegFee DECIMAL(8,2);

    BEGIN TRAN;
    BEGIN TRY
        SELECT @Status = Status, @ScheduleID = ScheduleID, @RegFee = RegFee
        FROM dbo.Registration WITH (UPDLOCK, ROWLOCK)
        WHERE RegID = @RegID;

        IF @Status IS NULL
            THROW 50001, N'挂号单不存在', 1;
        IF @Status <> N'已挂号'
            THROW 50004, N'只有“已挂号”的号可以退', 1;
        IF EXISTS (SELECT 1 FROM dbo.Visit WHERE RegID = @RegID)
            THROW 50004, N'已经接诊的号不能退', 1;

        SET @Operator = ISNULL(NULLIF(LTRIM(RTRIM(@Operator)), N''), N'挂号员');
        EXEC sys.sp_set_session_context @key = N'operator', @value = @Operator;

        UPDATE dbo.Registration SET Status = N'已退号' WHERE RegID = @RegID;
        UPDATE dbo.Schedule SET UsedNo = UsedNo - 1 WHERE ScheduleID = @ScheduleID;

        /* 退费记负数，账目可追溯 */
        INSERT INTO dbo.Payment (PayType, RegID, PrescID, Receivable, Received, PayMethod, PayTime, Cashier)
        VALUES (N'退挂号费', @RegID, NULL, @RegFee, -@RegFee, @PayMethod, SYSDATETIME(), @Operator);

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH

    SELECT @RegID AS RegID, N'已退号' AS Status;
END
GO

/* ---------- 查询某天排班余号 ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_GetScheduleRemain
    @WorkDate DATE,
    @DeptID INT = NULL,
    @DoctorID INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT s.ScheduleID, s.WorkDate, s.TimeSlot, s.TotalNo, s.UsedNo,
           (s.TotalNo - s.UsedNo) AS RemainNo,
           d.DoctorID, d.DoctorName, d.RegFee,
           dp.DeptID, dp.DeptName
    FROM dbo.Schedule s
    JOIN dbo.Doctor d ON d.DoctorID = s.DoctorID
    JOIN dbo.Department dp ON dp.DeptID = d.DeptID
    WHERE s.WorkDate = @WorkDate
      AND (@DeptID IS NULL OR dp.DeptID = @DeptID)
      AND (@DoctorID IS NULL OR d.DoctorID = @DoctorID)
    ORDER BY dp.DeptID, d.DoctorID, s.TimeSlot;
END
GO

PRINT N'13_proc_register.sql 执行完成。';
GO