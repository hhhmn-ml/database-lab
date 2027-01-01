SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ==========================================================
   文件：sql/30_seed_master.sql   作者：C 组员
   作用：清空并重灌主数据：12 科室、36 医师、7 天排班、60 种药品、5 个测试账号
   说明：本脚本可重复执行（先清空再插入）；会清空业务单据，请先确认。
         测试账号密码统一为 123456（数据库里只存哈希+盐）。
   ========================================================== */

USE TCMOutpatient;
GO

SET NOCOUNT ON;

/* ---------- 按外键顺序清空 ---------- */
DELETE FROM dbo.StatusLog;
DELETE FROM dbo.Payment;
DELETE FROM dbo.DecoctionOrder;
DELETE FROM dbo.PrescItem;
DELETE FROM dbo.Prescription;
DELETE FROM dbo.Visit;
DELETE FROM dbo.Registration;
DELETE FROM dbo.Schedule;
DELETE FROM dbo.Patient;
DELETE FROM dbo.UserAccount;
DELETE FROM dbo.Doctor;
DELETE FROM dbo.Drug;
DELETE FROM dbo.Department;

/* 说明：不重置自增列。业务编号只作为数据库内部主键，
   每次重灌后从当前值继续递增，不会影响任何功能与核对。 */

/* ---------- 1 科室（12 个） ---------- */
INSERT INTO dbo.Department (DeptName, Phone, Location) VALUES
(N'内科',       N'0571-88010001', N'门诊楼 2 楼'),
(N'针灸科',     N'0571-88010002', N'门诊楼 2 楼'),
(N'推拿科',     N'0571-88010003', N'门诊楼 3 楼'),
(N'妇科',       N'0571-88010004', N'门诊楼 3 楼'),
(N'儿科',       N'0571-88010005', N'门诊楼 1 楼'),
(N'骨伤科',     N'0571-88010006', N'门诊楼 4 楼'),
(N'皮肤科',     N'0571-88010007', N'门诊楼 4 楼'),
(N'耳鼻喉科',   N'0571-88010008', N'门诊楼 3 楼'),
(N'治未病科',   N'0571-88010009', N'门诊楼 2 楼'),
(N'脾胃病科',   N'0571-88010010', N'门诊楼 2 楼'),
(N'心病科',     N'0571-88010011', N'门诊楼 5 楼'),
(N'呼吸科',     N'0571-88010012', N'门诊楼 5 楼');
GO

/* ---------- 2 医师（36 人，每科 3 人） ---------- */
DECLARE @d1  INT = (SELECT DeptID FROM dbo.Department WHERE DeptName = N'内科');
DECLARE @d2  INT = (SELECT DeptID FROM dbo.Department WHERE DeptName = N'针灸科');
DECLARE @d3  INT = (SELECT DeptID FROM dbo.Department WHERE DeptName = N'推拿科');
DECLARE @d4  INT = (SELECT DeptID FROM dbo.Department WHERE DeptName = N'妇科');
DECLARE @d5  INT = (SELECT DeptID FROM dbo.Department WHERE DeptName = N'儿科');
DECLARE @d6  INT = (SELECT DeptID FROM dbo.Department WHERE DeptName = N'骨伤科');
DECLARE @d7  INT = (SELECT DeptID FROM dbo.Department WHERE DeptName = N'皮肤科');
DECLARE @d8  INT = (SELECT DeptID FROM dbo.Department WHERE DeptName = N'耳鼻喉科');
DECLARE @d9  INT = (SELECT DeptID FROM dbo.Department WHERE DeptName = N'治未病科');
DECLARE @d10 INT = (SELECT DeptID FROM dbo.Department WHERE DeptName = N'脾胃病科');
DECLARE @d11 INT = (SELECT DeptID FROM dbo.Department WHERE DeptName = N'心病科');
DECLARE @d12 INT = (SELECT DeptID FROM dbo.Department WHERE DeptName = N'呼吸科');

