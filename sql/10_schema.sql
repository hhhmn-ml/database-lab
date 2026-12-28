SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ==========================================================
   TCMOutpatient 中医门诊一体化诊疗服务管理系统
   文件：sql/10_schema.sql   作者：A 组长
   作用：建库 + 13 张表 + 主键/外键/CHECK/唯一约束/索引
   执行顺序：第 1 个执行（见 sql/00_readme.txt）
   注意：本脚本会删除并重建 13 张表，重跑会清空业务数据！
   ========================================================== */

IF DB_ID(N'TCMOutpatient') IS NULL
    CREATE DATABASE TCMOutpatient;
GO

USE TCMOutpatient;
GO

/* ---------- 先按依赖倒序删表，保证可重复执行 ---------- */
DROP TABLE IF EXISTS dbo.StatusLog;
DROP TABLE IF EXISTS dbo.Payment;
DROP TABLE IF EXISTS dbo.DecoctionOrder;
DROP TABLE IF EXISTS dbo.PrescItem;
DROP TABLE IF EXISTS dbo.Prescription;
DROP TABLE IF EXISTS dbo.Visit;
DROP TABLE IF EXISTS dbo.Registration;
DROP TABLE IF EXISTS dbo.Schedule;
DROP TABLE IF EXISTS dbo.UserAccount;
DROP TABLE IF EXISTS dbo.Doctor;
DROP TABLE IF EXISTS dbo.Patient;
DROP TABLE IF EXISTS dbo.Drug;
DROP TABLE IF EXISTS dbo.Department;
GO

/* ---------- 1 科室 ---------- */
CREATE TABLE dbo.Department (
    DeptID    INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    DeptName  NVARCHAR(50) NOT NULL,
    Phone     NVARCHAR(20) NULL,
    Location  NVARCHAR(50) NULL,
    CONSTRAINT UQ_Department_Name UNIQUE (DeptName)
);

/* ---------- 2 医师 ---------- */
CREATE TABLE dbo.Doctor (
    DoctorID    INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    DoctorName  NVARCHAR(50) NOT NULL,
    Gender      NCHAR(1) NOT NULL,
    Title       NVARCHAR(20) NOT NULL CONSTRAINT DF_Doctor_Title DEFAULT N'主治医师',
    LicenseNo   NVARCHAR(30) NOT NULL,
    DeptID      INT NOT NULL,
    Specialty   NVARCHAR(100) NULL,
    RegFee      DECIMAL(8,2) NOT NULL CONSTRAINT DF_Doctor_RegFee DEFAULT 0,
    CONSTRAINT CK_Doctor_Gender CHECK (Gender IN (N'男', N'女')),
    CONSTRAINT CK_Doctor_RegFee CHECK (RegFee >= 0),
    CONSTRAINT UQ_Doctor_License UNIQUE (LicenseNo),
    CONSTRAINT FK_Doctor_Dept FOREIGN KEY (DeptID) REFERENCES dbo.Department(DeptID)
);

/* ---------- 3 排班（号源） ---------- */
CREATE TABLE dbo.Schedule (
    ScheduleID  INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    DoctorID    INT NOT NULL,
    WorkDate    DATE NOT NULL,
    TimeSlot    NVARCHAR(10) NOT NULL,
    TotalNo     INT NOT NULL,
    UsedNo      INT NOT NULL CONSTRAINT DF_Schedule_UsedNo DEFAULT 0,
    CONSTRAINT CK_Schedule_Slot CHECK (TimeSlot IN (N'上午', N'下午', N'夜诊')),
    CONSTRAINT CK_Schedule_TotalNo CHECK (TotalNo > 0),
    CONSTRAINT CK_Schedule_UsedNo CHECK (UsedNo >= 0 AND UsedNo <= TotalNo),
    CONSTRAINT UQ_Schedule_DoctorTime UNIQUE (DoctorID, WorkDate, TimeSlot),
    CONSTRAINT FK_Schedule_Doctor FOREIGN KEY (DoctorID) REFERENCES dbo.Doctor(DoctorID)
);

