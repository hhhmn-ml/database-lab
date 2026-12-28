# -*- coding: utf-8 -*-
"""公共数据库连接层（A 组长维护，R2 之后冻结）。

约定：
- 连接 autocommit=True：事务边界全部在存储过程里，页面只负责调用；
- 只提供 get_connection / query / execute / close 四个函数；
- 页面一律用 ? 占位符传参，禁止把用户输入拼进 SQL。
"""
import pyodbc

from config import DB_CONFIG

_conn = None


def get_connection():
    """返回全局唯一连接（惰性创建）。"""
    global _conn
    if _conn is None:
        conn_str = (
            "DRIVER={%(driver)s};SERVER=%(server)s;DATABASE=%(database)s;"
            "UID=%(user)s;PWD=%(password)s;TrustServerCertificate=yes;Encrypt=no"
        ) % DB_CONFIG
        _conn = pyodbc.connect(conn_str, autocommit=True)
    return _conn


def query(sql, params=()):
    """执行查询/存储过程，返回 list[dict]；没有结果集时返回 []。"""
    cur = get_connection().cursor()
    cur.execute(sql, params)
    if cur.description is None:
        cur.close()
        return []
    columns = [d[0] for d in cur.description]
    rows = [dict(zip(columns, row)) for row in cur.fetchall()]
    cur.close()
    return rows


def execute(sql, params=()):
    """执行无结果集语句，返回受影响行数。"""
    cur = get_connection().cursor()
    cur.execute(sql, params)
    rowcount = cur.rowcount
    cur.close()
    return rowcount


def close():
    """关闭连接（退出程序时调用）。"""
    global _conn
    if _conn is not None:
        _conn.close()
        _conn = None