INSERT INTO dbo.Doctor (DoctorName, Gender, Title, LicenseNo, DeptID, Specialty, RegFee) VALUES
(N'张明远', N'男', N'主任医师',   N'LIC-0001', @d1,  N'失眠、脾胃病', 50),
(N'李文静', N'女', N'副主任医师', N'LIC-0002', @d1,  N'失眠、更年期综合征', 30),
(N'王建国', N'男', N'主治医师',   N'LIC-0003', @d1,  N'感冒、咳嗽', 15),
(N'赵雪梅', N'女', N'主任医师',   N'LIC-0004', @d2,  N'颈肩腰腿痛、面瘫', 50),
(N'孙海涛', N'男', N'副主任医师', N'LIC-0005', @d2,  N'失眠、偏头痛', 30),
(N'周敏',   N'女', N'主治医师',   N'LIC-0006', @d2,  N'月经不调、肥胖', 15),
(N'吴国强', N'男', N'主任医师',   N'LIC-0007', @d3,  N'颈椎病、腰椎间盘突出', 50),
(N'郑丽华', N'女', N'副主任医师', N'LIC-0008', @d3,  N'小儿推拿、消化不良', 30),
(N'冯建军', N'男', N'主治医师',   N'LIC-0009', @d3,  N'肩周炎、运动损伤', 15),
(N'陈晓燕', N'女', N'主任医师',   N'LIC-0010', @d4,  N'月经不调、不孕', 50),
(N'褚慧敏', N'女', N'副主任医师', N'LIC-0011', @d4,  N'盆腔炎、带下病', 30),
(N'卫兰',   N'女', N'主治医师',   N'LIC-0012', @d4,  N'痛经、产后调理', 15),
(N'蒋志强', N'男', N'主任医师',   N'LIC-0013', @d5,  N'小儿咳嗽、厌食', 50),
(N'沈芳',   N'女', N'副主任医师', N'LIC-0014', @d5,  N'小儿腹泻、遗尿', 30),
(N'韩丽',   N'女', N'主治医师',   N'LIC-0015', @d5,  N'小儿感冒、湿疹', 15),
(N'杨振华', N'男', N'主任医师',   N'LIC-0016', @d6,  N'骨折、脱位', 50),
(N'朱立新', N'男', N'副主任医师', N'LIC-0017', @d6,  N'软组织损伤、关节炎', 30),
(N'秦伟',   N'男', N'主治医师',   N'LIC-0018', @d6,  N'骨质疏松、腱鞘炎', 15),
(N'尤美玲', N'女', N'主任医师',   N'LIC-0019', @d7,  N'湿疹、荨麻疹', 50),
(N'许文博', N'男', N'副主任医师', N'LIC-0020', @d7,  N'痤疮、脱发', 30),
(N'何静',   N'女', N'主治医师',   N'LIC-0021', @d7,  N'带状疱疹、黄褐斑', 15),
(N'吕志刚', N'男', N'主任医师',   N'LIC-0022', @d8,  N'过敏性鼻炎、咽炎', 50),
(N'施雅琴', N'女', N'副主任医师', N'LIC-0023', @d8,  N'耳鸣、慢性咽炎', 30),
(N'张涛',   N'男', N'主治医师',   N'LIC-0024', @d8,  N'鼻窦炎、中耳炎', 15),
(N'孔令仪', N'女', N'主任医师',   N'LIC-0025', @d9,  N'体质调理、亚健康', 50),
(N'曹永康', N'男', N'副主任医师', N'LIC-0026', @d9,  N'失眠、疲劳综合征', 30),
(N'严丽娟', N'女', N'主治医师',   N'LIC-0027', @d9,  N'膏方调理、养生指导', 15),
(N'华建国', N'男', N'主任医师',   N'LIC-0028', @d10, N'胃痛、反酸、腹泻', 50),
(N'金秀英', N'女', N'副主任医师', N'LIC-0029', @d10, N'便秘、慢性胃炎', 30),
(N'魏东',   N'男', N'主治医师',   N'LIC-0030', @d10, N'消化不良、肠易激', 15),
(N'陶志远', N'男', N'主任医师',   N'LIC-0031', @d11, N'冠心病、心悸', 50),
(N'姜丽',   N'女', N'副主任医师', N'LIC-0032', @d11, N'高血压、心律失常', 30),
(N'戚宏伟', N'男', N'主治医师',   N'LIC-0033', @d11, N'胸闷、失眠', 15),
(N'谢文静', N'女', N'主任医师',   N'LIC-0034', @d12, N'哮喘、慢性咳嗽', 50),
(N'邹立国', N'男', N'副主任医师', N'LIC-0035', @d12, N'慢阻肺、支气管炎', 30),
(N'喻小梅', N'女', N'主治医师',   N'LIC-0036', @d12, N'过敏性鼻炎、感冒', 15);
GO

