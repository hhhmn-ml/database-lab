SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ==========================================================
   文件：sql/20_proc_clinic.sql   作者：B 组员
   作用：接诊（sp_CreateVisit）+ 开方（sp_CreatePrescription / sp_AddPrescItem /
         sp_RemovePrescItem / sp_SubmitPrescription）
   金额口径：行金额 = 药品单价 × 每剂用量 × 剂数；处方金额 = 各行之和。
   ========================================================== */

USE TCMOutpatient;
GO

/* ---------- 接诊：挂号单 -> 就诊记录 ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_CreateVisit
    @RegID INT,
    @Chief NVARCHAR(200) = NULL,
    @FourExam NVARCHAR(400) = NULL,
    @Syndrome NVARCHAR(100) = NULL,
    @Treatment NVARCHAR(200) = NULL,
    @Diagnosis NVARCHAR(200) = NULL,
    @Operator NVARCHAR(50) = N'医师'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Status NVARCHAR(10), @VisitID INT;

    BEGIN TRAN;
    BEGIN TRY
        SELECT @Status = Status FROM dbo.Registration WITH (UPDLOCK, ROWLOCK) WHERE RegID = @RegID;
        IF @Status IS NULL
            THROW 50001, N'挂号单不存在', 1;
        IF @Status <> N'已挂号'
            THROW 50004, N'该挂号单当前状态不能接诊', 1;
        IF EXISTS (SELECT 1 FROM dbo.Visit WHERE RegID = @RegID)
            THROW 50003, N'该挂号单已经接诊过了', 1;

        EXEC sys.sp_set_session_context @key = N'operator', @value = @Operator;

        INSERT INTO dbo.Visit (RegID, Chief, FourExam, Syndrome, Treatment, Diagnosis)
        VALUES (@RegID, @Chief, @FourExam, @Syndrome, @Treatment, @Diagnosis);
        SET @VisitID = CAST(SCOPE_IDENTITY() AS INT);

        UPDATE dbo.Registration SET Status = N'已就诊' WHERE RegID = @RegID;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH

    SELECT @VisitID AS VisitID;
END
GO

/* ---------- 开方：先建一张“草稿”处方 ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_CreatePrescription
    @VisitID INT,
    @PrescType NVARCHAR(10) = N'中药饮片',
    @Doses INT,
    @DecoctMethod NVARCHAR(20) = NULL,
    @NeedDecoction BIT = 0,
    @Operator NVARCHAR(50) = N'医师'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Visit WHERE VisitID = @VisitID)
        THROW 50001, N'就诊记录不存在', 1;
    IF @Doses IS NULL OR @Doses <= 0
        THROW 50001, N'剂数必须大于 0', 1;

    INSERT INTO dbo.Prescription (VisitID, PrescType, Doses, DecoctMethod, NeedDecoction)
    VALUES (@VisitID, @PrescType, @Doses, @DecoctMethod, @NeedDecoction);

    SELECT CAST(SCOPE_IDENTITY() AS INT) AS PrescID;
END
GO

/* ---------- 加一味药（只允许草稿态；自动重算金额） ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_AddPrescItem
    @PrescID INT,
    @DrugID INT,
    @DosePerDose DECIMAL(10,2),
    @UsageText NVARCHAR(50) = NULL,
    @Operator NVARCHAR(50) = N'医师'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @DosePerDose IS NULL OR @DosePerDose <= 0
        THROW 50001, N'每剂用量必须大于 0', 1;

    DECLARE @Status NVARCHAR(10), @Doses INT;

    BEGIN TRAN;
    BEGIN TRY
        SELECT @Status = Status, @Doses = Doses
        FROM dbo.Prescription WITH (UPDLOCK, ROWLOCK)
        WHERE PrescID = @PrescID;

        IF @Status IS NULL
            THROW 50001, N'处方不存在', 1;
        IF @Status <> N'草稿'
            THROW 50004, N'只有草稿处方可以修改明细', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.Drug WHERE DrugID = @DrugID)
            THROW 50001, N'药品不存在', 1;

        /* 同一处方同一药品只保留一行，重复添加视为追加剂量 */
        IF EXISTS (SELECT 1 FROM dbo.PrescItem WHERE PrescID = @PrescID AND DrugID = @DrugID)
            UPDATE dbo.PrescItem
            SET DosePerDose = DosePerDose + @DosePerDose,
                UsageText = ISNULL(@UsageText, UsageText)
            WHERE PrescID = @PrescID AND DrugID = @DrugID;
        ELSE
            INSERT INTO dbo.PrescItem (PrescID, DrugID, DosePerDose, UsageText)
            VALUES (@PrescID, @DrugID, @DosePerDose, @UsageText);

        UPDATE p
        SET TotalAmount = ISNULL(
                p.Doses * (SELECT SUM(d.UnitPrice * i.DosePerDose)
                           FROM dbo.PrescItem i
                           JOIN dbo.Drug d ON d.DrugID = i.DrugID
                           WHERE i.PrescID = p.PrescID), 0)
        FROM dbo.Prescription p
        WHERE p.PrescID = @PrescID;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH

    SELECT TotalAmount FROM dbo.Prescription WHERE PrescID = @PrescID;
