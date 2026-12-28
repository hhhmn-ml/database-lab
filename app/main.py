# -*- coding: utf-8 -*-
"""程序入口（B 组员维护）。

流程：登录（sp_Login）-> 主窗口（顶部标题栏 + 左侧导航 + 内容区）-> 进入主界面。
页面采用“延迟导入”：某人还没提交自己的页面时，对应 Tab 会显示“模块尚未就绪”，
这样三个人可以各自先提交、后集成，不会互相卡住。

另外：数据库配置（config.ini）在程序启动时才读取，
读不到时会弹出中文提示，而不是抛一串 traceback。
"""
import importlib
import os
import tkinter as tk
from tkinter import messagebox, ttk

# db 在 main() 里延迟导入（读取 config.ini 失败时要弹提示）
db = None

# Tab 标题 -> (模块路径, 类名)
PAGE_SPECS = {
    "挂号": ("pages.register", "RegisterPage"),
    "接诊开方": ("pages.clinic", "ClinicPage"),
    "药房调剂": ("pages.pharmacy", "PharmacyPage"),
    "代煎管理": ("pages.decoction", "DecoctionPage"),
    "收费": ("pages.payment", "PaymentPage"),
    "统计报表": ("pages.report", "ReportPage"),
}

# 角色 -> 可见 Tab（与 30_seed_master.sql 里的 5 个测试账号对应）
ROLE_PAGES = {
    "registrar": ["挂号"],
    "doctor": ["接诊开方"],
    "pharmacist": ["药房调剂", "代煎管理"],
    "cashier": ["收费"],
    "admin": ["挂号", "接诊开方", "药房调剂", "代煎管理", "收费", "统计报表"],
}

ROLE_NAMES = {
    "registrar": "挂号员",
    "doctor": "医师",
    "pharmacist": "药师",
    "cashier": "收费员",
    "admin": "管理员",
}

# 中医风格配色：宣纸底、深褐、朱红、竹青
PALETTE = {
    "bg": "#F5EFE1",        # 宣纸底色
    "card": "#FFFDF6",      # 表格/输入区浅底
    "ink": "#2F2A24",       # 墨色文字
    "muted": "#8A7C66",     # 次要文字
    "brown": "#6B4A32",     # 主色（深褐）
    "brown_dark": "#4A3323",  # 侧栏/状态栏
    "red": "#A63A2B",       # 朱红（强调）
    "red_hover": "#8E2F22",
    "bamboo": "#4F6B55",    # 竹青（提示文字）
    "line": "#D8C7A8",      # 边框线
    "head": "#EADFC7",      # 表头
    "cream": "#FBF4E4",     # 深色底上的浅字
}


