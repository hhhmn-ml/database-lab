TCMOutpatient 数据库脚本执行顺序
=================================

在 SSMS 里连接 localhost\SQLEXPRESS，按下面顺序逐个打开并 F5 执行。
每个脚本都可以重复执行（10 会清空数据重建表，30 会清空主数据重灌）。

01  sql/10_schema.sql        建库 + 13 张表 + 约束索引          （A 组长）
02  sql/11_security.sql      登录 app_user、最少权限            （A 组长）
03  sql/12_proc_account.sql  登录/账号/改密码存储过程            （A 组长）
04  sql/13_proc_register.sql 患者建档、挂号、退号、余号查询      （A 组长）
05  sql/20_proc_clinic.sql   接诊、开方、明细、提交审方          （B 组员）
06  sql/21_proc_payment.sql  药费缴费                           （B 组员）
07  sql/22_proc_pharmacy.sql 调剂扣库存、代煎工单流转            （C 组员）
08  sql/23_triggers.sql      负库存拦截、非法状态拦截、状态流水  （C 组员）
09  sql/24_views.sql         13 个视图 + 给 app_user 视图权限    （A 组长）
10  sql/30_seed_master.sql   科室/医师/排班/药品/测试账号        （C 组员）
11  sql/31_seed_demo.sql     用存储过程生成一条完整演示数据      （C 组员）

可选脚本：
    sql/40_test_register.sql     挂号测试（A）
    sql/41_test_clinic_pay.sql   开方与缴费测试（B）
    sql/42_test_pharmacy.sql     药房与触发器测试（C）
    sql/90_backup.sql            数据库备份（A）

执行注意：
1. 脚本用 UTF-8（带 BOM）保存，否则 SSMS 会把中文注释/中文常量读成乱码；
2. 顺序不能乱：先建表、再建过程、再建触发器，最后建视图和种子数据；
3. 10_schema.sql 会 DROP TABLE，重跑等于清空业务数据，演示前才这么做。