/* ---------- 4 患者 ---------- */
CREATE TABLE dbo.Patient (
    PatientID   INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    PatientName NVARCHAR(50) NOT NULL,
    Gender      NCHAR(1) NOT NULL,
    BirthDate   DATE NULL,
    Phone       NVARCHAR(20) NOT NULL,
    IDCard      NVARCHAR(18) NULL,
    Allergy     NVARCHAR(200) NULL,
    History     NVARCHAR(500) NULL,
    CONSTRAINT CK_Patient_Gender CHECK (Gender IN (N'男', N'女')),
    CONSTRAINT CK_Patient_Phone CHECK (Phone <> N'')
);
/* 身份证唯一；允许为空（过滤唯一索引，同一个人只留一个非空身份证） */
CREATE UNIQUE INDEX UX_Patient_IDCard ON dbo.Patient(IDCard) WHERE IDCard IS NOT NULL;

/* ---------- 5 药品（饮片 + 中成药） ---------- */
CREATE TABLE dbo.Drug (
    DrugID      INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    DrugCode    NVARCHAR(20) NOT NULL,
    DrugName    NVARCHAR(50) NOT NULL,
    Category    NVARCHAR(10) NOT NULL,
    Spec        NVARCHAR(20) NULL,
    Unit        NVARCHAR(10) NOT NULL CONSTRAINT DF_Drug_Unit DEFAULT N'g',
    UnitPrice   DECIMAL(10,2) NOT NULL,
    StockQty    DECIMAL(12,2) NOT NULL CONSTRAINT DF_Drug_Stock DEFAULT 0,
    SafetyStock DECIMAL(12,2) NOT NULL CONSTRAINT DF_Drug_Safety DEFAULT 0,
    CanDecoct   BIT NOT NULL CONSTRAINT DF_Drug_CanDecoct DEFAULT 1,
    CONSTRAINT CK_Drug_Category CHECK (Category IN (N'饮片', N'中成药', N'其他')),
    CONSTRAINT CK_Drug_Price CHECK (UnitPrice >= 0),
    CONSTRAINT CK_Drug_Stock CHECK (StockQty >= 0),
    CONSTRAINT CK_Drug_Safety CHECK (SafetyStock >= 0),
    CONSTRAINT UQ_Drug_Code UNIQUE (DrugCode)
);
CREATE INDEX IX_Drug_Name ON dbo.Drug(DrugName);

/* ---------- 6 挂号单 ---------- */
CREATE TABLE dbo.Registration (
    RegID       INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    PatientID   INT NOT NULL,
    ScheduleID  INT NOT NULL,
    SeqNo       INT NOT NULL,
    RegTime     DATETIME2(0) NOT NULL CONSTRAINT DF_Reg_Time DEFAULT SYSDATETIME(),
    RegFee      DECIMAL(8,2) NOT NULL,
    Status      NVARCHAR(10) NOT NULL CONSTRAINT DF_Reg_Status DEFAULT N'已挂号',
    CONSTRAINT CK_Reg_Status CHECK (Status IN (N'已挂号', N'已就诊', N'已退号')),
    CONSTRAINT CK_Reg_Fee CHECK (RegFee >= 0),
    CONSTRAINT CK_Reg_SeqNo CHECK (SeqNo > 0),
    CONSTRAINT UQ_Reg_ScheduleSeq UNIQUE (ScheduleID, SeqNo),
    CONSTRAINT FK_Reg_Patient FOREIGN KEY (PatientID) REFERENCES dbo.Patient(PatientID),
    CONSTRAINT FK_Reg_Schedule FOREIGN KEY (ScheduleID) REFERENCES dbo.Schedule(ScheduleID)
);
CREATE INDEX IX_Reg_Patient ON dbo.Registration(PatientID);

/* ---------- 7 就诊记录 ---------- */
CREATE TABLE dbo.Visit (
    VisitID    INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    RegID      INT NOT NULL,
    VisitTime  DATETIME2(0) NOT NULL CONSTRAINT DF_Visit_Time DEFAULT SYSDATETIME(),
    Chief      NVARCHAR(200) NULL,
    FourExam   NVARCHAR(400) NULL,
    Syndrome   NVARCHAR(100) NULL,
    Treatment  NVARCHAR(200) NULL,
    Diagnosis  NVARCHAR(200) NULL,
    CONSTRAINT UQ_Visit_Reg UNIQUE (RegID),
    CONSTRAINT FK_Visit_Reg FOREIGN KEY (RegID) REFERENCES dbo.Registration(RegID)
);

