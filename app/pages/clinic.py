# -*- coding: utf-8 -*-
"""接诊开方页（B 组员维护）。

页面契约：ClinicPage(parent, conn, user)，提供 refresh()。
流程：选当日挂号单 -> 保存就诊（sp_CreateVisit）-> 新建处方（sp_CreatePrescription）
      -> 逐味加药（sp_AddPrescItem）-> 提交审方（sp_SubmitPrescription）
"""
import datetime
import tkinter as tk
from tkinter import messagebox, ttk

import db
from pages import fill_tree, make_tree, selected_row


class ClinicPage(ttk.Frame):
    def __init__(self, parent, conn, user):
        super().__init__(parent)
        self.user = user or {}
        self.conn = conn
        self.reg = None
        self.visit_id = None
        self.presc_id = None
        self.drugs = []
        self.drug_map = {}
        self.build()
        self.refresh()

    # ---------------- 界面 ----------------
    def build(self):
        bar = ttk.Frame(self)
        bar.pack(fill="x", padx=8, pady=4)
        ttk.Label(bar, text="就诊日期").pack(side="left")
        self.ent_date = ttk.Entry(bar, width=12)
        self.ent_date.insert(0, datetime.date.today().isoformat())
        self.ent_date.pack(side="left", padx=4)
        ttk.Button(bar, text="查询挂号", command=self.load_regs).pack(side="left")
        self.lbl_patient = ttk.Label(bar, text="未选择患者", foreground="#4F6B55")
        self.lbl_patient.pack(side="left", padx=16)

        left = ttk.Frame(self)
        left.pack(side="left", fill="y", padx=8, pady=4)

        ttk.Label(left, text="当日挂号单").pack(anchor="w")
        self.reg_frame, self.reg_tree = make_tree(
            left,
            ("RegID", "SeqNo", "PatientName", "TimeSlot", "Status"),
            ("挂号号", "号序", "患者", "时段", "状态"),
            (60, 50, 100, 60, 70),
            height=12,
        )
        self.reg_frame.pack(fill="x")
        self.reg_tree.bind("<<TreeviewSelect>>", self.on_reg)

        ttk.Label(left, text="既往就诊").pack(anchor="w", pady=(10, 0))
        self.his_frame, self.his_tree = make_tree(
            left,
            ("VisitTime", "Syndrome", "DoctorName"),
            ("时间", "证型", "医师"),
            (130, 110, 80),
            height=8,
        )
        self.his_frame.pack(fill="x")

        right = ttk.Frame(self)
        right.pack(side="left", fill="both", expand=True, padx=8, pady=4)

        # 接诊表单
        vf = ttk.LabelFrame(right, text="接诊（保存后产生就诊记录）", padding=6)
        vf.pack(fill="x")

        fields = [
            ("主诉", "ent_chief"), ("四诊", "ent_four"), ("证型", "ent_syndrome"),
            ("治法", "ent_treat"), ("诊断", "ent_diag"),
        ]
        for i, (label, attr) in enumerate(fields):
            ttk.Label(vf, text=label).grid(row=i, column=0, sticky="w", pady=2)
            ent = ttk.Entry(vf, width=42)
            ent.grid(row=i, column=1, sticky="ew", pady=2)
            setattr(self, attr, ent)
        vf.columnconfigure(1, weight=1)
        ttk.Button(vf, text="保存就诊", command=self.save_visit, style="Accent.TButton").grid(row=5, column=1, sticky="w", pady=6)
        self.lbl_visit = ttk.Label(vf, text="请选择一条“已挂号”的挂号单", foreground="#8A7C66")
        self.lbl_visit.grid(row=6, column=1, sticky="w")

        # 开方
        pf = ttk.LabelFrame(right, text="开方（保存就诊后才能开方）", padding=6)
        pf.pack(fill="both", expand=True, pady=6)

        row1 = ttk.Frame(pf)
        row1.pack(fill="x")
        ttk.Label(row1, text="处方类型").pack(side="left")
        self.cmb_type = ttk.Combobox(row1, values=["中药饮片", "中成药"], width=10, state="readonly")
        self.cmb_type.set("中药饮片")
        self.cmb_type.pack(side="left", padx=4)
        ttk.Label(row1, text="剂数").pack(side="left")
        self.ent_doses = ttk.Spinbox(row1, from_=1, to=30, width=5)
        self.ent_doses.set(7)
        self.ent_doses.pack(side="left", padx=4)
        self.var_decoct = tk.BooleanVar(value=True)
        ttk.Checkbutton(row1, text="代煎", variable=self.var_decoct).pack(side="left", padx=4)
        ttk.Label(row1, text="煎法").pack(side="left")
        self.ent_method = ttk.Entry(row1, width=10)
        self.ent_method.insert(0, "代煎")
        self.ent_method.pack(side="left", padx=4)
        ttk.Button(row1, text="新建处方", command=self.new_prescription, style="Accent.TButton").pack(side="left", padx=8)
        self.lbl_presc = ttk.Label(row1, text="处方：未创建", foreground="#4F6B55")
        self.lbl_presc.pack(side="left", padx=8)

        row2 = ttk.Frame(pf)
        row2.pack(fill="x", pady=6)
        ttk.Label(row2, text="药品").pack(side="left")
        self.cmb_drug = ttk.Combobox(row2, width=28, state="readonly")
        self.cmb_drug.pack(side="left", padx=4)
        ttk.Label(row2, text="每剂用量").pack(side="left")
        self.ent_dose = ttk.Entry(row2, width=8)
        self.ent_dose.insert(0, "10")
        self.ent_dose.pack(side="left", padx=4)
        ttk.Label(row2, text="用法").pack(side="left")
        self.ent_usage = ttk.Entry(row2, width=8)
        self.ent_usage.insert(0, "水煎服")
        self.ent_usage.pack(side="left", padx=4)
        ttk.Button(row2, text="添加", command=self.add_item).pack(side="left", padx=4)
        ttk.Button(row2, text="删除选中", command=self.remove_item).pack(side="left", padx=4)

        self.item_frame, self.item_tree = make_tree(
            pf,
            ("DrugName", "DosePerDose", "Unit", "Doses", "UsageText", "LineAmount"),
            ("药品", "每剂用量", "单位", "剂数", "用法", "行金额"),
            (150, 80, 50, 50, 100, 80),
            height=4,
        )

        # 优先为提交审方按钮和处方金额预留空间
        row3 = ttk.Frame(pf)
        row3.pack(side="bottom", fill="x")

        # 药品明细表根据剩余空间自动调整大小
        self.item_frame.pack(fill="both", expand=True, pady=4)
        ttk.Button(row3, text="提交审方", command=self.submit_prescription, style="Accent.TButton").pack(side="left")
        self.lbl_total = ttk.Label(row3, text="处方金额：0.00 元", foreground="#4F6B55")
        self.lbl_total.pack(side="left", padx=16)

    # ---------------- 数据 ----------------
    def refresh(self):
        self.load_drugs()
        self.load_regs()

    def load_drugs(self):
        try:
            self.drugs = db.query("SELECT * FROM dbo.v_DrugList ORDER BY DrugCode")
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("加载药品失败", str(exc), parent=self)
            self.drugs = []
        self.drug_map = {}
        values = []
        for d in self.drugs:
            text = "%s（%s，¥%s/%s，库存%s%s）" % (
               d["DrugName"], d["Category"], d["UnitPrice"],
               d["Unit"], d["StockQty"], d["Unit"]
            )
            values.append(text)
            self.drug_map[text] = d
        self.cmb_drug["values"] = values
        if values:
            self.cmb_drug.set(values[0])

    def load_regs(self):
        work_date = self.ent_date.get().strip()
        try:
            rows = db.query(
                "SELECT * FROM dbo.v_RegistrationList WHERE WorkDate = ? ORDER BY ScheduleID, SeqNo",
                (work_date,),
            )
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("查询挂号失败", str(exc), parent=self)
            return
        fill_tree(self.reg_tree, rows, ("RegID", "SeqNo", "PatientName", "TimeSlot", "Status"))

    def load_history(self, patient_id):
        try:
            rows = db.query(
                "SELECT * FROM dbo.v_VisitHistory WHERE PatientID = ? ORDER BY VisitTime DESC",
                (patient_id,),
            )
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("查询既往就诊失败", str(exc), parent=self)
            return
        fill_tree(self.his_tree, rows, ("VisitTime", "Syndrome", "DoctorName"))

    def on_reg(self, _event=None):
        row = selected_row(self.reg_tree)
        if not row:
            return
        self.reg = row
        self.visit_id = None
        self.presc_id = None
        self.lbl_patient.config(text="%s  %s  手机 %s" % (row["PatientName"], row["Gender"], row["Phone"]))
        self.load_history(row["PatientID"])
        if row["Status"] == "已挂号":
            self.lbl_visit.config(text="可以选择接诊，填写病历后点“保存就诊”", foreground="#4F6B55")
        else:
            self.lbl_visit.config(text="该挂号单状态：%s（已接诊可在“既往就诊”查看）" % row["Status"], foreground="#8A7C66")
        self.lbl_presc.config(text="处方：未创建", foreground="#4F6B55")
        self.lbl_total.config(text="处方金额：0.00 元")
        fill_tree(self.item_tree, [], ("DrugName", "DosePerDose", "Unit", "Doses", "UsageText", "LineAmount"))

    # ---------------- 操作 ----------------
    def save_visit(self):
        if not self.reg:
            messagebox.showwarning("提示", "请先选择一条挂号单", parent=self)
            return
        if self.reg["Status"] != "已挂号":
            messagebox.showwarning("提示", "只有“已挂号”的挂号单可以接诊", parent=self)
            return
        try:
            rows = db.query(
                "EXEC dbo.sp_CreateVisit @RegID=?, @Chief=?, @FourExam=?, @Syndrome=?, "
                "@Treatment=?, @Diagnosis=?, @Operator=?",
                (
                    self.reg["RegID"],
                    self.ent_chief.get().strip(),
                    self.ent_four.get().strip(),
                    self.ent_syndrome.get().strip(),
                    self.ent_treat.get().strip(),
                    self.ent_diag.get().strip(),
                    self.user.get("DisplayName", "医师"),
                ),
            )
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("保存就诊失败", str(exc), parent=self)
            return
        self.visit_id = rows[0]["VisitID"] if rows else None
        self.lbl_visit.config(text="就诊记录已保存：%s，可以开方" % self.visit_id, foreground="#3F6B4A")
        messagebox.showinfo("成功", "就诊记录已保存（VisitID=%s）" % self.visit_id, parent=self)
        self.load_regs()
        self.load_history(self.reg["PatientID"])

    def new_prescription(self):
        if not self.visit_id:
            messagebox.showwarning("提示", "请先保存就诊记录，再开处方", parent=self)
            return
        try:
            doses = int(self.ent_doses.get())
        except ValueError:
            messagebox.showwarning("提示", "剂数必须是整数", parent=self)
            return
        try:
            rows = db.query(
                "EXEC dbo.sp_CreatePrescription @VisitID=?, @PrescType=?, @Doses=?, "
                "@DecoctMethod=?, @NeedDecoction=?, @Operator=?",
                (
                    self.visit_id,
                    self.cmb_type.get(),
                    doses,
                    self.ent_method.get().strip(),
                    1 if self.var_decoct.get() else 0,
                    self.user.get("DisplayName", "医师"),
                ),
            )
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("新建处方失败", str(exc), parent=self)
            return
        self.presc_id = rows[0]["PrescID"] if rows else None
        self.lbl_presc.config(text="处方 %s（草稿）" % self.presc_id, foreground="#4F6B55")
        fill_tree(self.item_tree, [], ("DrugName", "DosePerDose", "Unit", "Doses", "UsageText", "LineAmount"))
        self.lbl_total.config(text="处方金额：0.00 元")
        messagebox.showinfo("成功", "处方草稿已创建，处方号：%s" % self.presc_id, parent=self)

    def add_item(self):
        if not self.presc_id:
            messagebox.showwarning("提示", "请先点“新建处方”", parent=self)
            return
        drug = self.drug_map.get(self.cmb_drug.get())
        if not drug:
            messagebox.showwarning("提示", "请选择药品", parent=self)
            return
        try:
            dose = float(self.ent_dose.get())
        except ValueError:
            messagebox.showwarning("提示", "每剂用量必须是数字", parent=self)
            return
        try:
            rows = db.query(
                "EXEC dbo.sp_AddPrescItem @PrescID=?, @DrugID=?, @DosePerDose=?, "
                "@UsageText=?, @Operator=?",
                (
                    self.presc_id, drug["DrugID"], dose,
                    self.ent_usage.get().strip(),
                    self.user.get("DisplayName", "医师"),
                ),
            )
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("添加药品失败", str(exc), parent=self)
            return
        self.load_items(rows[0]["TotalAmount"] if rows else None)

    def remove_item(self):
        if not self.presc_id:
            messagebox.showwarning("提示", "请先点“新建处方”", parent=self)
            return
        row = selected_row(self.item_tree)
        if not row:
            messagebox.showwarning("提示", "请在明细里选择要删除的药", parent=self)
            return
        try:
            rows = db.query(
                "EXEC dbo.sp_RemovePrescItem @PrescID=?, @DrugID=?, @Operator=?",
                (self.presc_id, row["DrugID"], self.user.get("DisplayName", "医师")),
            )
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("删除药品失败", str(exc), parent=self)
            return
        self.load_items(rows[0]["TotalAmount"] if rows else None)

    def load_items(self, total=None):
        rows = db.query("SELECT * FROM dbo.v_PrescriptionDetail WHERE PrescID = ? ORDER BY DrugID", (self.presc_id,))
        fill_tree(
            self.item_tree, rows,
            ("DrugName", "DosePerDose", "Unit", "Doses", "UsageText", "LineAmount"),
        )
        if total is None and rows:
            total = sum(float(r["LineAmount"]) for r in rows)
        self.lbl_total.config(text="处方金额：%.2f 元" % (float(total or 0)))

    def submit_prescription(self):
        if not self.presc_id:
            messagebox.showwarning("提示", "请先开方", parent=self)
            return
        try:
            db.query(
                "EXEC dbo.sp_SubmitPrescription @PrescID=?, @Operator=?",
                (self.presc_id, self.user.get("DisplayName", "医师")),
            )
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("提交审方失败", str(exc), parent=self)
            return
        messagebox.showinfo("成功", "处方已提交审方，请让药师在“药房调剂”里处理", parent=self)
        self.lbl_presc.config(text="处方 %s（待审方）" % self.presc_id, foreground="#3F6B4A")
        self.presc_id = None