/* ---------- 3 排班：每位医师未来 7 天、上午 20 个号 / 下午 12 个号 ---------- */
;WITH n AS (
    SELECT TOP 7 ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS k
    FROM sys.all_objects
)
INSERT INTO dbo.Schedule (DoctorID, WorkDate, TimeSlot, TotalNo)
SELECT d.DoctorID,
       DATEADD(DAY, n.k, CAST(SYSDATETIME() AS DATE)),
       x.Slot,
       CASE x.Slot WHEN N'上午' THEN 20 ELSE 12 END
FROM dbo.Doctor d
CROSS JOIN n
CROSS JOIN (VALUES (N'上午'), (N'下午')) x(Slot);
GO

/* ---------- 4 药品：40 味饮片 + 20 种中成药 ---------- */
INSERT INTO dbo.Drug (DrugCode, DrugName, Category, Spec, Unit, UnitPrice, StockQty, SafetyStock, CanDecoct) VALUES
(N'YP001', N'人参',     N'饮片', N'统片', N'g', 3.00, 2000,  500, 1),
(N'YP002', N'黄芪',     N'饮片', N'统片', N'g', 0.15, 5000, 1000, 1),
(N'YP003', N'白术',     N'饮片', N'统片', N'g', 0.18, 5000, 1000, 1),
(N'YP004', N'茯苓',     N'饮片', N'统片', N'g', 0.12, 5000, 1000, 1),
(N'YP005', N'甘草',     N'饮片', N'统片', N'g', 0.10, 5000, 1000, 1),
(N'YP006', N'当归',     N'饮片', N'统片', N'g', 0.22, 5000, 1000, 1),
(N'YP007', N'熟地黄',   N'饮片', N'统片', N'g', 0.20, 5000, 1000, 1),
(N'YP008', N'白芍',     N'饮片', N'统片', N'g', 0.16, 5000, 1000, 1),
(N'YP009', N'川芎',     N'饮片', N'统片', N'g', 0.30, 5000, 1000, 1),
(N'YP010', N'陈皮',     N'饮片', N'统片', N'g', 0.08, 5000, 1000, 1),
(N'YP011', N'法半夏',   N'饮片', N'统片', N'g', 0.25, 3000,  800, 1),
(N'YP012', N'桂枝',     N'饮片', N'统片', N'g', 0.09, 5000, 1000, 1),
(N'YP013', N'麻黄',     N'饮片', N'统片', N'g', 0.10, 2000,  500, 1),
(N'YP014', N'苦杏仁',   N'饮片', N'统片', N'g', 0.14, 3000,  800, 1),
(N'YP015', N'石膏',     N'饮片', N'统片', N'g', 0.05, 5000, 1000, 1),
(N'YP016', N'知母',     N'饮片', N'统片', N'g', 0.20, 3000,  800, 1),
(N'YP017', N'柴胡',     N'饮片', N'统片', N'g', 0.25, 3000,  800, 1),
(N'YP018', N'黄芩',     N'饮片', N'统片', N'g', 0.18, 3000,  800, 1),
(N'YP019', N'黄连',     N'饮片', N'统片', N'g', 0.90, 2000,  500, 1),
(N'YP020', N'栀子',     N'饮片', N'统片', N'g', 0.20, 3000,  800, 1),
(N'YP021', N'大黄',     N'饮片', N'统片', N'g', 0.12, 3000,  800, 1),
(N'YP022', N'芒硝',     N'饮片', N'统片', N'g', 0.06, 2000,  500, 1),
(N'YP023', N'枳实',     N'饮片', N'统片', N'g', 0.15, 3000,  800, 1),
(N'YP024', N'厚朴',     N'饮片', N'统片', N'g', 0.18, 3000,  800, 1),
(N'YP025', N'酸枣仁',   N'饮片', N'统片', N'g', 0.80, 2000,  500, 1),
(N'YP026', N'远志',     N'饮片', N'统片', N'g', 0.45, 2000,  500, 1),
(N'YP027', N'龙眼肉',   N'饮片', N'统片', N'g', 0.50, 2000,  500, 1),
(N'YP028', N'木香',     N'饮片', N'统片', N'g', 0.25, 3000,  800, 1),
(N'YP029', N'砂仁',     N'饮片', N'统片', N'g', 0.90, 2000,  500, 1),
(N'YP030', N'丹参',     N'饮片', N'统片', N'g', 0.14, 4000,  800, 1),
(N'YP031', N'桃仁',     N'饮片', N'统片', N'g', 0.35, 2000,  500, 1),
(N'YP032', N'红花',     N'饮片', N'统片', N'g', 0.75, 1500,  400, 1),
(N'YP033', N'牛膝',     N'饮片', N'统片', N'g', 0.12, 3000,  800, 1),
(N'YP034', N'桔梗',     N'饮片', N'统片', N'g', 0.18, 3000,  800, 1),
(N'YP035', N'升麻',     N'饮片', N'统片', N'g', 0.22, 2000,  500, 1),
(N'YP036', N'麦冬',     N'饮片', N'统片', N'g', 0.30, 3000,  800, 1),
(N'YP037', N'五味子',   N'饮片', N'统片', N'g', 0.40, 2000,  500, 1),
(N'YP038', N'枸杞子',   N'饮片', N'统片', N'g', 0.35, 3000,  800, 1),
(N'YP039', N'杜仲',     N'饮片', N'统片', N'g', 0.20, 3000,  800, 1),
(N'YP040', N'桑寄生',   N'饮片', N'统片', N'g', 0.10, 4000,  800, 1),
(N'ZC001', N'六味地黄丸',   N'中成药', N'9g×10丸', N'盒', 18.50, 300, 50, 0),
(N'ZC002', N'逍遥丸',       N'中成药', N'6g×10袋', N'盒', 12.00, 300, 50, 0),
(N'ZC003', N'归脾丸',       N'中成药', N'9g×10丸', N'盒', 15.00, 300, 50, 0),
(N'ZC004', N'补中益气丸',   N'中成药', N'6g×10袋', N'盒', 13.00, 300, 50, 0),
(N'ZC005', N'藿香正气水',   N'中成药', N'10ml×10支', N'盒', 9.50, 300, 50, 0),
(N'ZC006', N'板蓝根颗粒',   N'中成药', N'10g×20袋', N'盒', 11.00, 300, 50, 0),
(N'ZC007', N'小柴胡颗粒',   N'中成药', N'10g×10袋', N'盒', 14.00, 300, 50, 0),
(N'ZC008', N'银翘解毒片',   N'中成药', N'0.5g×24片', N'盒', 8.50, 300, 50, 0),
(N'ZC009', N'二陈丸',       N'中成药', N'6g×10袋', N'盒', 10.50, 300, 50, 0),
(N'ZC010', N'香砂养胃丸',   N'中成药', N'9g×10丸', N'盒', 12.50, 300, 50, 0),
(N'ZC011', N'生脉饮',       N'中成药', N'10ml×10支', N'盒', 16.00, 300, 50, 0),
(N'ZC012', N'安宫牛黄丸',   N'中成药', N'3g×1丸', N'盒', 98.00, 100, 20, 0),
(N'ZC013', N'十全大补丸',   N'中成药', N'9g×10丸', N'盒', 19.00, 300, 50, 0),
(N'ZC014', N'乌鸡白凤丸',   N'中成药', N'9g×10丸', N'盒', 22.00, 300, 50, 0),
(N'ZC015', N'血府逐瘀胶囊', N'中成药', N'0.4g×24粒', N'盒', 25.00, 300, 50, 0),
(N'ZC016', N'复方丹参滴丸', N'中成药', N'27mg×180丸', N'盒', 21.00, 300, 50, 0),
(N'ZC017', N'玉屏风颗粒',   N'中成药', N'5g×15袋', N'盒', 17.00, 300, 50, 0),
(N'ZC018', N'知柏地黄丸',   N'中成药', N'9g×10丸', N'盒', 16.50, 300, 50, 0),
(N'ZC019', N'金匮肾气丸',   N'中成药', N'9g×10丸', N'盒', 17.50, 300, 50, 0),
(N'ZC020', N'参苓白术散',   N'中成药', N'6g×10袋', N'盒', 14.50, 300, 50, 0);
GO

