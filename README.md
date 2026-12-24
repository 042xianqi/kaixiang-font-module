# KAIYANG · TPTQ圆体 字体模块

作者 KAIYANG · 字体来源 酷安 · 自研版本从 0.0.1 起。

## 目录

| 目录 | 内容 |
|---|---|
| `模块/` | KernelSU 模块源码（脚本、WebUI、预置 XML、module.prop） |
| `构建脚本/` | 字体构建/验证/打包自研脚本 + 两份源 ttf |
| `文档/` | 版本记录、生效逻辑与扩展点、审核送审 |
| `产物/` | 打包输出（gitignore，不进 git） |
| `_build/` | 构建中间产物（gitignore，不进 git） |

## 构建

```sh
cd 构建脚本
python3 build_final.py     # 生成 _build/final.ttf 与 MiSansLatinVF.ttf
python3 verify_final.py    # 17 项断言
python3 pack_module.py     # 输出 产物/kaixiang_font_v0.0.1.zip
```

## 版本与仓库

- 版本唯一数据源：`模块/module.prop` 的 `version`；WebUI 顶栏与安装提示实时读取。
- 本地 git：`master`；云端：`https://github.com/042xianqi/kaixiang-font-module`（`main`）。
- 详见 `文档/版本记录.md`、`文档/生效逻辑与扩展点.md`。