def setup_style(root):
    """统一设置 ttk 样式，让所有页面自动带上中医配色。"""
    style = ttk.Style(root)
    try:
        style.theme_use("clam")
    except Exception:  # noqa: BLE001
        pass

    root.configure(bg=PALETTE["bg"])
    style.configure(
        ".",
        background=PALETTE["bg"],
        foreground=PALETTE["ink"],
        font=("Microsoft YaHei UI", 10),
        bordercolor=PALETTE["line"],
        lightcolor=PALETTE["line"],
        darkcolor=PALETTE["line"],
        troughcolor=PALETTE["bg"],
        focuscolor=PALETTE["brown"],
    )
    style.configure("TFrame", background=PALETTE["bg"])
    style.configure(
        "TLabelframe",
        background=PALETTE["bg"],
        bordercolor=PALETTE["line"],
        relief="solid",
        borderwidth=1,
    )
    style.configure(
        "TLabelframe.Label",
        background=PALETTE["bg"],
        foreground=PALETTE["brown"],
        font=("Microsoft YaHei UI", 10, "bold"),
    )
    style.configure("TLabel", background=PALETTE["bg"], foreground=PALETTE["ink"])

    style.configure(
        "TButton",
        background=PALETTE["brown"],
        foreground=PALETTE["cream"],
        borderwidth=0,
        padding=(12, 6),
        font=("Microsoft YaHei UI", 10),
    )
    style.map(
        "TButton",
        background=[("pressed", PALETTE["brown_dark"]), ("active", PALETTE["red"])],
        foreground=[("disabled", PALETTE["muted"])],
    )
    style.configure(
        "Accent.TButton",
        background=PALETTE["red"],
        foreground="#FFFDF6",
        borderwidth=0,
        padding=(12, 6),
        font=("Microsoft YaHei UI", 10, "bold"),
    )
    style.map(
        "Accent.TButton",
        background=[("pressed", PALETTE["red_hover"]), ("active", PALETTE["red_hover"])],
    )

    style.configure(
        "TEntry",
        fieldbackground="#FFFFFF",
        foreground=PALETTE["ink"],
        bordercolor=PALETTE["line"],
        padding=4,
        insertcolor=PALETTE["ink"],
    )
    style.configure(
        "TCombobox",
        fieldbackground="#FFFFFF",
        foreground=PALETTE["ink"],
        bordercolor=PALETTE["line"],
        padding=3,
    )
    style.map(
        "TCombobox",
        fieldbackground=[("readonly", "#FFFFFF")],
        foreground=[("readonly", PALETTE["ink"])],
        selectbackground=[("readonly", PALETTE["head"])],
        selectforeground=[("readonly", PALETTE["ink"])],
    )
    style.configure("TSpinbox", fieldbackground="#FFFFFF", bordercolor=PALETTE["line"], padding=3)
    style.configure("TCheckbutton", background=PALETTE["bg"], foreground=PALETTE["ink"])

    style.configure("TNotebook", background=PALETTE["bg"], borderwidth=0, tabmargins=(4, 4, 4, 0))
    style.configure(
        "TNotebook.Tab",
        background=PALETTE["line"],
        foreground=PALETTE["ink"],
        padding=(14, 7),
        font=("Microsoft YaHei UI", 10),
    )
    style.map(
        "TNotebook.Tab",
        background=[("selected", PALETTE["brown"])],
        foreground=[("selected", PALETTE["cream"])],
    )

    style.configure(
        "Treeview",
        background=PALETTE["card"],
        fieldbackground=PALETTE["card"],
        foreground=PALETTE["ink"],
        rowheight=28,
        borderwidth=0,
        font=("Microsoft YaHei UI", 10),
    )
    style.configure(
        "Treeview.Heading",
        background=PALETTE["head"],
        foreground=PALETTE["brown_dark"],
        relief="flat",
        font=("Microsoft YaHei UI", 10, "bold"),
    )
    style.map(
        "Treeview",
        background=[("selected", PALETTE["red"])],
        foreground=[("selected", "#FFFDF6")],
    )
    style.configure(
        "Vertical.TScrollbar",
        background=PALETTE["line"],
        troughcolor=PALETTE["bg"],
        bordercolor=PALETTE["bg"],
        arrowcolor=PALETTE["brown"],
    )


def _login(root):
    """登录对话框；登录模块还没提交时给出提示。"""
    try:
        from pages.login import login_dialog
    except Exception as exc:  # noqa: BLE001
        messagebox.showerror("提示", "登录模块尚未就绪：\n%s" % exc)
        return None
    return login_dialog(root, None)


def _build_page(title, container, user):
    """按约定构造页面；模块还没就绪时放一个占位页。"""
    module_name, class_name = PAGE_SPECS[title]
    try:
        module = importlib.import_module(module_name)
        page_class = getattr(module, class_name)
        return page_class(container, db.get_connection(), user)
    except Exception as exc:  # noqa: BLE001
        frame = ttk.Frame(container)
        ttk.Label(
            frame,
            text="模块尚未就绪：%s\n\n%s" % (title, exc),
            foreground=PALETTE["muted"],
            justify="left",
        ).pack(padx=30, pady=30)
        return frame


