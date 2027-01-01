# -*- coding: utf-8 -*-
"""代煎管理页（C 组员维护）。

页面契约：DecoctionPage(parent, conn, user)，提供 refresh()。
状态机：待接单 -> 煎制中 -> 已完成 -> 已取药，只能按顺序走，非法跳转会被触发器拦截。
"""
import tkinter as tk
from tkinter import messagebox, ttk

import db
from pages import fill_tree, make_tree, selected_row


class DecoctionPage(ttk.Frame):
    def __init__(self, parent, conn, user):
        super().__init__(parent)
        self.user = user or {}
        self.conn = conn
        self.decoct = None
        self.build()
        self.refresh()

    def build(self):
        top = ttk.Frame(self)
        top.pack(fill="x", padx=8, pady=4)
        ttk.Button(top, text="刷新", command=self.refresh).pack(side="left")
        self.lbl_info = ttk.Label(top, text="请选择一张代煎工单", foreground="#4F6B55")
        self.lbl_info.pack(side="left", padx=12)

        lf = ttk.LabelFrame(self, text="代煎工单", padding=6)
        lf.pack(fill="both", expand=True, padx=8, pady=4)
        self.tree_frame, self.tree = make_tree(
            lf,
            ("DecoctID", "OrderNo", "PatientName", "DoctorName", "Status", "AcceptTime", "FinishTime", "PickupType"),
            ("工单号", "工单编号", "患者", "医师", "状态", "接单时间", "完成时间", "取药方式"),
            (60, 100, 90, 80, 70, 140, 140, 70),
            height=14,
        )
        self.tree_frame.pack(fill="both", expand=True)
        self.tree.bind("<<TreeviewSelect>>", self.on_select)

        bf = ttk.Frame(lf)
        bf.pack(fill="x", pady=6)
        ttk.Button(bf, text="接单（待接单→煎制中）", command=self.accept, style="Accent.TButton").pack(side="left", padx=4)
        ttk.Label(bf, text="取药方式").pack(side="left", padx=(12, 4))
        self.cmb_pickup = ttk.Combobox(bf, values=["自取", "配送"], width=6, state="readonly")
        self.cmb_pickup.set("自取")
        self.cmb_pickup.pack(side="left")
        ttk.Button(bf, text="完成（煎制中→已完成）", command=self.finish, style="Accent.TButton").pack(side="left", padx=8)
        ttk.Button(bf, text="取药（已完成→已取药）", command=self.pickup, style="Accent.TButton").pack(side="left", padx=4)

    def refresh(self):
        try:
            rows = db.query(
                "SELECT * FROM dbo.v_DecoctionProgress ORDER BY DecoctID DESC"
            )
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("加载失败", str(exc), parent=self)
            return
        fill_tree(
            self.tree, rows,
            ("DecoctID", "OrderNo", "PatientName", "DoctorName", "Status",
             "AcceptTime", "FinishTime", "PickupType"),
        )

    def on_select(self, _event=None):
        row = selected_row(self.tree)
        if not row:
            return
        self.decoct = row
        self.lbl_info.config(
            text="已选工单 %s（%s，当前状态：%s）" % (row["OrderNo"], row["PatientName"], row["Status"]),
            foreground="#4F6B55",
        )

    def _call(self, proc, extra=""):
        if not self.decoct:
            messagebox.showwarning("提示", "请先选择一张代煎工单", parent=self)
            return
        sql = "EXEC dbo.%s @DecoctID=?, %s@Operator=?" % (proc, extra)
        params = [self.decoct["DecoctID"]]
        if extra:
            params.append(self.cmb_pickup.get())
        params.append(self.user.get("DisplayName", "煎药室"))
        try:
            db.query(sql, tuple(params))
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("操作失败", str(exc), parent=self)
            return
        messagebox.showinfo("成功", "操作完成", parent=self)
        self.decoct = None
        self.lbl_info.config(text="请选择下一张代煎工单", foreground="#4F6B55")
        self.refresh()

    def accept(self):
        self._call("sp_AcceptDecoction")

    def finish(self):
        self._call("sp_FinishDecoction", "@PickupType=?, ")

    def pickup(self):
        self._call("sp_PickupDecoction")