/* ---------- 8 处方 ---------- */
CREATE TABLE dbo.Prescription (
    PrescID      INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    VisitID      INT NOT NULL,
    PrescType    NVARCHAR(10) NOT NULL CONSTRAINT DF_Presc_Type DEFAULT N'中药饮片',
    Doses        INT NOT NULL,
    DecoctMethod NVARCHAR(20) NULL,
    NeedDecoction BIT NOT NULL CONSTRAINT DF_Presc_NeedDecoction DEFAULT 0,
    Status       NVARCHAR(10) NOT NULL CONSTRAINT DF_Presc_Status DEFAULT N'草稿',
    TotalAmount  DECIMAL(10,2) NOT NULL CONSTRAINT DF_Presc_Total DEFAULT 0,
    CreatedAt    DATETIME2(0) NOT NULL CONSTRAINT DF_Presc_Created DEFAULT SYSDATETIME(),
    CONSTRAINT CK_Presc_Type CHECK (PrescType IN (N'中药饮片', N'中成药')),
    CONSTRAINT CK_Presc_Doses CHECK (Doses > 0),
    CONSTRAINT CK_Presc_Status CHECK (Status IN (N'草稿', N'待审方', N'已调剂', N'已缴费', N'已退方')),
    CONSTRAINT CK_Presc_Total CHECK (TotalAmount >= 0),
    CONSTRAINT FK_Presc_Visit FOREIGN KEY (VisitID) REFERENCES dbo.Visit(VisitID)
);
CREATE INDEX IX_Presc_Visit ON dbo.Prescription(VisitID);
CREATE INDEX IX_Presc_Status ON dbo.Prescription(Status);

/* ---------- 9 处方明细（复合主键，处方删除时级联） ---------- */
CREATE TABLE dbo.PrescItem (
    PrescID     INT NOT NULL,
    DrugID      INT NOT NULL,
    DosePerDose DECIMAL(10,2) NOT NULL,
    UsageText   NVARCHAR(50) NULL,
    CONSTRAINT PK_PrescItem PRIMARY KEY (PrescID, DrugID),
    CONSTRAINT CK_Item_Dose CHECK (DosePerDose > 0),
    CONSTRAINT FK_Item_Presc FOREIGN KEY (PrescID) REFERENCES dbo.Prescription(PrescID) ON DELETE CASCADE,
    CONSTRAINT FK_Item_Drug FOREIGN KEY (DrugID) REFERENCES dbo.Drug(DrugID)
);

/* ---------- 10 代煎工单 ---------- */
CREATE TABLE dbo.DecoctionOrder (
    DecoctID   INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    PrescID    INT NOT NULL,
    OrderNo    NVARCHAR(20) NOT NULL,
    AcceptTime DATETIME2(0) NULL,
    FinishTime DATETIME2(0) NULL,
    PickupType NVARCHAR(10) NOT NULL CONSTRAINT DF_Decoct_Pickup DEFAULT N'自取',
    Status     NVARCHAR(10) NOT NULL CONSTRAINT DF_Decoct_Status DEFAULT N'待接单',
    Remark     NVARCHAR(100) NULL,
    CONSTRAINT CK_Decoct_Pickup CHECK (PickupType IN (N'自取', N'配送')),
    CONSTRAINT CK_Decoct_Status CHECK (Status IN (N'待接单', N'煎制中', N'已完成', N'已取药')),
    CONSTRAINT UQ_Decoct_Presc UNIQUE (PrescID),
    CONSTRAINT UQ_Decoct_OrderNo UNIQUE (OrderNo),
    CONSTRAINT FK_Decoct_Presc FOREIGN KEY (PrescID) REFERENCES dbo.Prescription(PrescID)
);

