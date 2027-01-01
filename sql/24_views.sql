SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ==========================================================
   文件：sql/24_views.sql   作者：A 组长
   作用：13 个视图 + 给 app_user 授予视图 SELECT 权限
   为什么用视图：app_user 没有表权限，页面只能通过视图读取数据；
                 视图只暴露需要的列，也是一种“列级最小权限”。
   ========================================================== */

USE TCMOutpatient;
GO

/* 1 排班余号 */
CREATE OR ALTER VIEW dbo.v_DoctorScheduleRemain AS
SELECT s.ScheduleID, dp.DeptID, dp.DeptName, d.DoctorID, d.DoctorName,
       s.WorkDate, s.TimeSlot, s.TotalNo, s.UsedNo,
       (s.TotalNo - s.UsedNo) AS RemainNo, d.RegFee
FROM dbo.Schedule s
JOIN dbo.Doctor d ON d.DoctorID = s.DoctorID
JOIN dbo.Department dp ON dp.DeptID = d.DeptID;
GO

/* 2 患者列表（建档后可查） */
CREATE OR ALTER VIEW dbo.v_PatientList AS
SELECT PatientID, PatientName, Gender, BirthDate, Phone, IDCard, Allergy, History
FROM dbo.Patient;
GO

/* 3 挂号单列表（含患者、医师、时段；页面按 WorkDate 过滤） */
CREATE OR ALTER VIEW dbo.v_RegistrationList AS
SELECT r.RegID, r.SeqNo, r.RegTime, r.RegFee, r.Status,
       p.PatientID, p.PatientName, p.Gender, p.BirthDate, p.Phone,
       s.ScheduleID, s.WorkDate, s.TimeSlot,
       d.DoctorID, d.DoctorName, dp.DeptID, dp.DeptName
FROM dbo.Registration r
JOIN dbo.Patient p ON p.PatientID = r.PatientID
JOIN dbo.Schedule s ON s.ScheduleID = r.ScheduleID
JOIN dbo.Doctor d ON d.DoctorID = s.DoctorID
JOIN dbo.Department dp ON dp.DeptID = d.DeptID;
GO

/* 4 患者既往就诊 */
CREATE OR ALTER VIEW dbo.v_VisitHistory AS
SELECT v.VisitID, v.RegID, p.PatientID, p.PatientName, v.VisitTime,
       v.Chief, v.FourExam, v.Syndrome, v.Treatment, v.Diagnosis,
       d.DoctorName, dp.DeptName
FROM dbo.Visit v
JOIN dbo.Registration r ON r.RegID = v.RegID
JOIN dbo.Patient p ON p.PatientID = r.PatientID
JOIN dbo.Schedule s ON s.ScheduleID = r.ScheduleID
JOIN dbo.Doctor d ON d.DoctorID = s.DoctorID
JOIN dbo.Department dp ON dp.DeptID = d.DeptID;
GO

/* 5 药品清单 */
CREATE OR ALTER VIEW dbo.v_DrugList AS
SELECT DrugID, DrugCode, DrugName, Category, Spec, Unit,
       UnitPrice, StockQty, SafetyStock, CanDecoct
FROM dbo.Drug;
GO

/* 6 处方列表（药房 / 缴费 / 报表共用） */
CREATE OR ALTER VIEW dbo.v_PrescriptionList AS
SELECT p.PrescID, p.VisitID, r.RegID, pt.PatientID, pt.PatientName,
       d.DoctorID, d.DoctorName, dp.DeptName,
       p.PrescType, p.Doses, p.TotalAmount, p.Status, p.NeedDecoction, p.CreatedAt
FROM dbo.Prescription p
JOIN dbo.Visit v ON v.VisitID = p.VisitID
JOIN dbo.Registration r ON r.RegID = v.RegID
JOIN dbo.Patient pt ON pt.PatientID = r.PatientID
JOIN dbo.Schedule s ON s.ScheduleID = r.ScheduleID
JOIN dbo.Doctor d ON d.DoctorID = s.DoctorID
JOIN dbo.Department dp ON dp.DeptID = d.DeptID;
GO

/* 7 处方明细（含行金额 = 单价 × 每剂用量 × 剂数） */
CREATE OR ALTER VIEW dbo.v_PrescriptionDetail AS
SELECT i.PrescID, i.DrugID, dr.DrugCode, dr.DrugName, dr.Unit, dr.UnitPrice,
       i.DosePerDose, p.Doses, i.UsageText,
       CAST(dr.UnitPrice * i.DosePerDose * p.Doses AS DECIMAL(10,2)) AS LineAmount,
       dr.StockQty
FROM dbo.PrescItem i
JOIN dbo.Prescription p ON p.PrescID = i.PrescID
JOIN dbo.Drug dr ON dr.DrugID = i.DrugID;
GO

