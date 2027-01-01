# -*- coding: utf-8 -*-
"""挂号页（A 组长维护）。

页面契约：RegisterPage(parent, conn, user)，提供 refresh() 方法。
流程：查/建患者 -> 选日期与排班看余号 -> 挂号（sp_Register）-> 可退号（sp_CancelRegister）
"""
import datetime
import tkinter as tk
from tkinter import messagebox, ttk

import db
from pages import fill_tree, make_tree, selected_row


class RegisterPage(ttk.Frame):
    def __init__(self, parent, conn, user):
        super().__init__(parent)
        self.user = user or {}
        self.conn = conn
        self.patient = None
        self.schedule = None
        self.schedule_rows = []
        self.build()
        self.refresh()

    # ---------------- 界面 ----------------
    def build(self):
        # 1. 患者
        pf = ttk.LabelFrame(self, text="1 患者（先查询，查不到再新建）", padding=6)
        pf.pack(fill="x", padx=8, pady=4)

        ttk.Label(pf, text="姓名").grid(row=0, column=0, sticky="w")
        self.ent_name = ttk.Entry(pf, width=12)
        self.ent_name.grid(row=0, column=1, padx=4)

        ttk.Label(pf, text="性别").grid(row=0, column=2, sticky="w")
        self.cmb_gender = ttk.Combobox(pf, values=["男", "女"], width=5, state="readonly")
        self.cmb_gender.set("男")
        self.cmb_gender.grid(row=0, column=3, padx=4)

        ttk.Label(pf, text="出生日期").grid(row=0, column=4, sticky="w")
        self.ent_birth = ttk.Entry(pf, width=11)
        self.ent_birth.insert(0, "1990-01-01")
        self.ent_birth.grid(row=0, column=5, padx=4)

        ttk.Label(pf, text="电话").grid(row=0, column=6, sticky="w")
        self.ent_phone = ttk.Entry(pf, width=13)
        self.ent_phone.grid(row=0, column=7, padx=4)

        ttk.Label(pf, text="身份证").grid(row=0, column=8, sticky="w")
        self.ent_idcard = ttk.Entry(pf, width=19)
        self.ent_idcard.grid(row=0, column=9, padx=4)

        ttk.Button(pf, text="按姓名查询", command=self.search_patient).grid(row=0, column=10, padx=4)
        ttk.Button(pf, text="新建患者", command=self.create_patient).grid(row=0, column=11, padx=4)

        self.patient_tree_frame, self.patient_tree = make_tree(
            pf,
            ("PatientID", "PatientName", "Gender", "Phone", "IDCard"),
            ("编号", "姓名", "性别", "电话", "身份证"),
            (60, 100, 50, 120, 170),
            height=3,
        )
        self.patient_tree_frame.grid(row=1, column=0, columnspan=12, sticky="ew", pady=4)
        self.patient_tree.bind("<<TreeviewSelect>>", self.on_patient)

        # 2. 排班
        sf = ttk.LabelFrame(self, text="2 排班与号源", padding=6)
        sf.pack(fill="x", padx=8, pady=4)

        ttk.Label(sf, text="日期").grid(row=0, column=0, sticky="w")
        self.ent_date = ttk.Entry(sf, width=12)
        self.ent_date.insert(0, datetime.date.today().isoformat())
        self.ent_date.grid(row=0, column=1, padx=4)

        ttk.Label(sf, text="科室").grid(row=0, column=2, sticky="w")
        self.cmb_dept = ttk.Combobox(sf, width=12, state="readonly")
        self.cmb_dept.grid(row=0, column=3, padx=4)
        self.cmb_dept.bind("<<ComboboxSelected>>", lambda _e: self.fill_doctors())

        ttk.Label(sf, text="医师").grid(row=0, column=4, sticky="w")
        self.cmb_doctor = ttk.Combobox(sf, width=12, state="readonly")
        self.cmb_doctor.grid(row=0, column=5, padx=4)

        ttk.Button(sf, text="查询余号", command=self.load_schedules).grid(row=0, column=6, padx=6)

        self.sch_frame, self.sch_tree = make_tree(
            sf,
            ("ScheduleID", "DeptName", "DoctorName", "WorkDate", "TimeSlot", "TotalNo", "UsedNo", "RemainNo", "RegFee"),
            ("编号", "科室", "医师", "日期", "时段", "总号", "已挂", "余号", "挂号费"),
            (60, 90, 90, 100, 60, 60, 60, 60, 70),
            height=6,
        )
        self.sch_frame.grid(row=1, column=0, columnspan=7, sticky="ew", pady=4)
        self.sch_tree.bind("<<TreeviewSelect>>", self.on_schedule)

        # 3. 挂号操作
        af = ttk.LabelFrame(self, text="3 挂号 / 退号", padding=6)
        af.pack(fill="both", expand=True, padx=8, pady=4)

        ttk.Button(af, text="确认挂号（收费）", command=self.do_register, style="Accent.TButton").grid(row=0, column=0, padx=4)
        ttk.Button(af, text="退号", command=self.do_cancel).grid(row=0, column=1, padx=4)
        self.lbl_info = ttk.Label(af, text="请选择患者与排班", foreground="#4F6B55")
        self.lbl_info.grid(row=0, column=2, sticky="w", padx=10)

        self.reg_frame, self.reg_tree = make_tree(
            af,
            ("RegID", "SeqNo", "PatientName", "DoctorName", "TimeSlot", "Status", "RegFee"),
            ("挂号号", "号序", "患者", "医师", "时段", "状态", "挂号费"),
            (70, 50, 100, 90, 60, 70, 70),
            height=5,
        )
        self.reg_frame.grid(row=1, column=0, columnspan=3, sticky="nsew", pady=6)
        af.rowconfigure(1, weight=1)
        af.columnconfigure(2, weight=1)

    # ---------------- 数据 ----------------
    def refresh(self):
        self.search_patient()
        self.load_schedules()
        self.load_registrations()

    def search_patient(self):
        keyword = self.ent_name.get().strip()
        try:
            rows = db.query(
                "SELECT * FROM dbo.v_PatientList WHERE PatientName LIKE ? ORDER BY PatientID",
                ("%" + keyword + "%",),
            )
        except Exception as exc:  # noqa: BLE001
            self.lbl_info.config(text="查询患者失败：" + str(exc), foreground="#A63A2B")
            return
        fill_tree(self.patient_tree, rows, ("PatientID", "PatientName", "Gender", "Phone", "IDCard"))

    def on_patient(self, _event=None):
        row = selected_row(self.patient_tree)
        if row:
            self.patient = row
            self.lbl_info.config(text="已选患者：%s（编号 %s）" % (row["PatientName"], row["PatientID"]), foreground="#4F6B55")

    def on_schedule(self, _event=None):
        row = selected_row(self.sch_tree)
        if row:
            self.schedule = row
            self.lbl_info.config(
                text="已选排班：%s %s %s（余号 %s）"
                % (row["DeptName"], row["DoctorName"], row["TimeSlot"], row["RemainNo"]),
                foreground="#4F6B55",
            )

    def create_patient(self):
        name = self.ent_name.get().strip()
        phone = self.ent_phone.get().strip()
        idcard = self.ent_idcard.get().strip() or None
        if not name or not phone:
            messagebox.showwarning("提示", "姓名和电话必填", parent=self)
            return
        try:
            rows = db.query(
                "EXEC dbo.sp_SavePatient @PatientName=?, @Gender=?, @BirthDate=?, "
                "@Phone=?, @IDCard=?, @Operator=?",
                (
                    name,
                    self.cmb_gender.get(),
                    self.ent_birth.get().strip() or None,
                    phone,
                    idcard,
                    self.user.get("DisplayName", "挂号员"),
                ),
            )
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("新建患者失败", str(exc), parent=self)
            return
        new_id = rows[0]["PatientID"] if rows else None
        messagebox.showinfo("成功", "患者已建档，编号：%s" % new_id, parent=self)
        self.search_patient()
        self.patient = {"PatientID": new_id, "PatientName": name, "Phone": phone}
        self.lbl_info.config(text="已选患者：%s（编号 %s）" % (name, new_id), foreground="#4F6B55")

    def load_schedules(self):
        work_date = self.ent_date.get().strip()
        if not work_date:
            messagebox.showwarning("提示", "请选择日期", parent=self)
            return
        try:
            rows = db.query("SELECT * FROM dbo.v_DoctorScheduleRemain WHERE WorkDate = ?", (work_date,))
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("查询排班失败", str(exc), parent=self)
            return
        self.schedule_rows = rows
        depts = sorted({r["DeptName"] for r in rows})
        self.cmb_dept["values"] = ["全部"] + depts
        if not self.cmb_dept.get() or self.cmb_dept.get() not in (["全部"] + depts):
            self.cmb_dept.set("全部")
        self.fill_doctors()
        self.apply_schedule_filter()

    def fill_doctors(self):
        dept = self.cmb_dept.get()
        doctors = sorted({r["DoctorName"] for r in self.schedule_rows
                          if dept in ("", "全部", r["DeptName"])})
        self.cmb_doctor["values"] = ["全部"] + doctors
        if self.cmb_doctor.get() not in (["全部"] + doctors):
            self.cmb_doctor.set("全部")
        self.apply_schedule_filter()

    def apply_schedule_filter(self):
        dept = self.cmb_dept.get()
        doctor = self.cmb_doctor.get()
        rows = [r for r in self.schedule_rows
                if dept in ("", "全部", r["DeptName"]) and doctor in ("", "全部", r["DoctorName"])]
        fill_tree(
            self.sch_tree,
            rows,
            ("ScheduleID", "DeptName", "DoctorName", "WorkDate", "TimeSlot", "TotalNo", "UsedNo", "RemainNo", "RegFee"),
        )

    def load_registrations(self):
        work_date = self.ent_date.get().strip()
        try:
            rows = db.query(
                "SELECT * FROM dbo.v_RegistrationList WHERE WorkDate = ? ORDER BY RegID DESC",
                (work_date,),
            )
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("查询挂号单失败", str(exc), parent=self)
            return
        fill_tree(
            self.reg_tree,
            rows,
            ("RegID", "SeqNo", "PatientName", "DoctorName", "TimeSlot", "Status", "RegFee"),
        )

    # ---------------- 操作 ----------------
    def do_register(self):
        if not self.patient:
            messagebox.showwarning("提示", "请先选择一个患者", parent=self)
            return
        schedule = selected_row(self.sch_tree)
        if not schedule:
            messagebox.showwarning("提示", "请先选择一个排班", parent=self)
            return
        try:
            rows = db.query(
                "EXEC dbo.sp_Register @PatientID=?, @ScheduleID=?, @Operator=?, @PayMethod=?",
                (
                    self.patient["PatientID"],
                    schedule["ScheduleID"],
                    self.user.get("DisplayName", "挂号员"),
                    "现金",
                ),
            )
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("挂号失败", str(exc), parent=self)
            return
        if rows:
            messagebox.showinfo(
                "挂号成功",
                "挂号号：%s\n号序：%s\n挂号费：%s 元（现金收讫）"
                % (rows[0]["RegID"], rows[0]["SeqNo"], schedule["RegFee"]),
                parent=self,
            )
        self.refresh()

    def do_cancel(self):
        reg = selected_row(self.reg_tree)
        if not reg:
            messagebox.showwarning("提示", "请在列表中选择要退号的挂号单", parent=self)
            return
        if reg["Status"] != "已挂号":
            messagebox.showwarning("提示", "只有“已挂号”的号可以退", parent=self)
            return
        if not messagebox.askyesno("确认", "确定要退 %s 的号吗？挂号费将原路退回。" % reg["PatientName"], parent=self):
            return
        try:
            db.query(
                "EXEC dbo.sp_CancelRegister @RegID=?, @Operator=?, @PayMethod=?",
                (reg["RegID"], self.user.get("DisplayName", "挂号员"), "现金"),
            )
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("退号失败", str(exc), parent=self)
            return
        messagebox.showinfo("成功", "已退号，号源已恢复", parent=self)
        self.refresh()