END
GO

/* ---------- 删一味药（只允许草稿态） ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_RemovePrescItem
    @PrescID INT,
    @DrugID INT,
    @Operator NVARCHAR(50) = N'医师'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Status NVARCHAR(10);

    BEGIN TRAN;
    BEGIN TRY
        SELECT @Status = Status FROM dbo.Prescription WITH (UPDLOCK, ROWLOCK) WHERE PrescID = @PrescID;
        IF @Status IS NULL
            THROW 50001, N'处方不存在', 1;
        IF @Status <> N'草稿'
            THROW 50004, N'只有草稿处方可以修改明细', 1;

        DELETE FROM dbo.PrescItem WHERE PrescID = @PrescID AND DrugID = @DrugID;

        UPDATE p
        SET TotalAmount = ISNULL(
                p.Doses * (SELECT SUM(d.UnitPrice * i.DosePerDose)
                           FROM dbo.PrescItem i
                           JOIN dbo.Drug d ON d.DrugID = i.DrugID
                           WHERE i.PrescID = p.PrescID), 0)
        FROM dbo.Prescription p
        WHERE p.PrescID = @PrescID;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH

    SELECT TotalAmount FROM dbo.Prescription WHERE PrescID = @PrescID;
END
GO

/* ---------- 提交审方：草稿 -> 待审方（必须有明细） ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_SubmitPrescription
    @PrescID INT,
    @Operator NVARCHAR(50) = N'医师'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Status NVARCHAR(10), @Items INT;

    BEGIN TRAN;
    BEGIN TRY
        SELECT @Status = Status FROM dbo.Prescription WITH (UPDLOCK, ROWLOCK) WHERE PrescID = @PrescID;
        IF @Status IS NULL
            THROW 50001, N'处方不存在', 1;
        IF @Status <> N'草稿'
            THROW 50004, N'只有草稿处方可以提交审方', 1;

        SELECT @Items = COUNT(*) FROM dbo.PrescItem WHERE PrescID = @PrescID;
        IF @Items = 0
            THROW 50001, N'处方还没有药，不能提交', 1;

        /* 提交前再算一次金额，防止单价被改后金额不一致 */
        UPDATE p
        SET TotalAmount = ISNULL(
                p.Doses * (SELECT SUM(d.UnitPrice * i.DosePerDose)
                           FROM dbo.PrescItem i
                           JOIN dbo.Drug d ON d.DrugID = i.DrugID
                           WHERE i.PrescID = p.PrescID), 0)
        FROM dbo.Prescription p
        WHERE p.PrescID = @PrescID;

        EXEC sys.sp_set_session_context @key = N'operator', @value = @Operator;
        UPDATE dbo.Prescription SET Status = N'待审方' WHERE PrescID = @PrescID;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH

    SELECT @PrescID AS PrescID, N'待审方' AS Status;
END
GO

PRINT N'20_proc_clinic.sql 执行完成。';
GO