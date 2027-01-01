# -*- coding: utf-8 -*-
"""药房调剂页（C 组员维护）。

页面契约：PharmacyPage(parent, conn, user)，提供 refresh()。
流程：选“待审方”处方 -> 看明细 -> 点“审方调剂”（sp_Dispense，扣库存、生成代煎工单）
"""
import tkinter as tk
from tkinter import messagebox, ttk

import db
from pages import fill_tree, make_tree, selected_row


class PharmacyPage(ttk.Frame):
    def __init__(self, parent, conn, user):
        super().__init__(parent)
        self.user = user or {}
        self.conn = conn
        self.presc_id = None
        self.build()
        self.refresh()

    def build(self):
        top = ttk.Frame(self)
        top.pack(fill="x", padx=8, pady=4)
        ttk.Button(top, text="刷新", command=self.refresh).pack(side="left")
        self.lbl_info = ttk.Label(top, text="请选择一张“待审方”的处方", foreground="#4F6B55")
        self.lbl_info.pack(side="left", padx=12)

        pf = ttk.LabelFrame(self, text="待审方处方", padding=6)
        pf.pack(fill="x", padx=8, pady=4)
        self.presc_frame, self.presc_tree = make_tree(
            pf,
            ("PrescID", "PatientName", "DoctorName", "PrescType", "Doses", "TotalAmount", "Status"),
            ("处方号", "患者", "医师", "类型", "剂数", "金额", "状态"),
            (60, 100, 90, 80, 50, 80, 70),
            height=8,
        )
        self.presc_frame.pack(fill="x")
        self.presc_tree.bind("<<TreeviewSelect>>", self.on_presc)

        df = ttk.LabelFrame(self, text="处方明细（调剂前核对）", padding=6)
        df.pack(fill="both", expand=True, padx=8, pady=4)
        ttk.Button(df, text="审方调剂（扣库存）", command=self.do_dispense, style="Accent.TButton").pack(anchor="w")
        self.item_frame, self.item_tree = make_tree(
            df,
            ("DrugName", "DosePerDose", "Doses", "Unit", "LineAmount", "StockQty"),
            ("药品", "每剂用量", "剂数", "单位", "行金额", "当前库存"),
            (150, 80, 60, 50, 80, 90),
            height=10,
        )
        self.item_frame.pack(fill="both", expand=True, pady=4)

        af = ttk.LabelFrame(self, text="库存预警（低于安全库存）", padding=6)
        af.pack(fill="x", padx=8, pady=4)
        self.alert_frame, self.alert_tree = make_tree(
            af,
            ("DrugCode", "DrugName", "Unit", "StockQty", "SafetyStock", "Gap"),
            ("编码", "药品", "单位", "库存", "安全库存", "缺口"),
            (80, 140, 50, 70, 80, 70),
            height=4,
        )
        self.alert_frame.pack(fill="x")
        self.alert_tree.bind("<<TreeviewSelect>>", lambda _e: None)

    def refresh(self):
        try:
            rows = db.query(
                "SELECT * FROM dbo.v_PrescriptionList WHERE Status = N'待审方' ORDER BY PrescID"
            )
            alerts = db.query("SELECT * FROM dbo.v_DrugStockAlert ORDER BY Gap DESC")
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("加载失败", str(exc), parent=self)
            return
        fill_tree(
            self.presc_tree, rows,
            ("PrescID", "PatientName", "DoctorName", "PrescType", "Doses", "TotalAmount", "Status"),
        )
        fill_tree(
            self.alert_tree, alerts,
            ("DrugCode", "DrugName", "Unit", "StockQty", "SafetyStock", "Gap"),
        )

    def on_presc(self, _event=None):
        row = selected_row(self.presc_tree)
        if not row:
            return
        self.presc_id = row["PrescID"]
        self.lbl_info.config(
            text="已选处方 %s（%s，%s 剂，%.2f 元）"
            % (self.presc_id, row["PatientName"], row["Doses"], float(row["TotalAmount"])),
            foreground="#4F6B55",
        )
        try:
            items = db.query(
                "SELECT * FROM dbo.v_PrescriptionDetail WHERE PrescID = ? ORDER BY DrugID",
                (self.presc_id,),
            )
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("加载明细失败", str(exc), parent=self)
            return
        fill_tree(
            self.item_tree, items,
            ("DrugName", "DosePerDose", "Doses", "Unit", "LineAmount", "StockQty"),
        )

    def do_dispense(self):
        if not self.presc_id:
            messagebox.showwarning("提示", "请先选择一张处方", parent=self)
            return
        if not messagebox.askyesno("确认", "确认审方并调剂这张处方吗？将扣减药品库存。", parent=self):
            return
        try:
            rows = db.query(
                "EXEC dbo.sp_Dispense @PrescID=?, @Operator=?",
                (self.presc_id, self.user.get("DisplayName", "药师")),
            )
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("调剂失败", str(exc), parent=self)
            return
        decoct = rows[0].get("DecoctID") if rows else None
        extra = "，已生成代煎工单 %s" % decoct if decoct else ""
        messagebox.showinfo("成功", "调剂完成，库存已扣减%s" % extra, parent=self)
        self.presc_id = None
        self.lbl_info.config(text="请继续选择下一张处方", foreground="#4F6B55")
        self.refresh()