/* ---------- 11 缴费单 ---------- */
CREATE TABLE dbo.Payment (
    PayID      INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    PayType    NVARCHAR(10) NOT NULL,
    RegID      INT NULL,
    PrescID    INT NULL,
    Receivable DECIMAL(10,2) NOT NULL,
    Received   DECIMAL(10,2) NOT NULL,
    PayMethod  NVARCHAR(10) NOT NULL,
    PayTime    DATETIME2(0) NOT NULL CONSTRAINT DF_Pay_Time DEFAULT SYSDATETIME(),
    Cashier    NVARCHAR(50) NOT NULL,
    CONSTRAINT CK_Pay_Type CHECK (PayType IN (N'挂号费', N'药费', N'退挂号费')),
    CONSTRAINT CK_Pay_Method CHECK (PayMethod IN (N'现金', N'微信', N'支付宝', N'银行卡', N'医保')),
    CONSTRAINT CK_Pay_OneRef CHECK ((RegID IS NOT NULL AND PrescID IS NULL) OR (RegID IS NULL AND PrescID IS NOT NULL)),
    CONSTRAINT CK_Pay_Amount CHECK (
        (PayType = N'退挂号费' AND Received < 0)
        OR (PayType <> N'退挂号费' AND Received >= 0 AND Received >= Receivable)
    ),
    CONSTRAINT FK_Pay_Reg FOREIGN KEY (RegID) REFERENCES dbo.Registration(RegID),
    CONSTRAINT FK_Pay_Presc FOREIGN KEY (PrescID) REFERENCES dbo.Prescription(PrescID)
);
/* 一张挂号单只能有一条挂号费；一张处方只能缴一次药费 */
CREATE UNIQUE INDEX UX_Pay_RegFee ON dbo.Payment(RegID) WHERE PayType = N'挂号费';
CREATE UNIQUE INDEX UX_Pay_RegRefund ON dbo.Payment(RegID) WHERE PayType = N'退挂号费';
CREATE UNIQUE INDEX UX_Pay_PrescFee ON dbo.Payment(PrescID) WHERE PayType = N'药费';

/* ---------- 12 账号（密码只存哈希+盐） ---------- */
CREATE TABLE dbo.UserAccount (
    UserID      INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    Username    NVARCHAR(50) NOT NULL,
    PwdHash     VARBINARY(32) NOT NULL,
    PwdSalt     VARBINARY(16) NOT NULL,
    RoleCode    NVARCHAR(20) NOT NULL,
    DisplayName NVARCHAR(50) NOT NULL,
    DoctorID    INT NULL,
    IsActive    BIT NOT NULL CONSTRAINT DF_User_Active DEFAULT 1,
    FailCount   INT NOT NULL CONSTRAINT DF_User_Fail DEFAULT 0,
    LockUntil   DATETIME2(0) NULL,
    CONSTRAINT UQ_User_Username UNIQUE (Username),
    CONSTRAINT CK_User_Role CHECK (RoleCode IN (N'admin', N'registrar', N'doctor', N'pharmacist', N'cashier')),
    CONSTRAINT CK_User_FailCount CHECK (FailCount >= 0),
    CONSTRAINT FK_User_Doctor FOREIGN KEY (DoctorID) REFERENCES dbo.Doctor(DoctorID)
);

/* ---------- 13 状态流水（触发器自动写入，可回放流程） ---------- */
CREATE TABLE dbo.StatusLog (
    LogID        BIGINT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    BizType      NVARCHAR(20) NOT NULL,
    BizID        INT NOT NULL,
    FromStatus   NVARCHAR(20) NULL,
    ToStatus     NVARCHAR(20) NOT NULL,
    OperatorName NVARCHAR(50) NOT NULL,
    LogTime      DATETIME2(0) NOT NULL CONSTRAINT DF_Log_Time DEFAULT SYSDATETIME(),
    CONSTRAINT CK_Log_BizType CHECK (BizType IN (N'挂号单', N'处方', N'代煎工单'))
);
CREATE INDEX IX_StatusLog_Biz ON dbo.StatusLog(BizType, BizID, LogTime);
GO

PRINT N'10_schema.sql 执行完成：13 张表已创建。';
GO