/* ---------- 5 测试账号（密码全部为 123456，仅存哈希+盐） ---------- */
DECLARE @s VARBINARY(16);
DECLARE @docID INT = (SELECT DoctorID FROM dbo.Doctor WHERE DoctorName = N'张明远');

SET @s = CRYPT_GEN_RANDOM(16);
INSERT INTO dbo.UserAccount (Username, PwdHash, PwdSalt, RoleCode, DisplayName, DoctorID)
VALUES (N'reg01', HASHBYTES('SHA2_256', @s + CONVERT(VARBINARY(200), N'123456')), @s,
        N'registrar', N'挂号员小王', NULL);

SET @s = CRYPT_GEN_RANDOM(16);
INSERT INTO dbo.UserAccount (Username, PwdHash, PwdSalt, RoleCode, DisplayName, DoctorID)
VALUES (N'doc01', HASHBYTES('SHA2_256', @s + CONVERT(VARBINARY(200), N'123456')), @s,
        N'doctor', N'张明远医师', @docID);

SET @s = CRYPT_GEN_RANDOM(16);
INSERT INTO dbo.UserAccount (Username, PwdHash, PwdSalt, RoleCode, DisplayName, DoctorID)
VALUES (N'phar01', HASHBYTES('SHA2_256', @s + CONVERT(VARBINARY(200), N'123456')), @s,
        N'pharmacist', N'李药师', NULL);

