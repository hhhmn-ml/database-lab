SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ==========================================================
   文件：sql/23_triggers.sql   作者：C 组员
   作用：
     1. trg_Drug_StockGuard      库存不能为负（直接改表也拦得住）
     2. trg_Decoction_StatusGuard 代煎状态只能按 待接单→煎制中→已完成→已取药 流转
     3. trg_Registration_StatusLog / trg_Prescription_StatusLog
                                  状态变化自动写 StatusLog，操作人取自 SESSION_CONTEXT
     4. trg_Payment_Check        药费实收不能小于应收
   说明：触发器是“最后一道防线”，正常业务走存储过程；
         触发器里 THROW 会回滚当前语句和事务。
    R4轮次：库存核对测试完成。
   ========================================================== */

USE TCMOutpatient;
GO

/* ---------- 1 库存不能为负 ---------- */
CREATE OR ALTER TRIGGER dbo.trg_Drug_StockGuard
ON dbo.Drug
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted WHERE StockQty < 0)
        THROW 50010, N'药品库存不能为负数（触发器 trg_Drug_StockGuard 拦截）', 1;
END
GO

/* ---------- 2 代煎状态机 + 状态流水 ---------- */
CREATE OR ALTER TRIGGER dbo.trg_Decoction_StatusGuard
ON dbo.DecoctionOrder
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN deleted d ON d.DecoctID = i.DecoctID
        WHERE i.Status <> d.Status
          AND NOT (
              (d.Status = N'待接单' AND i.Status = N'煎制中') OR
              (d.Status = N'煎制中' AND i.Status = N'已完成') OR
              (d.Status = N'已完成' AND i.Status = N'已取药')
          ))
        THROW 50005, N'代煎工单状态流转非法（触发器 trg_Decoction_StatusGuard 拦截）', 1;

    DECLARE @Op NVARCHAR(50) =
        COALESCE(CAST(SESSION_CONTEXT(N'operator') AS NVARCHAR(50)), N'system');

    INSERT INTO dbo.StatusLog (BizType, BizID, FromStatus, ToStatus, OperatorName)
    SELECT N'代煎工单', i.DecoctID, d.Status, i.Status, @Op
    FROM inserted i
    JOIN deleted d ON d.DecoctID = i.DecoctID
    WHERE i.Status <> d.Status;
END
GO

/* ---------- 3 挂号单状态流水 ---------- */
CREATE OR ALTER TRIGGER dbo.trg_Registration_StatusLog
ON dbo.Registration
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Op NVARCHAR(50) =
        COALESCE(CAST(SESSION_CONTEXT(N'operator') AS NVARCHAR(50)), N'system');

    INSERT INTO dbo.StatusLog (BizType, BizID, FromStatus, ToStatus, OperatorName)
    SELECT N'挂号单', i.RegID, d.Status, i.Status, @Op
    FROM inserted i
    JOIN deleted d ON d.RegID = i.RegID
    WHERE i.Status <> d.Status;
END
GO

/* ---------- 4 处方状态流水 ---------- */
CREATE OR ALTER TRIGGER dbo.trg_Prescription_StatusLog
ON dbo.Prescription
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Op NVARCHAR(50) =
        COALESCE(CAST(SESSION_CONTEXT(N'operator') AS NVARCHAR(50)), N'system');

    INSERT INTO dbo.StatusLog (BizType, BizID, FromStatus, ToStatus, OperatorName)
    SELECT N'处方', i.PrescID, d.Status, i.Status, @Op
    FROM inserted i
    JOIN deleted d ON d.PrescID = i.PrescID
    WHERE i.Status <> d.Status;
END
GO

/* ---------- 5 药费实收 >= 应收（约束之外的友好提示） ---------- */
CREATE OR ALTER TRIGGER dbo.trg_Payment_Check
ON dbo.Payment
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted WHERE PayType = N'药费' AND Received < Receivable)
        THROW 50011, N'药费实收金额不能小于应收金额', 1;
END
GO

PRINT N'23_triggers.sql 执行完成：5 个触发器已创建。';
GO
