# -*- coding: utf-8 -*-
"""页面包公共小工具（B 组员维护）。

make_tree / fill_tree 让各页面少写重复的 Treeview 代码。
"""
import tkinter as tk
from tkinter import ttk


def make_tree(parent, columns, headings=None, widths=None, height=8):
    """创建带滚动条的表格，返回 (容器, Treeview)。"""
    frame = ttk.Frame(parent)
    tree = ttk.Treeview(frame, columns=columns, show="headings", height=height)
    for i, col in enumerate(columns):
        tree.heading(col, text=(headings[i] if headings else col))
        tree.column(col, width=(widths[i] if widths else 90), anchor="w")
    ysb = ttk.Scrollbar(frame, orient="vertical", command=tree.yview)
    tree.configure(yscrollcommand=ysb.set)
    tree.pack(side="left", fill="both", expand=True)
    ysb.pack(side="right", fill="y")
    tree._rows = {}
    return frame, tree


def fill_tree(tree, rows, columns):
    """用 list[dict] 填充表格；每行原始数据保存在 tree._rows 里。"""
    tree.delete(*tree.get_children())
    tree._rows = {}
    for row in rows:
        values = ["" if row.get(c) is None else row.get(c) for c in columns]
        iid = tree.insert("", "end", values=values)
        tree._rows[iid] = row


def selected_row(tree):
    """返回当前选中行的原始 dict；未选中返回 None。"""
    iid = tree.selection()
    if not iid:
        return None
    return tree._rows.get(iid[0])