/* 8 代煎进度 */
CREATE OR ALTER VIEW dbo.v_DecoctionProgress AS
SELECT o.DecoctID, o.OrderNo, o.PrescID, pt.PatientName, d.DoctorName,
       o.Status, o.AcceptTime, o.FinishTime, o.PickupType, p.CreatedAt
FROM dbo.DecoctionOrder o
JOIN dbo.Prescription p ON p.PrescID = o.PrescID
JOIN dbo.Visit v ON v.VisitID = p.VisitID
JOIN dbo.Registration r ON r.RegID = v.RegID
JOIN dbo.Patient pt ON pt.PatientID = r.PatientID
JOIN dbo.Schedule s ON s.ScheduleID = r.ScheduleID
JOIN dbo.Doctor d ON d.DoctorID = s.DoctorID;
GO

/* 9 低库存预警 */
CREATE OR ALTER VIEW dbo.v_DrugStockAlert AS
SELECT DrugID, DrugCode, DrugName, Unit, StockQty, SafetyStock,
       CAST(SafetyStock - StockQty AS DECIMAL(12,2)) AS Gap
FROM dbo.Drug
WHERE StockQty < SafetyStock;
GO

/* 10 医师工作量（按日） */
CREATE OR ALTER VIEW dbo.v_DoctorWorkload AS
SELECT d.DoctorID, d.DoctorName, dp.DeptName,
       CAST(v.VisitTime AS DATE) AS VisitDate,
       COUNT(DISTINCT v.VisitID) AS VisitCount,
       COUNT(DISTINCT p.PrescID) AS PrescCount,
       ISNULL(SUM(p.TotalAmount), 0) AS TotalAmount
FROM dbo.Visit v
JOIN dbo.Registration r ON r.RegID = v.RegID
JOIN dbo.Schedule s ON s.ScheduleID = r.ScheduleID
JOIN dbo.Doctor d ON d.DoctorID = s.DoctorID
JOIN dbo.Department dp ON dp.DeptID = d.DeptID
LEFT JOIN dbo.Prescription p ON p.VisitID = v.VisitID
GROUP BY d.DoctorID, d.DoctorName, dp.DeptName, CAST(v.VisitTime AS DATE);
GO

/* 11 药品消耗 Top 20 */
CREATE OR ALTER VIEW dbo.v_DrugConsumptionTop AS
SELECT TOP 20 dr.DrugID, dr.DrugName, dr.Unit,
       CAST(SUM(i.DosePerDose * p.Doses) AS DECIMAL(12,2)) AS TotalQty,
       CAST(SUM(dr.UnitPrice * i.DosePerDose * p.Doses) AS DECIMAL(12,2)) AS TotalAmount
FROM dbo.PrescItem i
JOIN dbo.Prescription p ON p.PrescID = i.PrescID
JOIN dbo.Drug dr ON dr.DrugID = i.DrugID
WHERE p.Status IN (N'已调剂', N'已缴费')
GROUP BY dr.DrugID, dr.DrugName, dr.Unit
ORDER BY TotalQty DESC;
GO

/* 12 代煎统计 */
CREATE OR ALTER VIEW dbo.v_DecoctionStat AS
SELECT COUNT(*) AS CompletedCount,
       CAST(AVG(CASE WHEN AcceptTime IS NOT NULL AND FinishTime IS NOT NULL
                     THEN DATEDIFF(MINUTE, AcceptTime, FinishTime) / 60.0 END) AS DECIMAL(8,2)) AS AvgHours
FROM dbo.DecoctionOrder
WHERE Status IN (N'已完成', N'已取药');
GO

/* 13 状态流水（审计 / 报表） */
CREATE OR ALTER VIEW dbo.v_StatusLog AS
SELECT LogID, BizType, BizID, FromStatus, ToStatus, OperatorName, LogTime
FROM dbo.StatusLog;
GO

/* ---------- 给应用账号授予视图只读权限 ---------- */
GRANT SELECT ON dbo.v_DoctorScheduleRemain TO app_user;
GRANT SELECT ON dbo.v_PatientList          TO app_user;
GRANT SELECT ON dbo.v_RegistrationList     TO app_user;
GRANT SELECT ON dbo.v_VisitHistory         TO app_user;
GRANT SELECT ON dbo.v_DrugList             TO app_user;
GRANT SELECT ON dbo.v_PrescriptionList     TO app_user;
GRANT SELECT ON dbo.v_PrescriptionDetail   TO app_user;
GRANT SELECT ON dbo.v_DecoctionProgress    TO app_user;
GRANT SELECT ON dbo.v_DrugStockAlert       TO app_user;
GRANT SELECT ON dbo.v_DoctorWorkload       TO app_user;
GRANT SELECT ON dbo.v_DrugConsumptionTop   TO app_user;
GRANT SELECT ON dbo.v_DecoctionStat        TO app_user;
GRANT SELECT ON dbo.v_StatusLog            TO app_user;
GO

PRINT N'24_views.sql 执行完成：13 个视图已创建并授权。';
GO