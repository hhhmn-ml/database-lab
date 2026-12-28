# -*- coding: utf-8 -*-
"""读取数据库连接配置。

优先级：环境变量（TCM_DB_SERVER 等） > config.ini
config.ini 的查找位置：
  1) 打包成 exe 后：exe 所在目录（TCMOutpatient.exe 旁边）
  2) 源码运行时：本文件所在目录（app/）
  3) 当前工作目录
config.ini 不提交到 Git（见 .gitignore），只提交 config.ini.example。
"""
import configparser
import os
import pathlib
import sys


def _candidate_paths():
    paths = []
    if getattr(sys, "frozen", False):
        paths.append(pathlib.Path(sys.executable).resolve().parent / "config.ini")
    paths.append(pathlib.Path(__file__).resolve().parent / "config.ini")
    paths.append(pathlib.Path.cwd() / "config.ini")
    return paths


def _find_ini():
    for p in _candidate_paths():
        if p.exists():
            return p
    return None


INI_PATH = _find_ini()


def load_config():
    if INI_PATH is None:
        raise FileNotFoundError(
            "找不到 config.ini。请把 config.ini.example 复制为 config.ini"
            "（源码运行时放 app/ 目录，exe 运行时放 exe 同目录），"
            "并按本机情况填写 server / user / password。"
        )
    parser = configparser.ConfigParser()
    parser.read(INI_PATH, encoding="utf-8")
    if "database" not in parser:
        raise ValueError("config.ini 中缺少 [database] 段")
    cfg = dict(parser["database"])

    # 允许用环境变量覆盖，方便换机器
    env_map = {
        "server": "TCM_DB_SERVER",
        "database": "TCM_DB_NAME",
        "user": "TCM_DB_USER",
        "password": "TCM_DB_PASSWORD",
        "driver": "TCM_DB_DRIVER",
    }
    for key, env in env_map.items():
        if os.environ.get(env):
            cfg[key] = os.environ[env]

    for key in ("server", "database", "user", "password", "driver"):
        if not cfg.get(key):
            raise ValueError("config.ini 的 [database] 缺少配置项：%s" % key)
    return cfg


DB_CONFIG = load_config()