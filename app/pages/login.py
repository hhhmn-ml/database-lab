# -*- coding: utf-8 -*-
"""登录对话框（A 组长维护）。

页面契约：login_dialog(root, conn=None) -> dict | None
返回 sp_Login 的结果行：UserID / Username / RoleCode / DisplayName / DoctorID
"""
import tkinter as tk
from tkinter import messagebox, ttk

import db

# 与主窗口一致的中医配色
CREAM = "#FBF4E4"
BROWN = "#6B4A32"
BROWN_DARK = "#4A3323"
RED = "#A63A2B"
BG = "#F5EFE1"
MUTED = "#8A7C66"


class LoginDialog(tk.Toplevel):
    def __init__(self, parent):
        super().__init__(parent)
        self.title("TCMOutpatient 登录")
        self.resizable(False, False)
        self.result = None
        self.grab_set()
        self.configure(bg=BG)

        # 顶部深褐题头
        band = tk.Frame(self, bg=BROWN, height=74)
        band.pack(fill="x")
        band.pack_propagate(False)
        tk.Label(
            band, text="中 医 门 诊", bg=BROWN, fg=CREAM,
            font=("KaiTi", 20, "bold"),
        ).pack(side="left", padx=(20, 12))
        tk.Label(
            band, text="诊疗服务管理系统", bg=BROWN, fg="#D9C7AC",
            font=("Microsoft YaHei UI", 10),
        ).pack(side="left", pady=(26, 0))

        frame = ttk.Frame(self, padding=(26, 20))
        frame.pack(fill="both", expand=True)

        ttk.Label(frame, text="账号").grid(row=0, column=0, sticky="w", pady=8)
        self.ent_user = ttk.Entry(frame, width=26)
        self.ent_user.grid(row=0, column=1, pady=8)

        ttk.Label(frame, text="密码").grid(row=1, column=0, sticky="w", pady=8)
        self.ent_pwd = ttk.Entry(frame, width=26, show="*")
        self.ent_pwd.grid(row=1, column=1, pady=8)

        ttk.Button(
            frame, text="登  录", command=self.on_login, style="Accent.TButton"
        ).grid(row=2, column=0, columnspan=2, sticky="ew", pady=(16, 8), ipady=3)

        ttk.Label(
            frame,
            text="测试账号：reg01 / doc01 / phar01 / cash01 / admin    密码 123456",
            foreground=MUTED,
        ).grid(row=3, column=0, columnspan=2)

        self.ent_user.focus_set()
        self.bind("<Return>", lambda _e: self.on_login())
        self.update_idletasks()
        self.lift()
        self.focus_force()
        self._center(parent)

    def _center(self, parent):
        """把登录框放到屏幕中央，避免出现在角落。"""
        try:
            self.update_idletasks()
            w, h = self.winfo_width(), self.winfo_height()
            sw, sh = self.winfo_screenwidth(), self.winfo_screenheight()
            self.geometry("+%d+%d" % ((sw - w) // 2, (sh - h) // 3))
        except Exception:  # noqa: BLE001
            pass

    def on_login(self):
        username = self.ent_user.get().strip()
        password = self.ent_pwd.get()
        if not username or not password:
            messagebox.showwarning("提示", "请输入账号和密码", parent=self)
            return
        try:
            rows = db.query(
                "EXEC dbo.sp_Login @Username=?, @Password=?",
                (username, password),
            )
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("登录失败", str(exc), parent=self)
            return
        if not rows:
            messagebox.showerror("登录失败", "账号或密码错误", parent=self)
            return
        self.result = rows[0]
        self.destroy()


def login_dialog(root, conn=None):
    """弹出登录框，返回 user 字典或 None（关闭窗口即取消登录）。"""
    dialog = LoginDialog(root)
    root.wait_window(dialog)
    return dialog.result
