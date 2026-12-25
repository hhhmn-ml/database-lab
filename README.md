# TCMOutpatient 中医门诊一体化诊疗服务管理系统

数据库应用系统课程设计。**SQL Server + Python(tkinter) + pyodbc**，三人协作，Git 管理。

业务流程：挂号 → 接诊辨证 → 开方 → 药房调剂（扣库存）→ 代煎 → 缴费。

## 目录结构

```
sql/     数据库脚本（按编号顺序执行，见 sql/00_readme.txt）
app/     客户端原型（Python tkinter）
  config.py / config.ini.example / db.py   连接层（只由 A 修改）
  main.py                                   主窗口与角色装配
  pages/                                    各功能页面
doc/     设计文档、测试报告、演示脚本、答辩材料
```

## 从零部署（8 步）

1. 安装 SQL Server Express（实例名 SQLEXPRESS）、SSMS、Python 3.11（勾选 tcl/tk）、Git、ODBC Driver 17/18。
2. SSMS 连接 `localhost\SQLEXPRESS`（Windows 身份验证），确认实例可连。
3. 在 SSMS 里按顺序执行：`sql/10_schema.sql` → `11_security.sql` → `12_proc_account.sql` → `13_proc_register.sql` → `20_proc_clinic.sql` → `21_proc_payment.sql` → `22_proc_pharmacy.sql` → `23_triggers.sql` → `24_views.sql` → `30_seed_master.sql` → `31_seed_demo.sql`。
4. 若提示未开启混合模式：右键实例 → 属性 → 安全性 → 选“SQL Server 和 Windows 身份验证模式” → 重启服务。
5. `cd app`，`python -m pip install -r requirements.txt`。
6. 把 `app/config.ini.example` 复制为 `app/config.ini`，按本机情况填写（此文件不提交 Git）。
7. 双击 `app/run.bat`（或 `python app/main.py`）启动。
8. 用测试账号登录：`reg01`（挂号员）/ `doc01`（医师）/ `phar01`（药师）/ `cash01`（收费员）/ `admin`（管理员），密码都是 `123456`。

## 测试账号

| 账号 | 角色 | 能看到的功能 |
|---|---|---|
| reg01 | registrar | 挂号 |
| doc01 | doctor | 接诊开方 |
| phar01 | pharmacist | 药房调剂、代煎管理 |
| cash01 | cashier | 收费 |
| admin | admin | 全部页面（含统计报表） |

## 安全设计要点

- `app_user` 只有存储过程 EXECUTE 权限和视图 SELECT 权限，不能直接读写任何表；
- 密码只存 `SHA2_256` 哈希 + 随机盐，连续 5 次失败锁定 15 分钟；
- 所有写操作在存储过程里用事务 + `TRY/CATCH` + `XACT_ABORT`，失败回滚；
- 挂号用 `UPDLOCK` + 唯一约束防超挂；调剂按 `DrugID` 升序加锁防死锁；
- 触发器兜底：负库存、代煎状态非法跳转一律拦截；
- `StatusLog` 记录状态变化，操作人通过 `SESSION_CONTEXT('operator')` 传递，可回放流程；
- 数据库备份：`sql/90_backup.sql`（先用资源管理器建好 `D:\backup`）。

## 测试脚本

| 脚本 | 内容 |
|---|---|
| `sql/40_test_register.sql` | 挂号、超挂、退号、越权、密码锁定 |
| `sql/41_test_clinic_pay.sql` | 金额核对、空方提交、非法调剂、重复缴费 |
| `sql/42_test_pharmacy.sql` | 负库存拦截、非法状态、库存不足回滚、状态流水 |

前提：先执行 `30_seed_master.sql` 和 `31_seed_demo.sql`。