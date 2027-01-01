SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ==========================================================
   文件：sql/22_proc_pharmacy.sql   作者：C 组员
   作用：sp_Dispense（调剂并扣库存）、sp_AcceptDecoction、sp_FinishDecoction、
         sp_PickupDecoction
   并发要点：调剂按 DrugID 升序逐味加 UPDLOCK 行锁，两个会话反向调剂也不会死锁；
             库存不足直接 THROW，整个过程在事务里回滚。
    R4轮次：库存核对测试完成。
   ========================================================== */

USE TCMOutpatient;
GO

/* ---------- 调剂：待审方 -> 已调剂（扣库存，需要代煎则生成工单） ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_Dispense
    @PrescID INT,
    @Operator NVARCHAR(50) = N'药师'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Status NVARCHAR(10), @Doses INT, @NeedDecoction BIT, @DecoctID INT;
    DECLARE @DrugID INT, @NeedQty DECIMAL(12,2), @Stock DECIMAL(12,2), @DrugName NVARCHAR(50);

    BEGIN TRAN;
    BEGIN TRY
        SELECT @Status = Status, @Doses = Doses, @NeedDecoction = NeedDecoction
        FROM dbo.Prescription WITH (UPDLOCK, ROWLOCK)
        WHERE PrescID = @PrescID;

        IF @Status IS NULL
            THROW 50001, N'处方不存在', 1;
        IF @Status <> N'待审方'
            THROW 50004, N'只有“待审方”的处方可以调剂', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.PrescItem WHERE PrescID = @PrescID)
            THROW 50001, N'处方没有明细，不能调剂', 1;

        EXEC sys.sp_set_session_context @key = N'operator', @value = @Operator;

        /* 按 DrugID 升序逐个加锁：固定加锁顺序，避免死锁 */
        DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
            SELECT i.DrugID, i.DosePerDose * @Doses, d.DrugName
            FROM dbo.PrescItem i
            JOIN dbo.Drug d ON d.DrugID = i.DrugID
            WHERE i.PrescID = @PrescID
            ORDER BY i.DrugID;

        OPEN cur;
        FETCH NEXT FROM cur INTO @DrugID, @NeedQty, @DrugName;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            SELECT @Stock = StockQty
            FROM dbo.Drug WITH (UPDLOCK, ROWLOCK)
            WHERE DrugID = @DrugID;

            IF @Stock IS NULL
                THROW 50001, N'药品不存在', 1;
            IF @Stock < @NeedQty
            BEGIN
                DECLARE @msg NVARCHAR(200) =
                    CONCAT(N'库存不足：', @DrugName, N' 需要 ', @NeedQty, N'，现有库存 ', @Stock);
                THROW 50004, @msg, 1;
            END

            UPDATE dbo.Drug SET StockQty = StockQty - @NeedQty WHERE DrugID = @DrugID;

            FETCH NEXT FROM cur INTO @DrugID, @NeedQty, @DrugName;
        END
        CLOSE cur;
        DEALLOCATE cur;

        UPDATE dbo.Prescription SET Status = N'已调剂' WHERE PrescID = @PrescID;

        /* 需要代煎：生成一张“待接单”的工单（一张处方只能有一张工单） */
        IF @NeedDecoction = 1 AND NOT EXISTS (SELECT 1 FROM dbo.DecoctionOrder WHERE PrescID = @PrescID)
        BEGIN
            INSERT INTO dbo.DecoctionOrder (PrescID, OrderNo)
            VALUES (@PrescID, N'TMP' + RIGHT(CONVERT(NVARCHAR(36), NEWID()), 12));
            SET @DecoctID = CAST(SCOPE_IDENTITY() AS INT);

            UPDATE dbo.DecoctionOrder
            SET OrderNo = N'DC' + CONVERT(CHAR(8), GETDATE(), 112)
                        + RIGHT(N'0000' + CAST(@DecoctID AS NVARCHAR(10)), 4)
            WHERE DecoctID = @DecoctID;
        END

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH

    SELECT @PrescID AS PrescID, N'已调剂' AS Status,
           (SELECT DecoctID FROM dbo.DecoctionOrder WHERE PrescID = @PrescID) AS DecoctID;
END
GO

/* ---------- 代煎：待接单 -> 煎制中 ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_AcceptDecoction
    @DecoctID INT,
    @Operator NVARCHAR(50) = N'煎药室'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Status NVARCHAR(10);

    BEGIN TRAN;
    BEGIN TRY
        SELECT @Status = Status FROM dbo.DecoctionOrder WITH (UPDLOCK, ROWLOCK) WHERE DecoctID = @DecoctID;
        IF @Status IS NULL
            THROW 50001, N'代煎工单不存在', 1;
        IF @Status <> N'待接单'
            THROW 50004, N'只有“待接单”的工单可以接单', 1;

        EXEC sys.sp_set_session_context @key = N'operator', @value = @Operator;
        UPDATE dbo.DecoctionOrder
        SET Status = N'煎制中', AcceptTime = SYSDATETIME()
        WHERE DecoctID = @DecoctID;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH

    SELECT @DecoctID AS DecoctID, N'煎制中' AS Status;
END
GO

/* ---------- 代煎：煎制中 -> 已完成（登记取药方式） ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_FinishDecoction
    @DecoctID INT,
    @PickupType NVARCHAR(10) = N'自取',
    @Operator NVARCHAR(50) = N'煎药室'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @PickupType NOT IN (N'自取', N'配送')
        THROW 50001, N'取药方式只能是“自取”或“配送”', 1;

    DECLARE @Status NVARCHAR(10);

    BEGIN TRAN;
    BEGIN TRY
        SELECT @Status = Status FROM dbo.DecoctionOrder WITH (UPDLOCK, ROWLOCK) WHERE DecoctID = @DecoctID;
        IF @Status IS NULL
            THROW 50001, N'代煎工单不存在', 1;
        IF @Status <> N'煎制中'
            THROW 50004, N'只有“煎制中”的工单可以完成', 1;

        EXEC sys.sp_set_session_context @key = N'operator', @value = @Operator;
        UPDATE dbo.DecoctionOrder
        SET Status = N'已完成', FinishTime = SYSDATETIME(), PickupType = @PickupType
        WHERE DecoctID = @DecoctID;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH

    SELECT @DecoctID AS DecoctID, N'已完成' AS Status;
END
GO

/* ---------- 代煎：已完成 -> 已取药 ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_PickupDecoction
    @DecoctID INT,
    @Operator NVARCHAR(50) = N'煎药室'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Status NVARCHAR(10);

    BEGIN TRAN;
    BEGIN TRY
        SELECT @Status = Status FROM dbo.DecoctionOrder WITH (UPDLOCK, ROWLOCK) WHERE DecoctID = @DecoctID;
        IF @Status IS NULL
            THROW 50001, N'代煎工单不存在', 1;
        IF @Status <> N'已完成'
            THROW 50004, N'只有“已完成”的工单可以取药', 1;

        EXEC sys.sp_set_session_context @key = N'operator', @value = @Operator;
        UPDATE dbo.DecoctionOrder SET Status = N'已取药' WHERE DecoctID = @DecoctID;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH

    SELECT @DecoctID AS DecoctID, N'已取药' AS Status;
END
GO

PRINT N'22_proc_pharmacy.sql 执行完成。';
GO