def main():
    global db
    root = tk.Tk()
    root.withdraw()

    # 启动时才导入 db：config.ini 缺失 / 配置错误时给中文提示
    try:
        import db as _db
        db = _db
    except Exception as exc:  # noqa: BLE001
        messagebox.showerror(
            "启动失败",
            "读取数据库配置失败：\n\n%s\n\n"
            "请确认 config.ini 已放在本程序（或源码的 app 目录）旁边，"
            "并填好 server / database / user / password / driver。" % exc,
        )
        root.destroy()
        return

    setup_style(root)

    try:
        # 演示/调试用：设置环境变量 TCM_AUTO_LOGIN=reg01:123456 可跳过登录框
        auto_login = os.environ.get("TCM_AUTO_LOGIN", "")
        if ":" in auto_login:
            _name, _pwd = auto_login.split(":", 1)
            _rows = db.query("EXEC dbo.sp_Login @Username=?, @Password=?", (_name, _pwd))
            user = _rows[0] if _rows else None
            if not user:
                messagebox.showerror("登录失败", "TCM_AUTO_LOGIN 账号或密码错误")
                root.destroy()
                return
        else:
            user = _login(root)
    except Exception as exc:  # noqa: BLE001
        messagebox.showerror("连接数据库失败", str(exc))
        root.destroy()
        return

    if not user:
        root.destroy()
        return

    root.deiconify()
    root.title(
        "TCMOutpatient 中医门诊一体化诊疗服务管理系统 - %s（%s）"
        % (user.get("DisplayName", ""), ROLE_NAMES.get(user.get("RoleCode"), user.get("RoleCode", "")))
    )
    root.geometry("1360x820")
    root.minsize(1200, 680)

    titles = ROLE_PAGES.get(user.get("RoleCode"), [])
    if not titles:
        messagebox.showinfo("提示", "当前角色没有可用页面，请检查账号角色：" + str(user.get("RoleCode")))
        root.destroy()
        return

    # ---------- 顶部标题栏 ----------
    header = tk.Frame(root, bg=PALETTE["brown"], height=70)
    header.pack(fill="x")
    header.pack_propagate(False)
    tk.Label(
        header, text="中医门诊一体化诊疗服务管理系统",
        bg=PALETTE["brown"], fg=PALETTE["cream"], font=("KaiTi", 21, "bold"),
    ).pack(side="left", padx=(20, 10))
    tk.Label(
        header, text="TCM Outpatient Management",
        bg=PALETTE["brown"], fg="#D9C7AC", font=("Georgia", 10),
    ).pack(side="left", padx=(0, 10), pady=(26, 0))
    tk.Label(
        header,
        text="%s · %s" % (user.get("DisplayName", ""), ROLE_NAMES.get(user.get("RoleCode"), "")),
        bg=PALETTE["brown"], fg=PALETTE["cream"], font=("Microsoft YaHei UI", 10),
    ).pack(side="right", padx=20)

    # ---------- 底部状态栏（先 pack，保证贴底） ----------
    status = tk.Frame(root, bg=PALETTE["brown_dark"], height=26)
    status.pack(side="bottom", fill="x")
    status.pack_propagate(False)
    tk.Label(
        status, text="数据库：SQL Server · TCMOutpatient",
        bg=PALETTE["brown_dark"], fg="#E7DCC8", font=("Microsoft YaHei UI", 9),
    ).pack(side="left", padx=12)
    tk.Label(
        status, text="课程设计原型 v1.0",
        bg=PALETTE["brown_dark"], fg="#B9A88F", font=("Microsoft YaHei UI", 9),
    ).pack(side="right", padx=12)

    # ---------- 主体：左侧导航 + 右侧内容 ----------
    body = tk.Frame(root, bg=PALETTE["bg"])
    body.pack(fill="both", expand=True)
    sidebar = tk.Frame(body, bg=PALETTE["brown_dark"], width=168)
    sidebar.pack(side="left", fill="y")
    sidebar.pack_propagate(False)
    content = tk.Frame(body, bg=PALETTE["bg"])
    content.pack(side="left", fill="both", expand=True)

    pages = {}
    nav_buttons = {}

    def show(title):
        for t, btn in nav_buttons.items():
            btn.configure(bg=PALETTE["red"] if t == title else PALETTE["brown_dark"])
        frame = pages.get(title)
        if frame is None:
            frame = _build_page(title, content, user)
            pages[title] = frame
        elif hasattr(frame, "refresh"):
            try:
                frame.refresh()
            except Exception:  # noqa: BLE001
                pass
        for f in pages.values():
            f.pack_forget()
        frame.pack(fill="both", expand=True, padx=14, pady=12)

    tk.Label(
        sidebar, text="功能导航", bg=PALETTE["brown_dark"], fg="#B9A88F",
        font=("Microsoft YaHei UI", 9), anchor="w", padx=18,
    ).pack(fill="x", pady=(14, 6))

    for title in titles:
        btn = tk.Button(
            sidebar, text="  " + title, command=lambda t=title: show(t),
            bg=PALETTE["brown_dark"], fg="#F3EADA",
            activebackground=PALETTE["red"], activeforeground="#FFFFFF",
            relief="flat", bd=0, anchor="w", padx=14, pady=14,
            font=("Microsoft YaHei UI", 11), cursor="hand2",
        )
        btn.pack(fill="x")
        nav_buttons[title] = btn

    tk.Label(
        sidebar, text="中医门诊 · 课程设计", bg=PALETTE["brown_dark"], fg="#8A7A63",
        font=("Microsoft YaHei UI", 8), anchor="w", padx=18,
    ).pack(side="bottom", fill="x", pady=10)

    # 演示/截图用：TCM_START_PAGE 指定打开后先显示哪个页面
    start_page = os.environ.get("TCM_START_PAGE", "")
    show(start_page if start_page in titles else titles[0])

    def on_close():
        try:
            db.close()
        finally:
            root.destroy()

    root.protocol("WM_DELETE_WINDOW", on_close)
    root.mainloop()


if __name__ == "__main__":
    main()