SET @s = CRYPT_GEN_RANDOM(16);
INSERT INTO dbo.UserAccount (Username, PwdHash, PwdSalt, RoleCode, DisplayName, DoctorID)
VALUES (N'cash01', HASHBYTES('SHA2_256', @s + CONVERT(VARBINARY(200), N'123456')), @s,
        N'cashier', N'收费员小陈', NULL);

SET @s = CRYPT_GEN_RANDOM(16);
INSERT INTO dbo.UserAccount (Username, PwdHash, PwdSalt, RoleCode, DisplayName, DoctorID)
VALUES (N'admin', HASHBYTES('SHA2_256', @s + CONVERT(VARBINARY(200), N'123456')), @s,
        N'admin', N'系统管理员', NULL);
GO

/* ---------- 结果核对 ---------- */
SELECT (SELECT COUNT(*) FROM dbo.Department) AS 科室数,
       (SELECT COUNT(*) FROM dbo.Doctor)     AS 医师数,
       (SELECT COUNT(*) FROM dbo.Schedule)   AS 排班数,
       (SELECT COUNT(*) FROM dbo.Drug)       AS 药品数,
       (SELECT COUNT(*) FROM dbo.UserAccount) AS 账号数;
GO

PRINT N'30_seed_master.sql 执行完成。';
GO
